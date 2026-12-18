// The graphics driver: it carries out what Engine/Source/Runtime/Renderer/render.bend decides and decides nothing,
// as Bend-UI's web-driver.js does for a page (Engine/Docs/render-plan.md, R2).
//
// It keeps the renderer's State between calls, runs the commands each call gives back
// (Engine/Source/Runtime/Renderer/gpu/gpu.bend) on the backend (gpu-webgl2.js), and tells Bend what the GPU and
// the network answered. Every frame it hands Bend its two arrays to fill and draws the pass.
//
// It also reads what the page loaded for the renderer and hands the facts to Bend
// (Engine/Source/Runtime/Renderer/assets.bend): `skins` is { [name]: { info: <skin.json>, bin: <url of skin.bin>,
// textures: [url per part] } } as Engine/Source/Programs/gltf.ts writes them, `shaders` a project's entry of the
// shader catalog (Engine/Source/Programs/shaders/catalog.js: assets and diagnostics).
//
// This is runtime code: a game without the editor draws with it too.
//
// Limits now:
// - A file or a picture is fetched once and kept for the life of the page, by its address.
// - What the GPU says about one of the engine's own programs goes to the console.

import Render from "../../Renderer/render.bend";
import Assets from "../../Renderer/assets.bend";
import G from "../../Renderer/gpu/gpu.bend";
import { createBackend } from "./gpu-webgl2.js";

// A Bend list from an array, and an array from a Bend list.
const list = (items) => items.reduceRight((tail, head) => ({ $: "Con", head, tail }), { $: "Nil" });
export const flat = (l) => { const out = []; for (; l.$ === "Con"; l = l.tail) out.push(l.head); return out; };

// What the page loaded, as Engine/Source/Runtime/Renderer/assets.bend's values. A field a file does not have is 0.
function described(skins, shaders) {
  return Assets.assets(
    list(Object.entries(skins).map(([name, { info, bin, textures = [] }]) => Assets.skin(name, bin, info.bones, info.stride,
      info.layout.position, info.layout.normal, info.layout.uv, info.layout.joints, info.layout.weights, info.indexOffset, info.indices,
      list(info.parts.map((part, k) => Assets.part(part.first, part.count, textures[k] ?? "")))))),
    list((shaders.assets ?? []).map((a) => Assets.shader(a.id, a.label, a.language,
      list(a.parameters.map((p) => Assets.param(p.name, p.label, p.control, p.min ?? 0, p.max ?? 0, p.step ?? 0,
        list((p.options ?? []).map((o) => Assets.choice(o.label, o.value))), list(p.default)))), a.source))),
    list((shaders.diagnostics ?? []).map((d) => Assets.problem(d.path, d.message))));
}

// A renderer for `canvas`, ready for the actors of `opening`. `redraw` is called when something
// arrives late (a skin's file, a picture) and the picture must be drawn again.
export function createRenderer(canvas, opening, { skins = {}, shaders = {}, redraw = () => {} } = {}) {
  const backend = createBackend(canvas, { antialias: Render.antialias() });
  const fetched = new Map();   // address -> a promise of its bytes, or of its picture (null: none)
  const asked = new Map();     // id -> the command that last asked for a file or a picture
  let state, block = new Float32Array(0), vis = new Uint32Array(0);

  const bytes = (url) => fetched.get(url) ?? fetched.set(url, fetch(url).then((r) => r.ok ? r.arrayBuffer() : null, () => null)).get(url);
  const image = (url) => fetched.get(url) ?? fetched.set(url, new Promise((done) => {
    const img = new Image();
    img.onload = () => done(img);
    img.onerror = () => done(null);
    img.src = url;
  })).get(url);

  // What arrives late answers the command that asked, unless another took its id meanwhile.
  function later(cmd, promise, make) {
    asked.set(cmd.id, cmd);
    promise.then((got) => {
      if (asked.get(cmd.id) !== cmd) return;
      if (got) make(got);
      tell(got ? G.arrived(cmd.id) : G.absent(cmd.id));
      redraw();
    });
  }

  function apply(cmd) {
    switch (cmd.$) {
      case "Reset":
        asked.clear();
        backend.reset(cmd.kept);
        return;
      case "Mesh": {
        const { stride, attrs } = cmd.layout, source = cmd.source;
        const layout = flat(attrs).map((a) => ({ ...a, num: a.num.$ }));
        if (source.$ === "Numbers") {
          const indices = flat(source.indices);
          backend.mesh(cmd.id, stride, layout, new Float32Array(flat(source.vertices)), indices.length ? new Uint32Array(indices) : null, null);
        } else if (source.$ === "Stream") backend.mesh(cmd.id, stride, layout, null, null, source);
        else later(cmd, bytes(source.url), (buffer) =>
          backend.mesh(cmd.id, stride, layout, new Uint8Array(buffer, 0, source.index_at), new Uint32Array(buffer, source.index_at, source.indices), null));
        return;
      }
      case "Texture":
        if (cmd.pixels.$ === "Texels") backend.texels(cmd.id, cmd.pixels.w, cmd.pixels.h, cmd.pixels.at, cmd.pixels.rows);
        else if (cmd.pixels.$ === "Single") backend.single(cmd.id, cmd.pixels.w, cmd.pixels.h, cmd.pixels.at, cmd.pixels.fresh, cmd.pixels.mark);
        else later(cmd, image(cmd.pixels.url), (img) => backend.picture(cmd.id, img));
        return;
      case "Pipeline": {
        const made = backend.pipeline(cmd.id, cmd.vert, cmd.frag, cmd.lines, cmd.depth, cmd.over);
        if (made.error !== undefined) console.error(made.error);
        tell(made.error !== undefined ? G.failed(cmd.id, made.error) : G.linked(cmd.id, list(made.uniforms.map((u) => G.uniform(u.name, u.ty, u.size)))));
        return;
      }
      case "Bind":
        backend.bind(cmd.id, cmd.pipeline, flat(cmd.entries));
        return;
      case "Pass":
        backend.pass(cmd.r, cmd.g, cmd.b, flat(cmd.draws));
        return;
    }
  }

  // A call's answer: the next state, and the commands to run.
  function took(result) {
    state = result.fst;
    for (let c = result.snd; c.$ === "Con"; c = c.tail) apply(c.head);
  }
  const tell = (answer) => took(Render.answer(state, answer));

  took(Render.start(described(skins, shaders), opening));

  return {
    // One picture of `scene`, seen from `cam`.
    draw(scene, cam) {
      if (block.length !== Render.block_size(state)) block = new Float32Array(Render.block_size(state));
      if (vis.length !== Render.vis_size(state)) vis = new Uint32Array(Render.vis_size(state));
      state = Render.ready(state, scene, cam, canvas.width, canvas.height);
      Render.frame(state, scene, cam, canvas.width, canvas.height, block, vis);
      backend.frame(block, vis);
      if (Render.loading(state)) redraw();
    },
    // The scene's list of actors changed (an actor made or deleted).
    rebuild(scene) { took(Render.rebuild(state, scene)); },
    // Actor i of `scene` changed. Answers what is wrong with its shader ("" when nothing is).
    edited(scene, i) {
      took(Render.edited(state, scene, i));
      return Render.problem(state, i);
    },
  };
}
