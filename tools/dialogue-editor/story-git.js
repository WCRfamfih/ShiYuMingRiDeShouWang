const { execFile } = require("node:child_process");
const { realpath } = require("node:fs/promises");
const { promisify } = require("node:util");
const { RequestError, comparablePath } = require("./project-api.js");

const exec = promisify(execFile);
const areas = ["data/story", "data/dialogue"];

async function git(root, args) {
  const { stdout } = await exec("git", args, {
    cwd: root, timeout: 120000, windowsHide: true, maxBuffer: 2 * 1024 * 1024,
    env: { ...process.env, GIT_TERMINAL_PROMPT: "0", GIT_EDITOR: "true", GIT_MERGE_AUTOEDIT: "no" }
  });
  return stdout.trimEnd();
}

async function optional(root, args) {
  try {
    return await git(root, args);
  } catch (error) {
    if (typeof error.code !== "number") throw error;
    return "";
  }
}

async function branchState(root) {
  const top = await optional(root, ["rev-parse", "--show-toplevel"]);
  if (!top || comparablePath(await realpath(top)) !== comparablePath(root)) {
    return { available: false };
  }
  const branch = await optional(root, ["symbolic-ref", "--quiet", "--short", "HEAD"]);
  const reference = branch && await git(root, ["for-each-ref", "--format=%(upstream:remotename)%00%(upstream:remoteref)%00%(upstream)", "refs/heads/" + branch]);
  const [name, ref, trackingRef] = reference ? reference.split("\0") : [];
  const remotes = (await git(root, ["remote"])).split("\n");
  const remote = remotes.includes(name) ? name : remotes.includes("origin") ? "origin" : "";
  const target = remote && branch ? (ref?.startsWith("refs/heads/") ? ref : "refs/heads/" + branch) : "";
  const differences = trackingRef && await optional(root, ["rev-list", "--left-right", "--count", "HEAD..." + trackingRef]);
  const [ahead, behind] = differences ? differences.split(/\s+/).map(Number) : [null, null];
  const [changes, conflicts, merge] = await Promise.all([
    git(root, ["-c", "core.quotepath=false", "status", "--porcelain", "--untracked-files=all", "--", ...areas]),
    git(root, ["-c", "core.quotepath=false", "diff", "--name-only", "--diff-filter=U"]),
    optional(root, ["rev-parse", "--verify", "MERGE_HEAD"])
  ]);
  return {
    available: true, branch, remote, target, ahead, behind, merging: Boolean(merge),
    changes: changes ? changes.split("\n") : [], conflicts: conflicts ? conflicts.split("\n") : []
  };
}

async function storyGitStatus(root) {
  try {
    return await branchState(root);
  } catch {
    return { available: false };
  }
}

async function commit(root, input) {
  const message = typeof input.message === "string" ? input.message.trim() : "";
  if (!message || message.length > 160 || /[\r\n]/.test(message)) throw new RequestError(422, "请输入一行提交说明。");
  const changes = await Promise.all(areas.map(path => git(root, ["status", "--porcelain", "--", path])));
  const targets = areas.filter((_, index) => changes[index]);
  if (!targets.length) throw new RequestError(409, "没有可提交的剧本、资产目录或对白改动。");
  await git(root, ["add", "-A", "--", ...targets]);
  await git(root, ["commit", "--only", "-m", message, "--", ...targets]);
  const id = await git(root, ["rev-parse", "--short", "HEAD"]);
  return "本地提交已创建 · " + id;
}

async function storyGitAction(root, input) {
  const action = input?.action;
  if (!["commit", "pull", "merge", "push"].includes(action)) throw new RequestError(400, "请选择有效的 Git 操作。");
  const state = await storyGitStatus(root);
  if (!state.available || !state.branch) throw new RequestError(409, "请在 Git 仓库的本地分支上操作。");
  if (state.merging || state.conflicts.length) throw new RequestError(409, "仓库正在合并。请先在 Git 中处理冲突并完成合并。");
  if (action !== "commit" && !state.target) throw new RequestError(409, "当前分支还没有配置远端。");
  let message;
  try {
    if (action === "commit") {
      message = await commit(root, input);
    } else if (action === "push") {
      await git(root, ["push", "--set-upstream", "--", state.remote, "HEAD:" + state.target]);
      message = "已推送到远端。";
    } else {
      await git(root, ["fetch", "--no-tags", "--", state.remote, state.target]);
      const received = await git(root, ["rev-parse", "--verify", "FETCH_HEAD"]);
      const flags = action === "pull" ? ["--ff-only"] : ["--no-edit"];
      await git(root, ["merge", "--no-autostash", ...flags, "--", received]);
      message = action === "pull" ? "已拉取远端更新。" : "已合并远端更新。";
    }
  } catch (error) {
    if (error instanceof RequestError) throw error;
    const next = await storyGitStatus(root);
    if (next.conflicts?.length) throw new RequestError(409, "合并产生冲突，需在 Git 中完成处理。");
    const detail = error.stderr ?? "";
    if (/not possible to fast-forward|非快进|non-fast-forward|fetch first/i.test(detail)) {
      throw new RequestError(409, "本地与远端已有不同提交。请先拉取或合并远端，再推送。");
    }
    if (/would be overwritten|untracked working tree|local changes/i.test(detail)) {
      throw new RequestError(409, "本地文件与更新冲突。请先提交或处理这些改动。");
    }
    if (/Author identity unknown|unable to auto-detect email/i.test(detail)) {
      throw new RequestError(409, "Git 还没有设置提交者姓名和邮箱。");
    }
    if (/Permission denied|Authentication failed|Host key verification failed/i.test(detail)) {
      throw new RequestError(409, "远端连接鉴权失败，请检查本机 Git 凭据。");
    }
    throw new RequestError(409, "Git 操作失败。请检查仓库状态、远端连接或访问权限。");
  }
  return { message, git: await storyGitStatus(root) };
}

module.exports = { storyGitStatus, storyGitAction };
