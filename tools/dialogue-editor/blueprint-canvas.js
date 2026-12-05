(() => {
  "use strict";

  const model = window.BlueprintModel;
  const catalog = {
    npc: { label: "NPC 对话入口", help: "和指定人物交谈时发起", output: true },
    event: { label: "游戏事件入口", help: "游戏事件发起剧情", output: true },
    line: { label: "对白句", help: "编写台词和分支", input: true, output: true },
    monologue: { label: "主角独白", help: "从场景交互触发主角自言自语" },
    note: { label: "可读纸条", help: "编写和绑定场景中的纸条" },
    picture: { label: model.types.picture, help: "记录镜头、场景和人物动作", input: true, output: true },
    "level-transition": { label: model.types["level-transition"], help: "标记接下来承接的关卡类型", input: true, output: true },
    end: { label: "结束", help: "收束这条路径", input: true }
  };
  const clamp = (value, min, max) => Math.max(min, Math.min(max, value));
  const paragraphText = paragraph => paragraph ? window.DialogueModel.textOf(paragraph) : "";

  function element(tag, className, text = "") {
    const node = document.createElement(tag);
    node.className = className;
    node.textContent = text;
    return node;
  }

  function button(label, title, action, className = "") {
    const control = element("button", className, label);
    control.type = "button";
    control.setAttribute("aria-label", title);
    control.title = title;
    if (action) control.addEventListener("click", action);
    return control;
  }

  function svgElement(tag) {
    return document.createElementNS("http://www.w3.org/2000/svg", tag);
  }

  function pathBetween(from, to, self = false) {
    if (self) {
      const right = from.x + 38;
      const left = to.x - 38;
      const top = Math.min(from.y, to.y) - 44;
      return "M " + from.x + " " + from.y + " C " + right + " " + from.y + " " + right + " " + top +
        " " + (from.x + to.x) / 2 + " " + top + " S " + left + " " + to.y + " " + to.x + " " + to.y;
    }
    const reach = Math.max(36, Math.min(220, (Math.abs(to.x - from.x) + Math.abs(to.y - from.y)) * 0.46));
    return "M " + from.x + " " + from.y + " C " + (from.x + reach) + " " + from.y +
      " " + (to.x - reach) + " " + to.y + " " + to.x + " " + to.y;
  }

  function connect(root, actions) {
    const toolbar = element("header", "bp-toolbar");
    const title = element("h2", "", "剧情蓝图");
    const controls = element("div", "bp-toolbar-actions");
    const zoom = element("output", "bp-zoom", "100%");
    const viewport = element("div", "bp-viewport");
    viewport.tabIndex = 0;
    viewport.setAttribute("aria-label", "剧情蓝图画布");
    const world = element("div", "bp-world");
    const wires = svgElement("svg");
    wires.setAttribute("class", "bp-wires");
    wires.setAttribute("aria-hidden", "true");
    const menu = element("div", "bp-menu");
    menu.hidden = true;
    menu.setAttribute("aria-label", "添加模块");
    const empty = element("div", "bp-empty");
    const emptyText = element("p", "");
    const issue = element("p", "bp-diagnostics");
    issue.hidden = true;
    issue.setAttribute("role", "status");
    const cards = new Map();
    const edgePaths = new Map();
    const sceneViews = new Map();
    const composing = new WeakSet();
    let view = { x: 42, y: 52, scale: 1 };
    let graph;
    let sceneId;
    let selected;
    let options = {};
    let frame = 0;
    let gesture;
    let liveWire;
    let hoverPort;

    root.classList.add("bp-canvas");
    const add = button("＋ 模块", "添加模块", () => openAtCenter(), "bp-add");
    const smaller = button("−", "缩小", () => zoomAt(0.8), "quiet");
    const larger = button("＋", "放大", () => zoomAt(1.25), "quiet");
    const overview = button("适应", "适应画布", fit, "quiet");
    const emptyAction = button("添加模块", "添加第一个模块", () => openAtCenter(), "bp-empty-action");
    controls.append(add, smaller, zoom, larger, overview);
    toolbar.append(title, controls);
    empty.append(emptyText, emptyAction);
    viewport.append(wires, world, empty, issue, menu);
    root.replaceChildren(toolbar, viewport);

    const draftPath = svgElement("path");
    draftPath.setAttribute("class", "bp-wire bp-wire-draft");
    wires.append(draftPath);

    const middle = () => ({ x: viewport.clientWidth / 2, y: viewport.clientHeight / 2 });
    const worldAt = point => ({ x: (point.x - view.x) / view.scale, y: (point.y - view.y) / view.scale });
    function localPoint(event) {
      const bounds = viewport.getBoundingClientRect();
      return { x: event.clientX - bounds.left, y: event.clientY - bounds.top };
    }

    function schedule() {
      if (!frame) frame = requestAnimationFrame(paint);
    }

    function pointerOf(port) {
      if (!port) return null;
      return { id: port.dataset.node, port: port.dataset.port, direction: port.dataset.direction };
    }

    function opposite(first, second) {
      return second && first.direction !== second.direction;
    }

    function connectPorts(first, second) {
      if (!opposite(first, second)) return;
      const [from, to] = first.direction === "output" ? [first, second] : [second, first];
      actions.connect(from.id, from.port, to.id);
    }

    function portElement(descriptor) {
      const card = cards.get(descriptor.id);
      return descriptor.direction === "input" ? card?.input : card?.outputs.get(descriptor.port)?.button;
    }

    function centerOf(control, bounds) {
      if (!control) return null;
      const rect = control.getBoundingClientRect();
      return { x: rect.left + rect.width / 2 - bounds.left, y: rect.top + rect.height / 2 - bounds.top };
    }

    function paint() {
      frame = 0;
      world.style.transform = "translate(" + view.x + "px, " + view.y + "px) scale(" + view.scale + ")";
      const grid = 22 * view.scale;
      viewport.style.backgroundSize = grid + "px " + grid + "px";
      viewport.style.backgroundPosition = (view.x % grid) + "px " + (view.y % grid) + "px";
      zoom.value = Math.round(view.scale * 100) + "%";
      const bounds = viewport.getBoundingClientRect();
      for (const { from, port, to, path } of edgePaths.values()) {
        const a = centerOf(cards.get(from)?.outputs.get(port)?.button, bounds);
        const b = centerOf(cards.get(to)?.input, bounds);
        if (!a || !b) {
          path.removeAttribute("d");
          continue;
        }
        path.setAttribute("d", pathBetween(a, b, from === to));
        path.classList.toggle("bp-wire-selected", from === selected || to === selected);
      }
      const active = liveWire && centerOf(portElement(liveWire.source), bounds);
      if (!active) draftPath.removeAttribute("d");
      else {
        const target = centerOf(hoverPort, bounds) ?? liveWire.point;
        const [from, to] = liveWire.source.direction === "output" ? [active, target] : [target, active];
        draftPath.setAttribute("d", pathBetween(from, to));
      }
    }

    function align(x, y, scale = view.scale) {
      const center = middle();
      view.x = center.x - x * scale;
      view.y = center.y - y * scale;
      view.scale = scale;
      schedule();
    }

    function fit() {
      if (!cards.size) {
        Object.assign(view, { x: 42, y: 52, scale: 1 });
        schedule();
        return;
      }
      let left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity;
      for (const card of cards.values()) {
        left = Math.min(left, card.x - 12);
        top = Math.min(top, card.y);
        right = Math.max(right, card.x + card.root.offsetWidth + 12);
        bottom = Math.max(bottom, card.y + card.root.offsetHeight);
      }
      const scale = clamp(Math.min((viewport.clientWidth - 72) / (right - left),
        (viewport.clientHeight - 72) / (bottom - top)), 0.12, 1);
      align((left + right) / 2, (top + bottom) / 2, scale);
    }

    function focus(id) {
      const card = cards.get(id);
      if (!card) return false;
      align(card.x + card.root.offsetWidth / 2, card.y + card.root.offsetHeight / 2, Math.max(view.scale, 0.86));
      actions.select(id);
      return true;
    }

    function zoomAt(factor, point = middle()) {
      const anchor = worldAt(point);
      view.scale = clamp(view.scale * factor, 0.12, 1.8);
      view.x = point.x - anchor.x * view.scale;
      view.y = point.y - anchor.y * view.scale;
      schedule();
    }

    function reveal(id) {
      const card = cards.get(id);
      if (!card) return;
      const bounds = viewport.getBoundingClientRect();
      const padding = 12;
      const top = card.y * view.scale + view.y;
      const limit = Math.max(padding, bounds.height - card.root.offsetHeight * view.scale - padding);
      const offset = clamp(top, padding, limit) - top;
      if (offset) {
        view.y += offset;
        schedule();
      }
    }

    function position(card, x, y) {
      card.x = x;
      card.y = y;
      card.root.style.transform = "translate(" + x + "px, " + y + "px)";
    }

    function sayActive(id, index, input) {
      actions.active?.(id, index, input);
    }

    function makePort(id, port, direction) {
      const name = direction === "input" ? "输入端口" : "输出端口";
      const control = button("", name, event => {
        if (event.detail === 0) activatePort(control);
      }, "bp-port bp-port-" + direction);
      control.dataset.node = id;
      control.dataset.port = port;
      control.dataset.direction = direction;
      return control;
    }

    function createCard(node) {
      const card = element("article", "bp-card bp-card-" + node.type);
      card.dataset.node = node.id;
      card.dataset.type = node.type;
      card.tabIndex = 0;
      const header = element("header", "bp-card-header");
      const heading = element("strong", "");
      const subtitle = element("small", "");
      const paragraphs = element("div", "bp-copy");
      const output = element("div", "bp-outputs");
      const port = model.inputs(node)[0];
      const input = port ? makePort(node.id, port.id, "input") : null;
      header.append(heading, subtitle);
      if (input) header.append(input);
      card.append(header, paragraphs, output);
      card.addEventListener("focusin", () => actions.select(node.id));
      card.addEventListener("click", event => {
        if (event.target.closest(".bp-port")) return;
        actions.select(node.id);
      });
      return { root: card, heading, subtitle, paragraphs, output, input, outputs: new Map(), inputs: [] };
    }

    function updateTextareas(card, node) {
      const paragraphs = node.paragraphs?.length ? node.paragraphs : [null];
      for (let index = 0; index < paragraphs.length; index++) {
        let input = card.inputs[index];
        if (!input) {
          input = element("textarea", "bp-dialogue-text");
          input.rows = 2;
          const wording = node.type === "monologue" ? "独白" : "台词";
          input.placeholder = "在这里写" + wording;
          input.setAttribute("aria-label", "第 " + (index + 1) + " 段" + wording);
          input.dataset.paragraph = String(index);
          let beforeEdit;
          const readSelection = () => [input.selectionStart, input.selectionEnd];
          const change = () => {
            actions.edit(node.id, index, input.value, beforeEdit);
            beforeEdit = undefined;
            if (document.activeElement === input) sayActive(node.id, index, input);
          };
          input.addEventListener("compositionstart", () => { beforeEdit = readSelection(); });
          input.addEventListener("beforeinput", event => {
            if (!event.isComposing) beforeEdit = readSelection();
          });
          input.addEventListener("input", event => {
            if (!event.isComposing) change();
          });
          input.addEventListener("compositionstart", () => composing.add(input));
          input.addEventListener("compositionend", () => {
            composing.delete(input);
            change();
          });
          for (const event of ["focus", "select", "keyup", "pointerup"]) {
            input.addEventListener(event, () => sayActive(node.id, index, input));
          }
          card.inputs.push(input);
          card.paragraphs.append(input);
        }
        const value = paragraphText(paragraphs[index]);
        if (input.value !== value && !composing.has(input)) input.value = value;
      }
      while (card.inputs.length > paragraphs.length) card.inputs.pop().remove();
    }

    function updateCard(card, node, linkedPorts) {
      const definition = catalog[node.type];
      const defaultLabel = definition.label;
      card.heading.textContent = node.type === "line"
        ? options.speakerLabel?.(node) || node.speaker?.name || defaultLabel
        : node.title || defaultLabel;
      card.subtitle.textContent = node.type === "line" ? node.key || defaultLabel
        : node.type === "event" ? node.event || "" : node.type === "npc" ? options.actorLabel?.(node) || ""
          : node.type === "monologue" ? "当前主角"
            : (node.type === "picture" || node.type === "level-transition") && node.title ? defaultLabel : "";
      card.subtitle.hidden = !card.subtitle.textContent;
      card.root.setAttribute("aria-label", card.heading.textContent + (card.subtitle.hidden ? "" : " · " + card.subtitle.textContent));
      card.root.classList.toggle("bp-selected", selected === node.id);
      card.root.setAttribute("aria-current", String(selected === node.id));
      if (card.input) card.input.classList.toggle("bp-linked", linkedPorts.inputs.has(node.id));
      if (gesture?.kind !== "node" || gesture.id !== node.id) position(card, node.x, node.y);
      if (model.isSpoken(node)) updateTextareas(card, node);
      if (node.type === "note" || node.type === "picture") {
        card.paragraphs.textContent = node.body.trim() || "尚未填写正文";
      } else if (node.type === "level-transition") {
        const [start, end] = node.levelRange ?? [];
        const range = start === undefined ? "" : start === end ? "第" + start + "关" : "第" + start + "–" + end + "关";
        const levelType = model.levelTypes[node.levelType] || "未指定关卡类型";
        card.paragraphs.textContent = [range, levelType].filter(Boolean).join(" · ");
      }
      const ports = model.outputs(node);
      const active = new Set(ports.map(port => port.id));
      for (const [id, cached] of card.outputs) {
        if (active.has(id)) continue;
        cached.row.remove();
        card.outputs.delete(id);
      }
      ports.forEach((port, index) => {
        let entry = card.outputs.get(port.id);
        if (!entry) {
          const row = element("div", "bp-output-row");
          const label = element("span", "");
          const control = makePort(node.id, port.id, "output");
          row.append(label, control);
          entry = { row, label, button: control };
          card.outputs.set(port.id, entry);
        }
        const label = port.label || "选项 " + (index + 1);
        entry.label.textContent = label;
        entry.button.setAttribute("aria-label", "输出 · " + label);
        entry.button.title = "输出 · " + label;
        entry.button.classList.toggle("bp-linked", linkedPorts.outputs.has(node.id + ":" + port.id));
        if (card.output.children[index] !== entry.row) card.output.insertBefore(entry.row, card.output.children[index] ?? null);
      });
    }

    function show(next, id, settings = {}) {
      const changedScene = (settings.sceneId || next) !== sceneId;
      const changedKey = settings.sceneId || next;
      if (changedScene) {
        closeMenu();
        stopWire();
        gesture = null;
        sceneId = changedKey;
        view = settings.sceneId && sceneViews.get(settings.sceneId) || { x: 42, y: 52, scale: 1 };
        if (settings.sceneId) sceneViews.set(settings.sceneId, view);
      }
      graph = next;
      selected = id;
      options = settings;
      add.disabled = !next;
      smaller.disabled = larger.disabled = overview.disabled = !next?.nodes.length;
      empty.hidden = Boolean(next?.nodes.length);
      emptyText.textContent = settings.empty || (next ? "双击画布添加模块" : "选中左侧场次后编排剧情");
      emptyAction.hidden = !next;
      const problem = Array.isArray(settings.issues) ? settings.issues[0] : settings.issues;
      issue.textContent = typeof problem === "string" ? problem : problem?.message || "";
      issue.hidden = !issue.textContent;
      const nodes = next?.nodes ?? [];
      const edges = next?.edges ?? [];
      const nodeIds = new Set(nodes.map(node => node.id));
      const linkedPorts = {
        inputs: new Set(edges.map(edge => edge.to)),
        outputs: new Set(edges.map(edge => edge.from + ":" + edge.port))
      };
      for (const [key, card] of cards) {
        if (nodeIds.has(key)) continue;
        card.root.remove();
        cards.delete(key);
      }
      for (const node of nodes) {
        if (!catalog[node.type]) continue;
        let card = cards.get(node.id);
        if (!card) {
          card = createCard(node);
          cards.set(node.id, card);
          world.append(card.root);
        }
        updateCard(card, node, linkedPorts);
      }
      const keys = new Set(edges.map(edge => edge.from + ":" + edge.port));
      for (const [key, edge] of edgePaths) {
        if (keys.has(key)) continue;
        edge.path.remove();
        edgePaths.delete(key);
      }
      for (const edge of edges) {
        const key = edge.from + ":" + edge.port;
        const path = edgePaths.get(key)?.path ?? svgElement("path");
        if (!path.parentNode) {
          path.setAttribute("class", "bp-wire");
          wires.insertBefore(path, draftPath);
        }
        edgePaths.set(key, { ...edge, path });
      }
      if (changedScene && nodes.length && view.x === 42 && view.y === 52 && view.scale === 1 && viewport.clientWidth > 0) fit();
      schedule();
    }

    function openAtCenter() {
      const point = middle();
      openMenu(point, worldAt(point));
    }

    function closeMenu() {
      menu.hidden = true;
      menu.replaceChildren();
    }

    function stopWire() {
      portElement(liveWire?.source ?? {})?.classList.remove("bp-port-active");
      hoverPort?.classList.remove("bp-port-target");
      hoverPort = null;
      liveWire = null;
      schedule();
    }

    function openMenu(point, coordinates, link = null) {
      if (!graph) return;
      closeMenu();
      const input = element("input", "bp-menu-search");
      input.type = "search";
      input.placeholder = "查找模块";
      input.setAttribute("aria-label", "查找模块");
      input.autocomplete = "off";
      const entries = element("div", "bp-menu-entries");
      const available = Object.entries(catalog).filter(([type, kind]) =>
        (!options.allowedTypes || options.allowedTypes.includes(type)) &&
        (!link || (link.direction === "output" ? kind.input : kind.output)));
      function choose(type) {
        closeMenu();
        stopWire();
        const definition = catalog[type];
        const x = link ? coordinates.x - (link.direction === "input" ? 234 : 0) : coordinates.x;
        const y = coordinates.y - (link ? (link.direction === "output" ? 19 : definition.input ? 108 : 70) : 0);
        actions.add(type, Math.round(x), Math.round(y), link);
        viewport.focus({ preventScroll: true });
      }
      function updateEntries() {
        const query = input.value.trim().toLowerCase();
        entries.replaceChildren();
        for (const [type, definition] of available) {
          if (!query || (definition.label + definition.help + type).toLowerCase().includes(query)) {
            const choice = button(definition.label, definition.label, () => choose(type), "bp-menu-choice");
            choice.dataset.module = type;
            choice.append(element("small", "", definition.help));
            entries.append(choice);
          }
        }
        if (!entries.children.length) entries.append(element("p", "muted", "无匹配模块"));
      }
      menu.append(input, entries);
      input.addEventListener("input", updateEntries);
      menu.onkeydown = event => {
        const choices = [...entries.querySelectorAll("button")];
        const current = choices.indexOf(document.activeElement);
        if (event.key === "ArrowDown" || event.key === "ArrowUp") {
          event.preventDefault();
          if (event.key === "ArrowDown") choices[(current + 1) % choices.length]?.focus();
          else choices[current < 1 ? choices.length - 1 : current - 1]?.focus();
        }
        if (event.key === "Enter" && event.target === input) {
          event.preventDefault();
          choices[0]?.click();
        }
      };
      updateEntries();
      menu.hidden = false;
      menu.style.left = clamp(point.x, 8, Math.max(8, viewport.clientWidth - menu.offsetWidth - 8)) + "px";
      menu.style.top = clamp(point.y, 8, Math.max(8, viewport.clientHeight - menu.offsetHeight - 8)) + "px";
      input.focus({ preventScroll: true });
    }

    function startWire(control, point) {
      stopWire();
      liveWire = { source: pointerOf(control), point };
      control.classList.add("bp-port-active");
      schedule();
    }

    function activatePort(control) {
      const point = centerOf(control, viewport.getBoundingClientRect());
      const target = pointerOf(control);
      if (liveWire && opposite(liveWire.source, target)) {
        connectPorts(liveWire.source, target);
        stopWire();
      } else if (liveWire?.source.id === target.id && liveWire.source.port === target.port) {
        openMenu(point, worldAt(point), target);
      } else startWire(control, point);
    }

    function portAt(event) {
      return document.elementFromPoint(event.clientX, event.clientY)?.closest(".bp-port");
    }

    function moveWire(event, point) {
      if (!liveWire) return;
      hoverPort?.classList.remove("bp-port-target");
      const port = portAt(event);
      hoverPort = opposite(liveWire.source, pointerOf(port)) ? port : null;
      hoverPort?.classList.add("bp-port-target");
      liveWire.point = point;
      schedule();
    }

    viewport.addEventListener("pointerdown", event => {
      if (event.target.closest(".bp-menu, .bp-empty-action")) return;
      closeMenu();
      if (!graph || (event.button !== 0 && event.button !== 1)) return;
      const control = event.target.closest(".bp-port");
      const cardRoot = event.target.closest(".bp-card");
      const header = event.target.closest(".bp-card-header");
      const point = localPoint(event);
      const chord = event.button === 1 || event.altKey;
      if (control && !chord) {
        event.preventDefault();
        if (liveWire && opposite(liveWire.source, pointerOf(control))) {
          connectPorts(liveWire.source, pointerOf(control));
          stopWire();
          return;
        }
        startWire(control, point);
        gesture = { kind: "wire", point };
      } else if (!cardRoot || chord) {
        if (liveWire && !chord) {
          openMenu(point, worldAt(point), liveWire.source);
          return;
        }
        stopWire();
        event.preventDefault();
        viewport.focus({ preventScroll: true });
        gesture = { kind: "pan", point, x: view.x, y: view.y, select: !chord && !cardRoot };
      } else if (header && event.button === 0) {
        event.preventDefault();
        stopWire();
        cardRoot.focus({ preventScroll: true });
        const id = cardRoot.dataset.node;
        const card = cards.get(id);
        gesture = { kind: "node", point, id, x: card.x, y: card.y };
      }
      if (gesture) {
        gesture.pointer = event.pointerId;
        viewport.setPointerCapture(event.pointerId);
      }
    });

    viewport.addEventListener("pointermove", event => {
      if (!menu.hidden) return;
      const point = localPoint(event);
      if (gesture?.pointer !== event.pointerId) {
        if (!gesture) moveWire(event, point);
        return;
      }
      const dx = point.x - gesture.point.x;
      const dy = point.y - gesture.point.y;
      if (Math.hypot(dx, dy) > 4) gesture.moved = true;
      if (gesture.kind === "wire") moveWire(event, point);
      else if (gesture.moved) {
        if (gesture.kind === "pan") {
          viewport.classList.add("bp-panning");
          view.x = gesture.x + dx;
          view.y = gesture.y + dy;
        } else {
          const card = cards.get(gesture.id);
          if (card) position(card, gesture.x + dx / view.scale, gesture.y + dy / view.scale);
        }
        schedule();
      }
    });

    function finishGesture(event, cancelled = false) {
      if (!gesture || gesture.pointer !== event.pointerId) return;
      const operation = gesture;
      gesture = null;
      if (viewport.hasPointerCapture(event.pointerId)) viewport.releasePointerCapture(event.pointerId);
      viewport.classList.remove("bp-panning");
      if (operation.kind === "wire" && liveWire) {
        if (cancelled) return stopWire();
        if (!operation.moved) return;
        const source = liveWire.source;
        const target = pointerOf(portAt(event));
        if (opposite(source, target)) {
          connectPorts(source, target);
          stopWire();
        } else if (document.elementFromPoint(event.clientX, event.clientY)?.closest(".bp-viewport") === viewport && !target) {
          const emptySpace = !document.elementFromPoint(event.clientX, event.clientY)?.closest(".bp-card");
          const point = localPoint(event);
          if (emptySpace) openMenu(point, worldAt(point), source);
          else stopWire();
        } else stopWire();
      } else if (operation.kind === "node" && operation.moved) {
        const card = cards.get(operation.id);
        if (card && cancelled) position(card, operation.x, operation.y);
        else if (card) actions.move(operation.id, Math.round(card.x), Math.round(card.y));
      } else if (!cancelled && operation.kind === "pan" && !operation.moved && operation.select) actions.select(null);
      schedule();
    }

    viewport.addEventListener("pointerup", event => finishGesture(event));
    viewport.addEventListener("pointercancel", event => finishGesture(event, true));
    viewport.addEventListener("dblclick", event => {
      if (event.button !== 0 || event.target.closest(".bp-card, .bp-menu, .bp-empty-action")) return;
      const point = localPoint(event);
      stopWire();
      openMenu(point, worldAt(point));
    });
    viewport.addEventListener("wheel", event => {
      if (!graph || !menu.hidden || event.target.closest(".bp-copy")) return;
      event.preventDefault();
      zoomAt(Math.exp(-clamp(event.deltaY, -240, 240) * 0.0015), localPoint(event));
    }, { passive: false });
    viewport.addEventListener("keydown", event => {
      if (event.key === "Escape" && (!menu.hidden || liveWire)) {
        event.stopPropagation();
        closeMenu();
        stopWire();
        viewport.focus({ preventScroll: true });
      } else if (event.target === viewport && (event.key === "Enter" || event.key === "Insert")) {
        event.preventDefault();
        openAtCenter();
      } else if (event.key === "Delete" && event.target.matches(".bp-card")) {
        actions.delete?.(event.target.dataset.node);
      }
    });
    viewport.addEventListener("focusout", event => {
      if (!menu.hidden && event.relatedTarget && !menu.contains(event.relatedTarget)) {
        closeMenu();
        stopWire();
      }
    });
    new ResizeObserver(schedule).observe(viewport);
    show(null);
    return { show, focus, fit, reveal };
  }

  window.StoryCanvas = { connect };
})();
