(() => {
  "use strict";

  const model = window.DialogueModel;
  const $ = id => document.getElementById(id);
  const WIDTH = 258;
  const ROW = 29;
  const FIRST_PORT = 105;
  const INPUT_PORT = 19;
  const COLUMN = 398;

  const words = line => line.paragraphs.map(model.textOf).join(" ");
  const boxHeight = edgeCount => 92 + edgeCount * ROW;
  const clamp = (value, low, high) => Math.max(low, Math.min(value, high));

  function el(tag, className, text = "") {
    const node = document.createElement(tag);
    if (className) node.className = className;
    node.textContent = text;
    return node;
  }

  function button(text, action, className = "") {
    const node = el("button", className, text);
    node.type = "button";
    node.addEventListener("click", action);
    return node;
  }

  function automaticLayout(graph) {
    const points = new Map();
    function group(levels, gapFromPrevious) {
      const columns = new Map();
      for (const [id, level] of levels) {
        if (!columns.has(level)) columns.set(level, []);
        columns.get(level).push(id);
      }
      const height = id => boxHeight(graph.outgoing.get(id).length);
      const columnHeight = ids => ids.reduce((sum, id) => sum + height(id), 0) + Math.max(0, ids.length - 1) * 50;
      const largest = Math.max(0, ...[...columns.values()].map(columnHeight));
      for (const [level, ids] of [...columns].sort(([a], [b]) => a - b)) {
        const score = id => {
          const parents = (graph.incoming.get(id) ?? []).map(edge => points.get(edge.from)).filter(Boolean);
          return parents.length ? parents.reduce((sum, point) => sum + point.y + height(point.id) * 0.5, 0) / parents.length : Infinity;
        };
        ids.sort((a, b) => score(a) - score(b));
        let y = gapFromPrevious + (largest - columnHeight(ids)) * 0.5;
        for (const id of ids) {
          points.set(id, { id, x: level * COLUMN, y });
          y += height(id) + 50;
        }
      }
      return largest;
    }
    const mainHeight = group(graph.depth, 0);
    const unreachable = new Set([...graph.byId.keys()].filter(id => !graph.depth.has(id)));
    const extra = new Map();
    function visit(seed) {
      const pending = [seed];
      extra.set(seed, 0);
      for (let i = 0; i < pending.length; i++) {
        const id = pending[i];
        for (const edge of graph.outgoing.get(id)) {
          if (unreachable.has(edge.to) && !extra.has(edge.to)) {
            extra.set(edge.to, extra.get(id) + 1);
            pending.push(edge.to);
          }
        }
      }
    }
    for (const id of unreachable) {
      if (!extra.has(id) && !(graph.incoming.get(id) ?? []).some(edge => unreachable.has(edge.from))) visit(id);
    }
    for (const id of unreachable) if (!extra.has(id)) visit(id);
    group(extra, mainHeight + 124);
    return points;
  }

  function boundsOf(boxes) {
    let left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity;
    for (const box of boxes.values()) {
      left = Math.min(left, box.x - 16);
      top = Math.min(top, box.y - 13);
      right = Math.max(right, box.x + WIDTH + 88);
      bottom = Math.max(bottom, box.y + box.height + 28);
    }
    return { x: left, y: top, width: right - left, height: bottom - top };
  }

  function connect(editor, pickTarget) {
    const dialog = $("graphDialog");
    const stage = $("graphViewport");
    const board = $("graphNodes");
    const wires = $("graphEdges");
    const overview = $("graphOverview");
    let graph;
    let boxes = new Map();
    let cards = new Map();
    let selected = "";
    let previousDocument = null;
    let view = { x: 0, y: 0, scale: 1 };
    let mini = null;
    let animation = 0;
    let gesture = null;
    let connection = null;
    let candidate = null;
    let lastClick = { id: null, time: 0 };
    let matchingIds = new Set();

    function viewportPoint(event) {
      const rect = stage.getBoundingClientRect();
      return { x: event.clientX - rect.left, y: event.clientY - rect.top };
    }

    function worldPoint(point) {
      return { x: (point.x - view.x) / view.scale, y: (point.y - view.y) / view.scale };
    }

    function windowCenter() {
      return { x: stage.clientWidth * 0.5, y: stage.clientHeight * 0.5 };
    }

    function fit() {
      if (!boxes.size) return;
      const range = boundsOf(boxes);
      view.scale = clamp(Math.min((stage.clientWidth - 75) / range.width, (stage.clientHeight - 70) / range.height), 0.004, 1.12);
      locate({ x: range.x + range.width * 0.5, y: range.y + range.height * 0.5 });
    }

    function locate(point) {
      const center = windowCenter();
      view.x = center.x - point.x * view.scale;
      view.y = center.y - point.y * view.scale;
      paintSoon();
    }

    function zoomAt(factor, anchor = windowCenter()) {
      const point = worldPoint(anchor);
      view.scale = clamp(view.scale * factor, 0.004, 2.35);
      view.x = anchor.x - point.x * view.scale;
      view.y = anchor.y - point.y * view.scale;
      paintSoon();
    }

    function visible(box) {
      const x = box.x * view.scale + view.x;
      const y = box.y * view.scale + view.y;
      return x < stage.clientWidth + 50 && y < stage.clientHeight + 50 &&
        x + WIDTH * view.scale >= -50 && y + box.height * view.scale >= -50;
    }

    function focusLine(id, zoom = true) {
      if (!boxes.has(id)) return;
      const box = boxes.get(id);
      selected = id;
      if (zoom && view.scale < 0.65) view.scale = 0.82;
      locate({ x: box.x + WIDTH * 0.5, y: box.y + box.height * 0.5 });
      renderInspector();
    }

    function paintSoon() {
      if (!animation && dialog.open) animation = requestAnimationFrame(paint);
    }

    function makeCard(id) {
      const line = graph.byId.get(id);
      const card = el("article", "flow-card " + line.speaker);
      card.dataset.nodeId = id;
      card.tabIndex = 0;
      card.setAttribute("aria-label", id + " · " + editor.document().speakers[line.speaker]);
      card.title = "双击编辑正文";
      const header = el("header", "");
      header.append(el("strong", "", editor.document().speakers[line.speaker]), el("small", "", id === editor.document().entry ? "入口 · " + id : id));
      const copy = el("div", "flow-copy");
      copy.append(el("p", "", words(line) || "空白对白"));
      const outputs = el("div", "flow-outputs");
      graph.outgoing.get(id).forEach((edge, index) => {
        const row = el("div", "flow-output");
        const port = button("", event => {
          if (event.detail === 0) beginConnection(id, index);
        }, "flow-port");
        port.dataset.edgeIndex = String(index);
        port.title = "拖线 · " + edge.label;
        port.setAttribute("aria-label", "连接 " + edge.label);
        row.append(el("span", "", edge.label), port);
        outputs.append(row);
      });
      card.append(el("span", "flow-input"), header, copy, outputs);
      return card;
    }

    function chooseHighlighted(id) {
      const filter = $("graphFilter").value;
      switch (filter) {
        case "choices": return Boolean(graph.byId.get(id).choices?.length);
        case "unreachable": return !graph.depth.has(id);
        case "dead": return !graph.ending.has(id);
        default: return true;
      }
    }

    function paint() {
      animation = 0;
      if (!dialog.open || !graph) return;
      const grid = 24 * Math.max(0.5, view.scale);
      stage.style.backgroundSize = grid + "px " + grid + "px";
      stage.style.backgroundPosition = (view.x % grid) + "px " + (view.y % grid) + "px";

      for (const [id, card] of cards) {
        if (!visible(boxes.get(id)) && id !== selected && id !== connection?.from) {
          card.remove();
          cards.delete(id);
        }
      }
      for (const [id, box] of boxes) {
        if (!visible(box) && id !== selected && id !== connection?.from) continue;
        let card = cards.get(id);
        if (!card) {
          card = makeCard(id);
          cards.set(id, card);
          board.append(card);
        }
        card.style.transform = "translate(" + (view.x + box.x * view.scale) + "px," + (view.y + box.y * view.scale) + "px) scale(" + view.scale + ")";
        card.classList.toggle("selected", id === selected);
        card.classList.toggle("highlighted", matchingIds.has(id));
        card.classList.toggle("target", id === candidate);
        card.classList.toggle("dimmed", id !== selected && !chooseHighlighted(id));
        card.classList.toggle("invalid", !graph.ending.has(id));
        for (const port of card.querySelectorAll(".flow-port")) {
          port.classList.toggle("active", connection?.from === id && Number(port.dataset.edgeIndex) === connection.index);
        }
      }
      drawWires();
      drawOverview();
      $("graphZoomValue").value = Math.round(view.scale * 100) + "%";
      updateHint();
    }

    function prepareCanvas(canvas, width, height, scale) {
      const pixelWidth = Math.max(1, Math.round(width * scale));
      const pixelHeight = Math.max(1, Math.round(height * scale));
      if (canvas.width !== pixelWidth || canvas.height !== pixelHeight) {
        canvas.width = pixelWidth;
        canvas.height = pixelHeight;
      }
      const context = canvas.getContext("2d");
      context.setTransform(scale, 0, 0, scale, 0, 0);
      context.clearRect(0, 0, width, height);
      return context;
    }

    function startOf(box, index) {
      return { x: box.x + WIDTH, y: box.y + FIRST_PORT + index * ROW };
    }

    function endOf(box) {
      return { x: box.x - 2, y: box.y + INPUT_PORT };
    }

    function path(context, start, end, loopHeight) {
      const separation = end.x - start.x;
      context.beginPath();
      context.moveTo(start.x, start.y);
      if (separation >= 25) {
        const bend = clamp(separation * 0.5, 30, 170);
        context.bezierCurveTo(start.x + bend, start.y, end.x - bend, end.y, end.x, end.y);
      } else {
        const bend = Math.min(start.y, end.y) - loopHeight;
        context.bezierCurveTo(start.x + 55, start.y, start.x + 65, bend, start.x + 25, bend);
        context.lineTo(end.x - 27, bend);
        context.bezierCurveTo(end.x - 64, bend, end.x - 43, end.y, end.x, end.y);
      }
      context.stroke();
    }

    function tip(context, point, color) {
      context.fillStyle = color;
      context.beginPath();
      context.moveTo(point.x, point.y);
      context.lineTo(point.x - 8, point.y - 4);
      context.lineTo(point.x - 8, point.y + 4);
      context.closePath();
      context.fill();
    }

    function terminal(context, point, label, color) {
      context.fillStyle = "#14232e";
      context.strokeStyle = color;
      context.lineWidth = 1;
      context.beginPath();
      context.roundRect(point.x, point.y - 10, 49, 20, 5);
      context.fill();
      context.stroke();
      context.fillStyle = color;
      context.font = '11px "Microsoft YaHei UI", sans-serif';
      context.textAlign = "center";
      context.textBaseline = "middle";
      context.fillText(label, point.x + 24.5, point.y);
    }

    function drawWires() {
      const context = prepareCanvas(wires, stage.clientWidth, stage.clientHeight, Math.min(2, devicePixelRatio || 1));
      context.translate(view.x, view.y);
      context.scale(view.scale, view.scale);
      context.lineCap = "round";
      for (const [id, edges] of graph.outgoing) {
        const source = boxes.get(id);
        edges.forEach((edge, index) => {
          const destination = boxes.get(edge.to);
          if (!destination && !visible(source)) return;
          const from = startOf(source, index);
          const to = destination ? endOf(destination) : { x: from.x + 29, y: from.y };
          const highlight = id === selected || edge.to === selected;
          const color = !destination && edge.to !== null ? "#df867a" :
            highlight ? "#f0bd82" : destination ? "#6998ab" : "#7eb9a7";
          context.strokeStyle = color;
          context.lineWidth = Math.max(1.7, (highlight ? 1.5 : 0.62) / view.scale);
          path(context, from, to, 35 + index * 10);
          if (view.scale > 0.22) tip(context, to, color);
          if (!destination && view.scale > 0.28) terminal(context, to, edge.to === null ? "结束" : "缺少目标", color);
        });
      }
      if (connection?.point) {
        const from = startOf(boxes.get(connection.from), connection.index);
        const to = candidate && boxes.has(candidate) ? endOf(boxes.get(candidate)) : connection.point;
        context.strokeStyle = "#ffd097";
        context.lineWidth = Math.max(2, 1.7 / view.scale);
        context.setLineDash([7, 5]);
        path(context, from, to, 42);
        context.setLineDash([]);
        tip(context, to, "#ffd097");
      }
    }

    function drawOverview() {
      if (!overview.clientWidth || !boxes.size) return;
      const width = 180;
      const height = 104;
      const context = prepareCanvas(overview, width, height, Math.min(2, devicePixelRatio || 1));
      const range = boundsOf(boxes);
      const scale = Math.min((width - 13) / range.width, (height - 13) / range.height);
      const x = (width - range.width * scale) * 0.5 - range.x * scale;
      const y = (height - range.height * scale) * 0.5 - range.y * scale;
      mini = { x, y, scale };
      context.fillStyle = "#101b25";
      context.fillRect(0, 0, width, height);
      for (const [id, box] of boxes) {
        context.fillStyle = id === selected ? "#f2c793" : graph.depth.has(id) ? "#638b9d" : "#4e5a6c";
        context.fillRect(x + box.x * scale, y + box.y * scale, Math.max(1, WIDTH * scale), Math.max(1, box.height * scale));
      }
      const topLeft = worldPoint({ x: 0, y: 0 });
      context.strokeStyle = "#a9dce1";
      context.strokeRect(x + topLeft.x * scale, y + topLeft.y * scale, stage.clientWidth * scale / view.scale, stage.clientHeight * scale / view.scale);
    }

    function updateHint() {
      $("graphHint").textContent = connection
        ? "连接 " + graph.outgoing.get(connection.from)[connection.index].label + " · 选择目标节点或按 Esc 取消"
        : "拖动空白处平移 · 滚轮缩放 · 从输出端口拉线";
      stage.classList.toggle("connecting", Boolean(connection));
    }

    function refresh() {
      if (!dialog.open) return;
      const doc = editor.document();
      graph = model.graph(doc);
      if (!graph.byId.has(selected)) selected = graph.byId.has(editor.currentLine()) ? editor.currentLine() : doc.entry;
      const layout = automaticLayout(graph);
      boxes = new Map();
      for (const [id, initial] of layout) {
        const manual = Object.hasOwn(doc.graphPositions ?? {}, id) ? doc.graphPositions[id] : undefined;
        const useManual = Number.isFinite(manual?.x) && Number.isFinite(manual?.y);
        boxes.set(id, { ...(useManual ? { x: manual.x, y: manual.y } : initial), height: boxHeight(graph.outgoing.get(id).length) });
      }
      for (const card of cards.values()) card.remove();
      cards = new Map();
      connection = null;
      candidate = null;
      $("graphCounts").textContent = doc.title + " · " + doc.nodes.length + " 句 · " +
        doc.nodes.filter(line => line.choices?.length).length + " 个分支点 · " + (doc.nodes.length - graph.depth.size) + " 句不可达";
      $("graphUndo").disabled = !editor.canUndo();
      renderInspector();
      renderSearch();
      paintSoon();
    }

    function edit(mutate, id = selected) {
      selected = id;
      editor.editGraph(mutate, id);
    }

    function openLine(id) {
      selected = id;
      dialog.close();
      editor.selectLine(id);
    }

    function assign(from, index, target) {
      edit(doc => {
        const line = doc.nodes.find(item => item.id === from);
        if (line.choices?.length) line.choices[index].target = target;
        else line.next = target;
      }, from);
    }

    function nextId(doc) {
      const ids = new Set(doc.nodes.map(line => line.id));
      let index = doc.nodes.length + 1;
      while (ids.has("line_" + index)) index++;
      return "line_" + index;
    }

    function createLine(edgeIndex = null) {
      const doc = editor.document();
      const source = graph.byId.get(selected);
      const id = nextId(doc);
      const here = boxes.get(selected);
      const anchor = edgeIndex === null ? worldPoint(windowCenter()) : { x: here.x + COLUMN, y: here.y + edgeIndex * 60 };
      const position = { x: Math.round(anchor.x), y: Math.round(anchor.y) };
      if (edgeIndex === null) {
        position.x -= WIDTH / 2;
        position.y -= 54;
      }
      while ([...boxes.values()].some(box => Math.abs(box.x - position.x) < WIDTH && Math.abs(box.y - position.y) < box.height + 20)) position.y += 62;
      edit(document => {
        const node = {
          id, speaker: source?.speaker === "npc" ? "player" : "npc",
          paragraphs: [{ runs: [] }], next: null
        };
        if (edgeIndex !== null) {
          const sourceNode = document.nodes.find(item => item.id === source.id);
          if (sourceNode.choices?.length) {
            node.next = sourceNode.choices[edgeIndex].target;
            sourceNode.choices[edgeIndex].target = id;
          } else {
            node.next = sourceNode.next ?? null;
            sourceNode.next = id;
          }
        }
        document.nodes.push(node);
        document.graphPositions = { ...savedLayout(), [id]: position };
      }, id);
      focusLine(id);
    }

    function savedLayout() {
      return Object.fromEntries([...boxes].map(([id, box]) => [id, { x: Math.round(box.x), y: Math.round(box.y) }]));
    }

    function addChoice(id) {
      edit(doc => {
        const line = doc.nodes.find(item => item.id === id);
        if (!line.choices?.length) {
          line.choices = [{ label: "继续", target: line.next ?? null }];
          delete line.next;
        }
        line.choices.push({ label: "新选项", target: null });
      }, id);
    }

    function removeChoice(id, index) {
      edit(doc => {
        const line = doc.nodes.find(item => item.id === id);
        line.choices.splice(index, 1);
        if (!line.choices.length) {
          delete line.choices;
          line.next = null;
        }
      }, id);
    }

    function renderInspector() {
      const panel = $("graphInspector");
      panel.replaceChildren();
      const line = graph?.byId.get(selected);
      if (!line) return;
      const doc = editor.document();
      panel.append(el("h3", "", doc.speakers[line.speaker]), el("p", "muted", line.id));
      panel.append(el("p", "", words(line).slice(0, 250) || "空白对白"));
      if (!graph.depth.has(line.id)) panel.append(el("p", "graph-issue", "从入口无法到达"));
      if (!graph.ending.has(line.id)) panel.append(el("p", "graph-issue", "无结束出口"));
      const actions = el("div", "inline-actions");
      const entry = button("设为入口", () => edit(d => { d.entry = line.id; }));
      entry.disabled = doc.entry === line.id;
      actions.append(button("编辑正文", () => openLine(line.id), "primary"), entry);
      const remove = button("删除句子", () => {
        if (editor.removeLine(line.id)) focusLine(editor.currentLine());
      }, "quiet danger");
      remove.disabled = doc.nodes.length <= 1;
      actions.append(remove);
      panel.append(actions, el("h4", "", "输出连接"));
      graph.outgoing.get(line.id).forEach((edge, index) => {
        const row = el("div", "flow-route-control");
        if (line.choices?.length) {
          const label = el("input", "");
          label.value = line.choices[index].label;
          label.setAttribute("aria-label", "选项 " + (index + 1) + " 的文字");
          label.addEventListener("change", () => edit(d => {
            d.nodes.find(node => node.id === line.id).choices[index].label = label.value;
          }));
          row.append(label);
        } else {
          row.append(el("p", "", "下一句"));
        }
        const route = el("div", "inline-actions");
        route.append(button(edge.to ?? "结束对白", () => pickTarget(target => assign(line.id, index, target))));
        if (graph.byId.has(edge.to)) route.append(button("定位", () => focusLine(edge.to), "quiet"));
        route.append(button("插入后继", () => createLine(index), "quiet"));
        if (line.choices?.length) route.append(button("移除选项", () => removeChoice(line.id, index), "quiet danger"));
        row.append(route);
        panel.append(row);
      });
      panel.append(button("＋ 添加选择", () => addChoice(line.id)));
      const upstream = graph.incoming.get(line.id) ?? [];
      panel.append(el("h4", "", "上游引用 · " + upstream.length));
      for (const edge of upstream) panel.append(button(edge.from + " · " + edge.label, () => focusLine(edge.from), "quiet flow-reference"));
    }

    function renderSearch() {
      const list = $("graphMatches");
      list.replaceChildren();
      matchingIds = new Set();
      const query = $("graphSearch").value.trim().toLocaleLowerCase();
      list.hidden = !query;
      if (!query || !graph) return;
      const needles = query.split(/\s+/);
      for (const line of graph.byId.values()) {
        const haystack = [line.id, words(line), editor.document().speakers[line.speaker],
          ...graph.outgoing.get(line.id).map(edge => edge.label)].join(" ").toLocaleLowerCase();
        if (needles.every(word => haystack.includes(word))) matchingIds.add(line.id);
      }
      for (const id of [...matchingIds].slice(0, 30)) {
        list.append(button(id + " · " + words(graph.byId.get(id)).slice(0, 60), () => {
          focusLine(id);
          list.hidden = true;
        }, "quiet"));
      }
      if (!matchingIds.size) list.append(el("p", "", "找不到匹配节点。"));
      else if (matchingIds.size > 30) list.append(el("p", "", "找到 " + matchingIds.size + " 个节点，请输入更具体的关键词。"));
    }

    function beginConnection(id, index, point = null) {
      selected = id;
      connection = { from: id, index, point };
      candidate = null;
      renderInspector();
      paintSoon();
    }

    function cancelConnection() {
      connection = null;
      candidate = null;
      paintSoon();
    }

    function setConnectionTarget(id) {
      const { from, index } = connection;
      cancelConnection();
      assign(from, index, id);
    }

    function atPointer(event) {
      return document.elementFromPoint(event.clientX, event.clientY)?.closest("[data-node-id]")?.dataset.nodeId;
    }

    stage.addEventListener("pointerdown", event => {
      if (!graph || event.button > 1 || event.target.closest(".flow-navigation")) return;
      const clicked = event.target.closest("[data-node-id]")?.dataset.nodeId;
      const point = viewportPoint(event);
      const port = event.target.closest("[data-edge-index]");
      if (port && event.button === 0) {
        beginConnection(clicked, Number(port.dataset.edgeIndex), worldPoint(point));
        gesture = { kind: "wire", point, moved: false };
      } else if (connection && clicked && event.button === 0) {
        event.preventDefault();
        setConnectionTarget(clicked);
        return;
      } else if (clicked && event.button === 0) {
        selected = clicked;
        cancelConnection();
        renderInspector();
        const box = boxes.get(clicked);
        gesture = { kind: "node", id: clicked, point, x: box.x, y: box.y, moved: false };
        paintSoon();
      } else {
        cancelConnection();
        gesture = { kind: "pan", point, x: view.x, y: view.y, moved: false };
      }
      stage.setPointerCapture(event.pointerId);
      if (gesture.kind === "pan") stage.classList.add("grabbing");
      event.preventDefault();
    });

    stage.addEventListener("pointermove", event => {
      const point = viewportPoint(event);
      if (connection) {
        connection.point = worldPoint(point);
        candidate = atPointer(event) ?? null;
        paintSoon();
      }
      if (!gesture) return;
      const dx = point.x - gesture.point.x;
      const dy = point.y - gesture.point.y;
      if (!gesture.moved && Math.hypot(dx, dy) <= 4) return;
      gesture.moved = true;
      if (gesture.kind === "pan") {
        view.x = gesture.x + dx;
        view.y = gesture.y + dy;
      } else if (gesture.kind === "node") {
        const box = boxes.get(gesture.id);
        box.x = gesture.x + dx / view.scale;
        box.y = gesture.y + dy / view.scale;
      }
      paintSoon();
    });

    stage.addEventListener("pointerup", event => {
      if (!gesture) return;
      const previous = gesture;
      gesture = null;
      stage.classList.remove("grabbing");
      if (stage.hasPointerCapture(event.pointerId)) stage.releasePointerCapture(event.pointerId);
      if (previous.kind === "wire") {
        const destination = atPointer(event);
        if (previous.moved && destination) setConnectionTarget(destination);
        else if (previous.moved) cancelConnection();
      } else if (previous.kind === "node") {
        if (previous.moved) {
          lastClick = { id: null, time: 0 };
          edit(doc => {
            doc.graphPositions = savedLayout();
          }, previous.id);
        } else {
          const now = performance.now();
          if (lastClick.id === previous.id && now - lastClick.time < 285) {
            lastClick = { id: null, time: 0 };
            openLine(previous.id);
          } else lastClick = { id: previous.id, time: now };
        }
      }
    });

    stage.addEventListener("pointercancel", () => {
      gesture = null;
      stage.classList.remove("grabbing");
      cancelConnection();
      refresh();
    });

    stage.addEventListener("wheel", event => {
      event.preventDefault();
      zoomAt(Math.exp(-event.deltaY * 0.0017), viewportPoint(event));
    }, { passive: false });
    stage.addEventListener("keydown", event => {
      const id = event.target.closest("[data-node-id]")?.dataset.nodeId;
      if (event.target.closest("[data-edge-index]")) return;
      if (event.key === "Enter" && id) {
        if (connection) setConnectionTarget(id);
        else openLine(id);
      }
    });
    dialog.addEventListener("cancel", event => {
      if (!connection) return;
      event.preventDefault();
      cancelConnection();
    });
    dialog.addEventListener("close", () => {
      gesture = null;
      connection = null;
      candidate = null;
      lastClick = { id: null, time: 0 };
      stage.classList.remove("grabbing", "connecting");
    });
    overview.addEventListener("click", event => {
      if (!mini) return;
      const rect = overview.getBoundingClientRect();
      locate({
        x: (event.clientX - rect.left - mini.x) / mini.scale,
        y: (event.clientY - rect.top - mini.y) / mini.scale
      });
    });

    $("graphSearch").addEventListener("input", () => { renderSearch(); paintSoon(); });
    $("graphSearch").addEventListener("keydown", event => {
      if (event.key === "Enter" && matchingIds.size) {
        event.preventDefault();
        focusLine(matchingIds.values().next().value);
        $("graphMatches").hidden = true;
      }
    });
    $("graphFilter").addEventListener("change", paintSoon);
    $("graphZoomIn").addEventListener("click", () => zoomAt(1.22));
    $("graphZoomOut").addEventListener("click", () => zoomAt(1 / 1.22));
    $("graphFit").addEventListener("click", fit);
    $("graphLayout").addEventListener("click", () => {
      if (editor.document().graphPositions) edit(doc => { delete doc.graphPositions; });
      fit();
    });
    $("graphAdd").addEventListener("click", () => createLine());
    $("graphClose").addEventListener("click", () => openLine(selected));
    $("graphSave").addEventListener("click", editor.save);
    $("graphUndo").addEventListener("click", editor.undo);
    new ResizeObserver(paintSoon).observe(stage);

    function open(lineId = "") {
      const doc = editor.document();
      const sameDocument = editor.documentKey() === previousDocument;
      previousDocument = editor.documentKey();
      selected = lineId || editor.currentLine() || doc.entry;
      $("graphSearch").value = "";
      $("graphFilter").value = "all";
      if (!dialog.open) dialog.showModal();
      refresh();
      if (!sameDocument) fit();
      if (lineId || (sameDocument && !visible(boxes.get(selected)))) focusLine(selected);
      stage.focus();
    }

    return { open, refresh };
  }

  window.DialogueGraph = { connect };
})();
