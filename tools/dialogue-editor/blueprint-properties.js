(() => {
  "use strict";

  const model = window.DialogueModel;
  const blueprint = window.BlueprintModel;

  function element(tag, text = "", className = "") {
    const node = document.createElement(tag);
    node.textContent = text;
    node.className = className;
    return node;
  }

  function control(label, action, className = "mini quiet") {
    const node = element("button", label, className);
    node.type = "button";
    node.onclick = action;
    return node;
  }

  function field(label, input) {
    const node = element("label", label);
    node.append(input);
    return node;
  }

  function input(value, onChange, maxLength = 120, event = "input") {
    const node = element("input");
    node.value = value;
    node.maxLength = maxLength;
    node.addEventListener(event, () => onChange(node.value));
    return node;
  }

  function choices(entries, value, onChange) {
    const select = element("select");
    select.append(...entries.map(([key, label]) => new Option(label, key)));
    select.value = value;
    select.onchange = () => onChange(select.value);
    return select;
  }

  function connect(root, actions) {
    let activeText = null;
    let current;
    let effectsOpen = false;
    let effectScope = "";
    let updateEffectSelection;

    function actorField(node, key, label, direct) {
      if (direct) {
        const roles = Object.entries(direct.speakers);
        return field(label, choices(roles, node.speaker.role, role => {
          const name = direct.speakers[role];
          node.speaker = { role, name, asset: "" };
          actions.change();
        }));
      }
      const isSpeaker = key === "speaker";
      const value = isSpeaker ? node.speaker.asset : node.actor;
      const actors = actions.actors();
      const entries = actors.map(actor => [actor.id, actor.name + (!actor.resource ? " · 拟定" : "")]);
      if (!isSpeaker || !value) entries.unshift(["", isSpeaker ? "选择人物" : "选择发起者"]);
      const missing = value && !actors.some(actor => actor.id === value);
      if (missing) entries.push([value, "资产条目缺失"]);
      const select = choices(entries, value, id => {
        actions.setActor(node, key, id);
        show(node);
      });
      if (missing || isSpeaker && !value) select.selectedOptions[0].disabled = true;
      const group = element("div", "", "property-link-row");
      group.append(field(label, select), control("拟定", () => actions.draftActor(node, key)));
      return group;
    }

    function effects(node) {
      const details = element("details", "", "property-effects");
      details.open = effectsOpen;
      details.ontoggle = () => { effectsOpen = details.open; };
      details.append(element("summary", "文字效果"));
      const currentText = () => activeText?.node === node.id ? activeText : null;
      const paragraph = () => node.paragraphs[currentText()?.index] ?? node.paragraphs[0];
      const selected = () => {
        const area = currentText()?.area;
        return area?.isConnected && area.selectionStart !== area.selectionEnd;
      };
      const scopes = [["line", "整句"], ["paragraph", "当前段落"], ["selection", "选中文字"]];
      const controls = element("div", "", "property-effect-controls");
      const note = element("p", "", "property-note");
      const scope = choices(scopes, effectScope || (selected() ? "selection" : "line"), value => {
        effectScope = value;
        draw();
      });

      function apply(key, value) {
        const patch = { [key]: value };
        if (scope.value === "selection") {
          if (!selected()) {
            note.textContent = "请先在节点中选中文字。";
            return;
          }
          const { selectionStart, selectionEnd } = currentText().area;
          model.applyRange(paragraph(), selectionStart, selectionEnd, patch);
        } else {
          const target = scope.value === "line" ? node : paragraph();
          target.style = model.patchStyle(target.style, patch);
          if (!Object.keys(target.style).length) delete target.style;
        }
        note.textContent = "";
        actions.change(false);
      }

      function draw() {
        const text = currentText()?.area;
        const runs = selected() ? model.clip(paragraph().runs, text.selectionStart, text.selectionEnd) : [];
        const style = scope.value === "line" ? node.style : scope.value === "paragraph" ? paragraph().style
          : runs.length === 1 ? runs[0].style : null;
        const colors = node.palette ?? model.palette;
        controls.replaceChildren(field("主题色", choices([["", "继承"], ...Object.keys(colors).map(key => [key, key])],
          style?.theme ?? "", theme => apply("theme", theme || null))));
        for (const [key, label, min, max] of [
          ["cps", "字 / 秒", 1, 120], ["shake_px", "抖动幅度", 0, 8], ["shake_hz", "抖动频率", 1, 24],
        ]) {
          const number = input(style?.[key] ?? "", value => {
            if (!number.checkValidity()) return number.reportValidity();
            apply(key, value === "" ? null : Number(value));
          }, 12, "change");
          Object.assign(number, { type: "number", min, max, step: "any", placeholder: "继承" });
          controls.append(field(label, number));
        }
      }

      updateEffectSelection = () => {
        if (!details.open) return;
        if (!effectScope) scope.value = selected() ? "selection" : "line";
        draw();
      };
      details.append(field("应用范围", scope), controls, note);
      draw();
      return details;
    }

    function links(node, graph) {
      const panel = element("section", "", "property-links");
      panel.append(element("h3", "输出链接"));
      const destinations = graph.nodes.filter(candidate => blueprint.inputs(candidate).length);
      for (const port of blueprint.outputs(node)) {
        const row = element("div", "", "property-link");
        const choice = node.choices?.find(item => item.id === port.id);
        const edge = graph.edges.find(item => item.from === node.id && item.port === port.id);
        const opts = [["", node.type === "line" ? "结束对白" : "未连接"], ...destinations.map(target =>
          [target.id, actions.label(target)])];
        if (choice) {
          const title = element("div", "", "property-link-row");
          const label = input(choice.label, value => {
            choice.label = value;
            actions.change();
          }, 12000);
          label.placeholder = "选项文字";
          label.setAttribute("aria-label", "选项文字");
          title.append(label, control("删除", () => {
            blueprint.disconnect(graph, node.id, choice.id);
            node.choices = node.choices.filter(item => item.id !== choice.id);
            actions.change();
            show(node);
          }));
          row.append(title);
        }
        const target = element("div", "", "property-link-row");
        const select = choices(opts, edge?.to ?? "", id => {
          if (id) blueprint.connect(graph, node.id, port.id, id);
          else blueprint.disconnect(graph, node.id, port.id);
          actions.change();
          show(node);
        });
        select.setAttribute("aria-label", port.label + "的目标");
        target.append(select);
        if (edge) target.append(control("定位", () => actions.focus(edge.to)));
        row.append(target);
        panel.append(row);
      }
      if (node.type === "line") panel.append(control("＋ 添加选项", () => {
        const choice = { id: crypto.randomUUID(), label: "" };
        const next = graph.edges.find(item => item.from === node.id && item.port === "next");
        node.choices.push(choice);
        if (next) next.port = choice.id;
        actions.change();
        show(node);
        [...root.querySelectorAll('[aria-label="选项文字"]')].at(-1)?.focus();
      }));
      return panel;
    }

    function bindingFields(node, previewLabel, instruction) {
      const section = element("section", "", "property-note-fields");
      const binding = element("input");
      binding.readOnly = true;
      binding.value = actions.nodeBinding(node.id);
      binding.addEventListener("focus", () => binding.select());
      const hint = element("p", instruction, "property-note");
      hint.setAttribute("role", "status");
      const actionsRow = element("div", "", "inline-actions");
      actionsRow.append(control("复制绑定", async () => {
        try {
          await navigator.clipboard.writeText(binding.value);
          hint.textContent = "已复制。" + instruction;
        } catch {
          binding.focus();
          binding.select();
          hint.textContent = "已选中绑定。按 Ctrl+C 复制后粘贴到 Godot。";
        }
      }), control(previewLabel, () => actions.play(node.id)));
      section.append(field("Godot 绑定", binding), actionsRow, hint);
      return section;
    }

    function noteFields(node) {
      const section = element("section", "", "property-note-fields");
      const body = element("textarea");
      body.rows = 8;
      body.maxLength = blueprint.noteBodyLimit;
      body.value = node.body;
      body.addEventListener("input", () => {
        node.body = body.value;
        actions.change();
      });
      section.append(field("纸条标题", input(node.title, title => {
        node.title = title;
        actions.change();
      })), field("正文", body), bindingFields(node, "预览纸条", "粘贴到 Godot 纸条实例的 Blueprint Note Ref。"));
      return section;
    }

    function show(node) {
      if (current?.id !== node?.id) effectScope = "";
      if (activeText?.node !== node?.id) activeText = null;
      updateEffectSelection = null;
      current = node;
      if (!node) {
        root.textContent = "选择画布上的节点查看属性。";
        return;
      }
      const direct = actions.legacy();
      const graph = actions.graph();
      root.replaceChildren(element("h3", blueprint.types[node.type]));
      if (blueprint.isSpoken(node)) {
        if (node.type === "line") {
          root.append(actorField(node, "speaker", "说话人", direct));
          if (!direct && !node.speaker.asset && node.speaker.name) {
            root.append(element("p", "原说话人 · " + node.speaker.name, "property-note"));
          }
          root.append(field("句子 ID", input(node.key, key => {
            node.key = key.trim();
            actions.change();
          }, 12000)));
        } else {
          root.append(field("独白标题", input(node.title, title => {
            node.title = title;
            actions.change();
          })));
        }
        root.append(effects(node));
        const paragraphs = element("div", "", "inline-actions");
        paragraphs.append(control("＋ 段落", () => {
          node.paragraphs.push({ runs: [] });
          actions.change();
          show(node);
        }));
        if (node.paragraphs.length > 1) paragraphs.append(control("删除末段", () => {
          node.paragraphs.pop();
          actions.change();
          show(node);
        }));
        root.append(paragraphs);
        if (node.type === "monologue") root.append(bindingFields(node, "预览独白", "粘贴到 Godot 交互机关的独白绑定字段。"));
      } else if (node.type === "note") {
        root.append(noteFields(node));
      } else {
        if (!direct) root.append(field("模块标题", input(node.title, title => {
          node.title = title;
          actions.change();
        })));
        if (node.type === "npc" && !direct) root.append(actorField(node, "actor", "发起 NPC"));
        if (node.type === "event") root.append(field("游戏事件 ID", input(node.event, event => {
          node.event = event;
          actions.change();
        })));
        if (node.sourcePath) root.append(element("p", node.sourcePath, "property-note"));
      }
      if (blueprint.outputs(node).length) root.append(links(node, graph));
      if (node.type === "npc" || node.type === "event") root.append(control("从此入口排演", () => actions.play(node.id)));
      if (!direct || node.type === "line") root.append(control("删除节点", () => actions.remove(node.id), "mini quiet danger"));
    }

    function textActive(id, index, area) {
      activeText = { node: id, index, area };
      if (current?.id === id) updateEffectSelection?.();
    }

    return { show, textActive };
  }

  window.StoryProperties = { connect };
})();
