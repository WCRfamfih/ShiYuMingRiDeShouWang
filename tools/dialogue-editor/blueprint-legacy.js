(() => {
  "use strict";

  const model = typeof module === "object" ? require("./model.js") : window.DialogueModel;
  const record = value => value !== null && typeof value === "object" && !Array.isArray(value);
  const error = message => ({ error: message });

  function project(graph, original, { title, notes } = {}) {
    if (!graph || !Array.isArray(graph.nodes) || !Array.isArray(graph.edges) ||
        original?.version !== 1 || !Array.isArray(original.nodes) || !original.nodes.every(record) ||
        !record(original.speakers) || !record(original.palette)) {
      return error("无法读取此对白文件。");
    }

    const nodes = new Map();
    const starters = [];
    const lines = [];
    const keys = new Set();
    const originals = new Map(original.nodes.map(line => [line.id, line]));
    const sources = new Set();
    for (const node of graph.nodes) {
      if (!record(node) || !node.id || nodes.has(node.id)) return error("蓝图中的节点编号重复或缺失。");
      nodes.set(node.id, node);
      if (node.type === "npc") {
        starters.push(node);
        continue;
      }
      if (node.type === "end") continue;
      if (node.type !== "line") return error("游戏对白只支持一个 NPC 入口、对白句子和结束出口。");
      if (typeof node.key !== "string" || !model.keyPattern.test(node.key) || keys.has(node.key)) {
        return error("句子 ID 不能重复，只能用字母、数字、下划线和连字符。");
      }
      keys.add(node.key);
      if (node.sourceKey) {
        if (!originals.has(node.sourceKey) || sources.has(node.sourceKey)) return error("句子与原文件的对应关系有误。");
        sources.add(node.sourceKey);
      }
      const { role, name, asset } = node.speaker ?? {};
      if (!["player", "npc"].includes(role) || asset || (name && name !== original.speakers[role])) {
        return error(node.key + " 的说话人必须选用这份对白的原有角色。");
      }
      if (node.choices !== undefined && (!Array.isArray(node.choices) ||
          node.choices.some(choice => !record(choice) || typeof choice.id !== "string" || !choice.id))) {
        return error(node.key + " 的选项端口无效。");
      }
      if (["palette", "defaults", "style"].some(field => node[field] !== undefined && !record(node[field]))) {
        return error(node.key + " 的文字样式格式无效。");
      }
      lines.push(node);
    }
    if (starters.length !== 1) return error("游戏对白需要一个 NPC 入口。");

    const outputs = new Map();
    for (const node of [...starters, ...lines]) {
      const ports = node.type === "line" && node.choices?.length ? node.choices.map(choice => choice.id) : ["next"];
      if (new Set(ports).size !== ports.length) return error("同一个句子有重复的输出端口。");
      outputs.set(node.id, new Map(ports.map(port => [port, null])));
    }
    for (const edge of graph.edges) {
      const ports = outputs.get(edge?.from);
      const target = nodes.get(edge?.to);
      if (!ports?.has(edge.port) || ports.get(edge.port) || !["line", "end"].includes(target?.type)) {
        return error("蓝图中存在无效或重复的连线。");
      }
      ports.set(edge.port, target);
    }
    const entry = outputs.get(starters[0].id).get("next");
    if (entry?.type !== "line") return error("请将入口连到第一句对白。");

    const document = structuredClone(original);
    if (typeof title === "string" && title !== original.title) document.title = title;
    if (typeof notes === "string" && notes !== (original.catalog?.summary ?? "")) {
      document.catalog = { ...document.catalog, summary: notes };
    }
    document.entry = entry.key;
    const mappedLines = [];
    const originalPositions = record(original.graphPositions) ? original.graphPositions : {};
    const positions = new Map(Object.entries(originalPositions).filter(([key]) => !originals.has(key) && !keys.has(key)));

    for (const node of lines) {
      const previous = originals.get(node.sourceKey);
      const line = previous ? structuredClone(previous) : {};
      line.id = node.key;
      line.speaker = node.speaker.role;
      line.paragraphs = structuredClone(node.paragraphs);

      if (Object.entries(node.palette ?? {}).some(([key, value]) => document.palette[key] !== value)) {
        return error(node.key + " 使用了与游戏对白色板不同的颜色。");
      }
      const overrides = Object.entries(node.defaults ?? {}).filter(([key, value]) =>
        (document.defaults?.[key] ?? model.defaults[key]) !== value);
      if (node.style !== undefined || overrides.length) line.style = { ...Object.fromEntries(overrides), ...node.style };
      else delete line.style;

      const targetKey = port => {
        const target = outputs.get(node.id).get(port);
        return target?.type === "line" ? target.key : null;
      };
      if (node.choices?.length) {
        delete line.next;
        line.choices = node.choices.map(choice => {
          const old = Number.isInteger(choice.sourceIndex) ? previous?.choices?.[choice.sourceIndex] : undefined;
          return { ...(old && structuredClone(old)), label: choice.label, target: targetKey(choice.id) };
        });
      } else {
        if (previous?.choices?.length) delete line.choices;
        const hasNext = previous && Object.hasOwn(previous, "next");
        const target = targetKey("next");
        if (!previous || hasNext || previous.choices?.length || target !== null) line.next = target;
      }
      mappedLines.push(line);

      const oldPoint = Object.hasOwn(originalPositions, node.sourceKey) ? originalPositions[node.sourceKey] : undefined;
      const moved = Number.isFinite(node.x) && Number.isFinite(node.y) &&
        (!previous || node.x !== (node.sourceX ?? oldPoint?.x ?? node.x) || node.y !== (node.sourceY ?? oldPoint?.y ?? node.y));
      if (moved) positions.set(node.key, { ...oldPoint, x: node.x, y: node.y });
      else if (oldPoint !== undefined) positions.set(node.key, structuredClone(oldPoint));
    }

    document.nodes = mappedLines;
    if (positions.size || record(original.graphPositions)) {
      const ordered = new Map(Object.keys(originalPositions).filter(key => positions.has(key)).map(key => [key, positions.get(key)]));
      for (const [key, point] of positions) ordered.set(key, point);
      document.graphPositions = Object.fromEntries(ordered);
    }
    const issue = model.validate(document).errors[0];
    if (issue) return error(issue.id ? issue.id + " · " + issue.message : issue.message);
    return { document };
  }

  const api = { project };
  if (typeof module === "object") module.exports = api;
  else window.BlueprintLegacy = api;
})();
