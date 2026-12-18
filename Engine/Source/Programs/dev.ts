// File changes rebuild the editor in a process of its own (Engine/Source/Programs/editor-bundle.ts). The HTTP
// listener keeps serving the last complete bundle while Bend checks the project and Bun builds
// its replacement.
//
// It also writes what the editor saves: the editor POSTs a project's saved places to /save on
// the port Engine/Source/Editor/workspace/wire.bend names (that file says what every request and answer looks
// like), and this file writes them where Bend says (Engine/Source/Runtime/Engine/Scene/save.bend's file), for a
// project PROJECT.bend knows. A browser page cannot write
// a file in every browser (MDN: showSaveFilePicker is Chromium only), so the dev server does.
//
// For the Project window (Engine/Source/Editor/project/), it also makes a folder inside a project
// (POST /folder) and answers with the project's files again, reads a project's text file for the
// Inspector (POST /read), and writes the files of a scene, script or shader the editor created
// (POST /create). Delete (POST /delete) removes one project file from disk and refreshes the
// project's registry. All of them refuse a path that leaves the project's folder.
//
// For the script editor (Engine/Source/Editor/code/): it checks a script's text as it is being typed, with
// Bend's checker (POST /check, Engine/Source/Programs/script/check.ts; it answers the first problem as wire.bend
// writes it, or nothing), and writes a script's text (POST /write: only a script that is there already). Writing
// it changes the project's code, so the editor rebuilds and the registry checks it again: one
// that does not compile is left out and listed in its problems() (Engine/Source/Runtime/Scripting/problem.bend).
//
// Limits now:
// - File operations and checking a script work only under `bun run dev`.
// - Delete checks direct imports and the main scene. It does not rewrite references.
// - A check holds this server for about a second; the page asks for one at a time.
// - External source changes require a browser refresh after the new bundle is ready.

import { Glob } from "bun";
import { existsSync, lstatSync, mkdirSync, readdirSync, readFileSync, realpathSync, rmSync, statSync, unlinkSync, watch, writeFileSync } from "node:fs";
import { listProject } from "./project/files.js";
import { checkScript } from "./script/check.ts";
import { dirname, join, normalize, relative, resolve, sep } from "node:path";
import { codeFiles, imports, rules, ROOT } from "./layers";
import type { EditorBuild, EditorFile } from "./editor-bundle";

const PORT = "3100";

// Study-only characters' pages (refs/*/index.html), served beside the
// engine's page when they exist. refs/ is never built.
const REFERENCE_PAGES = existsSync("refs")
  ? readdirSync("refs").map((d) => `refs/${d}/index.html`).filter((p) => existsSync(p))
  : [];

let current = new Map<string, EditorFile>();
let previous = new Map<string, EditorFile>();
let queue = Promise.resolve();
let timer: Timer | undefined;

Bun.serve({
  hostname: "127.0.0.1",
  port: Number(PORT),
  fetch(req) {
    const path = new URL(req.url).pathname;
    const page = path === "/" || path === "/index.html" ? "/Engine/Source/Editor/index.html" : path;
    const file = current.get(page) ?? current.get(page.replace(/\/$/, "") + "/index.html") ?? previous.get(page);
    if (!file) {
      return current.size ? new Response("Not found", { status: 404 }) : new Response("The editor is building.", { status: 503 });
    }
    const headers = { "Content-Type": file.type, "Content-Length": String(file.body.byteLength), "Cache-Control": "no-cache" };
    return new Response(req.method === "HEAD" ? null : file.body, { headers });
  },
});

// One build of the editor, in a process of its own (Engine/Source/Programs/editor-bundle.ts says why), which
// answers where it wrote the files.
function buildEditor(): Promise<EditorFile[]> {
  return new Promise((done, failed) => {
    let answered = false;
    Bun.spawn(["bun", join(ROOT, "Engine", "Source", "Programs", "editor-bundle.ts"), "Engine/Source/Editor/index.html", ...REFERENCE_PAGES], {
      cwd: ROOT,
      stdout: "inherit",
      stderr: "inherit",
      ipc(build: EditorBuild) {
        answered = true;
        if ("error" in build) { failed(new Error(build.error)); return; }
        try {
          done(build.files.map(({ path, type, name }) => ({ path, type, body: new Uint8Array(readFileSync(join(build.dir, name))).buffer as ArrayBuffer })));
        } catch (error) {
          failed(error as Error);
        } finally {
          rmSync(build.dir, { recursive: true, force: true });
        }
      },
      onExit(_, code) { if (!answered) failed(new Error(`The editor's build ended without an answer (${code}).`)); },
    });
  });
}

