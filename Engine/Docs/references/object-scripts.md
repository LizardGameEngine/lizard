
## What was built (2026-11-25)

The owner chose the recommended answers to the four decisions, and, for a networked game on the
web, three changes: ids with a generation, an indexed World, and where each script runs. What
changed from the proposal above while building it:

- Bend's missing inference made a generic `Me<State, Message>` unworkable (every call would name
  its types), so a script gets its thing (`Me.Me`) and its State as two arguments and gives both
  back: `update(+me: Me.Me, +s: State, +dt: F32) -> Me.Me & State`.
- The engine cannot name a project's types, so an attachment's fields and a message's body are a
  Value (Engine/Source/Runtime/Scripting/value.bend); each project's registry writes the typed side from the
  declarations (Engine/Source/Programs/script/shape.js). This is also what lets the Inspector show any script's
  fields and the saved scene write them, with no generated editor.
- Messages are typed per project in `Projects/<name>/messages.bend`; the registry writes
  `messages_generated.bend` (Mail.send, Mail.broadcast, Mail.received).
- The project's old scripts (over the whole scene) are now systems, in `systems/`; `scripts/` holds
  the attached ones. Create offers both.
- Rules stay as they are; the engine's happenings reach scripts as Me.clicked and start. Turning
  the Rule editor into scripts the engine brings was not done (it works, and nothing needed it).
- A thing's id is the scene's (index and generation): there is no server yet, so no machine in it.

On 2026-12-18 `Me` was renamed, because the name did not say what it is: what a script receives
is its game object, `GameObject.GameObject` (`Engine/Source/Runtime/Scripting/game_object.bend`, Unity's
`gameObject`, Unreal's `GetOwner()`), and what is the script's own (where it runs) moved to
`Engine/Source/Runtime/Scripting/script.bend`. Where this page says `Me` and `me.bend`, read those. `run.bend`
is gone too: what is called on a script, and when, is the scheduler's
(`Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend`, `Engine/Docs/references/lifecycle.md`).

Where each part is:

| Step | Where |
| --- | --- |
| 1. Ids and tags | `Engine/Source/Runtime/Engine/Scene/id.bend`, `Engine/Source/Runtime/Engine/Scene/scene.bend` (id, tags, scripts, inbox), the Inspector's Tags (`Engine/Source/Editor/scene/view.bend`), saved by name (`Engine/Source/Runtime/Engine/Scene/save.bend`'s tagged) |
| 2. Scripts on things | `Engine/Source/Runtime/Scripting/attach.bend`, `me.bend`, `run.bend`, `value.bend`; `Engine/Source/Runtime/Play/game.bend` (the tick runs them after the systems); the registry's dispatch and `Engine/Source/Programs/script/check.ts`'s shape; the Inspector (`Engine/Source/Editor/inspector/scripts.bend`) |
| 3. Fields and references | The Inspector's fields by kind (number, switch, text, V3, a menu of things for a reference); saved with references by name (`Engine/Source/Runtime/Engine/Scene/save.bend`'s attached, settled) |
| 4. Messages | `Engine/Source/Runtime/Scripting/message.bend`, the generated Mail; delivered on the next tick (`run.bend`'s deliver) |
| 5. The World's index | `Engine/Source/Runtime/Scripting/world.bend`: by id, name, tag, script, and the World's ground cells (`near`) |

How it is checked: laws (`Engine/Source/Runtime/Engine/Scene/LAWS.bend`: ids and generations, a removed thing not found,
an old id never naming a new thing; `Engine/Source/Runtime/Scripting/LAWS.bend`: fields, messages to an id and to a
tag, things with no script unchanged; `Engine/Source/Runtime/Play/LAWS.bend`), the Arena's tests on real ticks
(`Tests/script/attached.bend`: two instances of one script, a reference followed and a removed one
not, a message on the next tick and once, order not mattering, the World's lookups), the save's tests
(`Tests/scene/save.bend`), the checker's tests (`Tests/tools/script-check.test.ts`), and the editor
in a browser (the Arena: fields shown, a speed changed and saved and read back, Play running it,
Stop giving the scene back).

## What a tick costs (measured, `bun Engine/Source/Programs/bench/scripts.ts`, WSL on this machine)

n things, each with the Arena's Walker, 60 ticks, in JavaScript (the browser's lane):

| n | ms per tick | of a 1/60 s tick | the World's index alone | with no script attached |
| --- | --- | --- | --- | --- |
| 10 | 0.34 | 2% | | 0.01 ms |
| 100 | 2.8 | 17% | 1.7–2.1 ms | 0.02 ms |
| 1000 | 24 | 145% | 21 ms | 0.1–0.2 ms |
| 10000 | 470 | 2800% | | |

Compiled for this machine (`bend Engine/Source/Programs/bench/scripts.bend -o ...`): 1000 things, 60 ticks in 0.535 s
including starting the program and making the scene, so at most 8.9 ms a tick.

What this says:
- The scripts themselves (their code, their fields to and from a Value, the dispatch) cost about
  3 µs a script in JavaScript. Nearly all the rest (about 87% at 1000) is making the World's index
  again every tick, with Base's String-keyed `Map`.
- On the web, one core runs a few hundred attached scripts within a tick; a thousand do not fit.
  Natively they fit in about half a tick, before using more cores.
- The next step for speed is to keep the index from tick to tick (updated as things move, made
  only once), and to index by number (an id's index) instead of by text.
