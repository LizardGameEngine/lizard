# Render R0: instruments and ground truth

Phase R0 of `Engine/Docs/render-plan.md`. Measured on 2026-11-25 on this Mac (Apple silicon, Metal 3),
Bun 1.3.2, Bend at bendlang/bend main 6180be5b, Playwright Chromium (playwright-core 1.61.1).

## Tools made

- `Engine/Source/Programs/shot.ts` + `Tests/render/shot.bend`: pictures of the canvas for every project, compared
  with a stored baseline. The shot list and the rule "two pictures are the same" are Bend
  (`Shots.shots()`, `Shots.same()`); the tool only takes pictures and counts differing pixels.
  Headless Chromium, SwiftShader, reduce motion on.
- Reproducibility: two runs in a row on unchanged code gave 0 differing pixels on all four
  projects (water, mannequin, character, animation).

## Breaches fixed

| Breach | Fix | Picture |
|---|---|---|
| `Engine/Source/Runtime/Platform/Web/draw.js` hard-coded `u_tint` | `Glsl.tint()` in `Engine/Source/Runtime/Renderer/shader/glsl.bend` | unchanged (same number) |
| `draw.js` sent the negated eye position as `u_eye_dir`; the rim was right only at the origin | `skinned_vert` writes `v_world`; `skinned_frag` uses `normalize(u_eye - v_world)` | changed: mannequin and animation, 5205 pixels, largest channel difference 31 (the rim). Before: `Tests/shots/<p>.before-rim-fix.png` |
| `Engine/Source/Runtime/Renderer/material.bend` had no `Limits now:` block | added | none |
| `Engine/Source/Runtime/Platform/Web/materials.js` re-checks values in JS | not fixed in R0: the Bend catalog lives in `Engine/Source/Editor/`, which `Engine/Source/Runtime/Platform/Web/` may not import; `materials.js` is deleted in R2, where values come from Bend | none |

## Experiments

**E1. Per-frame data path.** Filling 4096 F32 cells from Bend on the JS target (Bun, warm, mean
of 600 runs):

| Path | Time |
|---|---|
| `Array<F32>` with `Array.set` (`Array.new(F32, 12n, 0.0)` is a plain JS array of 4096) | 0.021 ms |
| `List<&2, F32>` + `flat()` + `new Float32Array` (today's path, `Engine/Source/Runtime/Platform/Web/gpu.js`) | 0.121 ms |

About 6 times faster, and no garbage per frame. The emulated-phone number (CPU 4x slower) is not
measured yet.

**E2. A `Float32Array` where Bend expects `Array<F32>`.** Works: `Array.set` writes into the
caller's `Float32Array` in place and returns the same object (`r === f` is true). The driver can
hand Bend a typed array and upload it with no copy. Not promised by Bend's docs beyond "an Array
argument is the caller's own array" (`bend/guide/GUIDE.md`, JS interop); recorded here so a Bend
change that breaks it is caught.

**E3 and E4. Capabilities on this Mac** (Chromium from Playwright):

| Launch | WebGL2 | WebGPU adapter | Notes |
|---|---|---|---|
| headless, SwiftShader | yes, max texture 8192, MSAA 4 | no (`navigator.gpu` exists, no adapter) | used by `Engine/Source/Programs/shot.ts` |
| headless, real GPU (`--use-angle=metal --enable-unsafe-webgpu`) | yes, 16384, MSAA 8 | yes, apple / metal-3 | WebGPU pictures can be taken headless |
| headed | yes | yes | same features |

WebGL2 extensions (all three): `EXT_color_buffer_float`, `EXT_color_buffer_half_float`,
`OES_texture_float_linear`, ASTC, S3TC, ETC, BPTC, `EXT_disjoint_timer_query_webgl2`.

WebGPU features on this Mac: `bgra8unorm-storage`, `clip-distances`, `core-features-and-limits`,
`depth-clip-control`, `depth32float-stencil8`, `dual-source-blending`, `float32-blendable`,
`float32-filterable`, `indirect-first-instance`, `primitive-index`, `rg11b10ufloat-renderable`,
`shader-f16`, `subgroups`, `texture-compression-astc`, `-bc`, `-etc2` (and sliced 3D),
`texture-formats-tier1`, `-tier2`, `timestamp-query`, `chromium-experimental-subgroup-matrix`.
No 64-bit atomics feature is reported.

WebGPU needs a secure context: on `about:blank` `navigator.gpu` gives no adapter; on
`http://localhost` it does.

Phones, the Windows desktop and the headset (decision D1) are not measured.

**E5. Bend's per-frame calls today** (Bun, warm, 300 runs after 30 warm-up):

| Call | animation project (mannequin, 171 bones) | character project |
|---|---|---|
| `Camera.frame` | 0.005 ms | 0.001 ms |
| `Scene.things` | 0.001 ms | 0.000 ms |
| `World.fade` | 0.000 ms | 0.000 ms |
| `Figure.palette` + `flat` | **16.0 ms** p50, 16.8 p95 | 0.057 ms |
| `Figure.lines` + `flat` | **16.0 ms** p50, 16.8 p95 (only when bones are shown) | 0.066 ms |

One mannequin costs a whole 60 fps frame on a fast desktop CPU before any drawing; with bones
shown, two frames. Everything else is negligible. This moves R9 (the CPU frame budget) right after
R2: no realistic scene with the mannequin can hold 60 fps until it is done.

**E6. Writing 4 MB from native Bend.** Not run yet; it matters from R5 (baker output) and is run
there.

## Not tested

- Anything on a phone or emulated phone.
- E6.
- The editor's interactions after the rim fix (only pictures were compared).
