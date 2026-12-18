# Render R2: the GPU vocabulary and the fixed driver

Phase R2 of `Engine/Docs/render-plan.md`. Done on 2026-12-07 on this Mac (Apple silicon), Bun 1.3.2,
Bend at bendlang/bend main 698b3c90 plus five local commits (branch `uniibots`: Window.copy,
Window.paste, IO.zone), Playwright Chromium (playwright-core 1.61.1, headless, SwiftShader).

## What was built

| File | What it is |
|---|---|
| `Engine/Source/Runtime/Renderer/gpu/gpu.bend` | The vocabulary: `Cmd` (Reset, Mesh, Texture, Pipeline, Bind, Pass), `Draw`, `Answer` (Linked, Failed, Arrived, Absent) |
| `Engine/Source/Runtime/Renderer/assets.bend` | What the page loaded (a skin's file and pictures, a project's shader files), as Bend values |
| `Engine/Source/Runtime/Renderer/frame/block.bend` | The frame block: one `Array<F32>`, each number's place, and its writers |
| `Engine/Source/Runtime/Renderer/frame/sync.bend` | A scene as a `Plan` (what is drawn, where its numbers are) and as commands |
| `Engine/Source/Runtime/Renderer/render.bend` | What the driver calls: `start`, `rebuild`, `edited`, `answer`, `frame`, `problem` |
| `Engine/Source/Runtime/Platform/Web/gpu-driver.js` | The driver: keeps the State, runs commands, tells Bend what the GPU and the network answered |
| `Engine/Source/Runtime/Platform/Web/gpu-webgl2.js` | The WebGL2 backend |
| `Tests/render/render.bend` | 23 checks |

Deleted: `Engine/Source/Runtime/Platform/Web/draw.js`, `gpu.js`, `materials.js`, `shaders.js` (515 lines). The two new
JavaScript files are 327 lines.

What left JavaScript with them:
- The second copy of the rule "what a parameter may be worth" (`materials.js`'s `validValue`):
  `frame` asks `shader/asset.bend`'s `value`.
- Which control fills which type of uniform, and the two messages about a shader file whose
  uniforms do not match its parameters (`shaders.js`): `render.bend`'s `suits` and `wrong_one`.
- What is drawn (`draw.js`: enabled, and shown or rigged): `Engine/Source/Runtime/Engine/Scene/hierarchy.bend`'s `drawn`.
- Every uniform and attribute name, the order of the draws, and each draw's depth and blend
  state. `bun run check` now fails if a file of `Engine/Source/Runtime/Platform/Web/` writes a shader variable's name
  (`LAYERS.bend`'s `shader_name`).

## Measured

Pictures (`bun Engine/Source/Programs/shot.ts`, baseline taken on this branch before the change): 0 differing
pixels on water, mannequin, character, animation and arena (arena was added to the shots).

The old and the new renderer side by side on one page (two canvases, same scene and camera), for
what the project shots do not show:

| Case | Differing pixels |
|---|---|
| mannequin with its bones shown | 0 |
| water with the shader file Ripples (GLSL) | 0 |
| the same with changed values (tint, density, pattern, highlights) | 0 |
| the same with values that are not valid (each falls to its default) | 0 |
| a shader file the project does not have (missing material) | 0 |
| a shader file with a problem (missing material) | 0 |
| a disabled thing | 0 |
| Ripples applied as an edit, after the first picture | 0 |
| bones shown as an edit | 0 |

One frame, 60 draws each, p50 / p95 in ms (headless, SwiftShader):

| Scene | Old | New |
|---|---|---|
| mannequin | 14.4 / 14.7 | 14.3 / 14.5 |
| mannequin, bones shown | 28.6 / 28.9 | 28.5 / 28.9 |
| water, Ripples | 0.0 / 0.1 | 0.0 / 0.1 |
| arena | 0.0 / 0.1 | 0.0 / 0.2 |

The mannequin's frame is still the cost of its pose (R0's E5): R9.

A game exported with `bun run export web water` builds (69,190 bytes of code on the wire) and
draws.

## Found on the way

- Base's `List.length` keeps a call open for every item (in Bend's JavaScript), and the browser's
  stack ends near 9,500 of them: counting the water plane's 9,600 indices from inside an event
  handler overflowed it, some of the times. A def that hands its result to its own last call is
  run as a loop instead (300,000 items counted in a test), so `frame/block.bend` counts and copies
  long lists that way (`count`, `count_u32`, `kept`). Any walk of a mesh's list in Bend needs the
  same care.
- The same holds for a text (found on 2026-12-07, outside the renderer): Base's `String.split` and
  `String.lines` keep a call open for every character, so the script editor stopped with the same
  error on a script of 1,000 lines (20,500 characters; 8,200 passed). `Engine/Source/Runtime/Core/text.bend`'s
  `lines` reads a text as a loop, and the script editor, the Project window's list of files and
  the dev server's answers use it (a script of 2,000 lines now draws).

## Not built, and why

- `gpu/patch.bend`, `frame/graph.bend`, `frame/plan.bend` and `Caps`: there is one pass, to the
  canvas, on one backend, so there is nothing to plan or to compare yet. A new scene is put on the
  GPU whole (the driver keeps fetched files, pictures and linked programs). They belong to the
  phase that adds a second target or the second backend (R3).
- `Figure.palette_into`: the bone matrices are still made as a list and copied into the block
  (same time as before). R9.
- The laws listed in the plan for R2 are about the graph and the patch, which do not exist. The
  renderer has tests, no laws.

## Not tested

- HLSL shader files on the GPU (no `dxc` on this machine). The rule that an HLSL uniform is
  bound by the last part of its name is tested on a made-up list of uniforms.
- A real GPU (pictures are SwiftShader's), a phone, a lost WebGL context.
- The frame time in the editor while a gizmo is dragged.

## Read in this session, and only remembered

Read: `Engine/Docs/render-plan.md` (R2, 2.2, 2.3), the four deleted files, Bend-UI's `Web.bend` and
`web-driver.js` (the pattern the driver follows), Bend's guide (Arrays, JS interop, Effects),
`Engine/Docs/references/render-r0.md`.

Not read (the plan's "Read first" list for R2): Filament's `FrameGraph`, Bevy's render graph,
Babylon's frame graph, Unreal's RDG and Unity's SRP documentation, Gregory on the render
pipeline. They are about the render graph, which was not built; they are to be read with it.
