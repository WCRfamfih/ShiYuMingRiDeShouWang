(() => {
  "use strict";

  const defaults = { theme: "text", cps: 32, shake_px: 0, shake_hz: 10 };
  const palette = { text: "#F1EBE2", emphasis: "#FFC981", clue: "#9BE5E7", danger: "#FF9D92" };
  const segmenter = new Intl.Segmenter(undefined, { granularity: "grapheme" });
  const segments = text => [...segmenter.segment(text)];
  const textOf = paragraph => paragraph.runs.map(run => run.text).join("");
  const isObject = value => value !== null && typeof value === "object" && !Array.isArray(value);
  const nonempty = value => typeof value === "string" && value.trim().length > 0;
  const keyPattern = /^[A-Za-z0-9_-]+$/;
  const clone = value => JSON.parse(JSON.stringify(value));
  const stages = { draft: "待编写", review: "待审阅", ready: "已定稿", archived: "已归档" };
  const eras = { "": "未指定", past: "过去", future: "未来", both: "两者" };

  function metadataOf(doc) {
    const meta = doc?.catalog ?? {};
    return {
      chapter: typeof meta.chapter === "string" ? meta.chapter : "",
      scene: typeof meta.scene === "string" ? meta.scene : "",
      era: Object.hasOwn(eras, meta.era) ? meta.era : "",
      stage: Object.hasOwn(stages, meta.stage) ? meta.stage : "draft",
      tags: Array.isArray(meta.tags) ? meta.tags.filter(tag => typeof tag === "string" && tag.trim()) : [],
      summary: typeof meta.summary === "string" ? meta.summary : ""
    };
  }

  function graph(doc) {
    const byId = new Map(doc.nodes.map(line => [line.id, line]));
    const outgoing = new Map();
    const incoming = new Map();
    const ending = new Set();
    for (const line of doc.nodes) {
      const edges = line.choices?.length
        ? line.choices.map(choice => ({ from: line.id, to: choice.target, label: choice.label || "空白选项" }))
        : [{ from: line.id, to: line.next ?? null, label: line.next ? "继续" : "结束" }];
      outgoing.set(line.id, edges);
      for (const edge of edges) {
        if (edge.to === null) ending.add(edge.from);
        else {
          if (!incoming.has(edge.to)) incoming.set(edge.to, []);
          incoming.get(edge.to).push(edge);
        }
      }
    }
    for (const id of ending) for (const edge of incoming.get(id) ?? []) ending.add(edge.from);
    const depth = new Map();
    if (byId.has(doc.entry)) depth.set(doc.entry, 0);
    for (const [id, level] of depth) {
      for (const edge of outgoing.get(id)) {
        if (byId.has(edge.to) && !depth.has(edge.to)) depth.set(edge.to, level + 1);
      }
    }
    return { byId, outgoing, incoming, ending, depth };
  }

  function styleError(style, colors) {
    if (!isObject(style)) return "样式格式无效";
    const limits = { cps: [1, 120], shake_px: [0, 8], shake_hz: [1, 24] };
    for (const [key, value] of Object.entries(style)) {
      if (key === "theme") {
        if (typeof value !== "string" || !Object.hasOwn(colors, value)) return "未知主题色";
      } else if (!Object.hasOwn(limits, key) || !Number.isFinite(value) || value < limits[key][0] || value > limits[key][1]) {
        return "语速或抖动参数超出范围";
      }
    }
    return "";
  }

  function validate(doc) {
    const errors = [];
    const warnings = [];
    const error = (message, id = null) => errors.push({ message, id });
    if (!isObject(doc) || doc.version !== 1 || !isObject(doc.speakers) || !isObject(doc.palette) || !Array.isArray(doc.nodes)) {
      return { errors: [{ message: "请选择版本为 1 的对白 JSON 文件。", id: null }], warnings };
    }
    for (const role of ["player", "npc"]) {
      if (!nonempty(doc.speakers[role])) error("请填写两位说话人的名称。");
    }
    if (Object.hasOwn(doc, "catalog")) {
      const meta = doc.catalog;
      if (!isObject(meta) ||
          ["chapter", "scene", "summary"].some(key => Object.hasOwn(meta, key) && typeof meta[key] !== "string") ||
          (Object.hasOwn(meta, "era") && !Object.hasOwn(eras, meta.era)) ||
          (Object.hasOwn(meta, "stage") && !Object.hasOwn(stages, meta.stage)) ||
          (Object.hasOwn(meta, "tags") && (!Array.isArray(meta.tags) || !meta.tags.every(nonempty)))) {
        error("章节、场景或对白管理信息格式无效。");
      }
    }
    if (!Object.hasOwn(doc.palette, "text") || Object.entries(doc.palette).some(([key, value]) => !keyPattern.test(key) || typeof value !== "string" || !/^#[0-9a-f]{6}$/i.test(value))) {
      error("色板须包含 text，颜色使用 #RRGGBB。");
    }
    if (styleError(Object.hasOwn(doc, "defaults") ? doc.defaults : {}, doc.palette)) error("文件默认样式无效。");
    const byId = new Map();
    for (const line of doc.nodes) {
      if (!isObject(line) || !nonempty(line.id) || !keyPattern.test(line.id)) {
        error("句子 ID 只能包含字母、数字、下划线或连字符。");
        continue;
      }
      if (byId.has(line.id)) error("重复的句子 ID。", line.id);
      byId.set(line.id, line);
      if (!["player", "npc"].includes(line.speaker)) error("说话人应为玩家或 NPC。", line.id);
      if (styleError(Object.hasOwn(line, "style") ? line.style : {}, doc.palette)) error("句子样式无效。", line.id);
      if (!Array.isArray(line.paragraphs)) {
        error("句子缺少正文。", line.id);
        continue;
      }
      let content = false;
      for (const paragraph of line.paragraphs) {
        if (!isObject(paragraph) || !Array.isArray(paragraph.runs) || styleError(Object.hasOwn(paragraph, "style") ? paragraph.style : {}, doc.palette)) {
          error("段落格式或样式无效。", line.id);
          continue;
        }
        if (paragraph.runs.some(run => !isObject(run) || typeof run.text !== "string" || !run.text || /[\r\n]/.test(run.text) || styleError(Object.hasOwn(run, "style") ? run.style : {}, doc.palette))) {
          error("文字片段格式或样式无效。", line.id);
          continue;
        }
        const text = textOf(paragraph);
        const boundaries = new Set(segments(text).map(part => part.index + part.segment.length));
        let endpoint = 0;
        if (paragraph.runs.some(run => !boundaries.has(endpoint += run.text.length))) error("文字样式切在组合字符中间。", line.id);
        content ||= nonempty(text);
      }
      if (!content) error("请填写这句对白。", line.id);
    }
    if (!byId.has(doc.entry)) error("入口句不存在。");
    for (const [id, line] of byId) {
      const choices = Object.hasOwn(line, "choices") ? line.choices : [];
      if (!Array.isArray(choices) || (choices.length && Object.hasOwn(line, "next"))) {
        error("普通跳转与分支选项只能使用一种。", id);
        continue;
      }
      if (choices.some(choice => !isObject(choice) || !nonempty(choice.label) || !Object.hasOwn(choice, "target"))) {
        error("请填写选项文字与去向。", id);
        continue;
      }
      const targets = choices.length ? choices.map(choice => choice.target) : [line.next ?? null];
      if (targets.some(target => target !== null && (typeof target !== "string" || !byId.has(target)))) error("有跳转指向不存在的句子。", id);
    }
    if (!errors.length) {
      const { depth, ending } = graph(doc);
      for (const id of byId.keys()) {
        if (!ending.has(id)) error("这一分支无法结束，请添加出口。", id);
        if (!depth.has(id)) warnings.push({ message: "从入口无法到达这句。", id });
      }
    }
    return { errors, warnings };
  }

  function styleOf(doc, line, paragraph, run) {
    return { ...defaults, ...doc.defaults, ...line.style, ...paragraph?.style, ...run?.style };
  }

  function effects(doc, line) {
    let time = 0;
    let index = 0;
    const paragraphs = line.paragraphs.map((paragraph, n) => {
      if (n) index += 1;
      return paragraph.runs.flatMap(run => {
        const style = styleOf(doc, line, paragraph, run);
        return segments(run.text).map(part => {
          time += 1 / style.cps;
          const glyph = { text: part.segment, style, time, index };
          index += [...part.segment].length;
          return glyph;
        });
      });
    });
    return { paragraphs, duration: time };
  }

  function makeRun(text, style) {
    return Object.keys(style).length ? { text, style } : { text };
  }

  function normalize(runs) {
    const result = [];
    for (const run of runs) {
      if (!run.text) continue;
      const style = Object.fromEntries(Object.entries(run.style ?? {}).sort(([a], [b]) => a.localeCompare(b)));
      const last = result.at(-1);
      if (last && JSON.stringify(last.style ?? {}) === JSON.stringify(style)) last.text += run.text;
      else result.push(makeRun(run.text, style));
    }
    return result;
  }

  function rangeBounds(text, from, to) {
    if (from === to) return [from, to];
    let start = from;
    let end = to;
    for (const part of segments(text)) {
      const right = part.index + part.segment.length;
      if (from > part.index && from < right) start = part.index;
      if (to > part.index && to < right) end = right;
    }
    return [start, end];
  }

  function clip(runs, start, end) {
    let offset = 0;
    const clipped = [];
    for (const run of runs) {
      const from = Math.max(0, start - offset);
      const to = Math.min(run.text.length, end - offset);
      if (from < to) clipped.push(makeRun(run.text.slice(from, to), { ...run.style }));
      offset += run.text.length;
    }
    return clipped;
  }

  function patchStyle(style, patch) {
    const result = { ...style };
    for (const [key, value] of Object.entries(patch)) {
      if (value === undefined) delete result[key];
      else result[key] = value;
    }
    return result;
  }

  function applyRange(paragraph, from, to, patch, clear = false) {
    const text = textOf(paragraph);
    [from, to] = rangeBounds(text, from, to);
    if (from === to) return;
    const middle = clip(paragraph.runs, from, to).map(run => makeRun(run.text, clear ? {} : patchStyle(run.style, patch)));
    paragraph.runs = normalize([...clip(paragraph.runs, 0, from), ...middle, ...clip(paragraph.runs, to, text.length)]);
  }

  function replaceText(paragraph, nextText, priorSelection) {
    const oldText = textOf(paragraph);
    if (oldText === nextText) return [paragraph];
    let start = 0;
    let end = oldText.length;
    let incomingEnd = nextText.length;
    const anchored = priorSelection && nextText.startsWith(oldText.slice(0, priorSelection[0])) &&
      nextText.endsWith(oldText.slice(priorSelection[1])) &&
      nextText.length >= priorSelection[0] + oldText.length - priorSelection[1];
    if (anchored) {
      [start, end] = priorSelection;
      incomingEnd -= oldText.length - end;
    } else {
      const old = segments(oldText);
      const incoming = segments(nextText);
      let prefix = 0;
      while (prefix < Math.min(old.length, incoming.length) && old[prefix].segment === incoming[prefix].segment) prefix++;
      let suffix = 0;
      while (suffix < Math.min(old.length, incoming.length) - prefix && old[old.length - suffix - 1].segment === incoming[incoming.length - suffix - 1].segment) suffix++;
      start = old[prefix]?.index ?? oldText.length;
      end = old[old.length - suffix]?.index ?? oldText.length;
      incomingEnd = incoming[incoming.length - suffix]?.index ?? nextText.length;
    }
    const oldBounds = new Set([0, ...segments(oldText).map(part => part.index + part.segment.length)]);
    const newBounds = new Set([0, ...segments(nextText).map(part => part.index + part.segment.length)]);
    while (start > 0 && !(oldBounds.has(start) && newBounds.has(start))) start--;
    while (end < oldText.length && !(oldBounds.has(end) && newBounds.has(incomingEnd))) {
      end++;
      incomingEnd++;
    }
    const inherited = clip(paragraph.runs, start < end ? start : Math.max(0, start - 1), Math.max(start + 1, end))[0]?.style ?? {};
    const prefix = clip(paragraph.runs, 0, start);
    const suffix = clip(paragraph.runs, end, oldText.length);
    const inserted = nextText.slice(start, incomingEnd).replace(/\r\n?/g, "\n").split("\n");
    return inserted.map((text, index) => {
      const runs = normalize([...(index === 0 ? prefix : []), makeRun(text, inherited), ...(index === inserted.length - 1 ? suffix : [])]);
      return { ...paragraph, runs };
    });
  }

  function fresh(example = false) {
    const document = {
      version: 1,
      title: example ? "门后的回声" : "未命名对白",
      speakers: { player: "守望者", npc: "巡路人" },
      palette: { ...palette },
      defaults: { ...defaults },
      entry: "arrival",
      nodes: [{ id: "arrival", speaker: "npc", paragraphs: [{ runs: [] }], next: null }]
    };
    if (example) {
      document.nodes = [
        { id: "arrival", speaker: "npc", paragraphs: [
          { runs: [{ text: "你也听见了？那扇门后面，" }, { text: "还有人在等。", style: { theme: "danger", cps: 16, shake_px: 2, shake_hz: 11 } }] },
          { style: { cps: 23 }, runs: [{ text: "你想先问我哪件事？" }] }
        ], choices: [{ label: "问北侧通道", target: "gate" }, { label: "先告别", target: null }] },
        { id: "gate", speaker: "player", paragraphs: [{ runs: [{ text: "我想知道，" }, { text: "谁还能打开那扇门？", style: { theme: "clue" } }] }], next: "farewell" },
        { id: "farewell", speaker: "npc", paragraphs: [{ runs: [{ text: "也许是过去的人。" }] }], next: null }
      ];
    }
    return document;
  }

  const api = { defaults, palette, stages, eras, metadataOf, graph, validate, styleError, styleOf, effects, textOf, clone, keyPattern, clip, patchStyle, applyRange, replaceText, fresh };
  if (typeof module === "object") module.exports = api;
  else window.DialogueModel = api;
})();
