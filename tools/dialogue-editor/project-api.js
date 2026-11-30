const { createHash, randomUUID } = require("node:crypto");
const { link, lstat, mkdir, readFile, readdir, realpath, rename, rm, rmdir, writeFile } = require("node:fs/promises");
const { basename, dirname, isAbsolute, join, relative, resolve, sep } = require("node:path");
const model = require("./model.js");

const suffix = ".dialogue.json";
const maxSize = 8 * 1024 * 1024;
const queues = new Map();
const comparablePath = value => process.platform === "win32" ? value.toLowerCase() : value;

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function revision(bytes) {
  return createHash("sha256").update(bytes).digest("hex");
}

function within(root, path) {
  const subpath = relative(root, path);
  return subpath !== ".." && !subpath.startsWith(".." + sep) && !isAbsolute(subpath);
}

function requestedPath(root, value) {
  if (typeof value !== "string" || !value.endsWith(suffix) ||
      value.split("/").some(part => !part || part === "." || part === ".." ||
        part.startsWith(".") || /[<>:"\\|?*\u0000-\u001f]/.test(part) || /[ .]$/.test(part) ||
        /^(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|$)/i.test(part))) {
    throw new RequestError(400, "请选择项目中的有效对白文件。");
  }
  const path = resolve(root, value);
  if (!within(root, path)) throw new RequestError(400, "文件必须位于对白目录。");
  return path;
}

async function existing(path) {
  try {
    const actual = await realpath(path);
    const entry = await lstat(path);
    if (comparablePath(actual) !== comparablePath(path) || !entry.isFile()) {
      throw new RequestError(400, "请选择对白目录里的普通文件。");
    }
    if (entry.size > maxSize) throw new RequestError(413, "对白文件太大。");
    return actual;
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}

function parse(bytes) {
  try {
    return JSON.parse(bytes.toString("utf8").replace(/^\uFEFF/, ""));
  } catch {
    throw new RequestError(422, "无法读取 JSON，请检查文件格式。");
  }
}

async function filesIn(root, directory, output, include = name => name.endsWith(suffix)) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    if (entry.name.startsWith(".") || entry.isSymbolicLink()) continue;
    const path = join(directory, entry.name);
    if (entry.isDirectory()) {
      const actual = await realpath(path);
      if (within(root, actual)) await filesIn(root, actual, output, include);
    } else if (entry.isFile() && include(entry.name)) {
      output.push(path);
    }
  }
}

function indexLine(line, speakers) {
  return {
    id: line.id, speaker: speakers[line.speaker],
    text: line.paragraphs.map(model.textOf).join("\n"),
    options: (line.choices ?? []).map(choice => choice.label).join("\n")
  };
}

const chapterFile = root => join(root, ".chapters.json");

async function optionalJson(path, fallback) {
  try {
    const info = await lstat(path);
    if (!info.isFile()) throw new RequestError(409, "项目库配置必须是普通文件。");
    return parse(await readFile(path));
  } catch (error) {
    if (error.code === "ENOENT") return fallback;
    throw error;
  }
}

async function registeredChapters(root) {
  const entries = await optionalJson(chapterFile(root), []);
  if (!Array.isArray(entries) || entries.some(name => typeof name !== "string" || !name.trim())) {
    throw new RequestError(422, "项目章节配置格式无效。");
  }
  return entries;
}

