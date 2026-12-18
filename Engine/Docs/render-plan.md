# Render layer plan: desktop-grade rendering on the web, written in Bend

Status (2026-12-07): R0 done (`Engine/Docs/references/render-r0.md`), R1 done (`Engine/Docs/references/render-r1.md`),
R2 done at the size one pass needs (`Engine/Docs/references/render-r2.md`: the vocabulary, the frame block and the
fixed driver are in; the render graph, the plan per tier and the patch wait for a second target). R9 in part
(2026-12-16, `Engine/Docs/references/characters.md`): the bones' matrices are written in place and characters out of
the picture are left out, so a mannequin went from 12 ms per frame to about 0.1; far characters take fewer
poses and the GPU mixes them (`frame/crowd.bend`); instances, culling of the
other things, dynamic resolution and the measurement on a phone are not done. Next: the rest of R9, then R3.

Path convention: `E/` = `/Users/isabellaherman/Documents/opengameworld/engine/`, `B/` = `/Users/isabellaherman/Documents/opengameworld/bend/`. Every path below is under one of those two roots. Nothing was edited in this session.

Tags on decisions: S1 Unreal/Unity, S2 trade-offs, S3 Gregory, S4 open-source source, S5 Bend, S6 performance; each tagged **[read]** (opened this session) or **[remembered]** (not opened; the executor must read it in that phase's "Read first" step and record it in `E/docs/references/`).

---

## 0. Findings that change the brief (all read in this session)

1. **A Bend `Array` on the JS target is a plain JS array, mutated in place, and crosses the Bend/JS boundary without a copy.** `B/guide/GUIDE.md:413-417` ("A value crosses without a copy: an `Array` argument is the caller's own array, updated in place"); `B/bend2/comp.ts:137,218-226,6064-6082` (`Array.set` compiles to `a[i & a.length-1] = v`). Sizes are powers of two; indexes wrap. This is the per-frame data path. It needs no new Bend feature.
2. **On the JS target a Bend `String` is a native JS string** (`comp.ts:213-215`: `String.append` is `+`, `String.eq` is `===`). Shader text is cheap to build in the browser. It is slow only inside the law checker.
3. **A WGSL/WebGPU lane for `!` is closed upstream as WONTFIX.** Issue bendlang/bend #920 (closed; `B/WONTFIX.txt:85-86` "No Vulkan or other extra GPU lanes. Metal and CUDA only"). The issue lists six structural reasons a port of the Metal runtime cannot work in WebGPU. So "Bend functions compiled to WGSL by the Bend compiler" is not coming; the engine must own its shader IR.
4. **Wasm from Bend's C output exists only downstream.** PR #866 (page target, Emscripten, a worker per core) is closed. Issues #1352 and #1598 are open. A downstream patch series (rofrol/bend, branch `wasm-2.0.35`) reports a game-loop step at 0.35 ms vs 0.96 ms for Bend's JS output, with 16 KB gzip. Plain upstream does not compile to wasm32 (`musttail` with by-value `Env`, 8 GiB heap reservation).
5. **64-bit atomics have a merged proposal.** `gpuweb/proposals/atomic-64-min-max.md`: status Merged, feature `atomic_vec2u_min_max`, functions `atomicStoreMin/atomicStoreMax` on `atomic<vec2u>`, no return value, storage buffers only. Whether any stable browser ships it was not verified.
6. **The 32-bit workaround for software rasterization is not good enough alone.** Scthe/nanite-webgpu README: 16-bit depth packed into 32 bits "produces tons of artifacts like z-fighting or leaks"; the README names "double rasterization (1st pass writes depth, 2nd does compareExchange())" as the alternative.
7. **Lumen's software tracing is desktop-only at Epic.** Epic's "Lumen Technical Details": traces the screen first, then the merged Global Distance Field by default; only static meshes, instanced meshes and landscape; covers 200 m from the camera; "The Mobile Renderer doesn't support Lumen".
8. **The export contract already sets budgets.** `E/export/contract.bend:88-94`: `pinned_bend() "2.0.40"`, `code_budget 300000` bytes, `asset_budget 2000000` bytes (playable within 10 s at 1.6 Mbit/s). The demo must meet these or the owner changes them.
9. **Bend's file effects carry bytes as `List<&2, U32>`, one cell per byte** (`B/bend2/base.bend:391-419`). Large binary output from native Bend tools must be written in chunks. This is a Bend obstacle to measure and report.
10. **Bugs and rule breaches in today's renderer:**
    - `E/platform/web/draw.js:234` hard-codes `u_tint` in JS (already known).
    - `E/platform/web/draw.js:233` sends the negated eye *position* as `u_eye_dir`. The rim light in `skinned_frag` is therefore only right when the character stands at the origin.
    - `E/engine/render/shader/glsl.bend:77` inverts a 4x4 matrix per vertex in `mesh_vert`.
    - `E/platform/web/materials.js:11-22` re-implements value rules that `E/engine/render/shader/asset.bend` owns (its own Limits block admits it).
    - `E/engine/render/material.bend` has no `Limits now:` block.
    - `E/docs/barriers.md:4,17` describes a native track with "bend-gpu with OpenGL"; no such code exists in the repository.
11. **No tool takes pictures of the canvas today** (grep found none), although `E/AGENTS.md:120-122` requires them. Phase R0 builds it.

---

## 1. Thesis: how this engine wins the race

Epic, Unity, three.js, Babylon and PlayCanvas are all porting or extending renderers designed for another place. Unreal's web target is its mobile renderer in a multi-gigabyte-class Wasm heap with no networking. three.js keeps two renderers and has GI only as add-ons. PlayCanvas writes each shader twice. None publishes phone numbers for a realistic scene. This engine wins on four things the others cannot copy cheaply, each grounded in what Bend is.

**1. Compute offline with every core, pay a dot product at runtime.** Bend's parallelism is real only natively (C on all cores, Metal/CUDA with `!`), and the browser gets one thread. So the engine moves the expensive mathematics to where Bend is strong and ships only the result:
- lightmaps and reflection probes for static places;
- **radiance transfer probes** for the open world: each probe stores how sky and sun light reach it, so day/night global illumination at runtime is one small matrix-vector product per probe, on a phone, with no ray tracing;
- distance fields, meshlet hierarchies, prefiltered environment maps, BRDF tables.

The baker imports the same Bend scene modules the game runs, so there is no exporter and no mismatch. The fixed seed makes every bake reproducible: a cache keyed by (seed, cell, version). No web engine has a baker in its own language; Unreal's and Unity's are separate C++ programs.

**2. One shading source, three executors.** Lighting is written once as a typed kernel IR in Bend. It is emitted as GLSL ES 3.00, emitted as WGSL, and evaluated on the CPU by a pure Bend interpreter. The interpreter makes shader mathematics testable in `bun run check` without a GPU, and each backend is tested against it pixel by pixel. three.js's TSL and Babylon's node materials emit two languages but cannot be evaluated or put under laws.

**3. The frame is data with laws.** Passes, targets, pipelines and draws are a Bend value. One fixed driver carries it out, in the `Web.bend` + `PATCH.bend` + `web-driver.js` pattern. Laws prove the structure: every pass reads only what an earlier pass wrote; every device capability set has a valid plan; uniform layouts in shader text and in the per-frame data block come from one definition. A new WebGPU feature becomes one capability flag plus one technique variant, and the law that every capability set has a plan forces the fallback to exist.

**4. Smallness is a feature the others cannot reach.** The engine page is 33.5 KB gzip and ready in 0.52 s on an emulated phone (`E/docs/not-in-bend.txt`). The benchmark page publishes page-ready time, bundle size, frame-time percentiles per device and per-pass costs, openly, where no competitor publishes any.

Desktop-grade is inside the plan, not after it. The architecture phases (R1-R3) make WebGPU a first-class backend before any lighting exists. Transfer probes (R7) give dynamic-sky GI on every tier. R10 adds the compute tier (clustered lights, GPU culling, distance-field probe relighting, a visibility-buffer experiment built to switch to `atomic_vec2u_min_max` when it ships).

---

## 2. Architecture

### 2.1 Decisions (one each)

| # | Decision | Why | Steps |
|---|---|---|---|
| A1 | The GPU vocabulary is **WebGPU-shaped** (targets, pipelines, bind groups, passes). The WebGL2 driver emulates it. | WebGL2 is the frozen API; WebGPU is where features arrive. wgpu and three.js's `WebGPURenderer` with its WebGL fallback backend do the same. | S4 [remembered: three.js `src/renderers/webgl-fallback/WebGLBackend.js`, wgpu GLES backend], S5 [read: Web.bend, PATCH.bend, web-driver.js] |
| A2 | **One typed shader IR in Bend, two emitters, one evaluator.** No build-time transpiler. | The editor makes graphs at run time, so the emitter must run in the page. A Wasm transpiler would cost more than the whole engine page. PlayCanvas's twice-written shaders are the failure to avoid. | S4 [remembered: three.js `src/nodes/`, `WGSLNodeBuilder.js`, `GLSLNodeBuilder.js`], S5 [read: #920, node.bend, compile.bend, glsl.bend] |
| A3 | **Three rates of work.** Plan (on capability, size or settings change), Sync (on scene change), Frame (every frame: Bend only writes numbers into `Array<F32>` blocks). | Bend-on-JS is the bottleneck (17 ms for one mannequin). Per-frame Bend work must be proportional to what moved, with no list building. Bevy's extract/prepare/queue split is the same idea. | S4 [remembered: Bevy render stages], S5 [read: GUIDE Arrays, comp.ts], S6 [read: figure.bend:36-39, gpu.js:6-8] |
| A4 | **Forward rendering on every tier**, with a depth prepass only on desktop tiers; clustered forward on the compute tier. | Phones are tile-based; MSAA and a single pass are their cheap path. Filament and Unreal's mobile renderer are forward. | S1 [remembered], S4 [remembered: Filament], S6 [phone costs unverified] |
| A5 | **Filament's standard model 1:1** for the BRDF, image-based lighting and tone mapping, with Khronos PBR Neutral as the default tone mapper. | The best-documented mobile-first PBR; constants can be cited by file and line. | S4 [remembered; paths in the brief] |
| A6 | **GI is three representations.** Lightmaps for static places with fixed light; transfer probes for the open world and for everything that moves; distance-field probe relighting on the compute tier for geometry that changes. | The MMORPG needs day/night; CS-class interiors need per-texel bounce; phones have no compute budget. | S1 [read: Lumen technical details; remembered: CS:GO/CS2 from the brief], S2 |
| A7 | **The baker is a new top-level `E/bake/` folder** (pure Bend modules with laws, one IO entry built natively), like `E/export/`. Never ships. | Effect files fail `--check-only` (`E/docs/barriers.md`), so pure and IO parts must be separate files. | S5 [read: barriers.md, EFFECTS.md, LAYERS.bend] |
| A8 | **GPU-compressed textures are produced offline in each format** (ASTC for phones, BC7 for desktop). Bend picks the file from the capabilities. No runtime transcoder. | A transcoder is third-party Wasm with logic outside Bend. Unreal's web preview is blocked on BC on phones. | S2, S6 [texture memory arithmetic only; remembered formats] |
| A9 | **No motion blur, no camera shake, no animated depth of field, ever.** Under reduce motion: time of day frozen, material time frozen, exposure does not adapt, and temporal anti-aliasing is replaced by MSAA or FXAA. | The owner gets motion sick; `E/editor/defaults/ACCESSIBILITY.bend`. | read |

Leads rejected, with reasons:
- **General "Bend subset to WGSL compute" compiler inside the engine: rejected.** The engine cannot see Bend's compiled form from Bend; upstream declined the lane (#920). The kernel IR (A2) includes a compute stage with bounded loops and covers what the renderer needs.
- **Packing depth and id into 32 bits: rejected** (finding 6). Two-pass rasterization now, `atomicStoreMax` when it ships.
- **DDGI with hardware rays: rejected for now** (no ray query in WebGPU). Probes are relit against distance fields instead.
- **Baking on the GPU with `!` for ray traversal: rejected.** `B/guide/SHADERS.md` measures per-ray tree walks as slower on the device than on the CPU pool. The baker traverses on CPU cores with parallel lets and uses `!` only for uniform work (environment prefiltering, per-voxel distance fields, table generation).

### 2.2 Modules and data flow

```
scene (Bend data) ──► Engine/Source/Runtime/Renderer/render.bend
                        ├─ frame/plan.bend   caps + settings ─► Graph (passes, targets)
                        ├─ frame/sync.bend   scene ─► resources + draw lists (as G.Cmd)
                        ├─ frame/block.bend  per frame ─► numbers into Array<F32> blocks
                        └─ shader/*          kernel IR ─► GLSL text | WGSL text | CPU value
                                   │ List<G.Cmd>, Array<F32>
                                   ▼
Engine/Source/Runtime/Platform/Web/gpu-driver.js ─► gpu-webgl2.js | gpu-webgpu.js   (fixed; decide nothing)
                                   │ G.Event (ready, failed, lost, resized, timing)
                                   ▼ back into render.bend

bake/ (native Bend, all cores) ─► lightmaps, probes, transfer, SDF, meshlets, IBL, DFG
Engine/Source/Programs/ (TS shells only) ─► read file formats, run external encoders, take pictures
```

New and changed Bend modules under `E/engine/render/`:

| File | Content |
|---|---|
| `shader/ir.bend` | `Ty`, `Expr`, `Stmt`, `Fn`, `Block`, `Program` (vertex, fragment, compute) |
| `shader/check.bend` | `ty(expr)`, `ok(program)`: typing of the IR |
| `shader/emit_glsl.bend`, `shader/emit_wgsl.bend` | text emitters |
| `shader/eval.bend` | CPU evaluator of `Expr`/`Fn` on `F32` values |
| `shader/compile.bend` (changed) | material graph to IR; dedup through Base's string-keyed `Map` instead of n² text compare |
| `shader/node.bend` (changed) | the artist-facing graph gains `Vec2`, `Vec4`, texture and surface nodes |
| `shader/builtin.bend` (replaces `glsl.bend`) | the engine's own programs as IR |
| `shader/lib/{brdf,light,shadow,ibl,sky,tonemap,lightmap,probe}.bend` | shading functions as IR `Fn` values |
| `gpu/gpu.bend` | the vocabulary: `Caps`, `Format`, `Cmd`, `Draw`, `Event` |
| `gpu/caps.bend` | `Tier`, `tier(caps)`, feature ledger |
| `gpu/patch.bend` | difference between two resource sets (the `PATCH.bend` idea for GPU objects) |
| `frame/graph.bend`, `frame/plan.bend`, `frame/sync.bend`, `frame/block.bend` | render graph, plan per tier, scene to draws, per-frame block layout |
| `light/{sun,sky,cascade,lightmap,probe,transfer,cluster}.bend` | light data and its CPU-side mathematics |
| `post/{bloom,grade,aa,ao,exposure}.bend` | settings and pass builders |
| `settings.bend` | every quality number, each with its source |
| `render.bend` | the four entry points the driver calls |

Driver files under `E/platform/web/`: `gpu-driver.js` (command decoding, id tables, asset fetching, events), `gpu-webgl2.js`, `gpu-webgpu.js`. `draw.js`, `gpu.js`, `materials.js`, `shaders.js` are deleted at the end of R2. `loop.js`, `input.js`, `run.js` stay.

### 2.3 The contract between Bend and the driver

```
# E/engine/render/render.bend
def start(+caps: G.Caps, +w: U32, +h: U32, +scene: S.Scene) -> State & List<&2, G.Cmd>
def rebuild(+st: State, +scene: S.Scene) -> State & List<&2, G.Cmd>
def edited(+st: State, +scene: S.Scene, +i: U32) -> State & List<&2, G.Cmd>
def on_event(+st: State, +ev: G.Event) -> State & List<&2, G.Cmd>
def frame(+st: State, +scene: S.Scene, +cam: Cam.Cam, +time: F32, +reduce: Bool,
          block: Array<F32>, vis: Array<U32>) -> Array<F32> & Array<U32>
def block_depth(+st: State) -> Nat      # the Array's size, a power of two
```

- `State` is `Data` (id tables, the current graph, the tier). The driver keeps it between calls and decides nothing, as `web-driver.js` keeps the page state.
- `G.Cmd` creates, replaces and drops GPU objects by `U32` id, and sets each pass's draw list. Commands flow only when something changed.
- Each `Draw` carries an instance index. Per-object transforms, the camera, the sun, cascade matrices and bone palettes live at fixed offsets in the frame block. The driver uploads the block once per frame (a uniform buffer plus an RGBA32F data texture on WebGL2; uniform and storage buffers on WebGPU) and replays the retained draw lists, skipping draws whose bit in `vis` is 0.
- Block offsets come from `frame/block.bend`, which also generates the uniform declarations in both shader languages. This closes the limit written in `glsl.bend:16-19` ("nothing checks that the two match").
- The names `rebuild` and `edited` keep the three entry points `E/editor/app.js:81-153` already uses.

### 2.4 Tiers

`Tier` is chosen in Bend by `Caps.tier(caps)`. The driver only reports raw facts (API, feature and extension names, limits, device pixel ratio).

| Tier | Device | Contains |
|---|---|---|
| T0 Base | WebGL2 without float colour targets | one forward pass, tone map inside the surface shader, sun, baked light, 1 shadow cascade, no post |
| T1 Phone | WebGL2 with half-float targets, or WebGPU on a phone | HDR target, 2 cascades, lightmaps, probes, box-projected reflections, MSAA, bloom, grading LUT, dynamic resolution |
| T2 Desktop | desktop WebGL2 | T1 plus 4 cascades, soft shadows, ambient occlusion, TAA (unless reduce motion), depth prepass |
| T3 Compute | WebGPU with compute | T2 plus clustered lights, GPU culling, compute ambient occlusion, distance-field probe relighting |
| T4 Flags | features as they ship | `atomic_vec2u_min_max` (single-pass visibility buffer), bindless, ray query, multi-draw indirect |

### 2.5 How new WebGPU features are absorbed

1. `gpu/caps.bend` holds a ledger: one entry per feature name, with the technique that uses it and its fallback.
2. `frame/plan.bend` selects technique variants from `Caps`. A law says every `Caps` value yields a valid graph.
3. The benchmark page (R11) lists the features the device reports that the ledger does not know, so the team sees a new feature the day a browser ships it.
4. Adding a feature is: one ledger entry, one technique variant, one driver case if a new command is needed, and the proof that the fallback law still holds.

---

## 3. Phases

Rules for every phase:
- Start with the phase's "Read first" list; write what was read into `E/docs/references/render-<phase>.md` with links and numbers (the existing convention of `E/docs/references/`).
- Every new feature file gets a `Limits now:` block. Every number cites its rule in a comment.
- Laws are structural only (F32 is axiomatic). Numeric checks go in `E/tests/render/*.bend` as `checks()` lists (`E/tools/test.ts`).
- `bun run check` passes before each commit.
- A change that must not alter the picture is measured with `E/tools/shot.ts` before and after.
- No editor menu or panel is added anywhere in this plan.
- If Bend blocks a step, write the minimal reproduction in `E/docs/not-in-bend.txt` or `E/docs/barriers.md`, open an upstream issue, and take the fallback named in the phase. Never move the work to JS.

### R0. Instruments and ground truth

**Goal.** Be able to measure before changing anything; settle the Bend unknowns the rest depends on.

**Files.**
- Create `E/tools/shot.ts`: starts the dev server, opens Chrome at a shot URL, waits for the page to post its pixels, writes them under `E/tests/shots/<name>.rgba`, compares with the stored baseline.
- Create `E/tests/render/shot.bend`: the list of shots (project, camera, size, frame time) and the comparison rule (`same(max_channel_diff, differing_pixels)`), as Bend defs.
- Change `E/tools/dev.ts`: a `/__shot` route that receives the pixels, and a `/__bench` route that receives a timing report.
- Create `E/platform/web/probe.js`: reads capabilities (WebGL2 extensions and limits, WebGPU adapter features and limits) and returns them as raw values. No decisions.
- Create `E/tests/render/experiments.bend` and `E/docs/references/render-r0.md` for the experiment results.
- Fix the breaches of finding 10: move `u_tint` into Bend; pass the real eye position to `skinned_frag` and compute the view vector per fragment; add `Limits now:` to `material.bend`; make `materials.js` ask `asset.bend` (`Asset.value`) instead of its own `validValue`.

**Experiments (each ends as a number or a yes/no in `render-r0.md`).**
- E1: time to fill a 4096-cell `Array<F32>` from Bend on the JS target, per frame, desktop and emulated phone (CPU 4x slower, the profile in `not-in-bend.txt`).
- E2: does passing a `Float32Array` where Bend expects `Array<F32>` work for `Array.get` and `Array.set`? (`comp.ts:137` suggests yes; not promised by Bend.) If yes, the driver uploads with no copy. If no, the driver copies with `Float32Array.set`, one native call.
- E3: capability table on each benchmark device: half-float and float colour targets, RGB9E5 filtering, ASTC/BC/ETC2, WebGPU features, timer queries.
- E4: headless Chrome with WebGL2 and with WebGPU on this Mac. If WebGPU fails headless, `shot.ts` opens a visible window; the page still self-reports.
- E5: cost of each per-frame call in `draw.js` today (Camera.frame, Scene.things, Figure.palette, Figure.lines, World.fade), median of 600 frames.
- E6: writing 4 MB through `File.write_bytes` from native Bend (finding 9): time and memory.

**Laws.** None new. **Tests.** `shot.bend` has a check that every shot names an existing project.

**Measure.** Baseline pictures of `water`, `mannequin`, `character`, `animation` projects; frame time p50/p95; bundle gzip; page-ready on the emulated phone.

**Accept.** `bun Engine/Source/Programs/shot.ts` reproduces its own baseline twice with zero differing pixels; the four breaches are fixed with pictures before/after (the rim-light fix changes the picture: show both to the owner); E1-E6 are written down.

**Read first.** S5 [read by me: GUIDE Arrays, comp.ts array runtime, EFFECTS.md]. Nothing else.

**Risk.** Headless GPU output differs between machines: baselines are per machine and never committed across machines; the comparison is always before/after on one machine.

**Owner.** D1 (benchmark devices).

### R1. The kernel IR: one shading source, three executors

**Goal.** Every shader the engine has today comes out of a typed IR, as GLSL and as WGSL, with identical pictures on WebGL2. This phase is in Vini's track.

**Files.** Create `shader/ir.bend`, `check.bend`, `emit_glsl.bend`, `emit_wgsl.bend`, `eval.bend`, `builtin.bend`; change `compile.bend`, `node.bend`, `material.bend` (`frag` returns a `Program`); delete `glsl.bend` when nothing imports it. Create `E/tests/render/ir.bend`, `E/tests/render/eval.bend`.

**Types and functions.**
```
type Ty is Data: F{} V2{} V3{} V4{} M3{} M4{} I{} U{} B{} Tex2D{} TexCube{} Tex2DArray{} Tex3D{} TexDepth{} Bad{}
type Expr is Data: Lit{v: F32} | LitU{v: U32} | Var{name: String, ty: Ty} | Make{ty: Ty, parts: List<&2, Expr>}
                 | Op1{op: U1, a: Expr} | Op2{op: U2, a: Expr, b: Expr} | Call{f: Builtin, args: List<&2, Expr>}
                 | Pick{c: Expr, a: Expr, b: Expr} | Part{a: Expr, sel: String} | Sample{tex: Expr, at: Expr, lod: Lod}
                 | Use{name: String, ret: Ty, args: List<&2, Expr>}
type Stmt is Data: Let{name: String, ty: Ty, e: Expr} | Set{name: String, e: Expr}
                 | If{c: Expr, yes: List<&2, Stmt>, no: List<&2, Stmt>} | Loop{var: String, count: U32, body: List<&2, Stmt>}
                 | Ret{e: Expr} | Discard{}
type Fn is Data: Fn{name: String, params: List<&2, Slot>, ret: Ty, body: List<&2, Stmt>}
type Block is Data: Block{name: String, fields: List<&2, Slot>}
type Program is Data: Program{stage: Stage, ins: List<&2, Slot>, outs: List<&2, Slot>, blocks: List<&2, Block>,
                              textures: List<&2, Slot>, fns: List<&2, Fn>, main: List<&2, Stmt>}
def Check.ty(e: Expr) -> Ty                      def Check.ok(+p: Program) -> Bool
def Glsl.text(+p: Program) -> String             def Wgsl.text(+p: Program) -> String
def Eval.run(+f: Fn, +fns: List<&2, Fn>, args: List<&2, Val>) -> Val
def Block.offsets(+b: Block) -> List<&2, U32>    # std140 rule; one source for both languages and frame/block.bend
```
Loops have a constant count (WGSL and GLSL ES both accept that; the checker can unfold it). Texture sampling in `Eval` reads a caller-supplied table.

**Laws** (`E/engine/render/LAWS.bend`).
- `builtin_programs_are_ok`: `Check.ok(p) == True{}` for each built-in program.
- `graph_lowers_to_its_type`: the IR type of a lowered material graph equals `N.ty(graph)` for the water material and for each constructor with abstract F32 leaves (the existing laws' style).
- `block_offsets_ascend` and `block_offsets_are_aligned` on each built-in block.
- `both_emitters_declare_every_slot`: the count of declarations each emitter writes equals the count of slots (structure of the text, counted by a def, not text comparison).
- Keep the existing dedup laws (`shared_node_is_written_once`, `output_is_the_last_line`).

**Tests.** `eval.bend`: each `Builtin` against a hand-computed value; `sin`, `mix`, `Mul` of vec3 by float. `ir.bend`: emitted GLSL of the five existing shaders links (run in the shot page, reported through `/__shot`).

**Measure.** Pictures of all four projects before/after: zero differing pixels on WebGL2. Shader text generation time for the water material, desktop and emulated phone. Bundle gzip before/after.

**Accept.** Zero-diff pictures; WGSL text of every built-in program is accepted by `GPUDevice.createShaderModule` on Chrome (checked in the shot page; no drawing yet); `bun run check` green.

**Read first.** S4: three.js `src/nodes/core/NodeBuilder.js`, `src/renderers/webgpu/nodes/WGSLNodeBuilder.js`, `src/renderers/webgl-fallback/nodes/GLSLNodeBuilder.js`; Babylon `packages/dev/core/src/Materials/Node/`. S1: Unreal material expressions to HLSL translator, Unity Shader Graph generation. S3: Gregory's rendering chapter on materials and shaders. All [remembered]; S5 [read].

**Risk.** The law checker is slow on string building (finding 2): laws count structure through defs on the IR, never compare long texts. If generation in the page exceeds 50 ms on the emulated phone (number to confirm from the 1.5 s first-frame rule of `contract.bend`), `export` pre-generates the texts natively and ships them as assets.

**Owner.** None. Coordinate with Vini: the HLSL/GLSL import path (`E/tools/shaders/`) keeps working unchanged on WebGL2.

### R2. The GPU vocabulary and the fixed driver (WebGL2)

**Goal.** The frame is Bend data. `draw.js` is gone. Pictures identical.

**Files.** Create `gpu/gpu.bend`, `gpu/patch.bend`, `frame/graph.bend`, `frame/plan.bend`, `frame/sync.bend`, `frame/block.bend`, `render.bend`; create `E/platform/web/gpu-driver.js`, `gpu-webgl2.js`; change `E/platform/web/run.js`, `E/editor/app.js` (same three calls, new renderer); delete `draw.js`, `gpu.js`, `materials.js`, `shaders.js`. Change `E/engine/anim/figure.bend`: add `palette_into(+f: Figure, +place: Tr.Transform, buf: Array<F32>, +at: U32) -> Array<F32>` (the fast version comes in R9; here it writes the existing list into the array). Create `E/tests/render/graph.bend`, `E/tests/render/sync.bend`.

**Types.**
```
type Caps is Data: Caps{api: Api, features: List<&2, String>, max_texture: U32, max_targets: U32, dpr: F32}
type Cmd is Data: Target{id, w, h, format, samples} | Mesh{id, layout, source} | Texture{id, desc, source}
                | Sampler{id, desc} | Pipeline{id, vert: String, frag: String, layout, state}
                | Bind{id, pipeline, entries} | Pass{id, order, target, load, draws: List<&2, Draw>} | Drop{id}
type Draw is Data: Draw{mesh: U32, first: U32, count: U32, pipeline: U32, bind: U32, instance: U32, vis: U32}
type Event is Data: Ready{id: U32} | Failed{id: U32, message: String} | Lost{} | Resized{w: U32, h: U32} | Timing{pass: U32, micros: U32}
type Pass is Data: Pass{name: String, reads: List<&2, U32>, writes: List<&2, U32>, kind: Kind}
type Graph is Data: Graph{targets: List<&2, TargetDesc>, passes: List<&2, Pass>}
def Graph.valid(+g: Graph) -> Bool
def Plan.graph(+caps: G.Caps, +s: Settings) -> Graph
```
The grid, bone lines, skinned and material meshes become four pipelines in one `Main` pass, with the same depth and blend states `draw.js:254-300` sets today (polygon offset from `Mesh.depth_offset()`).

**Laws.**
- `plan_is_valid`: `Graph.valid(Plan.graph(caps, s)) == True{}` for every `Api` and tier (finite case split).
- `pass_reads_what_was_written`: part of `valid`; stated separately for a two-pass example and its reversal (the reversal is invalid).
- `no_pass_reads_its_own_target`.
- `patch_of_equal_sets_is_empty`; `patch_drops_what_left`: structural laws on `gpu/patch.bend` over small id lists.
- `every_draw_names_a_made_mesh` on the sync of the water scene.

**Tests.** `sync.bend`: the water scene yields one material draw; the mannequin scene yields one skinned draw per part (the counts in `E/mannequin/gen/skin.json`).

**Measure.** Pictures: zero differing pixels on all four projects. Frame p50/p95 before/after. Per-frame Bend time (must be lower than E5, since lists are no longer walked per frame). Bundle gzip.

**Accept.** Zero-diff pictures; the editor's material editing, shader library and bone x-ray behave as before (run the existing `Tests/editor` and shader-catalog tests; say which interactions were only checked by hand); no `.js` file under `Engine/Source/Runtime/Platform/Web/` contains a number or a uniform name that is not read from a Bend value (grep check added to `E/tools/check.ts`).

**Read first.** S4: Filament `filament/src/fg/FrameGraph.h` and `FrameGraph.cpp`; Bevy `crates/bevy_render/src/render_graph/`; Babylon `packages/dev/core/src/FrameGraph/`. S1: Unreal RDG documentation, Unity SRP render graph. S3: Gregory on the render pipeline and render queues. [remembered]. S5 [read: Web.bend, PATCH.bend, web-driver.js].

**Risk.** E2 fails: copy with `Float32Array.set`. Cons-walking large static meshes at upload stays (it happens once); meshes from files never pass through Bend (as `skin.bin` today).

**Owner.** None.

### R3. The WebGPU backend, capabilities and tiers

**Goal.** The same Bend frame runs on WebGPU. Bend picks the tier.

**Files.** Create `E/platform/web/gpu-webgpu.js`, `gpu/caps.bend`; change `gpu-driver.js` (choose the backend Bend names), `frame/plan.bend`; create `E/tests/render/caps.bend`.

**Functions.** `Caps.tier(+c: G.Caps) -> Tier`; `Caps.backend(+c: G.Caps, +want: Maybe<Api>) -> Api` (WebGPU when present, WebGL2 otherwise; a URL parameter on test pages forces one for comparison); `Caps.ledger() -> List<&2, Feature>`.

**Laws.** `every_caps_has_a_tier` (total function; proved by cases); `tier_never_uses_a_missing_feature`: for each tier, every feature its plan needs is in that tier's requirement list; `plan_is_valid` extended to all tiers.

**Tests.** `caps.bend`: recorded capability sets from E3 map to the expected tiers.

**Measure.** Pictures on WebGPU against WebGL2 for all four projects, with the tolerance rule in `shot.bend` (the two APIs differ in depth range and rounding; the tolerance is fixed here and never loosened without the owner). Frame times on both backends. Pipeline creation time.

**Accept.** All four projects within tolerance on WebGPU; device loss is recovered (`Lost` event leads to a full `start`); imported shader assets show `Material.missing()` on WebGPU and this is written in `material.bend`'s Limits and in `E/docs/shaders.md` (they are GLSL-only until Vini's tool emits WGSL).

**Read first.** S4: three.js `src/renderers/webgpu/WebGPUBackend.js` and `src/renderers/common/Backend.js`; Babylon `Engines/webgpuEngine.ts`. WebGPU and WGSL specifications for clip space, texture origin, alignment. [remembered].

**Risk.** Coordinate conventions (clip z 0..1, flipped framebuffer y) leak into Bend: they are one `Caps`-dependent projection fix in `frame/block.bend`, with a test on a known point.

**Owner.** None.

### R4. Geometry and the PBR core

**Goal.** Normals, tangents, two UV sets; Filament's standard surface with one sun in an HDR target; tone mapping; skinned characters in the same pipeline. First realistic picture.

**Files.** Change `mesh.bend` (`Layout`, a mesh from a file: `FileMesh{url, layout, parts}` beside the list-built `Mesh`), `material.bend` (`Surface{base, normal, orm, emissive, ...}` as a third `Material` case built from graph nodes), `E/engine/scene/scene.bend` (nothing structural: `Shown` keeps one mesh and one material). Create `shader/lib/brdf.bend`, `lib/light.bend`, `lib/tonemap.bend`, `light/sun.bend`, `post/exposure.bend`, `settings.bend`. Change `E/tools/gltf.ts`: a static-mesh mode that writes `mesh.bin` + a Bend module describing layout, parts and materials; it refuses a mesh without NORMAL or TANGENT (the importer is the gate, as it already is for rigs). Create `E/tests/render/brdf.bend`, `E/projects/pbr/` (a test project: spheres over a roughness/metallic grid, as Filament's material guide shows).

**Functions.** `Brdf.d_ggx`, `Brdf.v_smith_ggx_correlated`, `Brdf.f_schlick`, `Brdf.fd_lambert`, `Brdf.surface(...)` as `Fn` values; `Tonemap.pbr_neutral`, `Tonemap.aces` as `Fn`; `Sun.direction(+time: F32, +reduce: Bool) -> V.V3` (frozen under reduce motion); `Exposure.ev100(...)` (manual exposure only in this phase).

**Laws.** `surface_program_is_ok` for every combination of {static, skinned} x {T0, T1+}; `layout_matches_pipeline`: the attribute list of each built-in pipeline equals the mesh layout it draws; `sun_stands_still_when_reduced`: `Sun.direction(t, True{}) == Sun.direction(0.0, True{})` for all `t` (structural: the function ignores `t`).

**Tests.** `brdf.bend` through `Eval`: `D_GGX`, `V`, `F` at fixed inputs against values computed from Filament's formulas; energy check of the white-furnace kind at a few roughness values within a tolerance; PBR Neutral at the reference points Khronos publishes.

**Measure.** The sphere-grid picture on both backends, compared with `Eval` rendering the same kernel on the CPU for a 64x64 crop (GPU within tolerance of CPU). Frame time of the mannequin scene; no regression against R3.

**Accept.** GPU equals CPU evaluation within tolerance on both backends; the mannequin is lit by the standard model (the half-Lambert look is gone: show the owner before/after and get her agreement before merging, since it changes what is seen); `mesh_vert` no longer inverts a matrix per vertex.

**Read first.** S4: Filament `shaders/src/surface_brdf.fs`, `surface_shading_model_standard.fs`, `surface_light_directional.fs`, `filament/src/ToneMapper.cpp`; Bevy `crates/bevy_pbr/src/render/pbr_lighting.wesl`. Karis 2013. S1: Unreal's shading model documentation. S3: Gregory on lighting. [remembered].

**Risk.** T0 has no HDR target: the surface shader tone maps itself (a `Program` variant, covered by the law above).

**Owner.** D3 (look), D9 (the mannequin's new lighting).

### R5. Textures and image-based lighting

**Goal.** Material maps on compressed textures; sky light, diffuse and specular.

**Files.** Create `E/tools/textures.ts` (a shell that runs external encoders and writes a Bend manifest per texture: format variants, size, mip offsets), `E/engine/render/texture.bend` (`Tex`, `variant(+caps, +t) -> Source`), `shader/lib/ibl.bend`, `shader/lib/sky.bend`, `light/sky.bend`, `E/bake/ibl.bend` (prefilter and SH projection, pure), `E/bake/dfg.bend` (the DFG table), `E/bake/cli.bend` (IO entry), `E/bake/LAWS.bend`, `E/bake/PROOF.bend`. Change `E/LAYERS.bend` (a `bake/` place and layer, typed, never ships), `node.bend` (texture nodes), `E/export/` asset roles for textures (with Caio). Create `E/tests/render/sh.bend`.

**Functions.** `Sky.radiance` as an IR `Fn` (one analytic sky; the model is chosen in "Read first" and recorded); `Sky.sh9(+sun: V.V3) -> List<&2, V.V3>` computed through `Eval` on a fixed direction set; `Ibl.prefilter(...)` in the baker, run with `!` where the work is uniform; runtime: the dynamic sky's specular cube is re-rendered and filtered one face per frame on the GPU when the sun moved more than a threshold (never under reduce motion, since the sun does not move).

**Laws.** `variant_exists_for_every_caps`: `Texture.variant` always returns a source the capability set can load (falls back to the uncompressed file); `sh_has_nine_bands`; `layers_bake_never_ships` (in `LAYERS.bend`'s own laws).

**Tests.** `sh.bend`: SH projection of a constant sky gives only the first coefficient; of a single direction gives the known basis values. DFG table values at corners against Filament's.

**Measure.** GPU memory of the test scene's textures per tier (computed in Bend from the manifest, shown on the bench page later); load time; picture of the sphere grid under sky light vs `Eval`.

**Accept.** A phone-class capability set loads only ASTC files; a desktop set only BC7; texture memory of the PBR test scene on T1 fits the budget chosen in D5.

**Read first.** S4: Filament `shaders/src/surface_light_indirect.fs`, `libs/ibl/src/CubemapIBL.cpp`, `CubemapSH.cpp`, `Engine/Source/Programs/cmgen`; Bevy `environment_map`. KTX and encoder tool documentation (`astcenc`, a BC7 encoder). Sky model paper of the model chosen. [remembered].

**Risk.** Encoders are not installed (`which astcenc` found none): `textures.ts` refuses with the install command, as the HLSL path does for `dxc`. Finding 9 slows baker output: write in chunks with `File.write_at`.

**Owner.** D5 (texture memory budget per tier), D2 (public name is not needed yet).

### R6. Sun shadows

**Goal.** Cascaded shadow maps with stable cascades and filtered edges, scaled by tier.

**Files.** Create `light/cascade.bend` (split distances, per-cascade matrices, texel snapping), `shader/lib/shadow.bend` (PCF; PCSS only on T2+), change `frame/plan.bend` (a shadow pass per cascade into a depth array or an atlas, chosen by capability), `frame/block.bend`. Create `E/tests/render/cascade.bend`.

**Laws.** `cascade_count_matches_tier`; `shadow_pass_precedes_main` (from `Graph.valid`); `cascades_cover_near_to_far` as a structural law on the split list's length and endpoints (first is the camera's near, last the shadow distance; values themselves are tests).

**Tests.** Split values against the practical split scheme at fixed inputs; a point known to be inside cascade 1 maps inside its texture; snapping moves the matrix by whole texels.

**Measure.** Shadow pass time per cascade (timer queries on desktop; on phones by turning cascades off and on and comparing frame time p50); shimmer check: two pictures one millimetre of camera travel apart differ in fewer shadow-edge pixels than the rule in `shot.bend`.

**Accept.** Skinned and static meshes cast and receive; T0 has one cascade; no shimmer by the rule above.

**Read first.** S4: Filament `filament/src/ShadowMap.cpp`, `ShadowMapManager.cpp`; Bevy `crates/bevy_light/src/cascade.rs`, `bevy_pbr/src/render/shadow_sampling.wesl`. S1: Unreal CSM and Source `env_cascade_light`. [remembered].

**Owner.** None.

### R7. The Bend-native baker: lightmaps, probes, transfer

**Goal.** CS-class static lighting, and day/night GI for the open world, computed natively in parallel and cheap at runtime. This is the phase that uses Bend's own strength.

**Files.** Create under `E/bake/`: `bvh.bend`, `trace.bend`, `gather.bend` (path-traced irradiance), `lightmap.bend`, `probe.bend`, `transfer.bend`, `cubemap.bend`, `pack.bend` (RGB9E5 and file layout), extend `cli.bend`. Create under `E/engine/render/`: `light/lightmap.bend`, `light/probe.bend`, `light/transfer.bend`, `shader/lib/lightmap.bend`, `shader/lib/probe.bend`. Change `E/tools/dev.ts` (serve baked files), `E/export/` (asset roles). Create `E/tests/bake/*.bend`, `E/projects/room/` (a closed test room with one window: the classic bounce test).

**Design.**
- The baker reads the same scene module the game imports, plus the mesh files the importer wrote.
- Traversal runs on CPU cores through parallel lets, split per lightmap tile and per probe so the two sides of each fork are balanced (`GUIDE.md` on balance). No `!` in traversal (SHADERS.md).
- Lightmaps: irradiance per texel on the mesh's second UV set, plus a dominant-direction texture so normal maps keep their relief in shade. The second UV set comes from the authoring tool; the importer refuses a lightmapped mesh without it (Limits: no automatic unwrapping).
- Probes: a regular grid per Place cell (`E/engine/core/place.bend`, 1024 m cells) at a spacing set in `settings.bend`. Each probe stores irradiance for fixed-light places, or a **transfer**: its response to each sky SH coefficient and to the sun from a small set of directions, including one bounce. Runtime irradiance = transfer applied to the current sky SH and sun, computed in Bend only when the sun moved, written into the probe texture a slice per frame.
- Reflection cubemaps with box projection for interiors.

**Laws.** `bvh_leaves_hold_every_triangle` (count law on a small mesh); `bvh_node_boxes_nest` cannot be proved with F32, so it is a test; `lightmap_tiles_cover_the_atlas_once` (integer law on the tiling); `probe_grid_index_roundtrip` (integer); `transfer_has_one_row_per_basis`.

**Tests.** A ray against a known triangle; the furnace test (a closed white box with a uniform emitter converges to the analytic value within tolerance); transfer applied to the baking sky reproduces the directly baked irradiance within tolerance; a baked file reads back equal.

**Measure.** Bake time of `Projects/room` on this Mac by core count (`+RTS --threads 1/2/4/8`): the speed-up curve is a publishable number. Runtime cost of lightmap + probe sampling (frame time with and without). Asset bytes.

**Accept.** The room shows visible colour bounce and soft contact shadows on both backends on T1; moving the sun with transfer probes changes indirect light with no rebake, at a measured per-update Bend cost under 1 ms on the emulated phone (if not, spread the update over more frames); with reduce motion on, the sun does not move and the probe texture is written once.

**Read first.** S4: Bevy `crates/bevy_pbr/src/lightmap/`, `light_probe/irradiance_volume.rs`, `environment_map`; `B/demos/app_ray_tracer_3d/main.bend` and `B/demos/app_slash_boss_3d/bend3d.bend` for Bend's parallel idioms. Papers: Sloan, Kautz, Snyder 2002 (precomputed radiance transfer); Stefanov and Gilabert, GDC 2012 (Far Cry 3 radiance transfer volumes); Valve's radiosity normal mapping and ambient cube notes; CS2 lighting documentation. S1: Unreal Lightmass and volumetric lightmaps, Unity adaptive probe volumes. [all remembered; the two Bend demos were listed, not read].

**Risk.** This is the largest single risk in the plan. Fallbacks in order: (1) if transfer probes do not converge or cost too much, ship irradiance probes baked at a few times of day and blend between them; (2) if the native baker is too slow, reduce lightmap resolution, never move it out of Bend; (3) if finding 9 blocks file output, write per-tile files. Light leaking through thin walls is a known probe problem: record it in Limits and place probes by the rule read in "Read first".

**Owner.** D6 (where bakes run for the real planet: developer machines, a build server, or on demand).

### R8. Post-processing

**Goal.** Bloom, colour grading, anti-aliasing, ambient occlusion, exposure. Vini's track; it can start as soon as R4 is merged and run beside R5-R7.

**Files.** Create `post/bloom.bend`, `post/grade.bend`, `post/aa.bend`, `post/ao.bend`, `shader/lib/post/*.bend`; change `frame/plan.bend`, `post/exposure.bend`. Create `E/tests/render/post.bend`.

**Design.** Bloom as a downsample/upsample chain whose mip count comes from the tier. Grading through a 3D LUT built by a Bend function from a `Grade` value (this is where the realistic and the stylized look differ: one data value, D3). AA: MSAA on T1, TAA on T2+ unless reduce motion, FXAA when neither. AO: a fragment GTAO on T2, the compute version in R10.

**Laws.** `post_chain_is_valid` per tier; `reduce_motion_has_no_temporal_pass`: for every tier, `Plan.graph` with reduce motion on contains no pass of kind `Temporal`; `exposure_is_fixed_when_reduced`.

**Tests.** LUT identity leaves colours unchanged (`Eval`); bloom threshold curve at fixed inputs; tone-mapped output of reference colours.

**Measure.** Each pass's cost per tier (timer queries on desktop; on/off frame-time difference on phones); pictures per pass on both backends.

**Accept.** Each pass can be removed from the plan by `settings.bend` alone; the phone tier's post chain costs less than the share of the frame fixed in D4.

**Read first.** S4: Filament `filament/src/materials/bloom/`, `materials/ssao/` (gtao), `materials/antiAliasing/taa`, `filament/src/ColorGrading.cpp`; Bevy `bloom/`, `taa/`, `tonemapping/`; the XeGTAO repository. [remembered].

**Owner.** D3, D7 (TAA policy under reduce motion, recommended in A9).

### R9. The CPU frame budget

**Goal.** A scene with several animated characters and hundreds of objects holds the frame target on the phone.

**Files.** Change `E/engine/anim/pose.bend`, `skin.bend`, `figure.bend`: model matrices in an `Array<F32>`, walked once in bone order (the importer already orders parents before children, `Engine/Source/Programs/gltf.ts`), written straight into the frame block. Create `frame/cull.bend` (coarse culling by Place cell and a uniform grid; writes `vis`), `frame/instances.bend` (static instances share one mesh and one draw), `frame/scale.bend` (dynamic resolution from frame-time samples). Create `E/tests/anim/palette_array.bend`.

**Laws.** `palette_array_has_sixteen_per_bone` (size law); `cull_never_hides_inside_the_frustum` cannot be proved (F32): test it. `scale_stays_in_range` is a clamp: structural if written with `F32.clamp` and proved by the clamp's law if Base has one, otherwise a test.

**Tests.** New palette equals the old list-based palette within a tolerance for the idle and walk clips at several times; culling against hand-placed boxes.

**Measure.** Pose + palette time per mannequin before/after on Bun (the existing 17 ms figure) and on the emulated phone; frame p50/p95/p99 with 1, 5, 10 mannequins; total per-frame Bend time.

**Accept.** One mannequin's pose + palette under 2 ms on the JS target on this Mac (proposal; confirm in D4), pictures identical within tolerance. If the target is missed after arrays, the remaining options go to the owner with the measured numbers: job-level Web Workers (each a Bend instance, results returned as transferable typed arrays; needs the block design of A3, which is why it is possible), or Wasm (D8).

**Read first.** S5: `B/bend2/base.bend` Array section, `B/guide/GUIDE.md` Arrays and Quantities [read]. S4: Bevy's visibility and batching modules; S3: Gregory on animation pipelines and visibility. [remembered].

**Risk.** Arrays are affine and cannot be shared between two readers: the pose pass owns the array and returns it. If an API is missing (for instance bulk copy), report it upstream and loop.

**Owner.** D4, D8.

### R10. The compute tier: desktop-grade on WebGPU

**Goal.** What no web engine ships in production, on T3, each part behind a capability and with a fallback already working from earlier phases.

**R10a. Clustered lights and GPU-driven drawing.** Files: `light/cluster.bend`, `shader/lib/cluster.bend` (compute stage in the IR: extend `emit_wgsl.bend`), `frame/gpu_cull.bend` (frustum and depth-pyramid culling in compute, indirect draws). Law: `compute_passes_only_on_compute_tiers`. Accept: 256 point lights in the test scene within the T3 frame target; same picture as CPU culling.

**R10b. Distance-field probe relighting.** Files: `E/bake/sdf.bend` (per-mesh and merged global distance fields; brute force per voxel over flat candidate lists, the shape SHADERS.md says suits `!`), `light/sdf.bend`, `shader/lib/trace.bend` (sphere tracing the global field in compute), `light/relight.bend` (a fixed number of probes re-traced per frame, the rest kept). The transfer probes of R7 remain the base; this adds response to geometry that changed. Accept: opening a door in the test room changes the indirect light within a measured number of frames; cost per frame stays under the share in D4. Fallback: transfer probes only.

**R10c. Virtual geometry experiment.** Files: `E/bake/meshlet.bend` (meshlet clustering and simplification hierarchy, offline, parallel), `frame/visbuffer.bend`, `shader/lib/raster.bend`. Two-pass compute rasterization now (depth with `atomicMax` on 32 bits, then id written where depth matches); one pass with `atomicStoreMax` on `atomic<vec2u>` when `Caps` reports `atomic_vec2u_min_max`. Accept or stop: it is kept only if it beats the hardware path on the dense test scene on the desktop benchmark machine; otherwise the result is written down and the code stays behind the flag. Limits: static meshes only.

**Laws (all).** `plan_is_valid` over the new capability flags; `fallback_exists`: removing any single T3/T4 feature from `Caps` still yields a valid plan.

**Tests.** Cluster assignment of hand-placed lights; a sphere-traced ray against an analytic sphere field through `Eval`; meshlet hierarchy invariants as integer laws where they are counts (every triangle is in exactly one leaf meshlet).

**Read first.** S1: Epic's Lumen and Nanite documentation and the SIGGRAPH 2021 Nanite talk [Lumen technical details read by me; the rest remembered]. S4: Scthe/nanite-webgpu source [README read by me], Bevy `meshlet` and `bevy_solari`, Babylon clustered lights, Godot's SDFGI source. Specifications: `gpuweb/proposals/atomic-64-min-max.md` [read]. Issue #920's prototype (`AdrielSantana/metal-bending`, `rt.js`) for measured WebGPU dispatch costs [issue read, code not].

**Risk.** Each sub-phase is independent and may be cut without touching the demo's phone path.

**Owner.** D10 (how much of R10 must be in the first public post).

### R11. The demo scene, the benchmark page, the post

**Goal.** A live link, running on a phone, that proves the claim, and a page that publishes the numbers.

**Files.** Create `E/projects/demo/` (scene modules, materials, baked data, credits), `E/projects/demo/CREDITS.md` (every CC0 source with its URL), `E/projects/bench/` (a `Web.bend` page built only from Bend-UI pieces: the canvas, the tier, the capability list, frame-time percentiles, per-pass costs where timers exist, texture memory, bundle bytes, page-ready time, unknown features from the ledger), `E/engine/render/bench.bend` (statistics as pure functions: percentiles, the report value), `E/tests/render/bench.bend`. Use `bun run export` for the build (with Caio).

**The scene.** An original place, not a copy of any map: a small sunlit street with an open interior room, so one view holds direct sun with cascaded shadows, a lightmapped interior with colour bounce, a doorway contrast for tone mapping, metal, plaster, wood and concrete from Poly Haven and ambientCG, and several mannequins playing library clips. One `Grade` value switches realistic and stylized (D3). On T3 the same scene adds many small lights and probe relighting. With reduce motion on (setting or system), it opens still, and motion starts only when the person presses play.

**Laws.** `demo_scene_is_complete` (`Scene.complete`); `demo_assets_within_budget`: the manifest's byte sums are under `Contract.code_budget()` and `Contract.asset_budget()` for the first view (or the budget D5 sets); `bench_report_has_every_field`.

**Measure and publish.** On each device of D1: page-ready time, bytes, tier, frame p50/p95/p99 over a fixed 60 s camera path (a cut sequence of still views under reduce motion), per-pass costs, texture memory, thermal drift (the same run after 10 minutes).

**Accept.** The frame target of D4 on every device of D1; identical pictures before and after `bun run export`; the bench page shows only measured values.

**What the owner tests.**
1. Open the live link on her phone: the scene appears within the contract's time, holds the frame target, and nothing moves by itself with reduce motion on.
2. Open it on a desktop with WebGPU and on one with WebGPU disabled: same scene, tier shown on the bench page.
3. Toggle the look (if D3 keeps both).
4. Move the sun on the open-world test (R7): indirect light follows.
5. Read the bench page numbers against the ones written in the post.
6. `bun run check` and `bun Engine/Source/Programs/shot.ts` on her machine: both pass.

**Owner.** D2 (name), D3, D11 (the post's text and claims; quotes marked unverified in the brief stay out unless she verifies them).

### Order and what may run in parallel

R0 → R1 → R2 → R3 → R4 are strictly in order. After R4: R5 → R6 → R7 on the main track, R8 beside them (Vini), R9 any time after R2. R10 after R7 and R9. R11 last; its scene authoring can begin after R5.

---

## 4. Decisions only the owner can make

- **D1. Benchmark devices.** Which phones, which desktop, which headset. Recommendation: her own phone, one mid-range Android from 2022 or later, one iPhone on iOS 26, this Mac, one Windows machine with a discrete GPU.
- **D2. The public name** of the render layer (needed by R11).
- **D3. The look of the first post:** realistic, stylized, or both through the grade switch. Recommendation: realistic first; it is the claim nobody has made on the web.
- **D4. Frame targets and budgets:** frames per second per tier, and the share of the frame for post-processing, GI updates and Bend. Recommendation: 60 on T1 phones that have WebGPU, 30 as the floor on T0.
- **D5. Asset budgets:** whether the demo keeps `Contract.asset_budget()` (2 MB before play) and streams the rest, and the texture memory limit per tier.
- **D6. Where bakes run** for the real planet.
- **D7. Temporal anti-aliasing under reduce motion.** Recommendation in A9: off.
- **D8. Wasm from Bend's C output.** It works downstream only, on a fork; the engine has just stopped depending on a fork. Recommendation: not now; keep the A3 boundary so the switch is one import; send the engine's measurements to issues #1352 and #1598.
- **D9. The mannequin's lighting changes** from half-Lambert to the standard model in R4.
- **D10. How much of R10 the first post must show.** Recommendation: R10a only; R10b and R10c as follow-up posts.
- **D11. The post's claims and quotes.**
- **D12. `E/export/contract.bend:88` pins Bend "2.0.40"** against the rule to follow the latest Bend (with Caio).
- **D13. `E/docs/barriers.md` describes a native track ("bend-gpu with OpenGL") that has no code.** Keep the claim, or correct the document.
- **D14. Automatic lightmap unwrapping** is left out (authoring tool provides the second UV set). Accept this limit or add a phase.

---

## 5. What was verified in this session and what is only remembered

**Read in this session.**
- Both `AGENTS.md` files; `E/master.txt`; `E/LAYERS.bend` (head); `E/tools/check.ts`, `test.ts`, `gltf.ts` (header); `E/package.json`, `bunfig.toml`.
- All of `E/platform/web/*.js`; `E/engine/render/mesh.bend`, `material.bend`, `LAWS.bend`, `PROOF.bend`, `shader/glsl.bend`, `shader/node.bend`, `shader/compile.bend` (header), `shader/asset.bend` (header); `E/engine/anim/figure.bend` (first 120 lines); signatures of `scene`, `camera`, `world`, `place`, `vec`, `transform`, `time`; `ACCESSIBILITY.bend`; `E/docs/not-in-bend.txt`, `shaders.md`, `barriers.md`, `world.txt`; `E/export/contract.bend:80-94`.
- `E/node_modules/bend-ui/Web.bend` (all), `web-driver.js` (first 120 lines), `PATCH.bend` (first 80 lines).
- `B/README.md`, `B/guide/SHADERS.md`, `B/guide/EFFECTS.md` (all); `B/guide/GUIDE.md` (parallelism, arrays, quantities, JS interop, tooling sections); `B/WONTFIX.txt`; `B/bend2/base.bend` (Array, File, type heads); `B/bend2/comp.ts` (array intrinsics and JS runtime); recent commit log.
- Upstream: issues #920, #1352, #1598 and PR #866 (description head) through `gh`.
- Web: Scthe/nanite-webgpu README; Epic "Lumen Technical Details"; `gpuweb/proposals/atomic-64-min-max.md`; Chrome "What's next for WebGPU" (dated 2024-11-21: it does not mention ray tracing, mesh shaders or HDR).

**Not read; remembered or taken from the brief.**
- Step 3: Gregory's *Game Engine Architecture* was not opened. Every phase lists the chapter topic to read.
- Step 4: no Filament, Bevy, three.js, Babylon or Godot source file was opened. Paths are from the brief or from memory and must be confirmed when read.
- Step 1: Unreal and Unity documentation other than the Lumen page.
- All papers (Karis 2013, precomputed radiance transfer, Far Cry 3 transfer volumes, XeGTAO, sky models).
- Texture format capabilities (RGB9E5 filtering, ASTC/BC availability) and MSAA being cheap on tile-based phones: remembered; E3 measures them.
- Every phone cost in this plan is unmeasured until R0 and each phase's measurements.
- Whether any stable browser ships `atomic_vec2u_min_max`.
- The two Bend demos named as baker references were listed, not read.

**Not tested.** Nothing was run: no build, no check, no page. E1-E6 exist because the claims they cover are read from source, not observed.

### Critical Files for Implementation
- /Users/isabellaherman/Documents/opengameworld/engine/platform/web/draw.js
- /Users/isabellaherman/Documents/opengameworld/engine/engine/render/shader/glsl.bend
- /Users/isabellaherman/Documents/opengameworld/engine/engine/render/shader/node.bend
- /Users/isabellaherman/Documents/opengameworld/engine/node_modules/bend-ui/web-driver.js
- /Users/isabellaherman/Documents/opengameworld/bend/guide/SHADERS.md