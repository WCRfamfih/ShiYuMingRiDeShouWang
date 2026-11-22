(() => {
  "use strict";

  const model = window.DialogueModel;
  const $ = id => document.getElementById(id);
  const styleFields = [...$("styleForm").querySelectorAll("[data-style]")];
  const editHistory = [];
  const redoHistory = [];
  const maxHistory = 100;
  const historyBudget = 4 * 1024 * 1024;
  const endKey = "@end";
  const paletteNames = { text: "正文", emphasis: "强调", clue: "线索", danger: "警示" };
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
  let doc = model.fresh(true);
  let current = doc.entry;
  let paragraphIndex = 0;
  let selection = [0, 0];
  let handle = null;
  let projectFile = null;
  let fileName = "";
  let saved = JSON.stringify(doc);
  let preview = null;
  let animationFrame = 0;
  let noticeTimeout = 0;
  let fileBusy = false;
  let listLimit = 100;
  let documentKey = 0;

  function element(tag, className, text = "") {
    const item = document.createElement(tag);
    if (className) item.className = className;
    if (text) item.textContent = text;
    return item;
  }

  function makeButton(label, action, className = "") {
    const button = element("button", className, label);
    button.type = "button";
    button.addEventListener("click", action);
    return button;
  }

  function fillSelect(select, options, selected) {
    select.replaceChildren();
    for (const [value, label] of options) select.append(new Option(label, value));
    select.value = selected;
  }

  function currentLine() {
    return doc.nodes.find(line => line.id === current) ?? doc.nodes[0];
  }

  function notify(text) {
    const notice = $("notification");
    const activeDialog = [...document.querySelectorAll("dialog[open]")].at(-1);
    (activeDialog ?? document.body).append(notice);
    notice.textContent = text;
    notice.hidden = false;
    clearTimeout(noticeTimeout);
    noticeTimeout = setTimeout(() => { notice.hidden = true; }, 4200);
  }

  function check(render = true) {
    const report = model.validate(doc);
    if (render) {
      const entries = $("diagnostics");
      entries.replaceChildren();
      for (const [list, warning] of [[report.errors, false], [report.warnings, true]]) {
        for (const issue of list) {
          const item = element("li");
          item.append(makeButton((issue.id ? "[" + issue.id + "] " : "") + issue.message, () => {
            if (issue.id && doc.nodes.some(line => line.id === issue.id)) selectLine(issue.id);
            else notify(issue.message);
          }, warning ? "quiet warning" : "quiet"));
          entries.append(item);
        }
      }
      const state = $("validationState");
      state.textContent = report.errors.length ? report.errors.length + " 项待修正" : report.warnings.length ? report.warnings.length + " 项提醒" : "通过";
      state.classList.toggle("invalid", report.errors.length > 0);
    }
    return report;
  }

  function snapshot() {
    return { data: JSON.stringify(doc), current, paragraphIndex };
  }

  function updateHeader() {
    const dirty = JSON.stringify(doc) !== saved;
    $("documentTitle").textContent = doc.title || "未命名对白";
    const status = $("fileStatus");
    status.textContent = (projectFile ? "项目 · " + projectFile.path : fileName || "本地草稿") + (dirty ? " · 未保存" : "");
    status.classList.toggle("dirty", dirty);
    $("undo").disabled = editHistory.length === 0;
    $("redo").disabled = redoHistory.length === 0;
    for (const action of ["newFile", "openFile", "saveAs", "saveFile"]) $(action).disabled = fileBusy;
  }

  function record(before, repaint = false) {
    if (before.data !== JSON.stringify(doc)) {
      editHistory.push(before);
      if (editHistory.length > maxHistory) editHistory.shift();
      let stored = editHistory.reduce((total, entry) => total + entry.data.length, 0);
      while (editHistory.length > 1 && stored > historyBudget) stored -= editHistory.shift().data.length;
      redoHistory.length = 0;
    }
    if (repaint) renderAll();
    else {
      updateHeader();
      renderList();
      check();
      loadPreview(current, false);
    }
  }

  function undo(redo = false) {
    const source = redo ? redoHistory : editHistory;
    const target = redo ? editHistory : redoHistory;
    const frame = source.pop();
    if (!frame) return;
    target.push(snapshot());
    doc = JSON.parse(frame.data);
    current = frame.current;
    paragraphIndex = frame.paragraphIndex;
    selection = [0, 0];
    renderAll();
  }

  function renderAll() {
    const line = currentLine();
    current = line.id;
    paragraphIndex = Math.min(paragraphIndex, line.paragraphs.length - 1);
    updateHeader();
    renderList();
    renderLine(line);
    check();
    loadPreview(current, false);
    workspace.refreshGraph();
  }

  function renderList() {
    const root = $("lineList");
    const query = $("lineSearch").value.trim().toLowerCase();
    root.replaceChildren();
    let count = 0;
    for (const line of doc.nodes) {
      const excerpt = line.paragraphs.map(model.textOf).join(" ");
      const name = doc.speakers[line.speaker];
      if (query && ![line.id, name, excerpt].some(value => value.toLowerCase().includes(query))) continue;
      count++;
      if (count > listLimit) continue;
      const item = makeButton("", () => selectLine(line.id), "line-item");
      item.setAttribute("aria-current", String(line.id === current));
      const caption = element("span", "line-caption");
      caption.append(element("span", "", name + " · " + line.id));
      if (doc.entry === line.id) caption.append(element("span", "entry", "入口"));
      item.append(caption, element("span", "line-excerpt", excerpt || "空白对白"));
      root.append(item);
    }
    if (!count) root.append(element("p", "muted", "没有匹配的对白句。"));
    else if (count > listLimit) root.append(makeButton("再显示 100 句", () => {
      listLimit += 100;
      renderList();
    }));
  }

  function selectLine(id) {
    current = id;
    paragraphIndex = 0;
    selection = [0, 0];
    renderAll();
  }

  function renderLine(line) {
    $("lineId").value = line.id;
    fillSelect($("speaker"), Object.entries(doc.speakers).filter(([key]) => key === "player" || key === "npc"), line.speaker);
    $("makeEntry").disabled = line.id === doc.entry;
    $("deleteLine").disabled = doc.nodes.length <= 1;
    renderParagraphs();
    renderFlow(line);
    renderIncoming(line);
    renderStyle();
  }

  function captureSelection(index, area) {
    paragraphIndex = index;
    selection = [area.selectionStart, area.selectionEnd];
    $("paragraphs").querySelectorAll(".paragraph").forEach((card, n) => card.classList.toggle("active", n === index));
    renderStyle();
  }

  function renderParagraphs() {
    const root = $("paragraphs");
    root.replaceChildren();
    const line = currentLine();
    line.paragraphs.forEach((paragraph, index) => {
      const card = element("div", "paragraph" + (index === paragraphIndex ? " active" : ""));
      const heading = element("div", "paragraph-top");
      heading.append(element("span", "", "段落 " + (index + 1)));
      if (line.paragraphs.length > 1) heading.append(makeButton("删除段落", () => {
        const before = snapshot();
        line.paragraphs.splice(index, 1);
        paragraphIndex = Math.max(0, Math.min(index, line.paragraphs.length - 1));
        selection = [0, 0];
        record(before, true);
      }, "quiet"));
      const area = element("textarea");
      area.value = model.textOf(paragraph);
      area.rows = 2;
      area.setAttribute("aria-label", "段落 " + (index + 1) + " 正文");
      const summary = element("p", "paragraph-effects");
      summary.textContent = paragraphSummary(paragraph);
      let beforeSelection = null;
      let compositionSelection = null;
      let composing = false;

      function storeText(priorSelection) {
        const before = snapshot();
        const updated = model.replaceText(paragraph, area.value, priorSelection);
        if (updated.length > 1) {
          const tailCaret = area.selectionStart - area.value.lastIndexOf("\n", area.selectionStart - 1) - 1;
          line.paragraphs.splice(index, 1, ...updated);
          paragraphIndex = index + updated.length - 1;
          selection = [Math.max(0, tailCaret), Math.max(0, tailCaret)];
          record(before, true);
          const next = root.querySelectorAll("textarea")[paragraphIndex];
          next.focus();
          next.setSelectionRange(Math.min(next.value.length, selection[0]), Math.min(next.value.length, selection[1]));
        } else {
          paragraph.runs = updated[0].runs;
          summary.textContent = paragraphSummary(paragraph);
          captureSelection(index, area);
          record(before);
        }
        beforeSelection = null;
      }

      area.addEventListener("beforeinput", event => {
        if (!composing && !event.isComposing) beforeSelection = [area.selectionStart, area.selectionEnd];
      });
      area.addEventListener("compositionstart", () => {
        composing = true;
        compositionSelection = [area.selectionStart, area.selectionEnd];
      });
      area.addEventListener("compositionend", () => {
        composing = false;
        storeText(compositionSelection);
      });
      area.addEventListener("input", event => {
        if (!composing && !event.isComposing) storeText(beforeSelection);
      });
      for (const type of ["focus", "mouseup", "select", "keyup"]) area.addEventListener(type, () => {
        if (!composing) captureSelection(index, area);
      });
      card.append(heading, area, summary);
      root.append(card);
    });
  }

  function paragraphSummary(paragraph) {
    const count = paragraph.runs.filter(run => Object.keys(run.style ?? {}).length).length;
    const definitions = [];
    if (paragraph.style?.cps !== undefined) definitions.push(paragraph.style.cps + " 字/秒");
    if (paragraph.style?.theme !== undefined) definitions.push(paletteNames[paragraph.style.theme] ?? paragraph.style.theme);
    if (paragraph.style?.shake_px !== undefined) definitions.push(paragraph.style.shake_px ? "段落抖动" : "段落静止");
    if (count) definitions.push(count + " 处文字效果");
    return definitions.join(" · ");
  }

  function getStyleTarget() {
    const line = currentLine();
    const paragraph = line.paragraphs[paragraphIndex];
    const scope = $("styleScope").value;
    if (scope === "line") return { style: line.style ?? {}, object: line, canEdit: true, caption: "作用于整句" };
    if (scope === "paragraph") return { style: paragraph.style ?? {}, object: paragraph, canEdit: true, caption: "作用于段落 " + (paragraphIndex + 1) };
    const sample = model.textOf(paragraph).slice(...selection);
    if (!sample) return { style: {}, canEdit: false, caption: "先在正文中选中文字" };
    const runs = model.clip(paragraph.runs, ...selection);
    const first = runs[0]?.style ?? {};
    const common = Object.fromEntries(Object.entries(first).filter(([key, value]) => runs.every(run => run.style?.[key] === value)));
    return { style: common, paragraph, canEdit: true, caption: "选中「" + [...sample].slice(0, 18).join("") + ([...sample].length > 18 ? "…" : "") + "」" };
  }

  function renderStyle() {
    const target = getStyleTarget();
    $("styleSelection").textContent = target.caption;
    $("resetStyle").disabled = !target.canEdit;
    for (const field of styleFields) {
      const key = field.dataset.style;
      field.disabled = !target.canEdit;
      if (key === "theme") {
        fillSelect(field, [["", "继承"], ...Object.keys(doc.palette).map(id => [id, paletteNames[id] ?? id])], target.style[key] ?? "");
      } else {
        field.value = target.style[key] ?? "";
      }
    }
    $("shakeMode").disabled = !target.canEdit;
    $("shakeMode").value = target.style.shake_px === undefined ? "" : target.style.shake_px === 0 ? "off" : "on";
  }

  function editStyle(patch, clear = false) {
    const target = getStyleTarget();
    if (!target.canEdit) return;
    const before = snapshot();
    if (target.object) {
      const next = clear ? {} : model.patchStyle(target.style, patch);
      if (Object.keys(next).length) target.object.style = next;
      else delete target.object.style;
    } else {
      model.applyRange(target.paragraph, ...selection, patch, clear);
    }
    document.querySelectorAll(".paragraph-effects").forEach((summary, index) => {
      summary.textContent = paragraphSummary(currentLine().paragraphs[index]);
    });
    renderStyle();
    record(before);
  }

  function targetOptions() {
    return [[endKey, "结束对白"], ...doc.nodes.map(line => [line.id, line.id + " · " + (model.textOf(line.paragraphs[0]).slice(0, 16) || "空白对白")])];
  }

  function targetSelect(target, onChange, label) {
    if (doc.nodes.length > 80) {
      const title = target == null ? "结束对白" : target;
      const trigger = makeButton(title + "　⌄", () => workspace.pickTarget(onChange));
      trigger.setAttribute("aria-label", label + "：" + title);
      return trigger;
    }
    const select = element("select");
    select.setAttribute("aria-label", label);
    fillSelect(select, targetOptions(), target ?? endKey);
    select.addEventListener("change", () => onChange(select.value === endKey ? null : select.value));
    return select;
  }

  function updateTarget(object, key, value) {
    const before = snapshot();
    object[key] = value;
    record(before, true);
  }

  function jumpAction(target) {
    const jump = makeButton("查看", () => selectLine(target), "quiet");
    jump.disabled = target === null || target === undefined;
    return jump;
  }

  function renderFlow(line) {
    const box = $("flowFields");
    box.replaceChildren();
    $("flowMode").value = line.choices?.length ? "choices" : "next";
    if (!line.choices?.length) {
      const row = element("div", "target-row");
      row.append(targetSelect(line.next, target => updateTarget(line, "next", target), "下一句"), jumpAction(line.next));
      box.append(row);
      return;
    }
    line.choices.forEach((choice, index) => {
      const row = element("div", "choice-row");
      const label = element("input");
      label.value = choice.label;
      label.placeholder = "选项文字";
      label.setAttribute("aria-label", "选项 " + (index + 1) + " 文字");
      label.addEventListener("input", () => {
        const before = snapshot();
        choice.label = label.value;
        record(before);
      });
      const remove = makeButton("删除", () => {
        const before = snapshot();
        line.choices.splice(index, 1);
        if (!line.choices.length) {
          delete line.choices;
          line.next = null;
        }
        record(before, true);
      }, "quiet danger");
      row.append(label, targetSelect(choice.target, target => updateTarget(choice, "target", target), "选项 " + (index + 1) + " 去向"), jumpAction(choice.target), remove);
      box.append(row);
    });
    box.append(makeButton("＋ 添加选项", () => {
      const before = snapshot();
      line.choices.push({ label: "", target: null });
      record(before, true);
    }, "add-option"));
  }

  function renderIncoming(line) {
    const box = $("incomingLinks");
    box.replaceChildren();
    const incoming = model.graph(doc).incoming.get(line.id) ?? [];
    if (!incoming.length) return;
    const links = element("div", "link-list");
    for (const edge of incoming.slice(0, 8)) {
      links.append(makeButton(edge.from + " · " + edge.label, () => selectLine(edge.from), "quiet mini"));
    }
    if (incoming.length > 8) links.append(makeButton("查看全部 " + incoming.length + " 个引用", () => workspace.openGraph(line.id), "mini"));
    box.append(element("h3", "", "上游引用"), links);
  }

  function loadPreview(id, play) {
    cancelAnimationFrame(animationFrame);
    const line = doc.nodes.find(item => item.id === id);
    if (!line) return;
    const prepared = model.effects(doc, line);
    const text = $("previewText");
    text.replaceChildren();
    $("previewChoices").replaceChildren();
    $("previewChoices").style.visibility = "hidden";
    $("previewSpeaker").textContent = doc.speakers[line.speaker];
    text.parentElement.classList.toggle("npc", line.speaker === "npc");
    for (const role of ["player", "npc"]) {
      const dot = $(role === "player" ? "previewActorPlayer" : "previewActorNpc");
      dot.textContent = doc.speakers[role];
      dot.classList.toggle("speaking", role === line.speaker);
    }
    const glyphs = [];
    for (const paragraph of prepared.paragraphs) {
      const row = element("p", "preview-paragraph");
      for (const glyph of paragraph) {
        const span = element("span", "preview-glyph", glyph.text);
        span.style.color = doc.palette[glyph.style.theme];
        span.classList.toggle("shake", glyph.style.shake_px > 0);
        row.append(span);
        glyphs.push({ ...glyph, span });
      }
      text.append(row);
    }
    const timed = play && prepared.duration > 0;
    preview = {
      line, glyphs, revealed: 0, playing: timed,
      start: performance.now(), complete: !timed
    };
    text.scrollTop = 0;
    for (const choice of line.choices ?? []) {
      const button = makeButton(choice.label || "空白选项", () => {
        if (preview.complete) feedPreview(choice.target);
      });
      $("previewChoices").append(button);
    }
    if (!timed) revealAll();
    else {
      $("previewStatus").textContent = "正在展开 · 可立即显示整句";
      $("previewNext").textContent = "展开整句";
      $("previewNext").disabled = false;
    }
    $("previewTime").textContent = prepared.duration.toFixed(2) + " s";
    if (timed || glyphs.some(glyph => glyph.style.shake_px > 0 && !reducedMotion.matches)) animationFrame = requestAnimationFrame(animate);
  }

  function revealAll() {
    for (const glyph of preview.glyphs) glyph.span.classList.add("revealed");
    preview.revealed = preview.glyphs.length;
    preview.playing = false;
    preview.complete = true;
    const choices = preview.line.choices?.length;
    $("previewChoices").style.visibility = "visible";
    $("previewStatus").textContent = choices ? "选择一项以继续对白" : "已显示整句";
    $("previewNext").textContent = preview.line.next ? "下一句" : "结束预览";
    $("previewNext").disabled = Boolean(choices);
  }

  function animate(now) {
    if (!preview) return;
    const time = (now - preview.start) / 1000;
    while (preview.playing && preview.revealed < preview.glyphs.length && preview.glyphs[preview.revealed].time <= time) {
      const glyph = preview.glyphs[preview.revealed++];
      glyph.span.classList.add("revealed");
      const container = $("previewText");
      const bottom = glyph.span.offsetTop + glyph.span.offsetHeight - container.offsetTop;
      if (bottom > container.scrollTop + container.clientHeight) container.scrollTop = bottom - container.clientHeight + 9;
    }
    if (preview.playing && preview.revealed === preview.glyphs.length) revealAll();
    const fract = value => value - Math.floor(value);
    let shaking = false;
    if (!reducedMotion.matches) {
      for (const glyph of preview.glyphs.slice(0, preview.revealed)) {
        if (glyph.style.shake_px <= 0) continue;
        const tick = Math.floor(time * glyph.style.shake_hz);
        const x = fract(Math.sin((glyph.index + 1) * 12.9898 + tick * 78.233) * 43758.5453) * 2 - 1;
        const y = fract(Math.sin((glyph.index + 1) * 93.9898 + tick * 27.719) * 24634.6345) * 2 - 1;
        glyph.span.style.transform = "translate(" + (x * glyph.style.shake_px) + "px," + (y * glyph.style.shake_px) + "px)";
        shaking = true;
      }
    }
    if (preview.playing || shaking) animationFrame = requestAnimationFrame(animate);
  }

  function feedPreview(target) {
    if (target === null || target === undefined) {
      cancelAnimationFrame(animationFrame);
      $("previewStatus").textContent = "对白已结束";
      $("previewNext").disabled = true;
      for (const button of $("previewChoices").children) button.disabled = true;
    } else {
      loadPreview(target, true);
    }
  }

  function canDiscard() {
    return JSON.stringify(doc) === saved || window.confirm("当前对白有未保存的改动。继续并放弃这些改动？");
  }

  function resetDocument(next, name, fileHandle, project = null, selectedLine = null) {
    doc = next;
    documentKey++;
    current = doc.nodes.some(line => line.id === selectedLine) ? selectedLine : doc.entry;
    paragraphIndex = 0;
    selection = [0, 0];
    fileName = name;
    handle = fileHandle;
    projectFile = project;
    saved = JSON.stringify(doc);
    editHistory.length = 0;
    redoHistory.length = 0;
    listLimit = 100;
    $("lineSearch").value = "";
    renderAll();
  }

  async function readFile(file, fileHandle = null) {
    try {
      const incoming = JSON.parse((await file.text()).replace(/^\uFEFF/, ""));
      const { errors } = model.validate(incoming);
      if (errors.length) throw new Error((errors[0].id ? "[" + errors[0].id + "] " : "") + errors[0].message);
      resetDocument(model.clone(incoming), file.name, fileHandle);
    } catch (error) {
      notify("无法打开文件。 " + error.message);
    }
  }

  async function openFile() {
    if (!canDiscard()) return;
    if (window.showOpenFilePicker) {
      try {
        const [fileHandle] = await window.showOpenFilePicker({ multiple: false, types: [{ description: "对白 JSON", accept: { "application/json": [".json"] } }] });
        await readFile(await fileHandle.getFile(), fileHandle);
        return;
      } catch (error) {
        if (error.name === "AbortError") return;
      }
    }
    $("fileInput").click();
  }

  async function saveFile(asNew) {
    if (fileBusy) return;
    if (check().errors.length) {
      notify("请先修正左侧文件检查中的问题。");
      return;
    }
    const savedSnapshot = JSON.stringify(doc);
    const data = JSON.stringify(doc, null, 2) + "\n";
    const name = fileName.split("/").at(-1) || (doc.title || "dialogue").replace(/[<>:"/\\|?*]/g, "-") + ".dialogue.json";
    fileBusy = true;
    updateHeader();
    if (projectFile && !asNew) {
      try {
        const { revision } = await workspace.saveProject(projectFile.path, JSON.parse(savedSnapshot), projectFile.revision);
        projectFile.revision = revision;
        saved = savedSnapshot;
        notify("已保存到项目 · " + projectFile.path);
      } catch (error) {
        notify(error.message);
      } finally {
        fileBusy = false;
        updateHeader();
      }
      return;
    }
    try {
      let target = asNew ? null : handle;
      if (!target && window.showSaveFilePicker) {
        target = await window.showSaveFilePicker({ suggestedName: name, types: [{ description: "对白 JSON", accept: { "application/json": [".json"] } }] });
      }
      if (target) {
        const writer = await target.createWritable();
        await writer.write(data);
        await writer.close();
        if (!projectFile) {
          handle = target;
          fileName = target.name;
          saved = savedSnapshot;
        }
        updateHeader();
        notify("已保存 " + target.name);
        return;
      }
    } catch (error) {
      if (error.name === "AbortError") return;
    } finally {
      fileBusy = false;
      updateHeader();
    }
    const url = URL.createObjectURL(new Blob([data], { type: "application/json;charset=utf-8" }));
    const link = element("a");
    link.href = url;
    link.download = name;
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    if (!projectFile) {
      saved = savedSnapshot;
      fileName = name;
    }
    updateHeader();
    notify("已下载 " + name);
  }

  function newLineId() {
    let next = doc.nodes.length + 1;
    while (doc.nodes.some(item => item.id === "line_" + next)) next++;
    return "line_" + next;
  }

  function replaceReferences(from, to) {
    for (const line of doc.nodes) {
      if (line.next === from) line.next = to;
      for (const choice of line.choices ?? []) if (choice.target === from) choice.target = to;
    }
    if (Object.hasOwn(doc.graphPositions ?? {}, from)) {
      const position = doc.graphPositions[from];
      delete doc.graphPositions[from];
      if (to !== null) doc.graphPositions = { ...doc.graphPositions, [to]: position };
      else if (!Object.keys(doc.graphPositions).length) delete doc.graphPositions;
    }
  }

  function paletteRow(id, value, locked = false) {
    const row = element("label", "palette-choice");
    const color = element("input");
    color.type = "color";
    color.value = value;
    color.setAttribute("aria-label", id ? "颜色 " + id : "新主题色");
    const key = element("input");
    key.type = "text";
    key.value = id;
    key.placeholder = "颜色 ID";
    key.readOnly = locked;
    key.setAttribute("aria-label", "颜色 ID");
    row.append(color, key);
    $("paletteFields").append(row);
  }

  function openSettings() {
    const fields = $("settingsForm").elements;
    fields.namedItem("title").value = doc.title || "未命名对白";
    fields.namedItem("player").value = doc.speakers.player;
    fields.namedItem("npc").value = doc.speakers.npc;
    for (const key of ["cps", "shake_px", "shake_hz"]) fields.namedItem(key).value = doc.defaults?.[key] ?? model.defaults[key];
    fillSelect(fields.namedItem("theme"), Object.keys(doc.palette).map(id => [id, paletteNames[id] ?? id]), doc.defaults?.theme ?? "text");
    const catalog = model.metadataOf(doc);
    for (const key of ["chapter", "scene", "summary"]) fields.namedItem(key).value = catalog[key];
    fields.namedItem("tags").value = catalog.tags.join("，");
    fillSelect(fields.namedItem("era"), Object.entries(model.eras), catalog.era);
    fillSelect(fields.namedItem("stage"), Object.entries(model.stages), catalog.stage);
    $("paletteFields").replaceChildren();
    for (const [id, value] of Object.entries(doc.palette)) paletteRow(id, value, true);
    $("settingsError").textContent = "";
    $("settingsDialog").showModal();
  }

  function applySettings(event) {
    event.preventDefault();
    const fields = new FormData(event.currentTarget);
    const colors = Object.create(null);
    for (const row of $("paletteFields").children) {
      const [color, key] = row.querySelectorAll("input");
      const id = key.value.trim();
      if (!model.keyPattern.test(id) || Object.hasOwn(colors, id)) {
        $("settingsError").textContent = "主题色 ID 需要唯一，只能用字母、数字、下划线或连字符。";
        return;
      }
      colors[id] = color.value;
    }
    if (!["title", "player", "npc"].every(key => String(fields.get(key)).trim())) {
      $("settingsError").textContent = "请填写标题和两位说话人的名称。";
      return;
    }
    const before = snapshot();
    doc.title = String(fields.get("title")).trim();
    doc.speakers = { player: String(fields.get("player")).trim(), npc: String(fields.get("npc")).trim() };
    doc.palette = colors;
    doc.defaults = {
      theme: fields.get("theme"), cps: Number(fields.get("cps")),
      shake_px: Number(fields.get("shake_px")), shake_hz: Number(fields.get("shake_hz"))
    };
    doc.catalog = {
      ...doc.catalog,
      chapter: String(fields.get("chapter")).trim(),
      scene: String(fields.get("scene")).trim(),
      era: fields.get("era"),
      stage: fields.get("stage"),
      tags: [...new Set(String(fields.get("tags")).split(/[,，]/).map(tag => tag.trim()).filter(Boolean))],
      summary: String(fields.get("summary")).trim()
    };
    $("settingsDialog").close();
    record(before, true);
  }

  $("lineSearch").addEventListener("input", () => {
    listLimit = 100;
    renderList();
  });
  $("addLine").addEventListener("click", () => {
    const before = snapshot();
    current = newLineId();
    paragraphIndex = 0;
    selection = [0, 0];
    doc.nodes.push({ id: current, speaker: "npc", paragraphs: [{ runs: [] }], next: null });
    record(before, true);
    $("paragraphs").querySelector("textarea").focus();
  });
  function removeLine(id) {
    if (doc.nodes.length <= 1) return false;
    const referenced = doc.nodes.some(line => line.id !== id && (line.next === id || line.choices?.some(choice => choice.target === id)));
    const message = referenced ? "删除此句，并将指向它的跳转改为结束？" : "删除当前对白句？";
    if (!window.confirm(message)) return false;
    const before = snapshot();
    const index = doc.nodes.findIndex(line => line.id === id);
    if (index === -1) return false;
    doc.nodes.splice(index, 1);
    replaceReferences(id, null);
    if (doc.entry === id) doc.entry = doc.nodes[0].id;
    current = doc.nodes[Math.min(index, doc.nodes.length - 1)].id;
    paragraphIndex = 0;
    selection = [0, 0];
    record(before, true);
    return true;
  }
  $("deleteLine").addEventListener("click", () => removeLine(current));
  $("makeEntry").addEventListener("click", () => updateTarget(doc, "entry", current));
  $("lineId").addEventListener("change", event => {
    const id = event.currentTarget.value.trim();
    if (id === current) return;
    if (!model.keyPattern.test(id) || doc.nodes.some(line => line.id === id)) {
      event.currentTarget.value = current;
      notify("请输入唯一的句子 ID，可使用字母、数字、下划线和连字符。");
      return;
    }
    const before = snapshot();
    currentLine().id = id;
    replaceReferences(current, id);
    if (doc.entry === current) doc.entry = id;
    current = id;
    record(before, true);
  });
  $("speaker").addEventListener("change", event => updateTarget(currentLine(), "speaker", event.currentTarget.value));
  $("addParagraph").addEventListener("click", () => {
    const before = snapshot();
    const line = currentLine();
    line.paragraphs.push({ runs: [] });
    paragraphIndex = line.paragraphs.length - 1;
    selection = [0, 0];
    record(before, true);
    $("paragraphs").querySelectorAll("textarea")[paragraphIndex].focus();
  });
  $("styleScope").addEventListener("change", renderStyle);
  $("styleForm").addEventListener("submit", event => event.preventDefault());
  for (const field of styleFields) field.addEventListener("change", () => {
    if (!field.reportValidity()) {
      renderStyle();
      return;
    }
    const key = field.dataset.style;
    const value = field.value === "" ? undefined : key === "theme" ? field.value : Number(field.value);
    editStyle({ [key]: value });
  });
  $("shakeMode").addEventListener("change", event => {
    const mode = event.currentTarget.value;
    const amplitude = getStyleTarget().style.shake_px;
    editStyle({ shake_px: mode === "" ? undefined : mode === "off" ? 0 : Math.max(amplitude || 2, 0.1) });
  });
  $("resetStyle").addEventListener("click", () => editStyle({}, true));
  $("flowMode").addEventListener("change", event => {
    const before = snapshot();
    const line = currentLine();
    if (event.currentTarget.value === "choices") {
      line.choices = [{ label: "", target: line.next ?? null }];
      delete line.next;
    } else {
      line.next = line.choices?.[0]?.target ?? null;
      delete line.choices;
    }
    record(before, true);
  });
  $("previewCurrent").addEventListener("click", () => loadPreview(current, true));
  $("previewFromStart").addEventListener("click", () => {
    if (check().errors.length) notify("请先修正文件检查里的问题。");
    else loadPreview(doc.entry, true);
  });
  $("previewNext").addEventListener("click", () => {
    if (!preview) return;
    if (preview.playing) revealAll();
    else if (!preview.line.choices?.length) feedPreview(preview.line.next);
  });
  $("openFile").addEventListener("click", openFile);
  $("fileInput").addEventListener("change", event => {
    const [file] = event.currentTarget.files;
    event.currentTarget.value = "";
    if (file) readFile(file);
  });
  $("newFile").addEventListener("click", () => {
    if (canDiscard()) resetDocument(model.fresh(), "", null);
  });
  $("saveFile").addEventListener("click", () => saveFile(false));
  $("saveAs").addEventListener("click", () => saveFile(true));
  $("undo").addEventListener("click", () => undo());
  $("redo").addEventListener("click", () => undo(true));
  $("settings").addEventListener("click", openSettings);
  $("cancelSettings").addEventListener("click", () => $("settingsDialog").close());
  $("settingsForm").addEventListener("submit", applySettings);
  $("addColor").addEventListener("click", () => {
    paletteRow("", "#aee1c7");
    $("paletteFields").lastElementChild.querySelector("input[type=text]").focus();
  });

  window.addEventListener("keydown", event => {
    if (!(event.ctrlKey || event.metaKey) || event.isComposing || $("settingsDialog").open) return;
    const key = event.key.toLowerCase();
    if ($("libraryDialog").open) {
      if (key === "s") event.preventDefault();
      return;
    }
    if (key === "s") {
      event.preventDefault();
      saveFile(event.shiftKey);
    } else if (key === "z" || key === "y") {
      event.preventDefault();
      undo(event.shiftKey || key === "y");
    }
  });
  window.addEventListener("beforeunload", event => {
    if (JSON.stringify(doc) !== saved) event.preventDefault();
  });

  const workspace = window.DialogueWorkspace.connect({
    document: () => doc,
    documentKey: () => documentKey,
    currentLine: () => current,
    canUndo: () => editHistory.length > 0,
    undo: () => undo(),
    save: () => saveFile(false),
    editGraph: (mutate, selectedId) => {
      const before = snapshot();
      mutate(doc);
      if (selectedId !== current) {
        current = selectedId;
        paragraphIndex = 0;
        selection = [0, 0];
      }
      record(before, true);
    },
    removeLine,
    projectPath: () => projectFile?.path,
    selectLine,
    canReplace: () => !fileBusy && canDiscard(),
    canManage: path => projectFile?.path !== path || (!fileBusy && JSON.stringify(doc) === saved),
    managed: (oldPath, result) => {
      if (projectFile?.path !== oldPath) return;
      if (result) {
        resetDocument(result.document, result.path, null, { path: result.path, revision: result.revision }, current);
      } else {
        resetDocument(doc, "", null, null, current);
      }
    },
    open: (next, path, revision, selectedLine) => resetDocument(next, path, null, { path, revision }, selectedLine),
    attach: (path, revision, snapshot) => {
      projectFile = { path, revision };
      handle = null;
      fileName = path;
      saved = JSON.stringify(snapshot);
      updateHeader();
    },
    notify
  });

  renderAll();
})();
