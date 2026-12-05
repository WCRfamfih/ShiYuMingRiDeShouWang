const { randomUUID } = require("node:crypto");
const { createReadStream } = require("node:fs");
const { lstat, mkdir, readFile, readdir, realpath, rename, unlink } = require("node:fs/promises");
const { extname, join, relative, sep } = require("node:path");
const { RequestError, comparablePath, encode, parse, revision, filesIn, requestBody, locked, withTemp, linkNew, expectRevision } = require("./project-api.js");
const { storyGitStatus, storyGitAction } = require("./story-git.js");
const model = require("./story-model.js");

const validators = { screenplays: model.storyError, assets: model.assetError };
const mediaTypes = {
  ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp",
  ".gif": "image/gif", ".avif": "image/avif", ".mp3": "audio/mpeg", ".ogg": "audio/ogg",
  ".opus": "audio/ogg", ".wav": "audio/wav", ".flac": "audio/flac", ".m4a": "audio/mp4"
};

async function info(path) {
  try {
    return await lstat(path);
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}

async function directory(root, parts, create = false) {
  let path = root;
  for (const part of parts) {
    path = join(path, part);
    if (create) await mkdir(path).catch(error => {
      if (error.code !== "EEXIST") throw error;
    });
    const entry = await info(path);
    if (!entry) return null;
    if (!entry.isDirectory() || comparablePath(await realpath(path)) !== comparablePath(path)) {
      throw new RequestError(422, "项目目录包含无法使用的链接或文件。");
    }
  }
  return path;
}

const records = (root, group, create) => directory(root, ["data", "story", group], create);
const filename = (folder, id) => join(folder, id + ".json");

async function regularFile(path) {
  const entry = await info(path);
  if (!entry) return null;
  if (!entry.isFile() || comparablePath(await realpath(path)) !== comparablePath(path)) {
    throw new RequestError(422, "请选择项目目录中的普通文件。");
  }
  return entry;
}

async function readRecord(path, group, id) {
  const entry = await regularFile(path);
  if (!entry) return null;
  if (entry.size > 8 * 1024 * 1024) throw new RequestError(413, "剧本或资产文件太大。");
  const bytes = await readFile(path);
  const document = parse(bytes);
  const error = validators[group](document, id);
  if (error) throw new RequestError(422, error);
  return { document, revision: revision(bytes) };
}

async function allRecords(root, group, issues = []) {
  const folder = await records(root, group);
  if (!folder) return [];
  const entries = await readdir(folder, { withFileTypes: true });
  const result = [];
  for (const entry of entries) {
    const id = entry.name.slice(0, -5);
    if (!entry.isFile() || !entry.name.endsWith(".json") || !model.id(id)) continue;
    try {
      const saved = await readRecord(filename(folder, id), group, id);
      if (saved) result.push(saved);
    } catch (error) {
      if (!error.status) throw error;
      issues.push("无法读取 " + group + "/" + entry.name + " · " + error.message);
    }
  }
  return result;
}

async function storyReferences(root) {
  const filePaths = new Set();
  for (const { document } of await allRecords(await realpath(root), "screenplays")) {
    for (const scene of document.scenes) {
      for (const dialogue of scene.dialogues ?? []) filePaths.add(comparablePath(dialogue.path));
    }
  }
  return filePaths;
}

async function assetAvailable(root, path) {
  if (!path) return false;
  try {
    return Boolean(await regularFile(join(root, path)));
  } catch (error) {
    if (error.status) return false;
    throw error;
  }
}

function screenplaySummary({ document, revision }) {
  return { id: document.id, title: document.title, level: document.level, sceneCount: document.scenes.length, revision,
    ...(document.trashedAt ? { trashedAt: document.trashedAt } : {}) };
}

async function index(root) {
  const issues = [];
  const scripts = (await allRecords(root, "screenplays", issues)).filter(item => item.document.id !== model.bindingCatalogueId);
  const savedAssets = await allRecords(root, "assets", issues);
  return {
    screenplays: scripts.filter(item => !item.document.trashedAt).map(screenplaySummary),
    screenplayTrash: scripts.filter(item => item.document.trashedAt).map(screenplaySummary),
    assets: await Promise.all(savedAssets.map(async ({ document, revision }) => ({
      ...document, revision, available: await assetAvailable(root, document.resource),
      previewAvailable: await assetAvailable(root, model.visual(document))
    }))),
    issues
  };
}

async function inventory(root) {
  const paths = [];
  for (const folder of ["assets", "scenes"]) {
    const path = await directory(root, [folder]);
    if (path) await filesIn(root, path, paths, name => Object.keys(model.kinds).some(kind =>
      model.resourcePath(kind, folder + "/" + name)));
  }
  return { paths: paths.map(path => relative(root, path).split(sep).join("/")).sort() };
}

async function changedRecord(root, group, id, expected, document) {
  const folder = await records(root, group, true);
  const path = filename(folder, id);
  const old = await readRecord(path, group, id);
  if (expected !== (old?.revision ?? null)) throw new RequestError(409, "文件已变化，请重新打开后再编辑。");
  if (group === "assets") {
    if (old && old.document.kind !== document.kind) throw new RequestError(422, "已登记资产的类型固定。");
    for (const field of ["resource", "preview"]) {
      if (document[field] && document[field] !== old?.document[field] && !await assetAvailable(root, document[field])) {
        throw new RequestError(422, "找不到选择的项目资源。");
      }
    }
  }
  if (group === "screenplays") {
    if (old?.document.trashedAt || document.trashedAt) {
      throw new RequestError(409, "请先从剧本回收站恢复这份剧本。");
    }
    const oldPaths = new Set(old?.document.scenes.flatMap(scene => (scene.dialogues ?? []).map(item => item.path)) ?? []);
    for (const item of document.scenes.flatMap(scene => scene.dialogues ?? [])) {
      if (!oldPaths.has(item.path) && !await assetAvailable(root, "data/dialogue/" + item.path)) {
        throw new RequestError(422, "找不到对白文件 · " + item.path);
      }
    }
  }
  return writeRecord(path, group, id, expected, document);
}

async function writeRecord(path, group, id, expected, document) {
  const bytes = encode(document);
  await withTemp(path, bytes, async temp => {
    if (expected !== null) {
      if ((await readRecord(path, group, id))?.revision !== expected) {
        throw new RequestError(409, "文件已变化，请重新打开后再编辑。");
      }
      await rename(temp, path);
    } else await linkNew(temp, path);
  });
  return { document, revision: revision(bytes) };
}

async function manageScreenplay(root, id, expected, input) {
  if (id === model.bindingCatalogueId) throw new RequestError(404, "找不到这份剧本。");
  const action = input?.action;
  if (!["rename", "copy", "trash", "restore"].includes(action)) throw new RequestError(422, "不支持的剧本操作。");
  const group = "screenplays";
  const folder = await records(root, group);
  const path = folder && filename(folder, id);
  const old = path && await readRecord(path, group, id);
  if (!old || old.revision !== expected) throw new RequestError(409, "剧本已变化，请刷新剧本管理。");
  const document = old.document;
  if (Boolean(document.trashedAt) !== (action === "restore")) {
    throw new RequestError(409, "剧本位置已变化，请刷新剧本管理。");
  }
  if (action === "rename" || action === "copy") {
    if (typeof input.title !== "string" || !input.title.trim() || input.title.trim().length > 120) {
      throw new RequestError(422, "请输入 120 字以内的剧本名称。");
    }
    document.title = input.title.trim();
  }
  if (action === "trash") document.trashedAt = new Date().toISOString();
  if (action === "restore") delete document.trashedAt;
  if (action === "copy") {
    const level = input.level ?? document.level;
    if (!model.hasLevel(level)) throw new RequestError(422, "请指定剧本所属关卡。");
    document.level = level;
    document.id = randomUUID();
    return screenplaySummary(await writeRecord(filename(folder, document.id), group, document.id, null, document));
  }
  return screenplaySummary(await writeRecord(path, group, id, expected, document));
}

async function removeAsset(root, id, expected) {
  const folder = await records(root, "assets");
  const path = folder && filename(folder, id);
  const saved = path && await readRecord(path, "assets", id);
  if (saved?.revision !== expected) throw new RequestError(409, "资产已变化，请刷新资产库。");
  const scripts = await allRecords(root, "screenplays");
  if (scripts.some(({ document }) => document.scenes.some(scene =>
    scene.location === id || scene.music === id || scene.cast.includes(id) || scene.props?.includes(id) ||
    scene.blueprint?.nodes.some(node => node.actor === id || node.speaker?.asset === id)))) {
    throw new RequestError(409, "这项资产正在剧本中使用。请先移除引用。");
  }
  await unlink(path);
  return { id };
}

async function serveMedia(root, request, response, path) {
  if (!model.mediaPath(path)) throw new RequestError(400, "请选择项目中的图片或音频。");
  const absolute = join(root, path);
  const entry = await regularFile(absolute);
  if (!entry) throw new RequestError(404, "找不到预览资源。");
  const headers = {
    "Content-Type": mediaTypes[extname(path).toLowerCase()],
    "Accept-Ranges": "bytes", "Cache-Control": "no-cache", "X-Content-Type-Options": "nosniff"
  };
  let start = 0;
  let end = entry.size - 1;
  if (request.headers.range) {
    const match = /^bytes=(\d*)-(\d*)$/.exec(request.headers.range);
    if (match?.[1]) {
      start = Number(match[1]);
      end = match[2] ? Math.min(end, Number(match[2])) : end;
    } else if (match?.[2]) start = Math.max(0, entry.size - Number(match[2]));
    if (!match || (!match[1] && !match[2]) || start > end) {
      response.writeHead(416, { ...headers, "Content-Range": "bytes */" + entry.size });
      response.end();
      return;
    }
    headers["Content-Range"] = "bytes " + start + "-" + end + "/" + entry.size;
  }
  response.writeHead(request.headers.range ? 206 : 200, { ...headers, "Content-Length": end - start + 1 });
  if (request.method === "HEAD" || !entry.size) return response.end();
  const stream = createReadStream(absolute, { start, end });
  stream.on("error", error => response.destroy(error));
  response.on("close", () => stream.destroy());
  stream.pipe(response);
}

function storyApi(projectDirectory, dialogueDirectory) {
  return async (request, url, reply, response) => {
    const root = await realpath(projectDirectory);
    const lock = await realpath(dialogueDirectory);
    const path = url.pathname;
    const method = request.method;
    if (path === "/api/story/media" && ["GET", "HEAD"].includes(method)) {
      return serveMedia(root, request, response, url.searchParams.get("path"));
    }
    if (path === "/api/story" && method === "GET") return reply(200, await locked(lock, () => index(root)));
    if (path === "/api/story/resources" && method === "GET") return reply(200, await inventory(root));
    if (path === "/api/story/git" && method === "GET") return reply(200, await locked(lock, () => storyGitStatus(root)));
    if (["PUT", "POST", "DELETE"].includes(method) && request.headers.origin !== request.editorOrigin) {
      request.resume();
      throw new RequestError(403, "请从本地剧本编辑器操作。");
    }
    if (path === "/api/story/git" && method === "POST") {
      const input = await requestBody(request);
      return reply(200, await locked(lock, () => storyGitAction(root, input)));
    }
    const id = url.searchParams.get("id");
    if (path === "/api/story/screenplays/manage" && method === "POST" && model.id(id)) {
      const expected = expectRevision(request);
      const input = await requestBody(request);
      const result = await locked(lock, () => manageScreenplay(root, id, expected, input));
      return reply(input.action === "copy" ? 201 : 200, result);
    }
    const group = path.split("/").at(-1);
    if (!Object.hasOwn(validators, group) || path !== "/api/story/" + group || !model.id(id)) {
      throw new RequestError(404, "找不到这份剧本或资产。");
    }
    if (method === "GET") {
      const folder = await records(root, group);
      const result = folder && await readRecord(filename(folder, id), group, id);
      if (!result || (group === "screenplays" && result.document.trashedAt)) {
        throw new RequestError(404, "找不到这份剧本或资产。");
      }
      return reply(200, result);
    }
    if (method === "PUT") {
      const create = request.headers["if-none-match"] === "*";
      const expected = expectRevision(request, create);
      const document = await requestBody(request);
      const error = validators[group](document, id, true);
      if (error) throw new RequestError(422, error);
      return reply(create ? 201 : 200, await locked(lock, () => changedRecord(root, group, id, expected, document)));
    }
    if (method === "DELETE" && group === "assets") {
      const expected = expectRevision(request);
      return reply(200, await locked(lock, () => removeAsset(root, id, expected)));
    }
    throw new RequestError(404, "找不到剧本操作接口。");
  };
}

module.exports = { storyApi, storyReferences };
