const { readFile, realpath, lstat } = require("node:fs/promises");
const { join, relative, sep } = require("node:path");
const { filesIn, locked, RequestError } = require("./project-api.js");

const MAX_SNAPSHOT_BYTES = 32 * 1024 * 1024;

function isContentPath(path) {
  if (path === "data/dialogue/.chapters.json") return true;
  if (path.split("/").some(part => !part || part.startsWith(".") ||
      /[<>:"\\|?*\u0000-\u001f]/.test(part) || /[ .]$/.test(part) ||
      /^(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|$)/i.test(part))) return false;
  return /^data\/story\/(?:screenplays|assets)\/[\w-]+\.json$/.test(path) ||
    path.startsWith("data/dialogue/") && path.endsWith(".dialogue.json");
}

async function snapshot(root, dialogueRoot) {
  root = await realpath(root);
  return locked(await realpath(dialogueRoot), async () => {
    const paths = [];
    for (const folder of ["dialogue", "story/assets", "story/screenplays"]) {
      await filesIn(root, join(root, "data", folder), paths, name => name.endsWith(".json"));
    }
    const chapterFile = join(root, "data", "dialogue", ".chapters.json");
    if ((await lstat(chapterFile).catch(error => {
      if (error.code !== "ENOENT") throw error;
    }))?.isFile()) paths.push(chapterFile);

    let size = 0;
    const files = Object.create(null);
    for (const path of paths.sort()) {
      const key = relative(root, path).split(sep).join("/");
      if (!isContentPath(key)) continue;
      size += (await lstat(path)).size;
      if (size > MAX_SNAPSHOT_BYTES) throw new RequestError(413, "文案快照超过大小限制。");
      files[key] = (await readFile(path)).toString("base64");
    }
    return { version: 1, files };
  });
}

module.exports = { snapshot, isContentPath, MAX_SNAPSHOT_BYTES };
