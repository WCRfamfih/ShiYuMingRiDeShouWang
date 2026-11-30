(() => {
  "use strict";

  const blueprint = typeof module === "object" ? require("./blueprint-model.js") : window.BlueprintModel;
  const kinds = { location: "场景", music: "音乐", character: "人物" };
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
    return kind === "character" && (image.test(path) || /\.(?:rigby|tscn|scn|tres|glb|gltf|fbx)$/i.test(path));
  }

  const imagePath = path => filePath(path) && assetFolder(path) && image.test(path);
  const mediaPath = path => imagePath(path) || resourcePath("music", path);

  function storyError(value, key) {
    if (!object(value) || value.version !== 1 || value.id !== key || !id(key) || !short(value.title) ||
        !notes(value.notes) || !Array.isArray(value.scenes)) return "剧本标题或文件格式有误。";
    const scenes = new Set();
    const bindingIds = new Set();
    for (const scene of value.scenes) {
      if (!object(scene) || !id(scene.id) || scenes.has(scene.id) || !short(scene.title) || !notes(scene.direction) ||
          ![scene.location, scene.music].every(ref => ref === "" || id(ref)) ||
          !Array.isArray(scene.cast) || !scene.cast.every(id) || !unique(scene.cast)) {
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

  const api = { kinds, id, roles, filePath, dialoguePath, resourcePath, imagePath, mediaPath, storyError, assetError,
    scene, screenplay, asset, visual };
  if (typeof module === "object") module.exports = api;
  else window.StoryModel = api;
})();
