
## Run

Needs Bend (`bend`) and a clone of [bendlang/bend](https://github.com/bendlang/bend) at `../bend` (the loader in `bunfig.toml`).

```sh
bun install
bun run dev      # http://localhost:3100
bun run check    # laws, types, tests, the refs/ fence
bun run build    # bundle to dist/
```

### Windows with WSL 2

Install Bun and Bend inside the Linux distribution. Keep the Bend checkout next to this project, so both are visible from WSL. From PowerShell in the project folder, run the dev server using your default WSL distribution.

```powershell
wsl --cd (Get-Location).Path --exec bash -lc 'bun run dev'
```

Open [the editor](http://localhost:3100/) in your Windows browser. On Windows drives mounted in WSL, the dev server checks source files periodically so it can pick up edits from Windows programs. HLSL needs the Linux versions of [DXC](https://github.com/microsoft/DirectXShaderCompiler/releases) and SPIRV-Cross (`sudo apt install spirv-cross` on Ubuntu).

## Shaders and materials

Open `http://localhost:3100/?project=water` and select **Water** in the Hierarchy. In the Inspector's Material, pick **Ripples (GLSL)** in the Shader menu, or pick a shader in the Project window (`Assets/shaders`) and press Apply. Add fragment shaders and their JSON descriptors to `projects/<project>/shaders/`, or use the Project window's Create > Shader. The dev server rebuilds the catalog when those files change. HLSL import uses DXC and SPIRV-Cross. See the [shader module guide](docs/shaders.md) for the asset format, supported controls, tools, and architectural decisions.

## Transform component

Open [the Transform example](http://localhost:3100/?project=arena&scene=Transform) and select **Arm**. The Transform section shows the parent and the position in meters. Changing the parent preserves the world pose. Enter Play and click **Control** to turn **Pivot** and move the Arm with it. The `scripts/TurnPivot.bend` file demonstrates a write to a referenced object.

Import `engine/script/transform.bend` as `transform` in a Bend script. Typing `transform.` in the script editor lists its functions. `position(me)` returns a world `Place`, `localPosition(me)` returns the offset in meters, and `rotation(me)` returns a quaternion. Use `rotationDegrees(me)` for Euler degrees. Write scale with `setLocalScale`. Writes to a referenced object take effect after the scripts in the tick have run.

Export the same scene with `bun run export web arena --scene Transform` and run it with `bun run export serve arena`.

## Files

| File | What it is |
| --- | --- |
| `PROJECT.bend` | The projects (Water, Character, Mannequin, Animation), which one opens, each one's main scene and starting camera, and Play with each project's scripts |
| `library/` | The animation library: `catalog.bend` (the folders, and the clip an entry becomes on a character) and one folder per collection (`quaternius/`: the source files, `clips.json`, the motions `tools/clips.ts` wrote, the credits) |
| `projects/animation/` | The Animation project: the mannequin, to try the library on (Project window: Library/Animations) |
| `tools/clips.ts` | The clip importer: the animations of .glb files + clips.json → motions (Bend) |
| `mannequin/` | The standard character: `rig.json`, what the importer wrote (`gen/`), its laws, its scene and its credits |
| `projects/water/` | The Water project: a plane with a material |
| `projects/character/` | The Character project: the hand-written test arm (`arm.bend`) and its scene |
| `engine/scene/world.bend` | The World: origin, axes, units, ground grid, sky, grid fade |
| `engine/scene/camera.bend` | The camera: orbit, pan, zoom, view and projection, the ray through a pixel; `close_up()` frames a person; `follow()` puts it behind a character |
| `engine/core/place.bend` | Places in an open World: a 1 km cell and a position inside it, so nothing loses precision kilometers from the origin; `delta(a, b)` gives meters around a chosen origin |
| `engine/core/vector.bend`, `engine/core/quat.bend`, `engine/core/transform.bend`, `engine/core/matrix3x4.bend` | Vectors, 4x4 matrices, quaternions, position/rotation/scale, and a matrix of 12 numbers for what only turns, stretches and moves |
| `engine/core/text.bend` | A long text's lines, read as a loop (Base's own walk fills the stack past some 15,000 characters) |
| `engine/scene/scene.bend` | The scene as data: things with a place and a look (Shown, Rigged, Hidden) |
| `engine/render/mesh.bend`, `engine/render/material.bend`, `engine/render/shader/` | Meshes, material graphs, GLSL written by Bend (incl. the skinned shaders) |
| `projects/*/shaders/`, `tools/shaders/`, `editor/shaders/` | Project shader assets, the tool that reads them, and the catalog it writes (as JSON for the GPU and as Bend for the editor; both generated, not tracked) |
| `engine/anim/skeleton.bend` | The rig standard: bones with roles (Root, Deform, Twist, Support, Chain) and slots, and its laws |
| `engine/anim/pose.bend` | Poses: local transforms, model/world matrices in one pass, bones as lines |
| `engine/anim/clip.bend` | Clips: rotation and position keys, sampled with slerp, looping |
| `engine/anim/gait.bend` | A walk and an idle made by code, per slot, baked into clips |
| `engine/anim/blend.bend` | Two poses mixed by one weight |
| `engine/anim/hand.bend` | The fingers close by one grip number |
| `engine/anim/ik.bend` | Two-bone IK (law of cosines) |
| `engine/anim/feet.bend` | The feet on the ground: each at its own height and tilted with the slope, the hips as low as the walk needs |
| `engine/anim/lean.bend` | The trunk of a walking character: ahead of the vertical uphill, upright downhill, the head level |
| `engine/anim/helpers.bend` | One rule per Twist and Support bone, applied after the clip |
| `engine/anim/skin.bend` | Skinning matrices, written straight into the frame's numbers, and the weight laws (16-bit, sum 65535) |
| `engine/anim/figure.bend` | The character component: skeleton, skin, clips, helpers, parameters (time, speed, grip, bones) |
| `engine/anim/locomotion.bend` | Walking through the World in Play: reads the actions Walk and Side, never keys, and goes where they point from the camera, turning to face it; `context()` is W/S and A/D |
| `engine/input/` | Input: `keys.bend` (Bend's key codes, and the browser's KeyboardEvent.code for each), `keyboard.bend` (held, pressed, let go: a fold over Bend's events; focus lost lets go of all), `actions.bend` (buttons and axes, contexts with priority), `pointer.bend` (a click is a press let go within 8 px) |
| `engine/play/` | Play mode: `tick.bend` (60 fixed ticks a second, at most 8 a frame), `game.bend` (one tick: input, rules, clocks), `play.bend` (the session: Edit, Playing, Paused, Step; Stop gives back the edited scene), `follow.bend` (the camera behind the character: level on small bumps, smooth in height, in front of what would hide them, over the head when close) |
| `engine/script/` | Scripts: `rule.bend` and `respond.bend` (rules: a thing, a trigger, a response), `problem.bend` (a script that does not compile; Play and the build wait for it), and scripts attached to things, as Unity's MonoBehaviour: `attach.bend` (an attachment and its fields), `value.bend` (fields and message bodies as data), `me.bend` (what a script gets: its own thing), `world.bend` (the World to read, indexed: by id, name, tag, script, and near a place), `message.bend` (messages to a thing or a tag, delivered on the next tick), `run.bend` (one tick of every attached script) |
| `engine/core/ray.bend`, `engine/scene/pick.bend` | Rays and boxes (the slab method), and which thing is under a pixel |
| `engine/components/component.bend` | The components only some things have (`Collider`; `Terrain`; `Motion`, which Play puts on a character), one of each kind per thing, on or off |
| `engine/physics/` | Collision: `shape.bend` (box, sphere, capsule), `solid.bend` (a shape where it stands: how far out of it, and where feet rest on it), `walk.bend` (one tick of a character: slide, step, fall), `bodies.bend` (the scene's colliders, and a character held by them), `grid.bend` (who is near whom, without asking everyone) |
| `engine/terrain/` | The ground: `land.bend` (the numbers of a Terrain), `height.bend` (how high the World is at a place: one function for the picture, the feet and the camera), `patch.bend` (its shape in squares, for the GPU), `lod.bend` (which squares are drawn: fine near, coarse far, to 10 km), `ground.bend` (the ground of a scene) |
| `engine/scene/save.bend` | Saving: the places, tags and parts that differ from a scene's code, the things made or deleted in the editor, the rules and the attached scripts with their fields, written as Bend to `projects/<name>/scenes/saved/<Scene>.bend` |
| `engine/scene/id.bend` | A thing's id: an index and a generation, given by the scene's book, never the id of another thing even after it is gone |
| `projects/<name>/` | A project: `scenes/` (a `.bend` per scene, and `scenes/saved/` what the editor saved), `scripts/` (scripts attached to things: State, start, update), `systems/` (over the whole scene), `messages.bend` (its messages), `shaders/`, and the generated `project_generated.bend` (its registry) and `messages_generated.bend` (typed send and receive), by `tools/project/registry.js`, not tracked. Existing whole-scene scripts in `scripts/` still run as systems |
| `projects/arena/` | The engine's test of attached scripts: one script on two things, a reference, messages to a tag and to one thing |
| `tools/bench/` | `bun tools/bench/scripts.ts`: the cost of a tick with n attached scripts, in JavaScript (the browser's lane); `bend tools/bench/scripts.bend` compiled, natively |
| `projects/prefabs.bend` | What the Hierarchy's Create makes: Empty, Plane, Character, the standard meshes, Terrain |
| `editor/viewport/` | The viewport's editor parts: the axis gizmo's rules (`gizmo.bend`), the Transform handles (`transform-gizmo.bend`, drawn as an SVG by the page `transform-view.bend`), the editor's shortcuts (`keys.bend`, with their laws) and selecting by click (`select.bend`) |
| `editor/hierarchy/`, `editor/inspector/`, `editor/project/`, `editor/console/` | The editor's windows, as Unity's: the scene's things (with Create and Delete), the selection's components or the asset picked, the project's files and the library (with Create: Folder, Scene, Script, Shader), and the editor's messages |
| `editor/code/` | The script editor: a script open over the viewport, in Bend's colors, checked by Bend as it is typed (`tools/script/check.ts`), the place of an error underlined, and Save |
| `editor/scene/`, `editor/animation/`, `editor/shaders/` | What the Inspector and the dock draw for a thing's Transform and Animation, a character's clips and transport, a material and its shader |
| `editor/icons/` | The asset icons: each kind's glyph and Bend-UI color token, drawn at 16 px and as the Project window's tiles |
| `editor/workspace/` | The layout (toolbar, Hierarchy, viewport, Inspector, dock), the state every window shares (`state.bend`), their shared pieces (`pieces.bend`), and what the editor asks of the dev server and of the page's address (`server.bend`, with `wire.bend`, `json.bend` and `address.bend`) |
| `docs/references/` | The sources each system was built from (Unity, Unreal, Godot, Blender, Bevy, MDN), with links and the numbers taken |
| `engine/render/render.bend`, `gpu/`, `frame/` | The renderer: a scene as commands for the GPU (`gpu/gpu.bend`), where each frame's numbers go (`frame/block.bend`), and what the driver calls |
| `platform/web/gpu-driver.js`, `gpu-webgl2.js` | The graphics driver (WebGL2): it carries out the renderer's commands and decides nothing. Runtime: a game without the editor uses it too |
| `platform/web/input.js` | Reading the keyboard and the pointer in the browser. Runtime |
| `platform/web/loop.js` | The browser's frames: dt, redraw, the canvas's size. Runtime |
| `editor/app.js` | The editor: mounts its three Bend pages (Editor Defaults, the Transform handles, the workspace) and carries out what `editor/workspace/effects.bend` says follows each event |
| `editor/defaults/` | Editor Defaults: gizmo + info, accessibility (`ACCESSIBILITY.bend`). One page written in Bend (`view.bend`): the gizmo is an SVG, and the page keeps the editor's camera |
| `engine/render/shader/asset.bend` | An imported shader's parameters, what each may be worth, and editing one on a material |
| `tools/gltf.ts` | The importer: a .glb + rig.json → skeleton, rules, weights (Bend) and skin.bin |
| `tools/check.ts` | `bun run check`: laws (the engine's, the editor's, the mannequin's), types (the `.bend` files `LAYERS.bend` says to check), tests, and the layers: every file in a layer, every import allowed or a named debt, no debt left unused |
| `LAYERS.bend`, `tools/layers.ts` | The engine's layers: the only list of its folders, which may import which, what ships in a game, and the named debts (laws in `LAWS.bend`); `tools/layers.ts` finds the files and imports it judges |
| `AGENTS.md` | The rules for agents working here; the game's vision is in the `opengame` repository |
| `tests/` | Numerical tests (`checks()` lists), run by `tools/test.ts` |
| `export/contract.bend` | Export's decisions about a game folder: what ships or is refused and why, cache, the code and asset budgets, the credits a game owes, the build machine it needs (laws in `LAWS.bend`, tests in `tests/export/export.bend`) |
| `export/needs.bend`, `export/pages.bend`, `export/files.bend` | What a game takes from its scene (skins, shaders, credits); its two pages as Bend-UI trees written as static text; everything export writes and how it reads a build |
| `export/web.ts`, `export/cli.ts` | `bun run export web <game>` builds `.export/web/<game>/` (`game.json` + `site/`: the pages, code in `site/_/`, assets in `site/a/`, both named by hash) or says why not; `bun run export serve <game>` plays it at localhost:3200. Only measures and writes: every decision is the Bend above |
| `platform/web/run.js` | `runGame`: the game without the editor (draws the scene, the editor's frame rule and walking keys), the player's counterpart of `startEditor` |
| `docs/not-in-bend.txt` | What the engine's Bend (`../bend`) has that released Bend 2.0.40 does not, why, and how to set it up |
| `docs/barriers.md` | Limits that exist only on the web or only natively, and what the engine does about each |
| `LAWS.bend`, `PROOF.bend` (in every module) | Each module keeps its laws beside its code; `bun run check` finds and proves every `PROOF.bend`. The root one holds the laws about projects and layers |
| `editor/index.html`, `editor/main.js` | The engine's page: opens the project PROJECT.bend names |

## The mannequin (`mannequin/`)

The engine's standard character, as Manny and Quinn are Unreal's: the
project the engine opens with, the character clips are made on and shown
on, and the rig other characters are checked against. The rig standard is
`engine/anim/skeleton.bend`; the mannequin is the character that keeps it, and
`bun run check` proves it every time (`mannequin/PROOF.bend`,
`tests/mannequin/mannequin.bend`). It is content: a game may bring its own character
instead. Its mesh and textures are third-party work, credited in
`mannequin/CREDITS.md`; the credit goes wherever the mannequin goes.

Re-import it after changing its `rig.json`:

```sh
bun tools/gltf.ts mannequin/gltf/sora_all.glb mannequin/rig.json mannequin/gen
```

## The animation library (`library/`)

Clips from anywhere are stored once as motions (`engine/anim/motion.bend`): for
each slot of the rig standard, how far it has turned from the T-pose.
`engine/anim/retarget.bend` makes a motion into a clip for one skeleton, so the
same motion plays on any character that keeps the standard. The catalog has
two folders: a third-party collection, with its name and credit on the
folder, and the clips made for this engine.

To try it: open the Animation project (`PROJECT.bend`'s `open()`), and in the
Project window open Library/Animations. A click on a clip tries it on the
mannequin, Add (in the Inspector) keeps it, and the dock's Animation tab plays
it, moves it a frame at a time or to any moment. Play works with Reduce
motion on: it is motion asked for, in place, and it stops when asked.

Import a collection again after changing its `clips.json`:

```sh
bun tools/clips.ts library/quaternius/clips.json library/quaternius/gen
```

## Study-only assets (`refs/`, never shipped)

`refs/` is for third-party assets kept only to study. There are none now.
Nothing outside it may import from it (`bun run check` fails if anything
does), and the build never sees it. When it has characters, `bun run dev`
also serves each `refs/<name>/index.html`, and `bun run check` proves each
`refs/<name>/PROOF.bend`.

## Walking

W / S walk ahead and back, A / D turn. Held keys walk continuously, and the
character blends from idle into its walk. With reduce motion on (in
`editor/defaults/ACCESSIBILITY.bend`, off by default, or in the system's
settings), each press is one step and nothing moves between presses.