function refreshEditor(reason: string) {
  clearTimeout(timer);
  const build = queue.then(async () => {
    console.log(`\nBuilding the editor (${reason})`);
    const files = await buildEditor();
    previous = current;
    current = new Map(files.map((file) => [file.path, file]));
    console.log(`Editor ready at http://localhost:${PORT}/`);
  });
  queue = build.catch((error) => console.error(error));
  return build;
}

// An editor write schedules its own rebuild. The watcher skips that exact version of the
// file even when checking and rebuilding take longer than a polling interval.
const written = new Map<string, string>();
function version(file: string) {
  const stat = statSync(file, { throwIfNoEntry: false });
  return stat ? `${stat.mtimeMs}:${stat.ctimeMs}:${stat.size}` : "";
}

function editorWrite(file: string, contents: string) {
  writeFileSync(file, contents);
  written.set(resolve(file), version(file));
}

// What the build writes (watching it would rebuild forever), and the script checker's drafts
// (Engine/Source/Programs/script/check.ts: hidden .checking-* folders), which are not the project's.
function ignored(path: string) {
  return path.endsWith("catalog_generated.bend") || path.endsWith("files_generated.bend") || path.endsWith("project_generated.bend") || path.endsWith("messages_generated.bend")
    || path.split("/").some((part) => part.startsWith(".checking"));
}

function changedOnDisk(file: string) {
  const path = resolve(file);
  if (written.has(path) && written.get(path) === version(path)) return;
  written.delete(path);
  clearTimeout(timer);
  timer = setTimeout(() => { void refreshEditor(file); }, 150);
}

if (process.env.WSL_DISTRO_NAME && /^\/mnt\/[a-z](?:\/|$)/i.test(process.cwd())) {
  // Edits made by Windows programs on a mounted drive bypass Linux file events.
  const sources = [
    "*.bend", "Engine/Source/Runtime/**/*.{bend,js}",
    "Engine/Source/Editor/**/*.{bend,js,css,html}", "Engine/Source/Runtime/Platform/Web/**/*.js", "Projects/**/*.bend", "Projects/*/shaders/**/*",
    "Engine/Content/Mannequin/**/*.bend", "Engine/Content/Library/**/*.bend",
    ...(existsSync("refs") ? ["refs/**/*.{bend,js,html,css}"] : []),
  ].map((pattern) => new Glob(pattern));
  function snapshot() {
    try {
      const files = new Map<string, string>();
      // Skip hidden directories before traversal. Bend removes its .checking drafts during builds.
      for (const glob of sources) {
        for (const file of glob.scanSync({ dot: false })) {
          if (file.split("/").includes("node_modules") || ignored(file)) continue;
          const stamp = version(file);
          if (stamp) files.set(file, stamp);
        }
      }
      return files;
    } catch (error) {
      const code = (error as NodeJS.ErrnoException).code;
      if (code !== "ENOENT" && code !== "ENOTDIR") console.error(error);
      // A directory disappeared mid-scan. Keep the last complete snapshot and retry next tick.
      return null;
    }
  }
  let previous = snapshot();
  setInterval(() => {
    const next = snapshot();
    if (!next) return;
    if (previous) {
      for (const file of new Set([...previous.keys(), ...next.keys()])) {
        if (previous.get(file) !== next.get(file)) changedOnDisk(file);
      }
    }
    previous = next;
  }, 1000);
} else {
  for (const dir of [".", "Engine/Source/Runtime", "Projects", "Engine/Content/Mannequin", "Engine/Content/Library", "Engine/Source/Editor", "Engine/Source/Runtime/Platform/Web", ...(existsSync("refs") ? ["refs"] : [])]) {
    watch(dir, { recursive: dir !== "." }, (_, file) => {
      if (!file) return;
      const path = file.replaceAll("\\", "/");
      if (ignored(path)) return;
      if ((dir === "Projects" && /^[^/]+\/shaders(?:\/|$)/.test(path))
        || (/\.(bend|js|css|html)$/.test(path) && !path.includes("node_modules"))) changedOnDisk(dir === "." ? path : join(dir, path));
    });
  }
}

