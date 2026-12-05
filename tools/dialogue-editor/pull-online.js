const { execFileSync } = require("node:child_process");
const { mkdir, lstat, readFile, rename, unlink } = require("node:fs/promises");
const { homedir } = require("node:os");
const { dirname, join } = require("node:path");
const { isContentPath, MAX_SNAPSHOT_BYTES } = require("./online-content.js");
const { parse, revision, withTemp } = require("./project-api.js");

const root = join(__dirname, "../..");
const defaultConfig = join(process.env.LOCALAPPDATA ?? homedir(), "Timewatch", "pull.json");
const configPath = process.env.TIMEWATCH_PULL_CONFIG ?? defaultConfig;
const checkOnly = process.argv.includes("--check");

async function maybeStat(path) {
  try {
    return await lstat(path);
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
    return null;
  }
}

async function localContent(key) {
  let parent = root;
  for (const part of key.split("/").slice(0, -1)) {
    parent = join(parent, part);
    const entry = await maybeStat(parent);
    if (entry && !entry.isDirectory()) throw new Error("文案目录不是普通目录 · " + key);
  }
  const path = join(root, key);
  const entry = await maybeStat(path);
  if (!entry) return { path, hash: null };
  if (!entry.isFile()) throw new Error("文案文件不是普通文件 · " + key);
  return { path, hash: revision(await readFile(path)) };
}

async function getSnapshot(auth, origin) {
  const header = Buffer.from(auth.user + ":" + auth.password).toString("base64");
  const response = await fetch(new URL("/api/online/snapshot", origin), {
    headers: { Authorization: "Basic " + header },
    redirect: "error",
    signal: AbortSignal.timeout(45_000)
  });
  if (!response.ok) throw new Error("无法拉取在线文案 · HTTP " + response.status);
  const data = await response.json();
  if (data?.version !== 1 || !data.files || typeof data.files !== "object" || Array.isArray(data.files)) {
    throw new Error("服务器返回了无法识别的文案快照。");
  }
  const changes = new Map();
  const insensitivePaths = new Set();
  let size = 0;
  for (const [key, encoded] of Object.entries(data.files)) {
    const normalized = key.toLowerCase();
    if (!isContentPath(key) || insensitivePaths.has(normalized) || typeof encoded !== "string") {
      throw new Error("文案快照包含无效或重复路径。");
    }
    insensitivePaths.add(normalized);
    const content = Buffer.from(encoded, "base64");
    if (content.toString("base64") !== encoded) throw new Error("文案文件损坏 · " + key);
    size += content.length;
    if (size > MAX_SNAPSHOT_BYTES) throw new Error("在线文案快照超过大小限制。");
    parse(content);
    changes.set(key, { content, hash: revision(content) });
  }
  return changes;
}

async function main() {
  if (!(await maybeStat(configPath))?.isFile()) throw new Error("找不到拉取凭据 · " + configPath);
  const auth = parse(await readFile(configPath));
  const origin = new URL(auth.origin);
  if (origin.protocol !== "https:" || origin.origin !== auth.origin ||
      typeof auth.user !== "string" || !auth.user || typeof auth.password !== "string" || !auth.password) {
    throw new Error("拉取凭据缺少 HTTPS 地址或账号密码。");
  }
  const gitDir = execFileSync("git", ["rev-parse", "--absolute-git-dir"], { cwd: root, encoding: "utf8" }).trim();
  const statePath = join(gitDir, "timewatch-online-" + revision(Buffer.from(origin.origin)).slice(0, 12) + ".json");
  const previous = (await maybeStat(statePath))?.isFile() ? parse(await readFile(statePath)) : {};
  const remote = await getSnapshot(auth, origin);
  const jobs = [];
  const conflicts = [];
  for (const key of new Set([...remote.keys(), ...Object.keys(previous)])) {
    if (!isContentPath(key)) throw new Error("本地同步记录包含无效路径。");
    const before = previous[key] ?? null;
    const next = remote.get(key);
    const current = next?.hash ?? null;
    if (current === before) continue;
    const local = await localContent(key);
    if (local.hash === current) continue;
    if (local.hash !== before) conflicts.push(key);
    else jobs.push({ ...local, key, content: next?.content });
  }
  if (conflicts.length) {
    throw new Error("这些文件同时在本地和服务器有改动，请先合并。此次拉取尚未写入任何内容。\n" + conflicts.join("\n"));
  }
  for (const job of jobs) {
    console.log((job.content ? "更新 " : "移除 ") + job.key);
    if (checkOnly) continue;
    if (job.content) {
      await mkdir(dirname(job.path), { recursive: true });
      await withTemp(job.path, job.content, temp => rename(temp, job.path));
    } else {
      await unlink(job.path);
    }
  }
  if (!checkOnly) {
    const hashes = Object.fromEntries([...remote].map(([key, record]) => [key, record.hash]));
    await withTemp(statePath, JSON.stringify(hashes), temp => rename(temp, statePath));
  }
  console.log((checkOnly ? "待同步 " : "已同步 ") + jobs.length + " 个文件。");
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
