const { execFile } = require("node:child_process");
const { createHash } = require("node:crypto");
const { readFile } = require("node:fs/promises");
const { createServer, get } = require("node:http");
const { join } = require("node:path");
const { projectApi } = require("./project-api.js");
const { storyApi, storyReferences } = require("./story-api.js");
const { snapshot } = require("./online-content.js");

const host = "127.0.0.1";
const port = Number(process.env.DIALOGUE_EDITOR_PORT ?? 4280);
const openRequested = process.argv.includes("--open");
const instance = createHash("sha256").update(__dirname).digest("hex").slice(0, 16);
const assets = new Map([
  ["/", ["story.html", "text/html"]],
  ["/index.html", ["story.html", "text/html"]],
  ["/dialogue-files.html", ["index.html", "text/html"]],
  ["/editor.css", ["editor.css", "text/css"]],
  ["/model.js", ["model.js", "text/javascript"]],
  ["/graph.js", ["graph.js", "text/javascript"]],
  ["/workspace.js", ["workspace.js", "text/javascript"]],
  ["/editor.js", ["editor.js", "text/javascript"]],
  ["/story.html", ["story.html", "text/html"]],
  ["/story.css", ["story.css", "text/css"]],
  ["/story.js", ["story.js", "text/javascript"]],
  ["/story-model.js", ["story-model.js", "text/javascript"]],
  ["/blueprint-model.js", ["blueprint-model.js", "text/javascript"]],
  ["/blueprint-canvas.js", ["blueprint-canvas.js", "text/javascript"]],
  ["/blueprint-canvas.css", ["blueprint-canvas.css", "text/css"]],
  ["/blueprint-properties.js", ["blueprint-properties.js", "text/javascript"]],
  ["/blueprint-legacy.js", ["blueprint-legacy.js", "text/javascript"]],
  ["/story-preview.js", ["story-preview.js", "text/javascript"]]
]);

if (!Number.isInteger(port) || port < 1024 || port > 65535) {
  console.error("DIALOGUE_EDITOR_PORT must be an integer between 1024 and 65535.");
  process.exit(1);
}

const origin = "http://" + host + ":" + port;
const publicOrigin = process.env.DIALOGUE_EDITOR_PUBLIC_ORIGIN;
if (publicOrigin && (!publicOrigin.startsWith("https://") || new URL(publicOrigin).origin !== publicOrigin)) {
  throw new Error("DIALOGUE_EDITOR_PUBLIC_ORIGIN must be an HTTPS origin without a trailing slash.");
}
const hosts = publicOrigin ? new Set([new URL(publicOrigin).host]) : new Set([host + ":" + port, "localhost:" + port]);
const projectRoot = join(__dirname, "../..");
const dialogueRoot = join(projectRoot, "data/dialogue");
const handleProject = projectApi(dialogueRoot, projectRoot, () => storyReferences(projectRoot));
const handleStory = storyApi(projectRoot, dialogueRoot);

function reply(request, response, status, type, data) {
  response.writeHead(status, {
    "Content-Type": type + "; charset=utf-8",
    "Content-Length": Buffer.byteLength(data),
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff"
  });
  response.end(request.method === "HEAD" ? undefined : data);
}

const server = createServer(async (request, response) => {
  if (!hosts.has(request.headers.host)) {
    reply(request, response, 403, "text/plain", "Loopback address required");
    return;
  }
  const path = request.url.split("?", 1)[0];
  if (path.startsWith("/api/")) {
    const json = (status, value) => reply(request, response, status, "application/json", JSON.stringify(value));
    try {
      const url = new URL(request.url, publicOrigin ?? origin);
      if (path === "/api/editor-mode" && request.method === "GET") return json(200, { online: Boolean(publicOrigin) });
      if (publicOrigin && path === "/api/story/git") return json(404, { error: "在线工作区使用只读拉取接口。" });
      if (publicOrigin && path === "/api/online/snapshot") {
        if (request.method !== "GET") return json(405, { error: "此接口只用于拉取。" });
        return json(200, await snapshot(projectRoot, dialogueRoot));
      }
      request.editorOrigin = publicOrigin ?? "http://" + request.headers.host;
      if (path === "/api/story" || path.startsWith("/api/story/")) await handleStory(request, url, json, response);
      else await handleProject(request, url, json);
    } catch (error) {
      if (!error.status) console.error(error);
      json(error.status ?? 500, { error: error.status ? error.message : "项目目录暂时无法访问。" });
    }
    return;
  }
  if (request.method !== "GET" && request.method !== "HEAD") {
    response.setHeader("Allow", "GET, HEAD");
    reply(request, response, 405, "text/plain", "Method not allowed");
    return;
  }
  if (path === "/health") {
    response.setHeader("X-Dialogue-Editor-Instance", instance);
    reply(request, response, 200, "text/plain", "OK");
    return;
  }
  const asset = assets.get(path);
  if (!asset) {
    reply(request, response, 404, "text/plain", "Not found");
    return;
  }
  const [name, type] = asset;
  try {
    const bytes = await readFile(join(__dirname, name));
    reply(request, response, 200, type, bytes);
  } catch (error) {
    console.error("Could not read " + name + ": " + error.message);
    reply(request, response, 500, "text/plain", "Editor asset unavailable");
  }
});

function openBrowser() {
  if (process.platform !== "win32") return;
  execFile("rundll32.exe", ["url.dll,FileProtocolHandler", origin], { windowsHide: true }, error => {
    if (error) console.log("Open this address in a browser: " + origin);
  });
}

function sameEditorIsRunning() {
  return new Promise(resolve => {
    const probe = get(origin + "/health", { timeout: 1000 }, response => {
      response.resume();
      resolve(response.statusCode === 200 && response.headers["x-dialogue-editor-instance"] === instance);
    });
    probe.on("timeout", () => probe.destroy());
    probe.on("error", () => resolve(false));
  });
}

server.on("error", async error => {
  if (error.code === "EADDRINUSE" && openRequested && await sameEditorIsRunning()) {
    console.log("Dialogue editor is already running at " + origin);
    openBrowser();
    return;
  }
  if (error.code === "EADDRINUSE") {
    console.error("Port " + port + " is busy. Set DIALOGUE_EDITOR_PORT to a free port, or open the running editor.");
  } else {
    console.error(error.message);
  }
  process.exitCode = 1;
});

server.listen(port, host, () => {
  console.log("Dialogue editor: " + origin);
  if (openRequested) openBrowser();
});
