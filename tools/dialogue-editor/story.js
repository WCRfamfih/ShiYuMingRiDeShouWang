(() => {
  "use strict";
  const model = window.StoryModel;
  const dialogueModel = window.DialogueModel;
  const blueprint = window.BlueprintModel;
  const $ = id => document.getElementById(id);
  const order = new Intl.Collator("zh-CN", { numeric: true });
  const urlFor = (group, id) => "/api/story/" + group + "?" + new URLSearchParams({ id });
  const mediaUrl = path => "/api/story/media?" + new URLSearchParams({ path });
  const snapshot = value => JSON.stringify(value);
  const byName = (items, key) => [...items].sort((a, b) => order.compare(a[key], b[key]));
  const levelOrder = new Map(model.levels.map((level, index) => [level, index]));
  const screenplayOrder = items => [...items].sort((a, b) =>
    (levelOrder.get(a.level) ?? Infinity) - (levelOrder.get(b.level) ?? Infinity) || order.compare(a.title, b.title));
  const freshId = () => crypto.randomUUID();
  const dialogueUrl = path => "/api/dialogues/file?" + new URLSearchParams({ path });

  let catalogue = { screenplays: [], screenplayTrash: [], assets: [], issues: [] };
  let directScreenplayManagement = true;
  let bindingCatalogue;
  let showScriptTrash = false;
  let scriptLibraryBusy = false;
  let managedScript;
  let dialogues = [];
  let chapters = [];
  let managedDialogue;
  let doc = null;
  let revision;
  let saved = "";
  let selected = "";
  let selectedNode = "";
  let propertyTab = "script";
  let legacy = null;
  let migrationErrors = new Map();
  let saveTimer;
  let saving;
  let saveError = "";
  let dragFrom = "";
  let busy = false;
  let assetFiles = [];
  let assetDraft = null;
  let assetRevision;
  let assetSaved = "";
  let assetTarget = null;
  let assetBusy = false;
  let gitState = { available: false };
  let gitBusy = false;
  let online = false;
  let refreshing = false;

  async function request(url, option) {
    let response;
    try {
      response = await fetch(url, { ...option, cache: "no-store" });
    } catch {
      throw new Error("暂时连不上剧本工作区，请稍后重试。");
    }
    if (!response.headers.get("content-type")?.includes("application/json")) {
      throw new Error("本地服务需要更新，请重启对白编辑器。");
    }
    const data = await response.json();
    if (!response.ok) throw Object.assign(new Error(data.error), { status: response.status });
    return data;
  }

  function json(body, method, rev) {
    const headers = { "Content-Type": "application/json" };
    if (rev === null) headers["If-None-Match"] = "*";
    else if (rev) headers["If-Match"] = '"' + rev + '"';
    return { method, headers, body: body === undefined ? undefined : snapshot(body) };
  }

  function el(tag, className, text = "") {
    const element = document.createElement(tag);
    element.className = className;
    element.textContent = text;
    return element;
  }

  function button(label, action, className = "mini", title = label) {
    const control = el("button", className, label);
    control.type = "button";
    control.setAttribute("aria-label", title);
    control.title = title;
    control.addEventListener("click", action);
    return control;
  }

  function notice(message = "", error = false) {
    $("storyNotice").hidden = !message;
    $("storyNotice").classList.toggle("issue", error);
    $("storyNotice").textContent = message;
  }

  function dirty() {
    return Boolean(doc && snapshot(doc) !== saved);
  }

  const currentScene = () => doc?.scenes.find(scene => scene.id === selected);
  const currentGraph = () => currentScene()?.blueprint;
  const currentNode = () => currentGraph()?.nodes.find(node => node.id === selectedNode);
  const findAsset = id => catalogue.assets.find(asset => asset.id === id);
  const assetsByKind = kind => byName(catalogue.assets.filter(asset => asset.kind === kind), "name");
  const artPending = asset => asset.description.startsWith("待人工绘制");
  const assetStatus = asset => !asset.resource ? "拟定" : !asset.available ? "资源缺失" : artPending(asset) ? "待人工绘制" : "已入库";

  function updateHeader() {
    const changed = dirty();
    $("storyFileStatus").textContent = !doc ? "" : !legacy && !doc.level ? "待指定所属关卡" : saving ? "正在保存…" : changed ? saveError ? "保存未完成" : "等待自动保存…" : online ? "已同步到服务器" : "已保存到项目";
    $("storyFileStatus").classList.toggle("dirty", changed);
    $("scriptSave").hidden = !saveError;
    $("scriptSave").disabled = busy || Boolean(saving) || !changed;
    $("rehearsalOpen").disabled = busy || !doc?.scenes.length;
    $("sceneRehearse").disabled = busy || !currentScene();
    $("scriptPicker").disabled = busy || (!legacy && !catalogue.screenplays.length);
    $("scriptNew").disabled = $("emptyNew").disabled = $("dialogueLibraryOpen").disabled = $("scriptLibraryOpen").disabled = busy;
    $("storyWork").inert = busy;
  }

  function screenplaySummary({ document, revision }) {
    return { id: document.id, title: document.title, level: document.level, sceneCount: document.scenes.length, revision,
      ...(document.trashedAt ? { trashedAt: document.trashedAt } : {}) };
  }

  async function screenplayLists(data) {
    directScreenplayManagement = Array.isArray(data.screenplayTrash);
    const stories = items => items.filter(item => item.id !== model.bindingCatalogueId);
    const active = stories(data.screenplays);
    if (directScreenplayManagement) {
      return { screenplays: active, screenplayTrash: stories(data.screenplayTrash) };
    }

    const summaries = await Promise.all(active.map(async script => {
      try {
        return screenplaySummary(await request(urlFor("screenplays", script.id)));
      } catch (error) {
        if (error.status === 404) return null;
        throw error;
      }
    }));
    const screenplays = [];
    const screenplayTrash = [];
    for (const script of summaries) {
      if (script) (script.trashedAt ? screenplayTrash : screenplays).push(script);
    }
    return { screenplays, screenplayTrash };
  }

  async function manageScreenplay(action, id, expected, title, level) {
    const url = urlFor("screenplays", id);
    if (directScreenplayManagement) {
      return request(urlFor("screenplays/manage", id), json({ action, title, level }, "POST", expected));
    }

    const { document, revision } = await request(url);
    if (revision !== expected || Boolean(document.trashedAt) !== (action === "restore")) {
      throw new Error("剧本已变化，请重新打开剧本管理。");
    }
    if (action === "rename" || action === "copy") document.title = title.trim();
    if (action === "trash") document.trashedAt = new Date().toISOString();
    if (action === "restore") delete document.trashedAt;
    const copy = action === "copy";
    if (copy) {
      document.id = freshId();
      document.level = level;
    }

    const error = model.storyError(document, document.id, copy);
    if (error) throw new Error(error);
    const result = await request(urlFor("screenplays", document.id), json(document, "PUT", copy ? null : expected));
    return screenplaySummary(result);
  }

  const bindingUrl = () => urlFor("screenplays", model.bindingCatalogueId);

  async function readBindingCatalogue() {
    const record = await request(bindingUrl());
    const error = model.storyError(record.document, model.bindingCatalogueId);
    if (error) throw new Error(error);
    return record;
  }

  const scriptLevel = () => legacy ? "" : doc?.level ?? "";
  const assignmentOf = (registry, id) => registry.assignments[id] ?? id;

  function bindingOptions(node) {
    const registry = bindingCatalogue?.document;
    const reference = blueprint.nodeBinding(doc.id, node.id);
    const targets = Object.entries(registry?.targets ?? {})
      .filter(([, target]) => target.type === node.type && target.group === scriptLevel())
      .map(([id, target]) => {
        const assigned = assignmentOf(registry, id);
        return { ...target, id, assigned, selected: assigned === reference };
      });
    return targets.sort((a, b) => order.compare(a.label, b.label));
  }

  async function setNodeBinding(node, option, enabled) {
    const script = doc;
    const level = scriptLevel();
    const reference = blueprint.nodeBinding(script.id, node.id);
    if (!level) throw new Error("请指定剧本所属关卡。");
    if (!await flush()) throw new Error(saveError || "请先保存这份剧本。");
    bindingCatalogue = await readBindingCatalogue();
    const document = structuredClone(bindingCatalogue.document);
    const expected = bindingCatalogue.revision;
    const target = document.targets[option.id];
    if (doc !== script || scriptLevel() !== level || target?.group !== level || target.type !== node.type) {
      throw new Error("该触发点不属于当前剧本的关卡。");
    }
    const assigned = assignmentOf(document, option.id);
    if (assigned !== option.assigned || (!enabled && assigned !== reference)) {
      throw new Error("此触发点的绑定已被修改，请重新选择。");
    }
    if (enabled && reference === option.id) delete document.assignments[option.id];
    else document.assignments[option.id] = enabled ? reference : "";
    try {
      bindingCatalogue = await request(bindingUrl(), json(document, "PUT", expected));
    } catch (error) {
      bindingCatalogue = await readBindingCatalogue().catch(() => null);
      throw error;
    }
  }

  async function loadCatalogue() {
    const [data, files, registry] = await Promise.all([request("/api/story"), request("/api/dialogues"),
      readBindingCatalogue().catch(() => null)]);
    bindingCatalogue = registry;
    catalogue = { ...data, ...await screenplayLists(data) };
    dialogues = byName(files.dialogues, "title");
    chapters = [...files.chapters].sort(order.compare);
    if (data.issues.length) notice(data.issues.slice(0, 3).join("\n"), true);
  }

  function canRefresh() {
    return !document.hidden && !document.querySelector("dialog[open]") && !busy && !saving && !dragFrom &&
      !legacy && !dirty() && !document.activeElement?.matches("input, textarea, select, [contenteditable=true]");
  }

  async function refreshOnlineScript() {
    if (refreshing || !canRefresh()) return;
    refreshing = true;
    const opened = doc;
    try {
      const update = await request("/api/story");
      if (doc !== opened || !canRefresh()) return;
      const previousAssets = snapshot(catalogue.assets);
      const lists = await screenplayLists(update);
      if (doc !== opened || !canRefresh()) return;
      const latest = lists.screenplays.find(item => item.id === opened?.id);
      catalogue = { ...update, ...lists };
      renderScriptPicker();
      if (!latest) {
        if (opened) await openScript("");
        return;
      }
      if (latest.revision !== revision) {
        const result = await request(urlFor("screenplays", latest.id));
        if (doc !== opened || !canRefresh()) return;
        doc = result.document;
        revision = result.revision;
        saved = snapshot(doc);
        if (!currentScene()) selected = doc.scenes[0]?.id ?? "";
        if (!currentNode()) selectedNode = "";
        await upgradeLegacyScenes();
        renderScript();
      } else if (snapshot(update.assets) !== previousAssets) {
        renderScene();
      }
    } catch {
      // Retain the current view during transient network failures.
    } finally {
      refreshing = false;
    }
  }

  function renderScriptPicker() {
    const scripts = screenplayOrder(catalogue.screenplays);
    $("scriptPicker").replaceChildren(new Option("选择剧本", ""),
      ...scripts.map(script => new Option(script.title + " · " + script.sceneCount + " 场", script.id)));
    if (legacy) $("scriptPicker").append(new Option("项目对白 · " + doc.title, "legacy"));
    $("scriptPicker").value = legacy ? "legacy" : doc?.id ?? "";
  }

  async function openScript(id, preserve = false) {
    const previous = preserve ? selected : "";
    let next = null;
    if (id) {
      const result = await request(urlFor("screenplays", id));
      next = result.document;
      revision = result.revision;
    }
    legacy = null;
    migrationErrors = new Map();
    doc = next;
    saved = doc ? snapshot(doc) : "";
    saveError = selectedNode = "";
    selected = doc?.scenes.some(scene => scene.id === previous) ? previous : doc?.scenes[0]?.id ?? "";
    propertyTab = selected && doc.level ? "scene" : "script";
    const location = new URL(window.location.href);
    location.searchParams.delete("dialogue");
    if (doc) location.searchParams.set("script", doc.id);
    else location.searchParams.delete("script");
    history.replaceState(null, "", location);
    if (doc) await upgradeLegacyScenes();
    renderScript();
  }

  async function upgradeLegacyScenes() {
    const sourceCache = new Map();
    const scenes = doc.scenes.filter(scene => !scene.blueprint);
    await Promise.all(scenes.map(async scene => {
      const graph = blueprint.empty();
      try {
        for (const item of scene.dialogues ?? []) {
          if (!sourceCache.has(item.path)) sourceCache.set(item.path, request(dialogueUrl(item.path)));
          const { document } = await sourceCache.get(item.path);
          if (!blueprint.importDialogue(graph, document, { assets: catalogue.assets, namespace: item.id, sourcePath: item.path })) {
            throw new Error("原文件校验失败 · " + item.path);
          }
        }
        for (const node of graph.nodes) {
          for (const id of [node.actor, node.speaker?.asset]) if (id && !scene.cast.includes(id)) scene.cast.push(id);
        }
        scene.blueprint = graph;
        delete scene.dialogues;
      } catch (error) {
        migrationErrors.set(scene.id, "旧对白尚未能导入。请确认源文件可用后重开剧本。\n" + error.message);
      }
    }));
    if (dirty()) queueSave();
  }

  async function openLegacy(path) {
    const { document, revision: current } = await request(dialogueUrl(path));
    const graph = blueprint.empty();
    if (!blueprint.importDialogue(graph, document, { sourcePath: path, preservePositions: true })) {
      throw new Error("这份项目对白暂时无法打开，请检查原始文件。");
    }
    const metadata = dialogueModel.metadataOf(document);
    const scene = model.scene(freshId());
    scene.title = metadata.scene || "项目对白";
    scene.blueprint = graph;
    doc = model.screenplay(freshId(), document.title || path);
    doc.notes = metadata.summary;
    doc.scenes.push(scene);
    legacy = { path, original: document };
    revision = current;
    saved = snapshot(doc);
    migrationErrors = new Map();
    saveError = selectedNode = "";
    selected = scene.id;
    propertyTab = "script";
    const location = new URL(window.location.href);
    location.searchParams.delete("script");
    location.searchParams.set("dialogue", path);
    history.replaceState(null, "", location);
    renderScript();
    canvas.fit();
  }

  function renderScript() {
    renderScriptPicker();
    $("storyEmpty").hidden = Boolean(doc);
    $("storyWork").hidden = !doc;
    if (doc) {
      $("sceneAdd").hidden = Boolean(legacy);
      $("sceneSearch").hidden = Boolean(legacy);
      $("sceneRemove").hidden = Boolean(legacy);
      $("legacyProperties").hidden = !legacy;
      $("legacyProperties").textContent = legacy?.path ?? "";
      $("scriptLevelField").hidden = Boolean(legacy);
      $("scriptLevel").value = scriptLevel();
      showScriptLevelStatus(scriptLevel() ? "" : "请指定所属关卡后保存。");
      renderSequence();
      renderScene();
    }
    updateHeader();
  }

  function reorder(list, from, to) {
    list.splice(to, 0, list.splice(from, 1)[0]);
    queueSave();
  }

  function renderSequence() {
    const list = $("sceneList");
    list.replaceChildren();
    if (!doc) return;
    const query = $("sceneSearch").value.trim().toLocaleLowerCase();
    doc.scenes.forEach((scene, index) => {
      const place = findAsset(scene.location)?.name ?? "";
      if (query && !(scene.title + " " + place + " " + scene.direction).toLocaleLowerCase().includes(query)) return;
      const line = el("li", "");
      line.draggable = !legacy;
      line.dataset.scene = scene.id;
      const choose = button("", () => {
        selected = scene.id;
        selectedNode = "";
        propertyTab = legacy ? "script" : "scene";
        renderSequence();
        renderScene();
        [...list.querySelectorAll(".scene-select")].find(control => control.getAttribute("aria-current") === "true")?.focus();
      }, "quiet scene-select", "第 " + (index + 1) + " 场 · " + scene.title);
      choose.setAttribute("aria-current", String(scene.id === selected));
      const label = el("span", "");
      const entries = scene.blueprint?.nodes.filter(blueprint.isEntry).length ?? scene.dialogues?.length ?? 0;
      label.append(el("strong", "", scene.title || "未命名场次"), el("small", "", [place, entries ? entries + " 个入口" : ""].filter(Boolean).join(" · ")));
      choose.append(el("span", "", String(index + 1).padStart(2, "0")), label);
      const arrows = el("div", "scene-order");
      arrows.hidden = Boolean(legacy);
      for (const [offset, arrow, text] of [[-1, "↑", "上移场次"], [1, "↓", "下移场次"]]) {
        const move = button(arrow, () => {
          reorder(doc.scenes, index, index + offset);
          renderSequence();
          [...list.children].find(row => row.dataset.scene === scene.id)?.querySelector(".scene-select")?.focus();
        }, "quiet", text);
        move.disabled = index + offset < 0 || index + offset >= doc.scenes.length;
        arrows.append(move);
      }
      line.addEventListener("dragstart", event => {
        dragFrom = scene.id;
        event.dataTransfer.effectAllowed = "move";
        event.dataTransfer.setData("text/plain", scene.id);
        line.classList.add("dragging");
      });
      const clearDrop = () => line.classList.remove("drop-before", "drop-after");
      const lowerHalf = event => {
        const rect = line.getBoundingClientRect();
        return event.clientY >= rect.top + rect.height / 2;
      };
      line.addEventListener("dragover", event => {
        if (!dragFrom || dragFrom === scene.id) return;
        event.preventDefault();
        clearDrop();
        line.classList.add(lowerHalf(event) ? "drop-after" : "drop-before");
      });
      line.addEventListener("dragleave", clearDrop);
      line.addEventListener("dragend", () => {
        dragFrom = "";
        line.classList.remove("dragging");
        for (const target of list.children) target.classList.remove("drop-before", "drop-after");
      });
      line.addEventListener("drop", event => {
        event.preventDefault();
        clearDrop();
        const from = doc.scenes.findIndex(item => item.id === dragFrom);
        if (from < 0 || from === index) return;
        const position = index + Number(lowerHalf(event)) - Number(from < index);
        dragFrom = "";
        reorder(doc.scenes, from, position);
        renderSequence();
      });
      line.append(choose, arrows);
      list.append(line);
    });
    if (!list.children.length) list.append(el("li", "muted", query ? "没有匹配的场次。" : "还没有场次。"));
  }

  function renderScene() {
    const scene = currentScene();
    if (scene) {
      $("sceneTitle").value = scene.title;
      $("sceneDirection").value = scene.direction;
      renderSceneAssets(scene);
    }
    $("scriptTitle").value = doc?.title ?? "";
    $("scriptNotes").value = doc?.notes ?? "";
    renderProperties();
    renderCanvas();
    updateHeader();
  }

  function showScriptLevelStatus(message) {
    $("scriptLevelStatus").hidden = !message;
    $("scriptLevelStatus").textContent = message;
  }

  function openScriptSettings() {
    propertyTab = "script";
    renderProperties();
    $("scriptLevel").focus();
  }

  function renderProperties() {
    for (const mode of ["script", "scene", "node"]) {
      const control = $(mode + "Properties");
      control.disabled = mode === "scene" && (!currentScene() || Boolean(legacy)) || mode === "node" && !currentNode();
      control.setAttribute("aria-pressed", String(mode === propertyTab));
      $(mode + "PropertiesPanel").hidden = mode !== propertyTab;
    }
    properties.show(propertyTab === "node" ? currentNode() : null);
  }

  function speakerLabel(node) {
    return findAsset(node.speaker?.asset)?.name || node.speaker?.name || "未设说话人";
  }

  function nodeLabel(node) {
    if (node.type === "line") return (node.key || "未命名对白") + " · " + speakerLabel(node);
    return node.title || node.event || findAsset(node.actor)?.name || blueprint.types[node.type];
  }

  function renderCanvas() {
    const scene = currentScene();
    const graph = scene?.blueprint;
    canvas.show(graph ?? null, selectedNode, {
      sceneId: scene?.id,
      empty: migrationErrors.get(scene?.id) ?? (scene ? "双击空白处添加模块。" : "添加场次后开始编排。"),
      speakerLabel,
      actorLabel: node => findAsset(node.actor)?.name || (legacy && legacy.original.speakers.npc) || "",
      issues: graph ? blueprint.issues(graph) : [],
      allowedTypes: legacy ? ["line"] : undefined
    });
  }

  function assetOptions(control, kind, blank, value = "", omitted = []) {
    control.replaceChildren(new Option(blank, ""));
    const options = assetsByKind(kind).filter(item => !omitted.includes(item.id));
    for (const status of ["已入库", "待人工绘制", "拟定", "资源缺失"]) {
      const items = options.filter(asset => assetStatus(asset) === status);
      if (!items.length) continue;
      const group = document.createElement("optgroup");
      group.label = status;
      group.append(...items.map(asset => new Option(asset.name, asset.id)));
      control.append(group);
    }
    if (value && !options.some(item => item.id === value)) control.append(new Option("引用的资产条目缺失", value));
    control.value = value;
  }

  function renderSceneAssets(scene) {
    const panel = $("sceneAssets");
    panel.replaceChildren();
    for (const [kind, label] of Object.entries(model.kinds)) {
      const box = el("section", "story-casting-group");
      const picker = el("div", "story-asset-picker");
      const select = el("select", "");
      select.id = "scene-asset-" + kind;
      const caption = el("label", "", kind === "character" ? "出场人物" : label);
      caption.htmlFor = select.id;
      const draft = button("拟定", () => openAssets(kind, { scene: scene.id, kind }), "mini", "拟定" + label);
      if (kind === "character" || kind === "prop") {
        const key = kind === "character" ? "cast" : "props";
        const refs = scene[key] ?? [];
        for (const id of refs) {
          const asset = findAsset(id);
          const item = el("div", "story-actor-row");
          const name = el("span", "", asset?.name ?? "条目缺失");
          if (asset) {
            name.append(el("small", "", " · " + assetStatus(asset)));
            if (kind === "prop" && asset.resource) name.title = asset.resource;
          }
          item.append(name, button("移出", () => {
            scene[key] = refs.filter(ref => ref !== id);
            changedScene(scene);
          }, "quiet mini", "移出 " + (asset?.name ?? label)));
          box.append(item);
        }
        assetOptions(select, kind, kind === "character" ? "添加出场人物" : "添加道具", "", refs);
        select.addEventListener("change", () => {
          if (!select.value) return;
          scene[key] = [...refs, select.value];
          changedScene(scene);
        });
      } else {
        assetOptions(select, kind, kind === "music" ? "无配乐" : "未设场景", scene[kind]);
        select.addEventListener("change", () => {
          scene[kind] = select.value;
          changedScene(scene);
        });
      }
      picker.append(select, draft);
      box.prepend(caption);
      box.append(picker);
      const item = findAsset(scene[kind]);
      if (item) {
        const detail = [assetStatus(item), item.description, item.resource].filter(Boolean).join("\n");
        box.append(el("p", "story-asset-line", detail));
      }
      panel.append(box);
    }
  }

  function changedScene(scene) {
    renderSequence();
    renderSceneAssets(scene);
    renderCanvas();
    if (propertyTab === "node") properties.show(currentNode());
    queueSave();
  }

  function queueSave() {
    clearTimeout(saveTimer);
    if (dirty() && !saving && (legacy || scriptLevel())) saveTimer = setTimeout(save, 450);
    updateHeader();
  }

  async function writeSnapshot(copy) {
    if (legacy) {
      const projection = window.BlueprintLegacy.project(copy.scenes[0].blueprint, legacy.original, { title: copy.title, notes: copy.notes });
      if (projection.error) throw new Error(projection.error);
      const result = await request(dialogueUrl(legacy.path), json(projection.document, "PUT", revision));
      revision = result.revision;
    } else {
      const error = model.storyError(copy, copy.id, true);
      if (error) throw new Error(error);
      const result = await request(urlFor("screenplays", copy.id), json(copy, "PUT", revision));
      revision = result.revision;
      const item = catalogue.screenplays.find(script => script.id === copy.id);
      if (item) Object.assign(item, screenplaySummary(result));
    }
    saved = snapshot(copy);
    renderScriptPicker();
  }

  async function save() {
    clearTimeout(saveTimer);
    if (saving) return saving;
    if (!dirty()) return true;
    if (busy) return false;
    const copy = structuredClone(doc);
    saveError = "";
    const operation = (async () => {
      try {
        await writeSnapshot(copy);
        notice();
        return true;
      } catch (error) {
        saveError = error.message;
        notice(error.message, true);
        return false;
      }
    })();
    saving = operation;
    updateHeader();
    const success = await operation;
    if (saving === operation) saving = null;
    if (success || snapshot(doc) !== snapshot(copy)) queueSave();
    else updateHeader();
    return success;
  }

  async function flush() {
    while (dirty()) if (!await save()) return false;
    return true;
  }

  async function maySwitch() {
    return await flush() || confirm("当前改动尚未写入项目。放弃本页改动并切换？");
  }

  function renderScriptLibrary() {
    const rows = $("scriptLibraryList");
    const query = $("scriptLibrarySearch").value.trim().toLocaleLowerCase();
    const scripts = showScriptTrash ? catalogue.screenplayTrash : catalogue.screenplays;
    const matches = screenplayOrder(scripts ?? []).filter(script =>
      [script.title, script.level].some(value => value?.toLocaleLowerCase().includes(query)));
    $("scriptLibraryHeading").textContent = showScriptTrash ? "剧本回收站" : "剧本管理";
    $("scriptLibraryTrash").textContent = showScriptTrash ? "返回剧本" : "回收站";
    $("scriptLibraryTrash").setAttribute("aria-pressed", String(showScriptTrash));
    rows.replaceChildren();
    for (const script of matches) {
      const row = el("article", "project-dialogue-row screenplay-row");
      const heading = showScriptTrash ? el("div", "") :
        button("", () => useManagedScript(script.id), "quiet screenplay-open", "打开「" + script.title + "」");
      const detail = [script.level, script.sceneCount + " 场"].filter(Boolean).join(" · ") + (!legacy && doc?.id === script.id ? " · 当前剧本" : "");
      heading.append(el("strong", "", script.title), el("small", "muted", detail));
      const actions = el("div", "inline-actions");
      if (showScriptTrash) {
        actions.append(button("恢复", () => updateManagedScript("restore", script)));
      } else {
        actions.append(button("重命名", () => showScriptManagement("rename", script), "mini quiet"),
          button("复制", () => showScriptManagement("copy", script), "mini quiet"),
          button("移入回收站", () => showScriptManagement("trash", script), "mini quiet danger"));
      }
      row.append(heading, actions);
      rows.append(row);
    }
    if (!matches.length) rows.append(el("p", "muted", query ? "没有匹配的剧本。" :
      showScriptTrash ? "回收站为空。" : "还没有剧本。"));
  }

  function setScriptLibraryBusy(value) {
    scriptLibraryBusy = value;
    $("scriptLibraryList").inert = value;
    for (const id of ["scriptLibraryClose", "scriptLibraryTrash", "scriptManageClose", "scriptManageSubmit"]) {
      $(id).disabled = value;
    }
  }

  async function openScriptLibrary() {
    showScriptTrash = false;
    $("scriptLibrarySearch").value = "";
    $("scriptLibraryStatus").textContent = "";
    renderScriptLibrary();
    $("scriptLibraryDialog").showModal();
    $("scriptLibrarySearch").focus();
    setScriptLibraryBusy(true);
    try {
      Object.assign(catalogue, await screenplayLists(await request("/api/story")));
      renderScriptPicker();
      renderScriptLibrary();
    } catch (error) {
      $("scriptLibraryStatus").textContent = error.message;
    } finally {
      setScriptLibraryBusy(false);
    }
  }

  async function useManagedScript(id) {
    if (scriptLibraryBusy) return;
    setScriptLibraryBusy(true);
    try {
      if (legacy || doc?.id !== id) {
        if (!await maySwitch()) return;
        busy = true;
        updateHeader();
        await openScript(id);
      }
      $("scriptLibraryDialog").close();
    } catch (error) {
      $("scriptLibraryStatus").textContent = error.message;
    } finally {
      busy = false;
      updateHeader();
      setScriptLibraryBusy(false);
    }
  }

  function showScriptManagement(action, script) {
    managedScript = { action, script };
    const labels = { rename: "重命名剧本", copy: "复制剧本", trash: "移入剧本回收站" };
    $("scriptManageTitle").textContent = labels[action];
    $("scriptManageStatus").textContent = "";
    const confirmTrash = action === "trash";
    const input = $("scriptManageInput");
    $("scriptManageName").hidden = input.disabled = confirmTrash;
    input.required = !confirmTrash;
    const selectingLevel = action === "copy";
    $("scriptCopyLevelField").hidden = $("scriptCopyLevel").disabled = !selectingLevel;
    $("scriptCopyLevel").required = selectingLevel;
    $("scriptCopyLevel").value = script.level ?? "";
    const suffix = " · 副本";
    input.value = action === "copy" ?
      script.title.slice(0, 120 - suffix.length).replace(/[\uD800-\uDBFF]$/, "") + suffix : script.title;
    $("scriptManageConfirm").hidden = !confirmTrash;
    $("scriptManageConfirm").textContent = confirmTrash ? "将「" + script.title + "」移入回收站？可随时恢复。" : "";
    $("scriptManageSubmit").textContent = confirmTrash ? "移入回收站" : action === "copy" ? "创建副本" : "保存";
    $("scriptManageDialog").showModal();
    if (!confirmTrash) {
      input.focus();
      input.select();
    }
  }

  async function updateManagedScript(action, script, title, level) {
    if (scriptLibraryBusy) return;
    setScriptLibraryBusy(true);
    const dialog = $("scriptManageDialog");
    const status = dialog.open ? $("scriptManageStatus") : $("scriptLibraryStatus");
    status.textContent = "";
    try {
      if (!await flush()) throw new Error(saveError || "请先保存当前剧本。");
      const editing = !legacy && doc?.id === script.id;
      const expected = editing ? revision : script.revision;
      const result = await manageScreenplay(action, script.id, expected, title, level);
      catalogue.screenplays = catalogue.screenplays.filter(item => item.id !== result.id);
      catalogue.screenplayTrash = (catalogue.screenplayTrash ?? []).filter(item => item.id !== result.id);
      (result.trashedAt ? catalogue.screenplayTrash : catalogue.screenplays).push(result);
      if (editing && action === "rename") {
        doc.title = result.title;
        revision = result.revision;
        saved = snapshot(doc);
        $("scriptTitle").value = result.title;
      }
      if (editing && action === "trash") {
        try {
          await openScript(screenplayOrder(catalogue.screenplays)[0]?.id);
        } catch (error) {
          await openScript();
          notice(error.message, true);
        }
      }
      renderScriptPicker();
      renderScriptLibrary();
      if (dialog.open) dialog.close();
      const done = { rename: "已重命名", copy: "已创建副本", trash: "已移入回收站", restore: "已恢复" };
      $("scriptLibraryStatus").textContent = done[action] + "「" + result.title + "」。";
    } catch (error) {
      status.textContent = error.message;
    } finally {
      setScriptLibraryBusy(false);
    }
  }

  function renderDialogueLibrary() {
    const query = $("dialogueLibrarySearch").value.trim().toLocaleLowerCase();
    const era = $("dialogueLibraryEra").value;
    const stage = $("dialogueLibraryStage").value;
    const rows = $("dialogueLibraryList");
    rows.replaceChildren();
    const groups = new Map();
    let matched = 0;
    for (const file of dialogues) {
      const meta = file.catalog;
      if (era !== "*" && meta.era !== era && !(meta.era === "both" && ["past", "future"].includes(era))) continue;
      if (stage !== "*" && meta.stage !== stage) continue;
      const text = [file.title, file.path, meta.chapter, meta.scene, meta.summary, ...meta.tags,
        ...file.lines.flatMap(line => [line.id, line.text, line.speaker, line.options])]
        .join(" ").toLocaleLowerCase();
      if (query && !query.split(/\s+/).every(word => text.includes(word))) continue;
      matched++;
      if (matched > 120) break;
      if (!groups.has(meta.chapter)) groups.set(meta.chapter, []);
      groups.get(meta.chapter).push(file);
    }
    if (era === "*" && stage === "*") {
      for (const chapter of chapters) {
        if (!groups.has(chapter) && (!query || chapter.toLocaleLowerCase().includes(query))) groups.set(chapter, []);
      }
    }
    for (const chapter of [...groups.keys()].sort((a, b) => a && b ? order.compare(a, b) : Number(!a) - Number(!b))) {
      const group = el("details", "project-dialogue-chapter");
      group.open = true;
      const items = groups.get(chapter);
      group.append(el("summary", "", (chapter || "未归类章节") + " · " + items.length + " 份对白"));
      for (const file of items) group.append(dialogueCard(file));
      rows.append(group);
    }
    if (!groups.size) rows.append(el("p", "muted", query || era !== "*" || stage !== "*" ? "没有匹配的项目对白。" : "项目还没有对白文件。"));
    if (matched > 120) rows.append(el("p", "muted", "继续搜索可缩小范围。"));
  }

  function dialogueCard(file) {
    const row = el("article", "project-dialogue-row");
    const heading = el("div", "");
    const location = [file.catalog.scene, file.path].filter(Boolean).join(" · ");
    heading.append(el("strong", "", file.title), el("small", "muted", location));
    if (file.issues.length) heading.append(el("small", "issue", file.issues[0]));
    const actions = el("div", "inline-actions");
    const edit = button("编辑原文件", () => useProjectDialogue(file.path, false));
    const importButton = button("导入本场", () => useProjectDialogue(file.path, true));
    edit.disabled = Boolean(file.issues.length);
    if (!edit.disabled) {
      row.classList.add("dialogue-editable");
      row.onclick = event => { if (!event.target.closest("button")) edit.click(); };
    }
    importButton.disabled = edit.disabled || !currentGraph() || Boolean(legacy);
    const rename = button("重命名", () => showDialogueManagement("rename", file), "mini quiet");
    const category = button("归类", () => showDialogueManagement("category", file), "mini quiet");
    const remove = button("删除", () => showDialogueManagement("delete", file), "mini quiet danger");
    rename.disabled = category.disabled = Boolean(file.issues.length);
    remove.disabled = file.linked || !file.revision;
    if (file.linked) remove.title = (file.linkSource === "story" ? "剧本" : "Godot") + "引用了这份对白";
    actions.append(edit, importButton, rename, category, remove);
    row.append(heading, actions);
    return row;
  }

  async function refreshDialogueLibrary() {
    const result = await request("/api/dialogues");
    dialogues = byName(result.dialogues, "title");
    chapters = [...result.chapters].sort(order.compare);
    renderDialogueLibrary();
  }

  async function openDialogueLibrary() {
    $("dialogueLibrarySearch").value = "";
    $("dialogueLibraryStatus").textContent = "";
    renderDialogueLibrary();
    $("dialogueLibraryDialog").showModal();
    try {
      await refreshDialogueLibrary();
    } catch (error) {
      $("dialogueLibraryStatus").textContent = error.message;
    }
  }

  async function showDialogueManagement(mode, file) {
    if (file && legacy?.path === file.path && !await flush()) {
      $("dialogueLibraryStatus").textContent = saveError;
      return;
    }
    if (file && legacy?.path === file.path) file = { ...file, revision };
    managedDialogue = { mode, file };
    $("dialogueManageTitle").textContent = { chapter: "新增章节", rename: "重命名对白", category: "归类对白", delete: "移入回收站" }[mode];
    $("dialogueManageError").textContent = "";
    $("dialogueManageSubmit").textContent = mode === "delete" ? "移入回收站" : "保存";
    const fields = $("dialogueManageFields");
    fields.replaceChildren();
    function field(label, name, value, max, disabled = false) {
      const input = el("input", "");
      Object.assign(input, { name, value, maxLength: max, disabled, required: !disabled && name !== "scene" });
      const row = el("label", "", label);
      row.append(input);
      fields.append(row);
    }
    if (mode === "chapter") field("章节名称", "name", "", 80);
    if (mode === "rename") {
      field("标题", "title", file.title, 160);
      field("文件名", "filename", file.path.split("/").at(-1), 180, file.linked);
    }
    if (mode === "category") {
      const row = el("label", "", "章节");
      const select = el("select", "");
      select.name = "chapter";
      select.append(new Option("未归类章节", ""), ...chapters.map(name => new Option(name, name)));
      select.value = file.catalog.chapter;
      row.append(select);
      fields.append(row);
      field("场景", "scene", file.catalog.scene, 120);
    }
    if (mode === "delete") fields.append(el("p", "", "将「" + file.title + "」移入回收站？"));
    $("dialogueManageDialog").showModal();
  }

  async function manageDialogue(event) {
    event.preventDefault();
    const submit = $("dialogueManageSubmit");
    if (submit.disabled) return;
    const { mode, file } = managedDialogue;
    const values = Object.fromEntries(new FormData(event.currentTarget));
    submit.disabled = $("dialogueManageClose").disabled = true;
    try {
      if (mode === "chapter") {
        await request("/api/dialogues/chapters", json(values, "POST"));
        $("dialogueLibrarySearch").value = "";
        $("dialogueLibraryEra").value = $("dialogueLibraryStage").value = "*";
      } else {
        const result = await request(dialogueUrl(file.path), json(mode === "delete" ? undefined : values,
          mode === "delete" ? "DELETE" : "PATCH", file.revision));
        if (file.path === legacy?.path) {
          if (mode === "delete") await openScript(catalogue.screenplays[0]?.id);
          else await openLegacy(result.path);
        }
      }
      await refreshDialogueLibrary();
      $("dialogueManageDialog").close();
    } catch (error) {
      $("dialogueManageError").textContent = error.message;
    } finally {
      submit.disabled = $("dialogueManageClose").disabled = false;
    }
  }

  async function refreshDialogueTrash() {
    const status = $("dialogueTrashStatus");
    const list = $("dialogueTrashList");
    status.textContent = "";
    list.replaceChildren();
    try {
      const { entries } = await request("/api/dialogues/trash");
      if (!entries.length) list.append(el("p", "muted", "回收站为空。"));
      for (const item of entries) {
        const row = el("article", "project-dialogue-row");
        const heading = el("div", "");
        heading.append(el("strong", "", item.title), el("small", "muted", item.path));
        row.append(heading, button("恢复", async event => {
          const control = event.currentTarget;
          control.disabled = true;
          try {
            await request("/api/dialogues/trash/restore?" + new URLSearchParams({ id: item.id }), { method: "POST" });
            await refreshDialogueLibrary();
            await refreshDialogueTrash();
          } catch (error) {
            status.textContent = error.message;
            control.disabled = false;
          }
        }));
        list.append(row);
      }
    } catch (error) {
      status.textContent = error.message;
    }
  }

  async function useProjectDialogue(path, importing) {
    if (busy || !importing && !await maySwitch()) return;
    const list = $("dialogueLibraryList");
    busy = list.inert = true;
    updateHeader();
    try {
      if (importing) {
        const scene = currentScene();
        if (!scene?.blueprint) return;
        const { document } = await request(dialogueUrl(path));
        const start = blueprint.importDialogue(scene.blueprint, document, { assets: catalogue.assets, sourcePath: path });
        if (!start) throw new Error("这份对白目前无法导入。");
        for (const node of scene.blueprint.nodes) {
          for (const id of [node.actor, node.speaker?.asset]) if (id && !scene.cast.includes(id)) scene.cast.push(id);
        }
        selectedNode = start.id;
        propertyTab = "node";
        changedScene(scene);
      } else await openLegacy(path);
      $("dialogueLibraryDialog").close();
      if (importing) canvas.focus(selectedNode);
    } catch (error) {
      $("dialogueLibraryStatus").textContent = error.message;
    } finally {
      busy = list.inert = false;
      updateHeader();
    }
  }

  async function startScript() {
    if (!await maySwitch()) return;
    $("newScriptError").textContent = "";
    $("newScriptForm").reset();
    $("newScriptDialog").showModal();
  }

  async function createScript(event) {
    event.preventDefault();
    if (busy) return;
    const title = event.currentTarget.elements.title.value.trim();
    const next = model.screenplay(freshId(), title);
    next.level = event.currentTarget.elements.level.value;
    if (!model.hasLevel(next.level)) {
      $("newScriptError").textContent = "请指定剧本所属关卡。";
      return;
    }
    const first = model.scene(freshId());
    first.title = "第一场";
    next.scenes.push(first);
    busy = true;
    updateHeader();
    const submit = event.currentTarget.querySelector("[type=submit]");
    submit.disabled = $("newScriptClose").disabled = true;
    try {
      const result = await request(urlFor("screenplays", next.id), json(next, "PUT", null));
      catalogue.screenplays.push(screenplaySummary(result));
      doc = result.document;
      revision = result.revision;
      saved = snapshot(doc);
      legacy = null;
      migrationErrors = new Map();
      saveError = selectedNode = "";
      selected = first.id;
      propertyTab = "scene";
      history.replaceState(null, "", "/?" + new URLSearchParams({ script: doc.id }));
      $("sceneSearch").value = "";
      $("newScriptDialog").close();
      renderScript();
    } catch (error) {
      $("newScriptError").textContent = error.message;
    } finally {
      submit.disabled = $("newScriptClose").disabled = false;
      busy = false;
      updateHeader();
    }
  }

  const assetForm = $("assetForm");
  const assetDialog = $("assetDialog");
  function assetDirty() {
    return assetDraft && snapshot(assetValues()) !== assetSaved;
  }

  function assetValues() {
    const fields = assetForm.elements;
    return { ...assetDraft, name: fields.name.value.trim(), description: fields.description.value,
      resource: fields.resource.value, preview: fields.resource.value && assetDraft.kind !== "music" ? fields.preview.value : "" };
  }

  function mayDiscardAsset() {
    return !assetDirty() || confirm("放弃当前资产条目未保存的改动？");
  }

  function renderAssetList() {
    const list = $("assetList");
    list.replaceChildren();
    const query = $("assetSearch").value.trim().toLocaleLowerCase();
    for (const item of assetsByKind($("assetKind").value)) {
      if (!(item.name + " " + item.description).toLocaleLowerCase().includes(query)) continue;
      const choice = button(item.name, () => {
        if (mayDiscardAsset()) setAsset(item);
      }, "quiet");
      choice.append(el("small", "muted", assetStatus(item)));
      choice.setAttribute("aria-current", String(item.id === assetDraft?.id));
      list.append(choice);
    }
    if (!list.children.length) list.append(el("p", "muted", query ? "没有匹配的资产。" : "此类型还没有资产。"));
  }

  function resourceOptions(select, values, active, placeholder) {
    select.replaceChildren(new Option(placeholder, ""), ...values.map(path => new Option(path, path)));
    if (active && !values.includes(active)) select.append(new Option(active + " · 缺失", active));
    select.value = active;
  }

  function setAsset(record) {
    assetDraft = record && Object.fromEntries(["version", "id", "kind", "name", "description", "resource", "preview"].map(key => [key, record[key]]));
    assetRevision = record?.revision ?? null;
    assetSaved = snapshot(assetDraft);
    $("assetError").textContent = "";
    assetForm.hidden = !record;
    $("assetEmpty").hidden = Boolean(record);
    renderAssetList();
    if (!record) return;
    const fields = assetForm.elements;
    fields.name.value = record.name;
    fields.description.value = record.description;
    resourceOptions(fields.resource, assetFiles.filter(path => model.resourcePath(record.kind, path)), record.resource, "暂不接入，保留拟定");
    resourceOptions(fields.preview, assetFiles.filter(model.imagePath), record.preview, "无额外预览图");
    $("assetDelete").hidden = !assetRevision;
    renderAssetState();
  }

  function renderAssetState() {
    const fields = assetForm.elements;
    const linked = Boolean(fields.resource.value);
    $("assetPreviewLabel").hidden = !linked || assetDraft.kind === "music";
    $("assetState").textContent = linked ? artPending(assetDraft) ? "待人工绘制" : "已关联项目资源" : "拟定 · 名称和描述";
    $("assetResourceStatus").textContent = linked && !assetFiles.includes(fields.resource.value)
      ? "资源文件缺失，接入新文件后可继续使用原有引用。"
      : linked && assetDraft.kind !== "music" && !fields.preview.value && !model.imagePath(fields.resource.value)
        ? "可为 Godot 场景或角色工程指定一张排演预览图。" : "";
  }

  async function openAssets(kind = "location", target = null) {
    assetTarget = target;
    $("assetKind").value = kind;
    $("assetSearch").value = "";
    setAsset(target ? model.asset(freshId(), kind) : null);
    assetDialog.showModal();
    if (target) assetForm.elements.name.focus();
    try {
      const { paths } = await request("/api/story/resources");
      assetFiles = paths;
      if (assetDialog.open && assetDraft) {
        const fields = assetForm.elements;
        resourceOptions(fields.resource, paths.filter(path => model.resourcePath(assetDraft.kind, path)), fields.resource.value, "暂不接入，保留拟定");
        resourceOptions(fields.preview, paths.filter(model.imagePath), fields.preview.value, "无额外预览图");
        renderAssetState();
      }
    } catch (error) {
      $("assetError").textContent = error.message;
    }
  }

  function disableAsset(value) {
    assetBusy = value;
    $("assetSave").disabled = $("assetDelete").disabled = $("assetsClose").disabled =
      $("assetKind").disabled = $("assetNew").disabled = value;
    $("assetList").inert = value;
    for (const name of ["name", "description", "resource", "preview"]) assetForm.elements[name].disabled = value;
  }

  async function saveAsset(event) {
    event.preventDefault();
    if (!assetDraft || assetBusy) return;
    const value = assetValues();
    const error = model.assetError(value, value.id);
    if (error) {
      $("assetError").textContent = error;
      return;
    }
    disableAsset(true);
    try {
      const result = await request(urlFor("assets", value.id), json(value, "PUT", assetRevision));
      const previous = catalogue.assets.findIndex(item => item.id === value.id);
      const item = { ...result.document, revision: result.revision, available: assetFiles.includes(value.resource),
        previewAvailable: assetFiles.includes(model.visual(value)) };
      if (previous < 0) catalogue.assets.push(item);
      else catalogue.assets[previous] = item;
      const target = assetTarget && doc?.scenes.find(scene => scene.id === assetTarget.scene);
      if (target && assetTarget.kind === value.kind) {
        if (value.kind === "character") {
          if (!target.cast.includes(value.id)) target.cast.push(value.id);
          const node = target.blueprint?.nodes.find(candidate => candidate.id === assetTarget.node);
          if (node) assignActor(node, assetTarget.field, item);
        } else if (value.kind === "prop") {
          target.props = [...new Set([...(target.props ?? []), value.id])];
        } else target[value.kind] = value.id;
        assetTarget = null;
        assetDialog.close();
      } else setAsset(item);
      if (currentScene()) changedScene(currentScene());
    } catch (error) {
      $("assetError").textContent = error.message;
    } finally {
      disableAsset(false);
    }
  }

  async function deleteAsset() {
    if (assetBusy || !assetRevision || !confirm("删除这个资产登记条目？")) return;
    const id = assetDraft.id;
    if (doc?.scenes.some(scene => scene.location === id || scene.music === id || scene.cast.includes(id) || scene.props?.includes(id) ||
        scene.blueprint?.nodes.some(node => node.actor === id || node.speaker?.asset === id))) {
      $("assetError").textContent = "当前剧本正在使用这项资产。";
      return;
    }
    disableAsset(true);
    try {
      await request(urlFor("assets", id), json(undefined, "DELETE", assetRevision));
      catalogue.assets = catalogue.assets.filter(item => item.id !== id);
      setAsset(null);
      renderScene();
    } catch (error) {
      $("assetError").textContent = error.message;
    } finally {
      disableAsset(false);
    }
  }

  function gitMessage(message = "", error = false) {
    $("gitNotice").textContent = message;
    $("gitNotice").classList.toggle("issue", error);
  }

  function renderGit() {
    const details = [gitState.branch || "未检出分支", gitState.remote || "未配置远端"];
    if (gitState.ahead !== null && gitState.ahead !== undefined) details.push("领先 " + gitState.ahead + " · 落后 " + gitState.behind);
    $("gitSummary").textContent = gitState.available ? details.join(" · ") : "当前项目没有可用的 Git 仓库。";
    const changes = gitState.conflicts?.length ? gitState.conflicts.map(path => "冲突 · " + path) : gitState.changes ?? [];
    $("gitChanges").replaceChildren(...changes.map(change => el("li", "", change)));
    const blocked = gitBusy || !gitState.available || !gitState.branch || gitState.merging || Boolean(gitState.conflicts?.length) || dirty();
    $("gitCommit").disabled = blocked || !gitState.changes?.length;
    $("gitPull").disabled = $("gitMerge").disabled = $("gitPush").disabled = blocked || !gitState.target;
    $("gitClose").disabled = gitBusy;
  }

  async function openGit() {
    $("gitDialog").showModal();
    gitMessage("正在读取 Git 状态…");
    gitBusy = true;
    renderGit();
    try {
      const ready = await flush();
      gitState = await request("/api/story/git");
      gitMessage(!ready ? saveError || "请先保存当前改动。" :
        gitState.merging || gitState.conflicts?.length ? "请先在 Git 中解决冲突并完成合并。" : "", !ready);
    } catch (error) {
      gitMessage(error.message, true);
    } finally {
      gitBusy = false;
      renderGit();
    }
  }

  async function sync(action, message) {
    if (gitBusy || dirty()) return;
    gitBusy = true;
    renderGit();
    gitMessage("正在执行 Git 操作…");
    try {
      const result = await request("/api/story/git", json({ action, message }, "POST"));
      gitState = result.git;
      if (action === "pull" || action === "merge") {
        const old = doc?.id;
        const oldPath = legacy?.path;
        await loadCatalogue();
        if (oldPath && dialogues.some(file => file.path === oldPath)) await openLegacy(oldPath);
        else {
          const target = catalogue.screenplays.some(item => item.id === old) ? old : catalogue.screenplays[0]?.id;
          await openScript(target, true);
        }
      }
      if (action === "commit") $("gitCommitForm").reset();
      gitMessage(result.message);
    } catch (error) {
      gitMessage(error.message, true);
      gitState = await request("/api/story/git").catch(() => gitState);
    } finally {
      gitBusy = false;
      renderGit();
    }
  }

  function assignActor(node, field, asset) {
    if (field === "actor") node.actor = asset?.id ?? "";
    else if (asset) node.speaker = { name: asset.name, asset: asset.id };
  }

  function selectNode(id) {
    if (selectedNode === (id ?? "") && propertyTab === (id ? "node" : legacy ? "script" : "scene")) return;
    selectedNode = id ?? "";
    propertyTab = id ? "node" : legacy ? "script" : "scene";
    renderProperties();
    renderCanvas();
  }

  function changeNode(redraw = true) {
    if (redraw) renderCanvas();
    properties.refreshPreview();
    queueSave();
  }

  function removeNode(id) {
    const graph = currentGraph();
    const node = graph?.nodes.find(candidate => candidate.id === id);
    if (!node || legacy && node.type !== "line" || !confirm("删除「" + nodeLabel(node) + "」及相连线路？")) return;
    blueprint.deleteNode(graph, id);
    if (selectedNode === id) selectNode(null);
    changedScene(currentScene());
  }

  function stage(sceneOnly, start) {
    if (!doc?.scenes.length) return;
    const index = sceneOnly ? doc.scenes.findIndex(scene => scene.id === selected) : 0;
    if (index >= 0) play(doc, index, catalogue.assets, { sceneOnly, start });
  }

  const play = window.StoryPreview.connect(request, mediaUrl);
  const showEffect = window.StoryPreview.connectEffects();
  const properties = window.StoryProperties.connect($("nodePropertiesPanel"), {
    actors: () => assetsByKind("character"),
    legacy: () => legacy?.original,
    graph: currentGraph,
    label: nodeLabel,
    bindingOptions,
    scriptLevel,
    openScriptSettings,
    setBinding: setNodeBinding,
    change: changeNode,
    focus: id => canvas.focus(id),
    remove: removeNode,
    play: id => stage(true, id),
    preview: node => {
      const opening = node && $("effectPreview").hidden;
      showEffect(currentGraph(), node, node?.type === "line" ? speakerLabel(node) : "主角 · 独白");
      if (opening) canvas.reveal(node.id);
    },
    setActor: (node, field, id) => {
      const asset = findAsset(id);
      if (asset?.kind !== "character" && (id || field === "speaker")) return;
      const scene = currentScene();
      if (id && !scene.cast.includes(id)) scene.cast.push(id);
      assignActor(node, field, asset);
      changedScene(scene);
    },
    draftActor: (node, field) => openAssets("character", {
      scene: currentScene().id, kind: "character", node: node.id, field
    })
  });
  const canvas = window.StoryCanvas.connect($("blueprintCanvas"), {
    select: selectNode,
    active: properties.textActive,
    move: (id, x, y) => {
      const node = currentGraph()?.nodes.find(candidate => candidate.id === id);
      if (!node) return;
      if (legacy && node.type !== "line") return renderCanvas();
      Object.assign(node, { x, y });
      changeNode();
    },
    edit: (id, index, text, priorSelection) => {
      const node = currentGraph()?.nodes.find(candidate => candidate.id === id);
      const paragraph = node?.paragraphs?.[index];
      if (!paragraph || dialogueModel.textOf(paragraph) === text) return;
      const parts = dialogueModel.replaceText(paragraph, text, priorSelection);
      node.paragraphs.splice(index, 1, ...parts);
      if (parts.length !== 1) {
        renderCanvas();
        if (propertyTab === "node") properties.show(node);
        const next = [...$("blueprintCanvas").querySelectorAll(".bp-card")].find(card => card.dataset.node === id)
          ?.querySelectorAll(".bp-dialogue-text")[index + parts.length - 1];
        next?.focus();
        next?.setSelectionRange(next.value.length, next.value.length);
      }
      changeNode(false);
    },
    connect: (from, port, to) => {
      if (blueprint.connect(currentGraph(), from, port, to)) {
        changeNode();
        if (propertyTab === "node") properties.show(currentNode());
      }
    },
    add: (type, x, y, link) => {
      const scene = currentScene();
      if (!scene?.blueprint || legacy && type !== "line") return;
      const original = legacy?.original;
      const defaults = original && { speaker: { role: "npc", name: original.speakers.npc, asset: "" } };
      const node = blueprint.create(type, freshId(), x, y, defaults ?? {});
      if (original) {
        node.palette = structuredClone(original.palette);
        if (original.defaults) node.defaults = structuredClone(original.defaults);
      }
      scene.blueprint.nodes.push(node);
      if (link?.direction === "output") blueprint.connect(scene.blueprint, link.id, link.port, node.id);
      else if (link?.direction === "input") blueprint.connect(scene.blueprint, node.id, "next", link.id);
      selectNode(node.id);
      renderSequence();
      queueSave();
    },
    delete: removeNode
  });

  for (const id of ["scriptLevel", "newScriptLevel", "scriptCopyLevel"]) {
    const placeholder = new Option("请选择关卡", "", true, true);
    placeholder.disabled = true;
    $(id).append(placeholder, ...model.levels.map(level => new Option(level, level)));
  }
  $("scriptLevel").onchange = event => {
    const select = event.currentTarget;
    const level = select.value;
    const registry = bindingCatalogue?.document;
    const references = new Set(doc.scenes.flatMap(scene => (scene.blueprint?.nodes ?? [])
      .filter(blueprint.isBound).map(node => blueprint.nodeBinding(doc.id, node.id))));
    if (registry && Object.keys(registry.targets).some(id =>
        registry.targets[id].group !== level && references.has(assignmentOf(registry, id)))) {
      select.value = scriptLevel();
      showScriptLevelStatus("请先解除原关卡的节点绑定，再更换所属关卡。");
      return;
    }
    doc.level = level;
    showScriptLevelStatus("");
    queueSave();
  };
  $("scriptNew").onclick = $("emptyNew").onclick = startScript;
  $("newScriptClose").onclick = () => $("newScriptDialog").close();
  $("newScriptForm").onsubmit = createScript;
  $("newScriptDialog").addEventListener("cancel", event => { if (busy) event.preventDefault(); });
  $("scriptSave").onclick = save;
  $("scriptPicker").onchange = async event => {
    const id = event.target.value;
    if (!id || id === "legacy" || !await maySwitch()) {
      renderScriptPicker();
      return;
    }
    busy = true;
    updateHeader();
    try {
      $("sceneSearch").value = "";
      await openScript(id);
    } catch (error) {
      notice(error.message, true);
      renderScriptPicker();
    } finally {
      busy = false;
      updateHeader();
    }
  };
  for (const [id, field] of [["scriptTitle", "title"], ["scriptNotes", "notes"]]) {
    $(id).oninput = event => {
      doc[field] = event.target.value;
      queueSave();
    };
  }
  for (const [id, field] of [["sceneTitle", "title"], ["sceneDirection", "direction"]]) {
    $(id).oninput = event => {
      currentScene()[field] = event.target.value;
      renderSequence();
      queueSave();
    };
  }
  $("sceneSearch").oninput = renderSequence;
  $("sceneAdd").onclick = () => {
    const item = model.scene(freshId());
    doc.scenes.push(item);
    selected = item.id;
    selectedNode = "";
    propertyTab = "scene";
    $("sceneSearch").value = "";
    renderSequence();
    renderScene();
    queueSave();
    $("sceneTitle").select();
  };
  $("sceneRemove").onclick = () => {
    const index = doc.scenes.findIndex(item => item.id === selected);
    if (index < 0 || !confirm("删除「" + doc.scenes[index].title + "」这场戏？")) return;
    doc.scenes.splice(index, 1);
    selected = doc.scenes[Math.min(index, doc.scenes.length - 1)]?.id ?? "";
    selectedNode = "";
    propertyTab = selected ? "scene" : "script";
    renderScript();
    queueSave();
  };
  for (const tab of ["script", "scene", "node"]) {
    $(tab + "Properties").onclick = () => {
      propertyTab = tab;
      renderProperties();
    };
  }
  $("scriptLibraryOpen").onclick = openScriptLibrary;
  $("scriptLibraryClose").onclick = () => $("scriptLibraryDialog").close();
  $("scriptLibrarySearch").oninput = renderScriptLibrary;
  $("scriptLibraryTrash").onclick = () => {
    showScriptTrash = !showScriptTrash;
    $("scriptLibrarySearch").value = "";
    $("scriptLibraryStatus").textContent = "";
    renderScriptLibrary();
  };
  $("scriptManageClose").onclick = () => $("scriptManageDialog").close();
  for (const id of ["scriptLibraryDialog", "scriptManageDialog"]) {
    $(id).oncancel = event => { if (scriptLibraryBusy) event.preventDefault(); };
  }
  $("scriptManageForm").onsubmit = event => {
    event.preventDefault();
    const { action, script } = managedScript;
    updateManagedScript(action, script, $("scriptManageInput").value, $("scriptCopyLevel").value);
  };

  $("dialogueLibraryOpen").onclick = openDialogueLibrary;
  $("dialogueLibraryClose").onclick = () => $("dialogueLibraryDialog").close();
  $("dialogueLibrarySearch").oninput = renderDialogueLibrary;
  const libraryEra = $("dialogueLibraryEra");
  const libraryStage = $("dialogueLibraryStage");
  libraryEra.append(...Object.entries(dialogueModel.eras).map(([id, name]) => new Option(name, id)));
  libraryStage.append(...Object.entries(dialogueModel.stages).map(([id, name]) => new Option(name, id)));
  libraryEra.onchange = libraryStage.onchange = renderDialogueLibrary;
  $("dialogueChapterNew").onclick = () => showDialogueManagement("chapter");
  $("dialogueManageClose").onclick = () => $("dialogueManageDialog").close();
  $("dialogueManageForm").onsubmit = manageDialogue;
  $("dialogueManageDialog").addEventListener("cancel", event => {
    if ($("dialogueManageClose").disabled) event.preventDefault();
  });
  $("dialogueTrashOpen").onclick = () => {
    $("dialogueTrashDialog").showModal();
    refreshDialogueTrash();
  };
  $("dialogueTrashClose").onclick = () => $("dialogueTrashDialog").close();
  $("rehearsalOpen").onclick = () => stage(false);
  $("sceneRehearse").onclick = () => stage(true);
  $("assetKind").append(...Object.entries(model.kinds).map(([value, label]) => new Option(label, value)));
  $("assetsOpen").onclick = () => openAssets();
  $("assetsClose").onclick = () => { if (mayDiscardAsset()) assetDialog.close(); };
  assetDialog.addEventListener("cancel", event => { if (assetBusy || !mayDiscardAsset()) event.preventDefault(); });
  $("assetKind").onchange = () => {
    if (!mayDiscardAsset()) {
      $("assetKind").value = assetDraft.kind;
      return;
    }
    assetTarget = null;
    setAsset(null);
  };
  $("assetSearch").oninput = renderAssetList;
  $("assetNew").onclick = () => {
    if (!mayDiscardAsset()) return;
    setAsset(model.asset(freshId(), $("assetKind").value));
    assetForm.elements.name.focus();
  };
  assetForm.elements.resource.onchange = renderAssetState;
  assetForm.elements.preview.onchange = renderAssetState;
  assetForm.onsubmit = saveAsset;
  $("assetDelete").onclick = deleteAsset;
  $("gitOpen").onclick = openGit;
  $("gitClose").onclick = () => $("gitDialog").close();
  $("gitDialog").addEventListener("cancel", event => { if (gitBusy) event.preventDefault(); });
  $("gitCommitForm").onsubmit = event => {
    event.preventDefault();
    sync("commit", event.currentTarget.elements.message.value);
  };
  $("gitPull").onclick = () => sync("pull");
  $("gitMerge").onclick = () => sync("merge");
  $("gitPush").onclick = () => sync("push");
  window.addEventListener("beforeunload", event => {
    if (dirty() || assetDialog.open && assetDirty()) event.preventDefault();
  });
  document.addEventListener("visibilitychange", () => {
    if (document.hidden && dirty()) save();
  });
  window.addEventListener("keydown", event => {
    if (!(event.ctrlKey || event.metaKey) || event.key.toLowerCase() !== "s" || document.querySelector("dialog[open]")) return;
    event.preventDefault();
    save();
  });

  (async () => {
    busy = true;
    updateHeader();
    try {
      const mode = await request("/api/editor-mode").catch(() => ({ online: false }));
      online = mode.online;
      $("gitOpen").hidden = online;
      if (online) setInterval(refreshOnlineScript, 6000);
      await loadCatalogue();
      const params = new URLSearchParams(location.search);
      const original = params.get("dialogue");
      const requested = params.get("script");
      const selected = catalogue.screenplays.find(item => item.id === requested)?.id ?? screenplayOrder(catalogue.screenplays)[0]?.id;
      if (original) await openLegacy(original);
      else await openScript(selected);
    } catch (error) {
      notice(error.message, true);
    } finally {
      busy = false;
      updateHeader();
    }
  })();
})();