// The editor's Save (Engine/Source/Editor/app.js): a project's folder and the text Bend wrote for it.
// The initial build generates the registries before the API imports PROJECT.bend.
await refreshEditor("startup").catch(() => {});
await rules();   // loads Bend's plugin, so the .bend files below can be imported
const Project = (await import(join(ROOT, "PROJECT.bend"))).default;
const Save = (await import(join(ROOT, "Engine/Source/Runtime/Engine/Scene/save.bend"))).default;
// The port, and how a check's answer is written, are the editor's to say (wire.bend).
const Wire = (await import(join(ROOT, "Engine/Source/Editor/workspace/wire.bend"))).default;
const SAVE_PORT = Wire.port();
const cors = { "Access-Control-Allow-Origin": `http://localhost:${PORT}`, "Access-Control-Allow-Methods": "POST", "Access-Control-Allow-Headers": "Content-Type" };
// A path inside a project's folder, or null when it would leave it.
function inside(folder: string, path: unknown) {
  if (typeof path !== "string") return null;
  const base = resolve(ROOT, "Projects", folder);
  const full = resolve(base, normalize(path));
  return full === base || full.startsWith(base + sep) ? full : null;
}
const known = (folder: unknown) => typeof folder === "string" && Project.folder(Project.preview(folder)) === folder;
// The text files the Inspector shows (Bend modules, shaders and their settings).
const TEXT = /\.(bend|glsl|hlsl|wgsl|shader|frag|vert|fs|vs|ps|json|txt|md)$/;

