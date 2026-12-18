// Hands the WGSL that Bend writes (Engine/Source/Runtime/Renderer/shader/emit_wgsl.bend) for every built-in program
// to the browser's WebGPU compiler, and prints what it says. Nothing is drawn: this checks that
// the text is valid WGSL (Engine/Docs/render-plan.md, R1).
//
//   bun Engine/Source/Programs/wgsl.ts
//
// The list of programs is Bend's (Engine/Source/Runtime/Renderer/shader/builtin.bend's all(), plus the water's
// material graph); this file only asks the compiler.
//
// Limits now:
// - It needs a GPU with WebGPU: headless Chromium is launched on the real GPU
//   (--use-angle=metal on a Mac). SwiftShader has no WebGPU adapter
//   (Engine/Docs/references/render-r0.md, E4).
// - Not part of `bun run check` (a CI machine may have no GPU).

import { chromium } from "playwright-core";
import plugin from "../../../../bend/bend2/main.ts";

Bun.plugin(plugin);
const Builtin = (await import("../Runtime/Renderer/shader/builtin.bend")).default;
const Wgsl = (await import("../Runtime/Renderer/shader/emit_wgsl.bend")).default;
const Material = (await import("../Runtime/Renderer/material.bend")).default;
const Water = (await import("../../../Projects/water/water.bend")).default;

const list = (l: any) => { const out = []; for (; l.$ === "Con"; l = l.tail) out.push(l.head); return out; };
const names = ["line_vert", "line_frag", "mesh_vert", "skinned_vert", "skinned_frag"];
const programs = list(Builtin.all()).map((p: any, i: number) => ({ name: names[i] ?? `program ${i}`, text: Wgsl.text(p) }));
programs.push({ name: "mesh_frag (water)", text: Wgsl.text(Builtin.mesh_frag(Material.graph(Water.material()))) });

const server = Bun.serve({ port: 0, fetch: () => new Response("<!doctype html><title>wgsl</title>", { headers: { "content-type": "text/html" } }) });
const browser = await chromium.launch({ args: ["--enable-unsafe-webgpu", "--use-angle=metal", "--enable-gpu"] });
let failed = 0;
try {
  const page = await browser.newPage();
  await page.goto(`http://localhost:${server.port}/`);
  const results = await page.evaluate(async (programs) => {
    const adapter = await navigator.gpu?.requestAdapter();
    if (!adapter) return null;
    const device = await adapter.requestDevice();
    const out = [];
    for (const { name, text } of programs) {
      const module = device.createShaderModule({ code: text });
      const info = await module.getCompilationInfo();
      out.push({ name, messages: info.messages.map((m) => `${m.type} ${m.lineNum}:${m.linePos} ${m.message}`) });
    }
    return out;
  }, programs);
  if (!results) { console.log("No WebGPU adapter on this machine."); failed = 1; }
  else for (const { name, messages } of results) {
    const errors = messages.filter((m: string) => m.startsWith("error"));
    if (errors.length) failed++;
    console.log(`${errors.length ? "FAIL" : "ok  "} ${name}`);
    for (const m of messages) console.log(`       ${m}`);
  }
} finally {
  await browser.close();
  server.stop();
}
if (failed && process.argv.includes("--print")) for (const p of programs) console.log(`\n// ${p.name}\n${p.text}`);
process.exit(failed ? 1 : 0);
