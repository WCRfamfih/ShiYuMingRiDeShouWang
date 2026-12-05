(() => {
  "use strict";
  const $ = id => document.getElementById(id);
  const model = window.DialogueModel;
  const assets = window.StoryModel;
  const graphModel = window.BlueprintModel;
  const basePalette = model.fresh().palette;
  const reduced = matchMedia("(prefers-reduced-motion: reduce)");
  function node(tag, className, text = "") {
    const element = document.createElement(tag);
    element.className = className;
    element.textContent = text;
    return element;
  }

  function blueprintStyle(graph, line) {
    return {
      palette: { ...basePalette, ...graph?.palette, ...line.palette },
      defaults: { ...graph?.defaults, ...line.defaults }
    };
  }

  function connectSpeech(text) {
    let frame = 0;

    function clear() {
      cancelAnimationFrame(frame);
      text.replaceChildren();
    }

    function play(dialogue, line, onComplete) {
      clear();
      const prepared = model.effects(dialogue, line);
      const glyphs = [];
      for (const paragraph of prepared.paragraphs) {
        const row = node("p", "preview-paragraph");
        for (const glyph of paragraph) {
          const span = node("span", "preview-glyph", glyph.text);
          span.style.color = dialogue.palette[glyph.style.theme];
          span.classList.toggle("shake", glyph.style.shake_px > 0);
          row.append(span);
          glyphs.push({ ...glyph, span });
        }
        text.append(row);
      }
      text.scrollTop = 0;
      let revealed = 0;
      let complete = false;
      const started = performance.now();
      const completeLine = () => {
        if (complete) return;
        for (const glyph of glyphs.slice(revealed)) glyph.span.classList.add("revealed");
        revealed = glyphs.length;
        complete = true;
        onComplete?.();
      };
      const animated = reduced.matches ? [] : glyphs.filter(glyph => glyph.style.shake_px > 0);
      const tick = now => {
        const time = (now - started) / 1000;
        const previous = revealed;
        while (revealed < glyphs.length && glyphs[revealed].time <= time) glyphs[revealed++].span.classList.add("revealed");
        if (revealed > previous) {
          const lineBottom = glyphs[revealed - 1].span.getBoundingClientRect().bottom;
          const overflow = lineBottom - text.getBoundingClientRect().bottom;
          if (overflow > 0) text.scrollTop += overflow;
        }
        if (revealed === glyphs.length) completeLine();
        for (const glyph of animated) {
          if (glyph.time > time && !complete) continue;
          const phase = Math.floor(time * glyph.style.shake_hz) + glyph.index * 2.1;
          const amplitude = glyph.style.shake_px;
          glyph.span.style.transform = "translateY(" + (Math.cos(phase * 7.3) * amplitude) + "px)";
        }
        if (!complete || animated.length) frame = requestAnimationFrame(tick);
      };
      frame = requestAnimationFrame(tick);
      return completeLine;
    }

    return { clear, play };
  }

  function connectEffects() {
    const panel = $("effectPreview");
    const bubble = $("effectPreviewSpeech");
    const speakerName = $("effectPreviewSpeaker");
    const empty = $("effectPreviewEmpty");
    const replay = $("effectReplay");
    const speech = connectSpeech($("effectPreviewText"));
    let current;
    let signature = "";

    replay.addEventListener("click", () => {
      if (current) speech.play(current.style, current.line);
    });

    return (graph, line, speaker) => {
      if (!line) {
        if (!panel.hidden) speech.clear();
        panel.hidden = true;
        current = undefined;
        signature = "";
        return;
      }
      const style = blueprintStyle(graph, line);
      const next = JSON.stringify([line.id, speaker, style, line.style, line.paragraphs]);
      if (signature === next) return;
      signature = next;
      const hasText = line.paragraphs.some(paragraph => paragraph.runs.some(run => run.text.trim()));
      current = hasText ? { style, line } : undefined;
      panel.hidden = false;
      bubble.hidden = replay.disabled = !hasText;
      empty.hidden = hasText;
      speakerName.textContent = speaker;
      if (hasText) speech.play(style, line);
      else speech.clear();
    };
  }

  function connect(request, mediaUrl) {
    const dialog = $("storyStageDialog");
    const audio = $("rehearsalAudio");
    const next = $("rehearsalAdvance");
    const status = $("rehearsalStatus");
    const speech = connectSpeech($("rehearsalText"));
    const entries = node("div", "story-stage-choices");
    entries.id = "rehearsalEntries";
    entries.setAttribute("role", "group");
    entries.setAttribute("aria-label", "本场剧情入口");
    const paper = node("article", "story-stage-note");
    const noteTitle = node("h3", "");
    const noteBody = node("div", "story-stage-note-body");
    noteBody.tabIndex = 0;
    noteBody.setAttribute("aria-label", "纸条正文");
    paper.hidden = true;
    paper.append(noteTitle, noteBody);
    $("rehearsalSpeech").before(entries, paper);
    let script;
    let library;
    let options;
    let scene;
    let blueprint;
    let triggerName = "";
    let index = 0;
    let route = 0;
    let generation = 0;
    let advance;

    function offer(label, action) {
      next.textContent = label;
      next.disabled = !action;
      advance = action;
    }

    function assetLabel(asset, empty) {
      if (!asset) return empty;
      return asset.name + (!asset.resource ? " · 拟定" : !asset.available ? " · 资源缺失" : "");
    }

    function clearLine() {
      speech.clear();
      paper.hidden = true;
      $("rehearsalSpeech").hidden = true;
      $("rehearsalChoices").replaceChildren();
      for (const actor of $("rehearsalCast").children) actor.classList.remove("speaking");
    }

    function musicFor(asset) {
      $("rehearsalMusic").textContent = assetLabel(asset, "无配乐");
      const source = asset?.available ? mediaUrl(asset.resource) : "";
      if (!source) {
        audio.pause();
        audio.removeAttribute("src");
        audio.load();
        audio.hidden = true;
        return;
      }
      audio.hidden = false;
      if (audio.getAttribute("src") !== source) {
        audio.src = source;
        audio.loop = true;
      }
      if (audio.paused) audio.play().catch(() => {});
    }

    function showScene(target, start = "") {
      generation++;
      clearLine();
      entries.replaceChildren();
      triggerName = "";
      const entering = script.scenes[target];
      if (!entering) {
        audio.pause();
        status.textContent = "排演结束";
        offer("退出排演", () => dialog.close());
        return;
      }
      scene = entering;
      blueprint = scene.blueprint;
      index = target;
      $("rehearsalPrevious").disabled = options.sceneOnly || index === 0;
      $("rehearsalNextScene").disabled = options.sceneOnly || index >= script.scenes.length - 1;
      $("rehearsalPosition").textContent = "第 " + (index + 1) + " 场 / 共 " + script.scenes.length + " 场";
      $("rehearsalScene").textContent = scene.title;
      const place = library.get(scene.location);
      $("rehearsalLocation").textContent = assetLabel(place, scene.location ? "场景条目缺失" : "未设场景");
      $("rehearsalDirection").textContent = scene.direction || place?.description || "";
      const background = $("rehearsalBackground");
      background.hidden = !place?.previewAvailable;
      if (place?.previewAvailable) background.src = mediaUrl(assets.visual(place));
      else background.removeAttribute("src");
      const cast = $("rehearsalCast");
      cast.replaceChildren();
      for (const id of scene.cast) {
        const actor = library.get(id);
        const card = node("div", "story-stage-actor");
        card.dataset.actor = id;
        if (actor?.previewAvailable) {
          const portrait = node("img", "");
          portrait.alt = "";
          portrait.src = mediaUrl(assets.visual(actor));
          card.append(portrait);
        }
        if (actor?.description) card.title = actor.description;
        card.append(node("span", "", assetLabel(actor, "人物条目缺失")));
        cast.append(card);
      }
      musicFor(library.get(scene.music));
      status.textContent = "";
      if (blueprint) {
        if (start) startFrom(start);
        else chooseEntry();
      } else if (scene.dialogues?.length) offer("开始对白", () => dialogueAt(0));
      else finishScene("本场没有对白");
    }

    function finishScene(message) {
      if (blueprint) renderEntrances(entrances());
      status.textContent = message;
      const continueStory = !options.sceneOnly && index < script.scenes.length - 1;
      offer(continueStory ? "进入下一场" : "结束排演", continueStory ? () => showScene(index + 1) : () => dialog.close());
    }

    const entrances = () => blueprint.nodes.filter(graphModel.isEntry);

    function entryLabel(item) {
      if (item.type === "event") return "游戏事件 · " + (item.title || item.event || "未命名事件");
      if (item.type === "note") return "阅读 · " + (item.title.trim() || "纸条");
      if (item.type === "monologue") return "独白 · " + (item.title.trim() || "主角独白");
      return "与" + (library.get(item.actor)?.name || item.title || "未指定 NPC") + "交谈";
    }

    function renderEntrances(items) {
      entries.replaceChildren();
      for (const item of items) {
        const button = node("button", "", entryLabel(item));
        button.type = "button";
        button.addEventListener("click", () => startFrom(item.id));
        entries.append(button);
      }
    }

    function chooseEntry() {
      const items = entrances();
      if (!items.length) {
        finishScene(blueprint.nodes.length ? "本场没有可触发的入口" : "本场尚未安排剧情");
        return;
      }
      if (items.length === 1) {
        status.textContent = entryLabel(items[0]);
        const action = { note: "阅读纸条", monologue: "播放独白" }[items[0].type] || "触发入口";
        offer(action, () => startFrom(items[0].id));
        return;
      }
      finishScene("选择本场的剧情入口");
    }

    function edge(from, port) {
      return blueprint.edges.find(link => link.from === from && link.port === port)?.to;
    }

    function startFrom(id) {
      generation++;
      entries.replaceChildren();
      const item = blueprint.nodes.find(candidate => candidate.id === id);
      if (item?.type === "note") {
        clearLine();
        noteTitle.textContent = item.title.trim() || "纸条";
        noteBody.textContent = item.body;
        paper.hidden = false;
        noteBody.scrollTop = 0;
        status.textContent = "";
        offer("收起纸条", () => {
          paper.hidden = true;
          chooseEntry();
        });
      } else if (item?.type === "monologue") {
        renderLine(blueprintStyle(blueprint, item), item, "主角 · 独白", null, item.title || "主角独白", [], () => {
          clearLine();
          chooseEntry();
        }, "收起独白");
      } else if (item?.type === "npc" || item?.type === "event") {
        triggerName = entryLabel(item);
        const target = edge(id, "next");
        if (target) playNode(target);
        else finishScene(triggerName + " · 入口未连线");
      } else {
        triggerName = "";
        playNode(id);
      }
    }

    function playNode(id) {
      const line = graphModel.playableFrom(blueprint, id);
      if (line?.type !== "line") {
        clearLine();
        finishScene(line?.title || "本段剧情已结束");
        return;
      }
      const actor = line.speaker?.asset;
      const speaker = library.get(actor)?.name || line.speaker?.name || "未指定说话人";
      const nextLine = edge(line.id, "next");
      const choices = (line.choices ?? []).map(choice => ({
        label: choice.label,
        choose: () => playNode(edge(line.id, choice.id))
      }));
      renderLine(blueprintStyle(blueprint, line), line, speaker, actor, triggerName || line.key || "对白", choices,
        () => playNode(nextLine), nextLine ? "继续剧情" : "结束本段");
    }

    async function dialogueAt(target) {
      const run = ++generation;
      clearLine();
      route = target;
      const item = scene.dialogues?.[route];
      if (!item) {
        finishScene("本场对白已结束");
        return;
      }
      status.textContent = "正在读取对白…";
      offer("继续");
      try {
        const dialogue = options.load ? await options.load(item.path) :
          (await request("/api/dialogues/file?" + new URLSearchParams({ path: item.path }))).document;
        if (run !== generation || !dialog.open) return;
        const validation = model.validate(dialogue);
        if (validation.errors.length) throw new Error(validation.errors[0].message);
        showLine(dialogue, dialogue.entry);
      } catch (error) {
        if (run !== generation || !dialog.open) return;
        status.textContent = item.path + " · " + error.message;
        offer("跳过这段对白", () => dialogueAt(route + 1));
      }
    }

    function showLine(dialogue, id) {
      if (!id) return dialogueAt(route + 1);
      const line = dialogue.nodes.find(candidate => candidate.id === id);
      if (!line) return dialogueAt(route + 1);
      const speaker = dialogue.speakers[line.speaker];
      const actor = scene.cast.find(cast => library.get(cast)?.name === speaker);
      const choices = (line.choices ?? []).map(choice => ({
        label: choice.label,
        choose: () => showLine(dialogue, choice.target)
      }));
      renderLine(dialogue, line, speaker, actor, (route + 1) + " / " + scene.dialogues.length + " 段对白", choices,
        () => showLine(dialogue, line.next), line.next ? "下一句" : "继续排演");
    }

    function renderLine(dialogue, line, speaker, actorId, message, options, proceed, label) {
      clearLine();
      $("rehearsalSpeaker").textContent = speaker;
      for (const actor of $("rehearsalCast").children) actor.classList.toggle("speaking", actor.dataset.actor === actorId);
      $("rehearsalSpeech").hidden = false;
      const choices = $("rehearsalChoices");
      status.textContent = message;
      const showAll = speech.play(dialogue, line, () => {
        for (const choice of options) {
          const button = node("button", "", choice.label || "空白选项");
          button.type = "button";
          button.addEventListener("click", choice.choose);
          choices.append(button);
        }
        if (options.length) offer("选择一项");
        else offer(label, proceed);
      });
      offer("展开整句", showAll);
    }

    audio.addEventListener("error", () => {
      if (audio.getAttribute("src")) $("rehearsalMusic").textContent += " · 音频加载失败";
    });
    next.addEventListener("click", () => advance?.());
    $("rehearsalPrevious").addEventListener("click", () => showScene(Math.max(0, index - 1)));
    $("rehearsalNextScene").addEventListener("click", () => showScene(index + 1));
    $("rehearsalClose").addEventListener("click", () => dialog.close());
    dialog.addEventListener("close", () => {
      if (dialog.open) return;
      generation++;
      clearLine();
      entries.replaceChildren();
      musicFor(null);
    });
    return (document, selected, catalogue, rehearsalOptions = {}) => {
      script = structuredClone(document);
      library = new Map(catalogue.map(asset => [asset.id, asset]));
      options = rehearsalOptions;
      dialog.showModal();
      showScene(selected, options.start);
    };
  }

  window.StoryPreview = { connect, connectEffects };
})();
