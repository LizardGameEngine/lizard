// Pictures of the canvas, to measure a change that must not alter what is seen (AGENTS.md,
// "Before a commit"). The shots and the rule that two pictures are the same live in Bend
// (Tests/render/shot.bend); this file only opens the pages, takes the pictures and counts the
// pixels that differ.
//
//   bun Engine/Source/Programs/shot.ts            take every shot and compare it with the stored one
//   bun Engine/Source/Programs/shot.ts --save     take every shot and store it as the new baseline
//
// Pictures go to Tests/shots/<project>.png (baseline) and Tests/shots/<project>.new.png (this
// run). The folder is ignored by git: pictures are compared on one machine, before and after.
//
// The page is the editor (Engine/Source/Editor/index.html) served by Bun with Bend's loader, as `bun run dev`
// serves it, in headless Chromium with software GL (SwiftShader) and reduce motion on, so two
// runs give the same pixels.
//
// Limits now:
// - It needs Playwright's Chromium on this machine (`bunx playwright-core install chromium`).
// - The shot waits a fixed time after the page settles for skins to arrive; a slow machine
//   may need a longer wait (WAIT below).

import { chromium } from "playwright-core";
import { spawn } from "bun";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import plugin from "../../../../bend/bend2/main.ts";
import { writeShaderCatalog } from "./shaders/catalog.js";
import { writeProjectFiles } from "./project/files.js";
import { writeRegistries } from "./project/registry.js";

Bun.plugin(plugin);
const Shots = (await import("../../../Tests/render/shot.bend")).default;

const PORT = 3190;
const WAIT = 1500;   // ms after load for skin files and textures to arrive
const DIR = "Tests/shots";
const save = process.argv.includes("--save");

const list = (l: any) => { const out = []; for (; l.$ === "Con"; l = l.tail) out.push(l.head); return out; };

writeShaderCatalog();
writeProjectFiles();
writeRegistries();
mkdirSync(DIR, { recursive: true });
const server = spawn(["bun", `--port=${PORT}`, "Engine/Source/Editor/index.html"], { stdout: "ignore", stderr: "inherit" });
for (let i = 0; i < 100; i++) {
  try { await fetch(`http://localhost:${PORT}/`); break; } catch { await Bun.sleep(100); }
}

// A launch that fails must not leave the page's server running (it would hold this command's output).
const browser = await chromium.launch({
  args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"],
}).catch((error: Error) => { server.kill(); throw error; });

// Counts, in the browser, the pixels of two PNGs that differ, and the largest channel difference.
async function differ(page: any, a: Buffer, b: Buffer) {
  return page.evaluate(async ([a, b]: string[]) => {
    const load = async (src: string) => {
      const img = new Image(); img.src = src; await img.decode();
      const c = new OffscreenCanvas(img.width, img.height);
      const g = c.getContext("2d")!; g.drawImage(img, 0, 0);
      return g.getImageData(0, 0, img.width, img.height);
    };
    const [x, y] = [await load(a), await load(b)];
    if (x.width !== y.width || x.height !== y.height) return { max: 255, pixels: x.width * x.height };
    let max = 0, pixels = 0;
    for (let i = 0; i < x.data.length; i += 4) {
      let d = 0;
      for (let k = 0; k < 4; k++) d = Math.max(d, Math.abs(x.data[i + k] - y.data[i + k]));
      if (d) pixels++;
      max = Math.max(max, d);
    }
    return { max, pixels };
  }, [`data:image/png;base64,${a.toString("base64")}`, `data:image/png;base64,${b.toString("base64")}`]);
}

let failed = 0;
try {
  for (const shot of list(Shots.shots())) {
    const name = Shots.project(shot);
    const page = await browser.newPage({ viewport: { width: Shots.width(shot), height: Shots.height(shot) } });
    await page.emulateMedia({ reducedMotion: "reduce" });
    const errors: string[] = [];
    page.on("pageerror", (e: Error) => errors.push(e.message));
    await page.goto(`http://localhost:${PORT}/?project=${name}`, { waitUntil: "networkidle" });
    await page.waitForTimeout(WAIT);
    const png = await page.locator("#scene").screenshot();
    const base = `${DIR}/${name}.png`;
    if (errors.length) console.log(`  page errors in ${name}: ${errors.join(" | ")}`);
    if (save || !existsSync(base)) {
      writeFileSync(base, png);
      console.log(`saved ${base}`);
    } else {
      writeFileSync(`${DIR}/${name}.new.png`, png);
      const { max, pixels } = await differ(page, readFileSync(base), png);
      const ok = Shots.same(max, pixels);
      if (!ok) failed++;
      console.log(`${ok ? "same" : "DIFFERENT"} ${name}: ${pixels} pixels differ, largest channel difference ${max}`);
    }
    await page.close();
  }
} finally {
  await browser.close();
  server.kill();
}
process.exit(failed ? 1 : 0);
