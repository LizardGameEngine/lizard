# References: who walks the characters, and how often

`Engine/Source/Runtime/Play/authority.bend`. A machine that keeps up walks every character in every tick, as before:
nothing is late and nothing is drawn in the past. When a frame's work takes longer than a tick, the
characters farther than 10 m from the player's walk less often, at most once in 3 ticks (20 a second),
and are drawn between two of their walks. A whole second that keeps up brings them back, a step at a time.

## Why this shape

The first try (2026-12-17) walked every character but the player's 20 times a second on every machine.
It doubled the frame rate of 300 characters on a processor four times slower, and cost a desktop that
already kept up 50 ms of delay for nothing. The engines read on 2026-12-18 never do that: lowering how
often something is updated is a budget measured on the machine, or a priority by distance, and only
under pressure. No engine read turns a mode on at a number of characters.

## Read on 2026-12-18

Notes, with every quote and line: `tothinkabout/research_notes/Taxa e suavização de personagens remotos/`
(not in git); the report: `tothinkabout/reports/Taxa e suavização de personagens remotos.md`.

- Unreal, Animation Budget Allocator
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-budget-allocator-in-unreal-engine):
  a budget "in milliseconds of work to perform on the game thread", `a.Budget.BudgetMs` 1.0 by default,
  that "dynamically throttle[s] Skeletal Mesh Component animation ticking" and "will favor the closest,
  most significant meshes"; slowed meshes may be interpolated between updates (`a.Budget.InterpolationMaxRate`
  6, `a.Budget.MaxInterpolatedComponents` 16). The model for `took` and for who eases off first.
- Unreal, Iris prioritization (https://dev.epicgames.com/documentation/en-us/unreal-engine/iris-prioritization-in-unreal-engine):
  the Sphere prioritizer, "used by default for all actors with a replicated world location", gives full
  priority within `InnerRadius=1000.0` (cm). The source of `near()`, 10 m.
- Unity, Netcode for Entities, ghost optimization
  (https://docs.unity3d.com/Packages/com.unity.netcode@7.3/manual/optimization/optimize-ghosts.html):
  one packet per tick filled by importance; `GhostDistanceImportance` sends far ghosts less often.
- Unity, Netcode for Entities, interpolation (https://docs.unity3d.com/Packages/com.unity.netcode@7.3/manual/interpolation.html):
  interpolated ghosts are drawn at `T - (RTT/2 + InterpolationTimeNetTicks)`, 2 ticks by default.
- Unity, Netcode for GameObjects, NetworkTransform
  (https://docs.unity3d.com/Packages/com.unity.netcode.gameobjects@3.3/manual/components/helper/networktransform.html,
  and its source at commit 480ba82, `NetworkTransform.cs`): `Teleport` sets a bit (`k_TeleportingBit`) and
  the receiver's `ApplyTeleportingState` empties its interpolators and applies the new values. The model
  for `cleared`.
- Unreal, networked movement in the Character Movement Component
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/understanding-networked-movement-in-the-character-movement-component-for-unreal-engine)
  and `FRepMovement` (https://dev.epicgames.com/documentation/en-us/unreal-engine/API/Runtime/Engine/FRepMovement):
  a teleport (`bTeleport`) makes clients snap "instead of applying smoothing"; `TeleportSeq` is a
  "Monotonic 3-bit teleport sequence bumped by the server on explicit teleport".
- Quake III Arena, ioquake3 at commit 2d3151f: `sv_fps` 20 (`code/server/sv_init.c` line 667), the source of
  `most()`; entities drawn between two snapshots (`CG_InterpolateEntityPosition`, `code/cgame/cg_ents.c`);
  `EF_TELEPORT_BIT` toggled on a teleport, and `cg_snapshot.c` then sets `interpolate = qfalse`.
- Jason Gregory, *Game Engine Architecture*, 7.7.1, read on 2026-12-17: a game of one player is "a
  degenerate multiplayer game"; Quake's server ran at 20 frames a second and its client at 60.

Not found in a primary source: Unreal's default smoothing mode, times and distances, and a pawn's
default `NetUpdateFrequency` (Unreal's source is private). Not read: Valve's "Source Multiplayer
Networking" (a bot check stopped it).

## Measured

On 2026-12-18, on an M5, in the browser with frames not held to the screen, the median of three runs taken
in turns with the build before (`f421b6e`), everyone walking and colliding. The machine was busy (load 7
to 13), so single runs move a lot; before and after ran in turns, under the same load.

At the machine's own speed, where a frame's work is 1.5 to 4.6 ms and the lever stays at 1:

- 100 characters, wheel 2400: 493 fps before, 484 after.
- 300 characters, wheel 2400: 211 fps before, 210 after.

With the processor four times slower:

- 100, close camera (wheel 840): 53 before, 54 after.
- 100, wheel 2400: 143 before, 214 after (runs from 109 to 244).
- 100, wheel 2800: 274 before, 264 after.
- 300, wheel 2400: 7 before, 19 after.

The lever, in Bun at full speed, 300 frames of a crowd walking, each frame timed as `run.js` times it:
100 characters, 0.8 ms of work a frame, at step 1 in 239 of 240 frames (one early frame, while the code
warmed up, raised it for a second); 300 characters, 1.8 ms, at step 1 in all 240.

## What it costs, and when

- Nothing while the machine keeps up: the same walking as before, tick for tick (Tests/play/authority.bend).
- Fallen behind: far characters are seen up to 50 ms late, and the player's meets them up to one of
  their walks ahead of where they are drawn; a far walk that starts gets 2 cm farther in a second.
- A frame slow for another reason (a tab coming back, the garbage collector) eases walking off for a
  second.
- A character moved by a script, while eased off, glides there: scripts cannot say "teleport" yet.