Bun.serve({
  port: SAVE_PORT,
  async fetch(req, server) {
    if (req.method === "OPTIONS") return new Response(null, { headers: cors });
    const route = new URL(req.url).pathname;
    if (req.method !== "POST" || !["/save", "/folder", "/read", "/create", "/check", "/write", "/delete"].includes(route)) return new Response("not found", { status: 404, headers: cors });
    server.timeout(req, 0);
    if (route === "/delete" && req.headers.get("Origin") !== cors["Access-Control-Allow-Origin"]) {
      return new Response("Delete must originate in the local editor.", { status: 403, headers: cors });
    }
    const body = await req.json();
    const { folder } = body;
    // Only a project PROJECT.bend knows by that folder: an unknown one opens the default project.
    if (!known(folder)) return new Response("unknown project", { status: 400, headers: cors });
    if (route === "/folder") {
      const full = inside(folder, body.path);
      if (!full) return new Response("outside the project", { status: 400, headers: cors });
      mkdirSync(full, { recursive: true });
      console.log(`made Projects/${folder}/${body.path}/`);
      return new Response(listProject(folder).join("\n"), { headers: cors });
    }
    if (route === "/read") {
      const full = inside(folder, body.path);
      if (!full || !TEXT.test(full)) return new Response("not a text file of the project", { status: 400, headers: cors });
      return new Response(readFileSync(full, "utf8"), { headers: cors });
    }
    // Create: the files Bend wrote (Engine/Source/Editor/project/templates.bend), none of which may be there yet.
    // Publish the updated project before the browser opens the new file.
    if (route === "/create") {
      const files = Array.isArray(body.files) ? body.files : [];
      const fulls = files.map((f: any) => typeof f?.text === "string" ? inside(folder, f.path) : null);
      if (!files.length || fulls.some((f: string | null) => !f)) return new Response("outside the project", { status: 400, headers: cors });
      if (fulls.some((f: string) => existsSync(f))) return new Response("a file with that name is there already", { status: 409, headers: cors });
      files.forEach((f: any, i: number) => { mkdirSync(dirname(fulls[i]!), { recursive: true }); editorWrite(fulls[i]!, f.text); console.log(`created Projects/${folder}/${f.path}`); });
      await refreshEditor(`Projects/${folder}/${files[0].path}`);
      return new Response("created", { headers: cors });
    }
    if (route === "/delete") {
      const { path } = body;
      const full = inside(folder, path);
      if (!full || typeof path !== "string" || path.split("/").some((part: string) => !part || part.startsWith("."))
        || path.endsWith("_generated.bend")) {
        return new Response("Select a file in the project.", { status: 400, headers: cors });
      }
      try {
        const entry = lstatSync(full, { throwIfNoEntry: false });
        if (!entry) return new Response("The file is already gone.", { status: 404, headers: cors });
        const projectPath = `Projects/${folder}/${path}`;
        if (!entry.isFile() || relative(realpathSync(ROOT), realpathSync(full)).split(sep).join("/") !== projectPath) {
          return new Response("Select a regular file in the project.", { status: 400, headers: cors });
        }
        if (path === `scenes/${Project.main(Project.preview(folder))}.bend`) {
          return new Response("The project's main scene is required.", { status: 409, headers: cors });
        }
        const importer = codeFiles().find((file) => !file.endsWith("_generated.bend") && !ignored(file.split(sep).join("/"))
          && resolve(ROOT, file) !== full && imports(file).some((input) => resolve(ROOT, input) === full));
        if (importer) return new Response(`Remove the import in ${importer} first.`, { status: 409, headers: cors });
        unlinkSync(full);
        written.set(full, "");
      } catch (error) {
        console.error(error);
        return new Response("Could not delete the file.", { status: 500, headers: cors });
      }
      console.log(`deleted Projects/${folder}/${path}`);
      try {
        await refreshEditor(`Projects/${folder}/${path}`);
      } catch (error) {
        console.error(error);
        return new Response("The file was deleted, but the project could not be reloaded.", { status: 503, headers: cors });
      }
      return new Response(path, { headers: cors });
    }
    // A script (scripts/<Name>.bend) or a system (systems/<Name>.bend) of the project, and its text.
    const script = typeof body.path === "string" ? /^(scripts|systems)\/([A-Za-z][A-Za-z0-9_]*)\.bend$/.exec(body.path) : null;
    if (route === "/check" || route === "/write") {
      if (!script || typeof body.text !== "string") return new Response("not a script of the project", { status: 400, headers: cors });
      if (route === "/check") {
        const p = await checkScript(folder, script[2]!, body.text, script[1] as "scripts" | "systems");
        return new Response(p ? Wire.problem(p.kind, p.line, p.col, p.len, p.text, p.where) : "", { headers: cors });
      }
      // The registry checks the saved script before the refreshed editor is published.
      const full = join(ROOT, "Projects", folder, body.path);
      if (!existsSync(full)) return new Response("no such script", { status: 404, headers: cors });
      editorWrite(full, body.text);
      console.log(`wrote Projects/${folder}/${body.path}`);
      await refreshEditor(`Projects/${folder}/${body.path}`);
      return new Response(`Projects/${folder}/${body.path}`, { headers: cors });
    }
    // Save: the scene's saved file, beside it (Engine/Source/Runtime/Engine/Scene/save.bend's file).
    const { scene, text } = body;
    if (typeof text !== "string" || typeof scene !== "string" || !/^[A-Za-z][A-Za-z0-9_]*$/.test(scene)
      || !existsSync(join(ROOT, "Projects", folder, "scenes", `${scene}.bend`)))
      return new Response("no such scene", { status: 400, headers: cors });
    const path = Save.file(folder, scene);
    const full = join(ROOT, path);
    const changed = !existsSync(full) || readFileSync(full, "utf8") !== text;
    // A scene saved for the first time has no folder for its saved file yet.
    if (changed) { mkdirSync(dirname(full), { recursive: true }); editorWrite(full, text); }
    console.log(`saved ${path}`);
    if (changed) await refreshEditor(path);
    return new Response(path, { headers: cors });
  },
});
