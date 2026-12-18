// export's hands for the web: it measures, generates, bundles, hashes and writes. Every decision
// (what a game takes, the text of each generated file, what each built file is, whether the
// build ships, the manifest, the serve headers) is Engine/Source/Programs/Export/files.bend's, through the Bend loader
// of ../bend (the engine's Bend, see Engine/Docs/not-in-bend.txt).
//
// Limits now:
// - Bundling is Bun.build on the generated page with ../bend's loader, as `bend <page> -o <dir>`
//   does, plus the names files.bend gives (_/ and a/). A page with an inline module script is
//   not supported: the generated page has none.
// - `bun run check` runs in full before every build (about 40 s): nothing ships unchecked.
// - The build writes into a stage folder and renames it into place; a crash leaves the stage
//   behind (.export/web/<game>.stage-*), never a half-written game.

import { existsSync, mkdirSync, readdirSync, renameSync, rmSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { closure, imports } from "../layers";

export const ROOT = join(import.meta.dir, "..", "..", "..", "..");
const BEND = join(ROOT, "..", "bend");

// Bend modules load through ../bend's plugin, as Engine/Source/Programs/test.ts does.
async function loader() {
  return (await import(join(BEND, "bend2", "main.ts"))).default;
}

async function files() {
  Bun.plugin(await loader());
  // PROJECT.bend imports each project's registry, which is generated (Engine/Source/Programs/project/registry.js).
  // A script that does not compile stops the export: a game is never built without one.
  const { writeRegistries, said } = await import("../project/registry.js");
  const { problems } = await writeRegistries(join(ROOT, "Projects"));
  if (problems.length) throw new Error(`a script does not compile, so the game is not exported:\n${problems.map(said).join("\n")}`);
  return (await import("./files.bend")).default;
}

type Bend = Awaited<ReturnType<typeof files>>;

const list = (l: { $: string; head?: any; tail?: any }) => {
  const out: any[] = [];
  for (let x = l; x.$ === "Con"; x = x.tail) out.push(x.head);
  return out;
};

const sha256 = (b: Uint8Array | string) => new Bun.CryptoHasher("sha256").update(b).digest("hex");

async function sh(cmd: string[], cwd = ROOT) {
  const p = Bun.spawn(cmd, { cwd, stdout: "pipe", stderr: "pipe" });
  const [out, err] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  return { code: await p.exited, out, err };
}

// What the build machine has: the Bend version ../bend is at, whether its loader has the module
// tree shaking, and the shader tools.
async function toolchain(F: Bend) {
  const tag = (await sh(["git", "-C", BEND, "describe", "--tags", "--abbrev=0"])).out.trim().replace(/^v/, "");
  const comp = existsSync(join(BEND, "bend2", "comp.ts")) ? await Bun.file(join(BEND, "bend2", "comp.ts")).text() : "";
  const treeshake = comp.includes('&& !k.includes(":");');
  return F.tools(tag || "unknown", treeshake, Bun.which("dxc") !== null, Bun.which("spirv-cross") !== null);
}

function walk(dir: string, base = dir): string[] {
  return readdirSync(dir).flatMap((n) => {
    const p = join(dir, n);
    return statSync(p).isDirectory() ? walk(p, base) : [relative(base, p)];
  }).sort();
}

export async function exportWeb(slug: string, say = console.log, scene = ""): Promise<{ ok: boolean; folder?: string; build?: string }> {
  const F = await files();
  if (!F.known(slug)) {
    say(`no game named "${slug}": the games are PROJECT.bend's projects (water, character, mannequin, animation)`);
    return { ok: false };
  }
  if (scene && F.scene_name(slug, scene) !== scene) {
    say(`no scene named "${scene}" in "${slug}"`);
    return { ok: false };
  }

  say("checking (bun run check)...");
  const checks = (await sh(["bun", "run", "check"])).code === 0;
  const tools = await toolchain(F);

  // Generated sources, all text from Bend.
  const gen = join(ROOT, F.gen_dir(slug));
  rmSync(gen, { recursive: true, force: true });
  mkdirSync(gen, { recursive: true });
  await Bun.write(join(gen, "game.bend"), F.scene_module(slug, scene));
  await Bun.write(join(gen, "entry.js"), F.scene_entry(slug, scene));
  await Bun.write(join(gen, "index.html"), F.index_html(slug));
  await sh(["bun", "Engine/Source/Programs/shaders/catalog.js"]);
  const catalog = await Bun.file(join(ROOT, "Engine", "Source", "Editor", "shaders", "catalog.generated.json")).json().catch(() => ({}));
  const wanted = new Set(list(F.scene_shaders(slug, scene)));
  const mine = catalog[F.shader_folder(slug)] ?? { assets: [], diagnostics: [] };
  await Bun.write(join(gen, "shaders.json"), JSON.stringify({
    assets: (mine.assets ?? []).filter((a: any) => wanted.has(a.id)),
    diagnostics: (mine.diagnostics ?? []).filter((d: any) => wanted.has(d.id)),
  }, null, 2));

  // Bundle into a stage folder.
  const folder = join(ROOT, F.folder(slug));
  const stage = `${folder}.stage-${process.pid}`;
  const site = join(stage, "site");
  rmSync(stage, { recursive: true, force: true });
  say("bundling...");
  try {
    await Bun.build({
      entrypoints: [join(gen, "index.html")],
      outdir: site,
      target: "browser",
      minify: true,
      naming: { entry: "[name].[ext]", chunk: F.code_naming(), asset: F.asset_naming() },
      // Asset URLs are used by fetch and <img>, which resolve them against the page, not the
      // chunk in _/: without this they come out as "../a/…" and break when the game is served
      // below the root of its host.
      publicPath: F.public_path(),
      plugins: [await loader()],
      throw: true,
    });
  } catch (e) {
    rmSync(stage, { recursive: true, force: true });
    say(`bundling failed:\n${e instanceof AggregateError ? e.errors.join("\n") : e}`);
    return { ok: false };
  }
  await Bun.write(join(site, "credits.html"), F.scene_credits(slug, scene));

  // Measure every file, then let Bend decide.
  let entries = F.entries_none();
  for (const path of walk(site).reverse()) {
    const bytes = new Uint8Array(await Bun.file(join(site, path)).arrayBuffer());
    entries = F.entry(path, bytes.length, Bun.gzipSync(bytes, { level: 9 }).length, sha256(bytes), entries);
  }
  // What the build reaches from its page, and the generated game's own imports: LAYERS.bend,
  // through files.bend, refuses a file that may not ship or an import a game may not make.
  const genRel = F.gen_dir(slug);
  const reached = closure([`${genRel}/index.html`]);
  let reachedList = F.paths_none(), froms = F.paths_none(), tos = F.paths_none();
  for (const p of [...reached].reverse()) reachedList = F.path(p, reachedList);
  for (const f of reached.filter((p) => p.startsWith(`${genRel}/`) && /\.(bend|js|html)$/.test(p)))
    for (const t of imports(f)) { froms = F.path(f, froms); tos = F.path(t, tos); }
  const outcome = F.scene_release(checks, slug, scene, entries, existsSync(join(site, "credits.html")), tools, reachedList, froms, tos);
  if (!F.shipped(outcome)) {
    rmSync(stage, { recursive: true, force: true });
    say(F.reasons_text(outcome).trimEnd());
    return { ok: false };
  }

  const build = sha256(F.id_text(outcome)).slice(0, 12);
  await Bun.write(join(stage, "game.json"), F.json(outcome, build));
  rmSync(folder, { recursive: true, force: true });
  renameSync(stage, folder);
  const m = await Bun.file(join(folder, "game.json")).json();
  say(`${relative(ROOT, folder)}  build ${build}`);
  say(`  code ${m.load.code} bytes, assets ${m.load.assets} bytes on the wire; ${m.entries.length} files`);
  say(`  credits: ${m.credits.map((c: any) => c.title).join(", ") || "none"}`);
  return { ok: true, folder, build };
}

// The built folder on localhost, with the headers Bend gives each file. Files Bend says travel
// gzipped are sent gzipped to a browser that accepts it.
export async function serve(slug: string, port = 3200, say = console.log) {
  const F = await files();
  const site = join(ROOT, F.site_dir(slug));
  if (!existsSync(join(site, "index.html"))) {
    say(`no build of "${slug}" yet: run bun run export web ${slug}`);
    return null;
  }
  const server = Bun.serve({
    port,
    async fetch(req) {
      const url = new URL(req.url);
      const path = url.pathname === "/" ? "index.html" : decodeURIComponent(url.pathname.slice(1));
      const file = Bun.file(join(site, path));
      if (path.includes("..") || !(await file.exists())) return new Response("not found", { status: 404 });
      const headers: Record<string, string> = { "Content-Type": F.content_type(path), "Cache-Control": F.cache_control(path) };
      const body = new Uint8Array(await file.arrayBuffer());
      if (F.compresses(path) && (req.headers.get("accept-encoding") ?? "").includes("gzip")) {
        headers["Content-Encoding"] = "gzip";
        return new Response(Bun.gzipSync(body), { headers });
      }
      return new Response(body, { headers });
    },
  });
  say(`serving ${relative(ROOT, site)} at http://localhost:${server.port}/`);
  return server;
}
