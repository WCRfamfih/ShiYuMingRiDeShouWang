(() => {
  "use strict";

  const blueprint = typeof module === "object" ? require("./blueprint-model.js") : window.BlueprintModel;
  const bindingCatalogueId = "2c5b6bd8-7cb3-4ad0-acac-b4903be13cd1";
  const puzzleLevels = Array.from({ length: 36 }, (_, index) => "第" + (index + 1) + "关");
  const storyLevels = ["剧情关1", "剧情关2", "剧情关3", "剧情关4", "剧情关5", "剧情关6", "剧情关7", "剧情关8"];
  const storyAfter = [0, 0, 0, 5, 15, 27, 36, 36];
  const campaignLevels = ["", ...puzzleLevels].flatMap((puzzle, index) => [
    ...(puzzle ? [puzzle] : []),
    ...storyLevels.filter((_, chapter) => storyAfter[chapter] === index)
  ]);
  const levels = [...campaignLevels, "序章", "后院旧梯（试玩）", "账房封存（试玩）", "白盒"];
  const hasLevel = value => levels.includes(value);
  const kinds = { location: "场景", music: "音乐", character: "人物", prop: "道具" };
  const idPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
  const roles = ["player", "npc"];
  const image = /\.(?:png|jpe?g|webp|gif|avif)$/i;
  const audio = /\.(?:ogg|mp3|wav|flac|m4a|opus)$/i;
  const object = value => value !== null && typeof value === "object" && !Array.isArray(value);
  const id = value => typeof value === "string" && idPattern.test(value);
  const short = value => typeof value === "string" && Boolean(value.trim()) && value.length <= 120;
  const notes = value => typeof value === "string" && value.length <= 12000;
  const unique = values => new Set(values).size === values.length;

  function filePath(value) {
    return typeof value === "string" && value.length <= 512 && value.split("/").every(part =>
      part && !part.startsWith(".") && !/[<>:"\\|?*\u0000-\u001f]|[ .]$/.test(part));
  }

  const assetFolder = path => path.startsWith("assets/") || path.startsWith("scenes/");
  const dialoguePath = path => filePath(path) && path.endsWith(".dialogue.json");

  function resourcePath(kind, path) {
    if (!filePath(path) || !assetFolder(path)) return false;
    if (kind === "music") return audio.test(path);
    if (kind === "location") return image.test(path) || /\.(?:tscn|scn)$/i.test(path);
    if (kind === "prop") return image.test(path) || /\.(?:tscn|scn|glb|gltf|fbx)$/i.test(path);
    return kind === "character" && (image.test(path) || /\.(?:rigby|tscn|scn|tres|glb|gltf|fbx)$/i.test(path));
  }

  const imagePath = path => filePath(path) && assetFolder(path) && image.test(path);
  const mediaPath = path => imagePath(path) || resourcePath("music", path);

  function bindingCatalogueError(value) {
    const reference = text => {
      if (typeof text !== "string") return false;
      const parts = text.split("/");
      return parts.length === 2 && parts.every(id) && parts[0] !== bindingCatalogueId;
    };
    if (value.trashedAt || value.scenes.length || !object(value.targets) || !object(value.assignments)) {
      return "Godot 绑定表格式无效。";
    }
    for (const [key, target] of Object.entries(value.targets)) {
      if (!reference(key) || !object(target) || !["note", "monologue"].includes(target.type) ||
          !hasLevel(target.group) || !short(target.label)) return "Godot 触发点格式无效。";
    }
    for (const [key, assigned] of Object.entries(value.assignments)) {
      if (!Object.hasOwn(value.targets, key) || (assigned !== "" && !reference(assigned))) {
        return "Godot 绑定格式无效。";
      }
    }
    return "";
  }

  function storyError(value, key, requireLevel = false) {
    if (!object(value) || value.version !== 1 || value.id !== key || !id(key) || !short(value.title) ||
        !notes(value.notes) || !Array.isArray(value.scenes) ||
        (value.trashedAt !== undefined && (typeof value.trashedAt !== "string" ||
          !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value.trashedAt) ||
          !Number.isFinite(Date.parse(value.trashedAt))))) return "剧本标题或文件格式有误。";
    if (key === bindingCatalogueId) return bindingCatalogueError(value);
    if ((requireLevel || value.level !== undefined) && !hasLevel(value.level)) return "请指定剧本所属关卡。";
    const scenes = new Set();
    const bindingIds = new Set();
    for (const scene of value.scenes) {
      if (!object(scene) || !id(scene.id) || scenes.has(scene.id) || !short(scene.title) || !notes(scene.direction) ||
          ![scene.location, scene.music].every(ref => ref === "" || id(ref)) ||
          !Array.isArray(scene.cast) || !scene.cast.every(id) || !unique(scene.cast) ||
          (scene.props !== undefined && (!Array.isArray(scene.props) || !scene.props.every(id) || !unique(scene.props)))) {
        return "场次的标题、演出说明或资产引用有误。";
      }
      scenes.add(scene.id);
      if (Object.hasOwn(scene, "blueprint")) {
        const invalid = blueprint.error(scene.blueprint);
        if (invalid) return "「" + scene.title + "」" + invalid;
        for (const node of scene.blueprint.nodes) {
          if (!blueprint.isBound(node)) continue;
          if (bindingIds.has(node.id)) return "剧本内有重复的场景绑定节点 ID。";
          bindingIds.add(node.id);
        }
        if (!Object.hasOwn(scene, "dialogues")) continue;
      }
      if (!Array.isArray(scene.dialogues)) return "场次缺少剧情蓝图。";
      const dialogues = new Set();
      for (const item of scene.dialogues) {
        if (!object(item) || !id(item.id) || dialogues.has(item.id) || !dialoguePath(item.path) || !object(item.casting) ||
            !roles.every(role => item.casting[role] === "" || scene.cast.includes(item.casting[role]))) {
          return "对白文件或说话人的绑定有误。";
        }
        dialogues.add(item.id);
      }
    }
    return "";
  }

  function assetError(value, key) {
    if (!object(value) || value.version !== 1 || value.id !== key || !id(key) || !Object.hasOwn(kinds, value.kind) ||
        !short(value.name) || !notes(value.description)) return "资产名称或文件格式有误。";
    if (value.resource !== "" && !resourcePath(value.kind, value.resource)) return "请选择对应类型的项目资源。";
    if (value.preview !== "" && (!value.resource || value.kind === "music" || !imagePath(value.preview))) return "预览图必须来自项目。";
    return "";
  }

  const scene = key => ({ id: key, title: "未命名场次", direction: "", location: "", music: "", cast: [], blueprint: blueprint.empty() });
  const screenplay = (key, title) => ({ version: 1, id: key, title, notes: "", scenes: [] });
  const asset = (key, kind) => ({ version: 1, id: key, kind, name: "", description: "", resource: "", preview: "" });
  function visual(asset) {
    return asset?.preview || (imagePath(asset?.resource) ? asset.resource : "");
  }

  const api = { kinds, id, roles, levels, puzzleLevels, storyLevels, hasLevel, bindingCatalogueId, filePath, dialoguePath, resourcePath, imagePath, mediaPath, storyError, assetError,
    scene, screenplay, asset, visual };
  if (typeof module === "object") module.exports = api;
  else window.StoryModel = api;
})();
