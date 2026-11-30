(() => {
  "use strict";

  const model = window.DialogueModel;
  const $ = id => document.getElementById(id);
  const order = new Intl.Collator("zh-CN", { numeric: true, sensitivity: "base" });

  async function request(path, options) {
    let response;
    try {
      response = await fetch(path, { ...options, cache: "no-store" });
    } catch {
      throw new Error("无法连接对白项目库，请确认本地编辑器服务已启动。");
    }
    if (!response.headers.get("content-type")?.includes("application/json")) {
      throw new Error("项目库需要新版 localhost 服务，请重启对白编辑器。");
    }
    const data = await response.json();
    if (!response.ok) throw new Error(data.error);
    return data;
  }

  const fileUrl = path => "/api/dialogues/file?" + new URLSearchParams({ path });
  const json = body => ({ headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
  const words = text => text.trim().toLocaleLowerCase().split(/\s+/).filter(Boolean);
  const matches = (parts, needles) => {
    const corpus = parts.join("\n").toLocaleLowerCase();
    return needles.every(word => corpus.includes(word));
  };
  const wordsOfLine = line => line.paragraphs.map(model.textOf).join(" ");
  const sorted = (items, key) => [...items].sort((a, b) => order.compare(key(a), key(b)));

  function el(tag, className, content = "") {
    const node = document.createElement(tag);
    node.className = className;
    node.textContent = content;
    return node;
  }

  function button(label, action, className = "quiet") {
    const node = el("button", className, label);
    node.type = "button";
    node.addEventListener("click", action);
    return node;
  }

  function groupBy(items, getKey) {
    const groups = new Map();
    for (const item of items) {
      const key = getKey(item);
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key).push(item);
    }
    return groups;
  }

  function snippet(line, query) {
    const text = (line.text + " " + line.options).replace(/\s+/g, " ").trim();
    const index = query.map(word => text.toLocaleLowerCase().indexOf(word)).find(start => start >= 0) ?? 0;
    const start = Math.max(0, index - 18);
    return (start ? "…" : "") + text.slice(start, start + 88) + (text.length > start + 88 ? "…" : "");
  }

  function connect(editor) {
    let catalogue = [];
    let chapterNames = [];
    let loading = false;
    let projectError = "";
    let projectLimit = 100;
    let targetLimit = 80;
    let targetHandler = null;
    let timer;
    let managedFile = null;
    let restoring = false;
    const moreMatches = new Set();
    const collapsedChapters = new Set();
    const defaultChapter = "未归类章节";
    const defaultScene = "未归类场景";

    function schedule(action) {
      clearTimeout(timer);
      timer = setTimeout(action, 90);
    }

    async function refresh() {
      if (loading) return;
      const results = $("libraryResults");
      const scroll = results.scrollTop;
      loading = true;
      projectError = "";
      renderLibrary();
      try {
        const data = await request("/api/dialogues");
        catalogue = sorted(data.dialogues, item => item.title + " " + item.path);
        chapterNames = sorted(data.chapters, value => value);
      } catch (error) {
        projectError = error.message;
      } finally {
        loading = false;
        renderLibrary();
        results.scrollTop = scroll;
      }
    }

    async function openProject(item, lineId = null) {
      if (!editor.canReplace()) return;
      try {
        const payload = await request(fileUrl(item.path));
        const check = model.validate(payload.document);
        if (check.errors.length) throw new Error(check.errors[0].message);
        editor.open(payload.document, item.path, payload.revision, lineId);
        if ($("libraryDialog").open) $("libraryDialog").close();
      } catch (error) {
        editor.notify("无法打开对白。 " + error.message);
      }
    }

    function makeCard(result, query) {
      const { file, hits } = result;
      const meta = file.catalog;
      const card = el("article", "catalog-card" + (editor.projectPath() === file.path ? " current" : ""));
      const row = el("div", "catalog-card-row");
      const body = el("div", "catalog-card-body");
      const title = el("div", "catalog-title");
      title.append(el("h4", "", file.title), el("small", "", model.stages[meta.stage] + " · " + model.eras[meta.era]));
      const detail = [file.lines.length + " 句", (file.choices ?? 0) + " 项选择", ...meta.tags].join("  ·  ");
      body.append(title, el("p", "catalog-detail", detail), el("p", "catalog-detail catalog-path", file.path));
      if (meta.summary) body.append(el("p", "catalog-detail", meta.summary));
      if (file.issues.length) body.append(el("p", "catalog-detail issue", file.issues[0]));
      const actions = el("div", "inline-actions catalog-manage");
      const edit = button("编辑", () => openProject(file), "catalog-open");
      edit.setAttribute("aria-label", "编辑「" + file.title + "」 · " + file.path);
      actions.append(edit);
      for (const [mode, label] of [["rename", "重命名"], ["category", "归类"], ["delete", "删除"]]) {
        const control = button(label, () => showManage(file, mode), mode === "delete" ? "quiet trash-action" : "quiet");
        control.setAttribute("aria-label", label + " · " + file.title);
        control.disabled = !file.revision || (mode !== "delete" && file.issues.length > 0);
        actions.append(control);
      }
      row.append(body, actions);
      card.append(row);
      if (query.length && hits.length) {
        const rows = el("div", "hit-list");
        const visibleHits = moreMatches.has(file.path) ? hits : hits.slice(0, 7);
        for (const match of visibleHits) {
          rows.append(button(match.speaker + " · " + match.id + "　" + snippet(match, query), () => openProject(file, match.id)));
        }
        if (visibleHits.length < hits.length) rows.append(button("查看全部 " + hits.length + " 句匹配", () => {
          moreMatches.add(file.path);
          renderLibrary();
        }));
        card.append(rows);
      }
      return card;
    }

    function renderLibrary() {
      const out = $("libraryResults");
      out.replaceChildren();
      $("libraryRefresh").disabled = loading;
      $("libraryAdd").disabled = loading || Boolean(projectError);
      $("libraryNewChapter").disabled = loading || Boolean(projectError);
      $("libraryAdd").textContent = editor.projectPath() ? "存为项目副本" : "加入项目";
      if (loading || projectError) {
        $("libraryCounts").textContent = loading ? "正在读取项目对白…" : "";
        out.append(el("p", projectError ? "catalog-detail issue" : "catalog-detail", projectError || "扫描本地目录…"));
        return;
      }

      const query = words($("librarySearch").value);
      const era = $("libraryEra").value;
      const stage = $("libraryStage").value;
      const visible = [];
      for (const file of catalogue) {
        const meta = file.catalog;
        if (stage !== "*" && meta.stage !== stage) continue;
        if (era !== "*" && meta.era !== era && !(meta.era === "both" && (era === "past" || era === "future"))) continue;
        const fields = [file.path, file.title, meta.chapter, meta.scene, meta.summary, ...meta.tags, model.eras[meta.era]];
        const hits = query.length ? file.lines.filter(line => matches([line.text, line.options, line.speaker, line.id], query)) : [];
        const relevant = !query.length || hits.length || matches(fields, query) ||
          matches(fields.concat(file.lines.flatMap(line => [line.id, line.speaker, line.text, line.options])), query);
        if (relevant) visible.push({ file, hits });
      }

      const lineCount = catalogue.reduce((sum, file) => sum + file.lines.length, 0);
      $("libraryCounts").textContent = catalogue.length + " 份对白 · " + lineCount + " 句" + (visible.length !== catalogue.length ? " · " + visible.length + " 份匹配" : "");
      const chapters = groupBy(visible.slice(0, projectLimit), ({ file }) => file.catalog.chapter);
      if (era === "*" && stage === "*") {
        const populated = new Set(catalogue.map(file => file.catalog.chapter));
        for (const name of chapterNames) {
          if (!populated.has(name) && matches([name], query)) chapters.set(name, []);
        }
      }
      if (!chapters.size) out.append(el("p", "catalog-detail", catalogue.length ? "没有匹配的对白。" : "项目库还没有对白。可把当前文档加入项目。"));
      const chapterOrder = sorted([...chapters.keys()].filter(Boolean), value => value);
      if (chapters.has("")) chapterOrder.push("");
      for (const chapter of chapterOrder) {
        const results = chapters.get(chapter);
        const group = el("details", "chapter-group");
        group.dataset.chapter = chapter;
        group.open = !collapsedChapters.has(chapter) || Boolean(query.length);
        group.addEventListener("toggle", () => {
          if (query.length) return;
          if (group.open) collapsedChapters.delete(chapter);
          else collapsedChapters.add(chapter);
        });
        const title = el("summary", "", chapter || defaultChapter);
        title.append(el("small", "", results.length + " 份对白"));
        group.append(title);
        if (!results.length) {
          const empty = el("div", "scene-group catalog-empty");
          empty.append(el("p", "catalog-detail", "在对白的「归类」中选择此章节。"));
          group.append(empty);
        }
        const scenes = groupBy(results, ({ file }) => file.catalog.scene || defaultScene);
        for (const scene of sorted(scenes.keys(), value => value)) {
          const section = el("section", "scene-group");
          section.append(el("h3", "", scene));
          for (const result of scenes.get(scene)) section.append(makeCard(result, query));
          group.append(section);
        }
        out.append(group);
      }
      if (visible.length > projectLimit) out.append(button("再显示 100 份对白", () => {
        projectLimit += 100;
        renderLibrary();
      }, "more-results"));
    }

    function showManage(file, mode) {
      if (!editor.canManage(file.path)) {
        editor.notify("请先保存当前对白，再从项目库管理这份文件。");
        return;
      }
      managedFile = { file, mode };
      const form = $("manageForm");
      const fields = form.elements;
      const renaming = mode === "rename";
      const categorizing = mode === "category";
      const deleting = mode === "delete";
      $("manageTitle").textContent = renaming ? "重命名对白" : categorizing ? "归类对白" : "移入回收站";
      $("managePath").textContent = file.path;
      $("manageRename").hidden = !renaming;
      $("manageCategory").hidden = !categorizing;
      $("manageDelete").hidden = !deleting;
      const linkLabel = file.linkSource === "story" ? "剧本" : "Godot";
      $("manageDelete").textContent = file.linked
        ? linkLabel + "已引用此文件。请先调整引用。"
        : "将「" + file.title + "」移入回收站？之后可以恢复到原路径。";
      $("manageLinkNote").hidden = !file.linked;
      $("manageLinkNote").textContent = linkLabel + "已引用此文件的路径，文件名已锁定。";
      fields.title.value = file.title;
      fields.title.required = renaming;
      fields.filename.value = file.path.split("/").at(-1);
      fields.filename.disabled = !renaming || file.linked;
      fields.filename.required = !fields.filename.disabled;
      fields.chapter.replaceChildren(new Option(defaultChapter, ""), ...chapterNames.map(name => new Option(name)));
      fields.chapter.value = file.catalog.chapter;
      fields.scene.value = file.catalog.scene;
      function sceneSuggestions() {
        const scenes = new Set(catalogue.filter(item => item.catalog.chapter === fields.chapter.value)
          .map(item => item.catalog.scene).filter(Boolean));
        $("manageScenes").replaceChildren(...sorted(scenes, name => name).map(name => new Option(name)));
      }
      fields.chapter.onchange = sceneSuggestions;
      sceneSuggestions();
      $("manageError").textContent = "";
      const submit = $("manageSubmit");
      submit.textContent = deleting ? "移入回收站" : "保存";
      submit.classList.toggle("danger-action", deleting);
      submit.disabled = deleting && file.linked;
      $("manageDialog").showModal();
      if (renaming) fields.title.select();
      if (categorizing) fields.chapter.focus();
    }

    async function manage(event) {
      event.preventDefault();
      const submit = $("manageSubmit");
      if (!managedFile || submit.disabled) return;
      const { file, mode } = managedFile;
      if (!editor.canManage(file.path)) {
        $("manageError").textContent = "请先保存当前对白。";
        return;
      }
      const { title, filename, chapter, scene } = event.currentTarget.elements;
      const deleting = mode === "delete";
      const renamePath = !filename.disabled && filename.value !== file.path.split("/").at(-1);
      const change = mode === "rename" ? { title: title.value, filename: renamePath ? filename.value : undefined }
        : { chapter: chapter.value, scene: scene.value };
      const requestData = deleting ? { headers: {} } : json(change);
      requestData.headers["If-Match"] = '"' + file.revision + '"';
      submit.disabled = $("manageClose").disabled = true;
      try {
        const result = await request(fileUrl(file.path), { method: deleting ? "DELETE" : "PATCH", ...requestData });
        editor.managed(file.path, deleting ? null : result);
        if (mode === "category") collapsedChapters.delete(result.document.catalog.chapter);
        $("manageDialog").close();
        await refresh();
        editor.notify(deleting ? "已移入回收站。" : mode === "rename" ? "对白已重命名。" : "对白已归类。");
      } catch (error) {
        $("manageError").textContent = error.message;
      } finally {
        submit.disabled = $("manageClose").disabled = false;
      }
    }

    function showChapter() {
      $("chapterError").textContent = "";
      const input = $("chapterForm").elements.chapter;
      input.value = "";
      $("chapterDialog").showModal();
      input.focus();
    }

    async function addChapter(event) {
      event.preventDefault();
      const form = event.currentTarget;
      const submit = form.querySelector("button[type=submit]");
      if (submit.disabled) return;
      submit.disabled = $("chapterClose").disabled = true;
      try {
        const { name } = await request("/api/dialogues/chapters", { method: "POST", ...json({ name: form.elements.chapter.value }) });
        $("chapterDialog").close();
        $("librarySearch").value = "";
        $("libraryEra").value = $("libraryStage").value = "*";
        await refresh();
        const group = [...$("libraryResults").querySelectorAll(".chapter-group")].find(group => group.dataset.chapter === name);
        group?.querySelector("summary").focus();
        editor.notify("已创建章节 · " + name);
      } catch (error) {
        $("chapterError").textContent = error.message;
      } finally {
        submit.disabled = $("chapterClose").disabled = false;
      }
    }

    async function loadTrash() {
      const out = $("trashResults");
      out.replaceChildren(el("p", "catalog-detail", "正在读取回收站…"));
      $("trashError").textContent = "";
      try {
        const { entries } = await request("/api/dialogues/trash");
        out.replaceChildren();
        if (!entries.length) out.append(el("p", "catalog-detail", "回收站为空。"));
        for (const item of entries) {
          const row = el("article", "catalog-card trash-entry");
          const body = el("div", "");
          body.append(el("strong", "", item.title), el("p", "catalog-detail catalog-path", item.path),
            el("p", "catalog-detail", new Date(item.deletedAt).toLocaleString()));
          row.append(body, button("恢复", async event => {
            if (restoring) return;
            const control = event.currentTarget;
            control.disabled = $("trashClose").disabled = restoring = true;
            $("trashError").textContent = "";
            try {
              await request("/api/dialogues/trash/restore?" + new URLSearchParams({ id: item.id }), { method: "POST" });
              await Promise.all([loadTrash(), refresh()]);
              editor.notify("已恢复 · " + item.path);
            } catch (error) {
              $("trashError").textContent = error.message;
            } finally {
              control.disabled = $("trashClose").disabled = restoring = false;
            }
          }, ""));
          out.append(row);
        }
      } catch (error) {
        out.replaceChildren();
        $("trashError").textContent = error.message;
      }
    }

    async function saveProject(path, document, revision = null) {
      const condition = revision === null ? { "If-None-Match": "*" } : { "If-Match": '"' + revision + '"' };
      return request(fileUrl(path), {
        method: "PUT",
        headers: { "Content-Type": "application/json", ...condition },
        body: JSON.stringify(document)
      });
    }

    function showStore() {
      const doc = editor.document();
      const check = model.validate(doc);
      if (check.errors.length) {
        editor.notify("请先修正当前对白的文件错误。");
        return;
      }
      $("storeError").textContent = "";
      $("storeForm").elements.filename.value = "";
      $("storeDialog").showModal();
    }

    async function store(event) {
      event.preventDefault();
      const form = event.currentTarget;
      const input = form.elements.filename;
      const submit = form.querySelector("button[type=submit]");
      if (submit.disabled) return;
      const suffix = ".dialogue.json";
      const name = input.value.trim();
      const file = name.endsWith(suffix) ? name : name + suffix;
      if (!name || name.startsWith(".") || /[<>:"/\\|?*]/.test(name)) {
        $("storeError").textContent = "请输入单个文件名，例如 chapter_01_gate。";
        return;
      }
      const snapshot = model.clone(editor.document());
      submit.disabled = true;
      try {
        const { revision } = await saveProject(file, snapshot);
        editor.attach(file, revision, snapshot);
        $("storeDialog").close();
        $("libraryDialog").close();
        editor.notify("已保存到项目 · " + file);
      } catch (error) {
        $("storeError").textContent = error.message;
      } finally {
        submit.disabled = false;
      }
    }

    function pickTarget(handler) {
      targetHandler = handler;
      targetLimit = 80;
      $("targetSearch").value = "";
      $("targetDialog").showModal();
      renderTargets();
      $("targetSearch").focus();
    }

    function renderTargets() {
      const out = $("targetResults");
      out.replaceChildren();
      if (!targetHandler) return;
      const query = words($("targetSearch").value);
      const doc = editor.document();
      function pick(value) {
        const action = targetHandler;
        $("targetDialog").close();
        targetHandler = null;
        action(value);
      }
      if (!query.length || matches(["结束对白"], query)) out.append(button("结束对白", () => pick(null)));
      const found = doc.nodes.filter(line => matches([line.id, doc.speakers[line.speaker], wordsOfLine(line)], query));
      for (const line of found.slice(0, targetLimit)) {
        out.append(button(line.id + " · " + (wordsOfLine(line).slice(0, 90) || "空白对白"), () => pick(line.id)));
      }
      if (found.length > targetLimit) out.append(button("再显示 80 句", () => {
        targetLimit += 80;
        renderTargets();
      }));
    }

    $("libraryEra").append(new Option("全部时代", "*"), ...Object.entries(model.eras).map(([id, label]) => new Option(label, id)));
    $("libraryStage").append(new Option("全部进度", "*"), ...Object.entries(model.stages).map(([id, label]) => new Option(label, id)));
    $("projectLibrary").addEventListener("click", () => {
      $("libraryDialog").showModal();
      $("librarySearch").focus();
      refresh();
    });
    $("libraryRefresh").addEventListener("click", refresh);
    $("libraryClose").addEventListener("click", () => $("libraryDialog").close());
    $("libraryAdd").addEventListener("click", showStore);
    $("libraryNewChapter").addEventListener("click", showChapter);
    $("chapterClose").addEventListener("click", () => $("chapterDialog").close());
    $("chapterForm").addEventListener("submit", addChapter);
    $("manageClose").addEventListener("click", () => $("manageDialog").close());
    $("manageForm").addEventListener("submit", manage);
    $("libraryTrash").addEventListener("click", () => {
      $("trashDialog").showModal();
      loadTrash();
    });
    $("trashClose").addEventListener("click", () => $("trashDialog").close());
    for (const id of ["manage", "chapter", "trash"]) {
      $(id + "Dialog").addEventListener("cancel", event => {
        if ($(id + "Close").disabled) event.preventDefault();
      });
    }
    $("storeClose").addEventListener("click", () => $("storeDialog").close());
    $("storeForm").addEventListener("submit", store);
    $("librarySearch").addEventListener("input", () => {
      projectLimit = 100;
      moreMatches.clear();
      schedule(renderLibrary);
    });
    for (const id of ["libraryEra", "libraryStage"]) $(id).addEventListener("change", () => {
      projectLimit = 100;
      renderLibrary();
    });
    const graph = window.DialogueGraph.connect(editor, pickTarget);
    $("branchMap").addEventListener("click", () => graph.open());
    $("targetClose").addEventListener("click", () => $("targetDialog").close());
    $("targetSearch").addEventListener("input", () => {
      targetLimit = 80;
      renderTargets();
    });
    return { saveProject, pickTarget, openByPath: path => openProject({ path }), openGraph: graph.open, refreshGraph: graph.refresh };
  }

  window.DialogueWorkspace = { connect };
})();
