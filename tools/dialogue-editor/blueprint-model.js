(() => {
  "use strict";

  const dialogueModel = typeof module === "object" ? require("./model.js") : window.DialogueModel;
  const types = { npc: "NPC 对话", event: "游戏事件", line: "对白句", monologue: "主角独白",
    note: "可读纸条", picture: "画面描述", "level-transition": "关卡衔接", end: "结束" };
  const levelTypes = { "single-future": "单时间线·未来", dual: "双时间线", story: "剧情交流", mixed: "混合关卡" };
  const noteBodyLimit = 12000;
  const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
  const segmenter = new Intl.Segmenter(undefined, { granularity: "grapheme" });
  const uuid = value => typeof value === "string" && uuidPattern.test(value);
  const object = value => value !== null && typeof value === "object" && !Array.isArray(value);
  const short = value => typeof value === "string" && value.length <= 120;
  const reference = value => value === "" || uuid(value);
  const outputKey = (from, port) => from + "/" + port;
  const keyError = key => !key || !dialogueModel.keyPattern.test(key);
  const empty = () => ({ nodes: [], edges: [] });
  const nodeBinding = (scriptId, nodeId) => scriptId + "/" + nodeId;
  const isBound = node => node.type === "note" || node.type === "monologue";
  const isSpoken = node => node.type === "line" || node.type === "monologue";
  const isEntry = node => isBound(node) || node.type === "npc" || node.type === "event";
  const isEditorial = node => node?.type === "picture" || node?.type === "level-transition";

  function create(type, id, x, y, options = {}) {
    const base = { id, type, x, y };
    switch (type) {
      case "npc":
        return { ...base, title: options.title ?? "", actor: options.actor ?? "",
          ...(options.sourcePath ? { sourcePath: options.sourcePath } : {}) };
      case "event":
        return { ...base, title: options.title ?? "", event: options.event ?? "" };
      case "line":
        return { ...base, key: options.key ?? "line-" + id.slice(0, 8),
          speaker: { name: "", asset: "", ...options.speaker }, paragraphs: [{ runs: [] }], choices: [] };
      case "monologue":
        return { ...base, title: options.title ?? "", paragraphs: [{ runs: [] }] };
      case "note":
      case "picture":
        return { ...base, title: options.title ?? "", body: options.body ?? "" };
      case "level-transition":
        return { ...base, title: options.title ?? "", levelType: options.levelType ?? "" };
      case "end":
        return { ...base, title: options.title ?? "" };
      default:
        throw new RangeError("未知的剧情模块类型");
    }
  }

  function inputs(node) {
    return node?.type === "line" || node?.type === "end" || isEditorial(node) ? [{ id: "in", label: "输入" }] : [];
  }

  function outputs(node) {
    if (!node || node.type === "end" || isBound(node)) return [];
    if (node.type === "line" && node.choices?.length) {
      return node.choices.map(choice => ({ id: choice.id, label: choice.label || "未命名选项" }));
    }
    return [{ id: "next", label: node.type === "line" || isEditorial(node) ? "继续" : "发起" }];
  }

  function playableFrom(graph, id) {
    const visited = new Set();
    while (id && !visited.has(id)) {
      visited.add(id);
      const node = graph.nodes.find(candidate => candidate.id === id);
      if (!isEditorial(node)) return node;
      id = graph.edges.find(edge => edge.from === id && edge.port === "next")?.to;
    }
    return undefined;
  }

  function connect(graph, from, port, to) {
    const source = graph.nodes.find(node => node.id === from);
    const target = graph.nodes.find(node => node.id === to);
    if (!outputs(source).some(output => output.id === port) || !inputs(target).length) return false;
    const existing = graph.edges.find(edge => edge.from === from && edge.port === port);
    if (existing) existing.to = to;
    else graph.edges.push({ from, port, to });
    return true;
  }

  function disconnect(graph, from, port) {
    const index = graph.edges.findIndex(edge => edge.from === from && edge.port === port);
    if (index === -1) return false;
    graph.edges.splice(index, 1);
    return true;
  }

  function deleteNode(graph, id) {
    const index = graph.nodes.findIndex(node => node.id === id);
    if (index === -1) return false;
    graph.nodes.splice(index, 1);
    graph.edges = graph.edges.filter(edge => edge.from !== id && edge.to !== id);
    return true;
  }

  function paragraphsError(node, palette) {
    if (!Array.isArray(node.paragraphs) || !node.paragraphs.length) return "需要至少一个正文段落。";
    for (const paragraph of node.paragraphs) {
      if (!object(paragraph) || !Array.isArray(paragraph.runs) ||
          dialogueModel.styleError(paragraph.style ?? {}, palette)) return "段落格式或样式无效。";
      for (const run of paragraph.runs) {
        if (!object(run) || typeof run.text !== "string" || !run.text || /[\r\n]/.test(run.text) ||
            dialogueModel.styleError(run.style ?? {}, palette)) return "文字片段格式或样式无效。";
      }
      if (paragraph.runs.length < 2) continue;
      const text = dialogueModel.textOf(paragraph);
      const boundaries = new Set(Array.from(segmenter.segment(text), part => part.index + part.segment.length));
      let position = 0;
      if (paragraph.runs.some(run => !boundaries.has(position += run.text.length))) return "文字样式切在组合字符中间。";
    }
    return "";
  }

  function lineError(node) {
    if (typeof node.key !== "string" || !object(node.speaker) || typeof node.speaker.name !== "string" || !reference(node.speaker.asset) ||
        (node.speaker.role !== undefined && !["player", "npc"].includes(node.speaker.role)) ||
        (node.sourceKey !== undefined && (typeof node.sourceKey !== "string" || keyError(node.sourceKey))) ||
        ((node.sourceX !== undefined || node.sourceY !== undefined) &&
          (!Number.isFinite(node.sourceX) || !Number.isFinite(node.sourceY)))) {
      return "对白句的 ID 或说话人格式无效。";
    }
    if (!Array.isArray(node.choices)) return "对白选项格式无效。";
    const choiceIds = new Set();
    for (const choice of node.choices) {
      if (!object(choice) || !uuid(choice.id) || choiceIds.has(choice.id) || typeof choice.label !== "string" ||
          (choice.sourceIndex !== undefined && (!Number.isInteger(choice.sourceIndex) || choice.sourceIndex < 0))) {
        return "对白选项格式无效。";
      }
      choiceIds.add(choice.id);
    }
    return spokenError(node);
  }

  function spokenError(node) {
    const palette = node.palette ?? dialogueModel.palette;
    if (!object(palette) || !Object.hasOwn(palette, "text") || Object.entries(palette).some(([key, value]) =>
      keyError(key) || typeof value !== "string" || !/^#[0-9a-f]{6}$/i.test(value))) return "对白主题色格式无效。";
    if (dialogueModel.styleError(node.defaults ?? {}, palette) || dialogueModel.styleError(node.style ?? {}, palette)) {
      return "对白句样式无效。";
    }
    return paragraphsError(node, palette);
  }

  function sourcePath(value) {
    return typeof value === "string" && value.length <= 512 && value.endsWith(".dialogue.json") &&
      value.split("/").every(part => part && !part.startsWith(".") && !/[<>:"\\|?*\u0000-\u001f]|[ .]$/.test(part));
  }

  function error(graph) {
    if (!object(graph) || !Array.isArray(graph.nodes) || !Array.isArray(graph.edges)) return "剧情蓝图格式无效。";
    const nodes = new Map();
    for (const node of graph.nodes) {
      if (!object(node) || !uuid(node.id) || nodes.has(node.id) || !Object.hasOwn(types, node.type) ||
          !Number.isFinite(node.x) || !Number.isFinite(node.y)) return "剧情模块的 ID、类型或坐标无效。";
      if (node.type === "line") {
        const invalid = lineError(node);
        if (invalid) return invalid;
      } else if (node.type === "monologue") {
        if (!short(node.title)) return "独白标题格式无效。";
        const invalid = spokenError(node);
        if (invalid) return invalid;
      } else if (node.type === "note" || node.type === "picture") {
        if (!short(node.title) || typeof node.body !== "string" || node.body.length > noteBodyLimit) {
          return types[node.type] + "的标题或正文格式无效。";
        }
      } else if (node.type === "level-transition") {
        const range = node.levelRange;
        if (!short(node.title) || typeof node.levelType !== "string" ||
            (node.levelType !== "" && !Object.hasOwn(levelTypes, node.levelType)) ||
            (range !== undefined && (!Array.isArray(range) || range.length !== 2 ||
              !range.every(n => Number.isInteger(n) && n >= 1 && n <= 36) || range[0] > range[1])) ||
            (node.body !== undefined && (typeof node.body !== "string" || node.body.length > noteBodyLimit))) {
          return "关卡衔接的标题或关卡类型无效。";
        }
      } else if (!short(node.title) || (node.type === "npc" && !reference(node.actor)) ||
          (node.type === "event" && !short(node.event)) ||
          (node.sourcePath !== undefined && (node.type !== "npc" || !sourcePath(node.sourcePath)))) {
        return "剧情模块的标题、发起者或事件格式无效。";
      }
      nodes.set(node.id, node);
    }
    const resolved = new Set();
    for (const edge of graph.edges) {
      if (!object(edge) || typeof edge.port !== "string" || !nodes.has(edge.from) || !nodes.has(edge.to) ||
          !outputs(nodes.get(edge.from)).some(output => output.id === edge.port) ||
          !inputs(nodes.get(edge.to)).length || resolved.has(outputKey(edge.from, edge.port))) {
        return "剧情蓝图有无效或重复的连线。";
      }
      resolved.add(outputKey(edge.from, edge.port));
    }
    return "";
  }

  function issues(graph) {
    const result = [];
    const note = (node, message) => result.push({ id: node?.id ?? null, message });
    const keys = new Map();
    const edges = new Map();
    const destinations = new Map();
    for (const edge of graph.edges) {
      edges.set(outputKey(edge.from, edge.port), edge.to);
      if (!destinations.has(edge.from)) destinations.set(edge.from, []);
      destinations.get(edge.from).push(edge.to);
    }
    const triggers = graph.nodes.filter(node => node.type === "npc" || node.type === "event");
    const reached = new Set(triggers.map(node => node.id));
    if (!triggers.length && graph.nodes.some(node => !isBound(node) && !isEditorial(node))) note(null, "添加 NPC 或游戏事件作为剧情入口。");
    for (const id of reached) for (const to of destinations.get(id) ?? []) reached.add(to);
    for (const node of graph.nodes) {
      if (!isBound(node) && !isEditorial(node) && !reached.has(node.id)) note(node, "没有发起模块能到达这个节点。");
      switch (node.type) {
        case "npc":
          if (!node.actor && !node.sourcePath) note(node, "请选择发起对白的 NPC。");
          break;
        case "event":
          if (!node.event.trim()) note(node, "请填写发起剧情的游戏事件。");
          break;
        case "note":
          if (!node.body.trim()) note(node, "这份纸条还没有正文。");
          break;
        case "monologue":
          if (!node.paragraphs.some(paragraph => dialogueModel.textOf(paragraph).trim())) note(node, "这段独白还没有正文。");
          break;
        case "line":
          if (keyError(node.key)) note(node, "句子 ID 只能包含字母、数字、下划线或连字符。");
          else if (keys.has(node.key)) {
            if (keys.get(node.key)) note(keys.get(node.key), "句子 ID 重复。");
            keys.set(node.key, null);
            note(node, "句子 ID 重复。");
          } else keys.set(node.key, node);
          if (!node.speaker.asset && !node.speaker.name.trim()) note(node, "请给这句对白选择人物。");
          if (!node.paragraphs.some(paragraph => dialogueModel.textOf(paragraph).trim())) note(node, "这句对白还没有正文。");
          if (node.choices.some(choice => !choice.label.trim())) note(node, "有选项还没有文字。");
          break;
      }
      if ((node.type === "npc" || node.type === "event") && !edges.has(outputKey(node.id, "next"))) {
        note(node, "发起模块还没有连接到下一个节点。");
      }
    }
    return result;
  }

  function importDialogue(graph, dialogue, options = {}) {
    if (dialogueModel.validate(dialogue).errors.length) return null;
    const { assets = [], namespace = "" } = options;
    const lookup = name => assets.find(asset => asset.kind === "character" && asset.name === name)?.id ?? "";
    const x = options.x ?? 24;
    const y = options.y ?? graph.nodes.reduce((bottom, node) => Math.max(bottom, node.y), -280) + 304;
    const allocated = new Set(graph.nodes.map(node => node.id));
    let increment = 0;
    const makeId = () => {
      let id;
      do {
        if (uuid(namespace)) {
          const prefix = namespace.slice(0, -12);
          const suffix = (parseInt(namespace.slice(-12), 16) + increment++) % (2 ** 48);
          id = prefix + suffix.toString(16).padStart(12, "0");
        } else id = globalThis.crypto.randomUUID();
      } while (allocated.has(id));
      allocated.add(id);
      return id;
    };
    const existingKeys = new Set(graph.nodes.filter(node => node.type === "line").map(node => node.key));
    const depth = dialogueModel.graph(dialogue).depth;
    const maxDepth = [...depth.values()].reduce((max, level) => Math.max(max, level), 0);
    const rows = new Map();
    const starter = create("npc", makeId(), x, y, {
      title: String(dialogue.title || dialogue.speakers.npc).slice(0, 120),
      actor: options.actor ?? lookup(dialogue.speakers.npc), sourcePath: options.sourcePath
    });
    graph.nodes.push(starter);
    const lines = new Map();
    for (const original of dialogue.nodes) {
      const column = (depth.get(original.id) ?? maxDepth + 1) + 1;
      const row = rows.get(column) ?? 0;
      rows.set(column, row + 1);
      const base = original.id;
      let key = base;
      for (let suffix = 2; existingKeys.has(key); suffix++) key = base + "-" + suffix;
      existingKeys.add(key);
      const name = dialogue.speakers[original.speaker];
      const point = options.preservePositions && Object.hasOwn(dialogue.graphPositions ?? {}, original.id)
        ? dialogue.graphPositions[original.id] : null;
      const hasPoint = Number.isFinite(point?.x) && Number.isFinite(point?.y);
      const line = create("line", makeId(), hasPoint ? point.x : x + 350 * column,
        hasPoint ? point.y : y + 308 * row, {
        key, speaker: { name, asset: lookup(name), role: original.speaker }
      });
      line.paragraphs = dialogueModel.clone(original.paragraphs);
      line.choices = (original.choices ?? []).map((choice, index) => ({
        id: makeId(), label: choice.label, ...(options.sourcePath ? { sourceIndex: index } : {})
      }));
      if (original.style) line.style = dialogueModel.clone(original.style);
      if (dialogue.defaults) line.defaults = dialogueModel.clone(dialogue.defaults);
      line.palette = dialogueModel.clone(dialogue.palette);
      if (options.sourcePath) line.sourceKey = original.id;
      if (options.preservePositions) {
        line.sourceX = line.x;
        line.sourceY = line.y;
      }
      lines.set(original.id, line);
      graph.nodes.push(line);
    }
    const bounds = graph.nodes.slice(-lines.size).reduce(({ left, right }, line) => ({
      left: Math.min(left, line.x), right: Math.max(right, line.x)
    }), { left: Infinity, right: -Infinity });
    starter.x = Math.min(starter.x, bounds.left - 350);
    const finish = create("end", makeId(), bounds.right + 350, y, { title: "结束对白" });
    graph.nodes.push(finish);
    graph.edges.push({ from: starter.id, port: "next", to: lines.get(dialogue.entry).id });
    for (const original of dialogue.nodes) {
      const line = lines.get(original.id);
      const targets = line.choices.length ? original.choices.map(choice => choice.target) : [original.next];
      outputs(line).forEach((port, index) => graph.edges.push({
        from: line.id, port: port.id, to: lines.get(targets[index])?.id ?? finish.id
      }));
    }
    return starter;
  }

  const api = { types, levelTypes, noteBodyLimit, nodeBinding, isBound, isSpoken, isEntry, empty, create, inputs, outputs,
    playableFrom, connect, disconnect, deleteNode, issues, error, importDialogue };
  if (typeof module === "object") module.exports = api;
  else window.BlueprintModel = api;
})();