async function gameReferences(gameRoot) {
  const refs = new Set();
  if (!gameRoot) return refs;
  const files = [];
  await filesIn(gameRoot, gameRoot, files, name => /\.(?:tscn|tres|gd|godot)$/.test(name));
  for (const path of files) {
    const source = await readFile(path, "utf8");
    for (const match of source.matchAll(/res:\/\/data\/dialogue\/([^"'\r\n]+?\.dialogue\.json)(?=["'\s]|$)/g)) {
      refs.add(comparablePath(match[1]));
    }
  }
  return refs;
}

const noStoryLinks = async () => new Set();

async function list(root, gameRoot, storyLinks = noStoryLinks) {
  const files = [];
  await filesIn(root, root, files);
  const [references, registered, stories] = await Promise.all([gameReferences(gameRoot), registeredChapters(root), storyLinks()]);
  const chapters = new Set(registered);
  const dialogues = [];
  for (const path of files) {
    const key = relative(root, path).split(sep).join("/");
    const linkSource = references.has(comparablePath(key)) ? "game" : stories.has(comparablePath(key)) ? "story" : "";
    const item = { path: key, title: basename(path, suffix), catalog: model.metadataOf({}), lines: [], issues: [],
      linked: Boolean(linkSource), linkSource };
    try {
      const actual = await existing(path);
      if (!actual) continue;
      const bytes = await readFile(actual);
      item.revision = revision(bytes);
      const doc = parse(bytes);
      if (typeof doc?.title === "string" && doc.title.trim()) item.title = doc.title;
      item.catalog = model.metadataOf(doc);
      if (item.catalog.chapter) chapters.add(item.catalog.chapter);
      const checks = model.validate(doc);
      item.issues = checks.errors.map(error => error.message);
      if (!checks.errors.length) {
        item.lines = doc.nodes.map(line => indexLine(line, doc.speakers));
        item.choices = doc.nodes.reduce((count, line) => count + (line.choices?.length ?? 0), 0);
      }
    } catch (error) {
      item.issues = [error.status ? error.message : "暂时无法读取文件。"];
    }
    dialogues.push(item);
  }
  return { dialogues, chapters: [...chapters] };
}

async function read(root, key) {
  const path = await existing(requestedPath(root, key));
  if (!path) throw new RequestError(404, "找不到这份对白。");
  const bytes = await readFile(path);
  return { document: parse(bytes), revision: revision(bytes) };
}

async function requestBody(request) {
  if (!/^application\/json(?:\s*;|$)/i.test(request.headers["content-type"] ?? "")) {
    request.resume();
    throw new RequestError(415, "请提交对白 JSON。");
  }
  const pieces = [];
  let size = 0;
  for await (const piece of request) {
    size += piece.length;
    if (size <= maxSize) pieces.push(piece);
  }
  if (size > maxSize) throw new RequestError(413, "对白文件太大。");
  return parse(Buffer.concat(pieces));
}

function encode(value) {
  return Buffer.from(JSON.stringify(value, null, 2) + "\n");
}

function documentBytes(document) {
  const checks = model.validate(document);
  if (checks.errors.length) {
    const { id, message } = checks.errors[0];
    throw new RequestError(422, id ? id + " · " + message : message);
  }
  return encode(document);
}

async function locked(root, action) {
  const previous = queues.get(root) ?? Promise.resolve();
  const operation = previous.catch(() => {}).then(action);
  queues.set(root, operation);
  try {
    return await operation;
  } finally {
    if (queues.get(root) === operation) queues.delete(root);
  }
}

async function checkedFile(root, key, expected) {
  const path = requestedPath(root, key);
  const actual = await existing(path);
  const bytes = actual ? await readFile(actual) : null;
  if (expected !== (bytes ? revision(bytes) : null)) {
    throw new RequestError(409, "磁盘上的文件已变化。请刷新或重新打开后再编辑。");
  }
  return { path, actual, bytes };
}

async function linkNew(source, destination) {
  try {
    await link(source, destination);
  } catch (error) {
    if (error.code === "EEXIST") throw new RequestError(409, "此路径已有同名文件。");
    throw error;
  }
}

async function withTemp(destination, bytes, action) {
  const temp = join(dirname(destination), "." + randomUUID() + ".tmp");
  await writeFile(temp, bytes, { flag: "wx" });
  try {
    await action(temp);
  } finally {
    await rm(temp, { force: true }).catch(() => {});
  }
}

async function write(root, key, bytes, expected) {
  const { path, actual } = await checkedFile(root, key, expected);
  if (!actual && dirname(path) !== root) throw new RequestError(400, "请在对白目录根路径创建新文件。");
  const destination = actual ?? path;
  await withTemp(destination, bytes, async temp => {
    if (actual) {
      await checkedFile(root, key, expected);
      await rename(temp, destination);
    } else await linkNew(temp, destination);
  });
  return { revision: revision(bytes) };
}

async function assertUnlinked(gameRoot, storyLinks, key) {
  if ((await gameReferences(gameRoot)).has(comparablePath(key))) {
    throw new RequestError(409, "Godot 正在引用这个文件路径。请先调整游戏引用，再改文件名或移入回收站。");
  }
  if ((await storyLinks()).has(comparablePath(key))) {
    throw new RequestError(409, "有剧本正在引用这份对白。请先在剧本中移除引用。");
  }
}

async function update(root, gameRoot, storyLinks, key, change, expected) {
  const { actual, bytes } = await checkedFile(root, key, expected);
  const document = parse(bytes);
  const editingTitle = typeof change?.title === "string";
  const editingCategory = typeof change?.chapter === "string" && typeof change?.scene === "string";
  if (editingTitle === editingCategory) throw new RequestError(400, "请选择重命名或归类。");
  let nextKey = key;
  if (editingTitle) {
    document.title = change.title.trim();
    if (!document.title || document.title.length > 160) throw new RequestError(422, "对白标题需要 1 至 160 个字符。");
    if (change.filename !== undefined) {
      const name = typeof change.filename === "string" ? change.filename.trim() : "";
      if (!name || name.includes("/") || name.length > 180) throw new RequestError(400, "请输入单个有效文件名。");
      const file = name.endsWith(suffix) ? name : name + suffix;
      nextKey = key.slice(0, key.lastIndexOf("/") + 1) + file;
    }
  } else {
    const chapter = change.chapter.trim();
    const scene = change.scene.trim();
    if (scene.length > 120) throw new RequestError(422, "场景名最多 120 个字符。");
    document.catalog = { ...document.catalog, chapter, scene };
  }
  const nextBytes = documentBytes(document);
  if (nextKey === key) return { path: key, document, ...await write(root, key, nextBytes, expected) };
  const destination = requestedPath(root, nextKey);
  await assertUnlinked(gameRoot, storyLinks, key);
  if (comparablePath(nextKey) === comparablePath(key)) {
    throw new RequestError(409, "文件名只改了大小写。可先改成一个不同的名称。");
  }
  await withTemp(actual, nextBytes, async temp => {
    await checkedFile(root, key, expected);
    await linkNew(temp, destination);
    try {
      await rm(actual);
    } catch (error) {
      await rm(destination).catch(() => {});
      throw error;
    }
  });
  return { path: nextKey, document, revision: revision(nextBytes) };
}

async function createChapter(root, input) {
  const name = typeof input?.name === "string" ? input.name.trim() : "";
  if (!name || name.length > 80 || /[\r\n]/.test(name)) throw new RequestError(422, "章节名需要 1 至 80 个字符。");
  const registered = await registeredChapters(root);
  if ((await list(root)).chapters.includes(name)) throw new RequestError(409, "已经有同名章节。");
  const path = chapterFile(root);
  await withTemp(path, encode([...registered, name]), temp => rename(temp, path));
  return { name };
}

async function trashRoot(root, create = false) {
  const path = join(root, ".trash");
  if (create) await mkdir(path).catch(error => {
    if (error.code !== "EEXIST") throw error;
  });
  try {
    if (!(await lstat(path)).isDirectory()) throw new RequestError(409, "回收站目录不可用。");
    return path;
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}

const trashId = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

async function trashItem(root, id) {
  const trash = await trashRoot(root);
  if (!trash || !trashId.test(id)) return null;
  const directory = join(trash, id);
  try {
    if (!(await lstat(directory)).isDirectory()) return null;
    const source = join(directory, "dialogue.json");
    if (!(await lstat(source)).isFile()) return null;
    const entry = await optionalJson(join(directory, "entry.json"), null);
    return entry ? { id, directory, source, entry } : null;
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}

async function listTrash(root) {
  const trash = await trashRoot(root);
  if (!trash) return { entries: [] };
  const entries = [];
  for (const id of await readdir(trash)) {
    const item = await trashItem(root, id);
    if (item) entries.push({ ...item.entry, id });
  }
  return { entries: entries.sort((a, b) => b.deletedAt.localeCompare(a.deletedAt)) };
}

async function moveToTrash(root, gameRoot, storyLinks, key, expected) {
  const { actual, bytes } = await checkedFile(root, key, expected);
  await assertUnlinked(gameRoot, storyLinks, key);
  const id = randomUUID();
  const directory = join(await trashRoot(root, true), id);
  let title = basename(key, suffix);
  try {
    const document = parse(bytes);
    if (typeof document?.title === "string" && document.title.trim()) title = document.title;
  } catch (error) {
    if (error.status !== 422) throw error;
  }
  await mkdir(directory);
  const metadata = join(directory, "entry.json");
  try {
    await writeFile(metadata, encode({ path: key, title, deletedAt: new Date().toISOString() }), { flag: "wx" });
    await checkedFile(root, key, expected);
    await rename(actual, join(directory, "dialogue.json"));
  } catch (error) {
    await rm(metadata, { force: true }).catch(() => {});
    await rmdir(directory).catch(() => {});
    throw error;
  }
  return { id };
}

async function restore(root, id) {
  const item = await trashItem(root, id);
  if (!item) throw new RequestError(404, "找不到回收站中的对白。");
  const path = requestedPath(root, item.entry.path);
  const parent = dirname(path);
  const actualParent = await realpath(parent).catch(error => {
    if (error.code === "ENOENT") throw new RequestError(409, "原目录已不存在，请先恢复原目录。");
    throw error;
  });
  if (comparablePath(actualParent) !== comparablePath(parent)) throw new RequestError(409, "原目录已发生变化。");
  await linkNew(item.source, path);
  try {
    await rm(item.source);
  } catch (error) {
    await rm(path).catch(() => {});
    throw error;
  }
  await rm(join(item.directory, "entry.json"), { force: true }).catch(() => {});
  await rmdir(item.directory).catch(() => {});
  return { path: item.entry.path };
}

function expectRevision(request, create = false) {
  const header = request.headers["if-match"];
  if (create ? header !== undefined : typeof header !== "string" || !/^"[0-9a-f]{64}"$/.test(header)) {
    request.resume();
    throw new RequestError(428, "缺少有效的文件版本，请重新打开文件。");
  }
  return create ? null : header.slice(1, -1);
}

function projectApi(projectDirectory, gameRoot, storyLinks = noStoryLinks) {
  return async function handleProject(request, url, reply) {
    const root = await realpath(projectDirectory);
    const path = url.searchParams.get("path");
    if (url.pathname === "/api/dialogues" && request.method === "GET") {
      reply(200, await locked(root, () => list(root, gameRoot, storyLinks)));
      return;
    }
    if (url.pathname === "/api/dialogues/file" && request.method === "GET") {
      reply(200, await read(root, path));
      return;
    }
    if (url.pathname === "/api/dialogues/trash" && request.method === "GET") {
      reply(200, await locked(root, () => listTrash(root)));
      return;
    }
    if (["PUT", "PATCH", "DELETE", "POST"].includes(request.method) &&
        request.headers.origin !== "http://" + request.headers.host) {
      request.resume();
      throw new RequestError(403, "请从本地对白编辑器操作。");
    }
    if (url.pathname === "/api/dialogues/file" && request.method === "PUT") {
      const create = request.headers["if-none-match"] === "*";
      const expected = expectRevision(request, create);
      requestedPath(root, path);
      const bytes = documentBytes(await requestBody(request));
      reply(create ? 201 : 200, await locked(root, () => write(root, path, bytes, expected)));
      return;
    }
    if (url.pathname === "/api/dialogues/file" && request.method === "PATCH") {
      const expected = expectRevision(request);
      const change = await requestBody(request);
      reply(200, await locked(root, () => update(root, gameRoot, storyLinks, path, change, expected)));
      return;
    }
    if (url.pathname === "/api/dialogues/file" && request.method === "DELETE") {
      const expected = expectRevision(request);
      reply(200, await locked(root, () => moveToTrash(root, gameRoot, storyLinks, path, expected)));
      return;
    }
    if (url.pathname === "/api/dialogues/chapters" && request.method === "POST") {
      const input = await requestBody(request);
      reply(201, await locked(root, () => createChapter(root, input)));
      return;
    }
    if (url.pathname === "/api/dialogues/trash/restore" && request.method === "POST") {
      reply(200, await locked(root, () => restore(root, url.searchParams.get("id"))));
      return;
    }
    throw new RequestError(404, "找不到这个项目接口。");
  };
}

module.exports = { projectApi, RequestError, comparablePath, encode, parse, revision, filesIn, requestBody, locked, withTemp, linkNew, expectRevision };
