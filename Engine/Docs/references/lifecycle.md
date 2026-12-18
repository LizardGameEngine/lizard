# References: the lifecycle of objects and the tick

Read on 2026-12-18 for the lifecycle (what is called on an object from its creation to its end)
and the scheduler (which tick runs when). The last section says what the project's owner decided
from it, on the same day; the code is `Engine/Source/Runtime/Engine/Lifecycle/`.

Notes, with every quote and URL: `tothinkabout/research_notes/Lifecycle e tick/` (not in git).
"UNVERIFIED" marks what no page read here states.

## What was read, and what was not

- Unreal: the official guides and the C++ API reference on dev.epicgames.com (5.9, with 5.5 and
  4.27 member pages), the 5.5 to 5.7 release notes, and three forum threads answered by Epic
  staff. **Unreal's source was not read**: the repository answered 404, so no function body
  was seen.
- Unity: the manual and scripting reference (6000.7, and the 2022.3 execution-order page),
  Entities 1.3.
- Godot: master at `a7f39f70` (`scene/main/node.cpp`, `scene_tree.cpp`, `main/main.cpp`).
- Bevy: main at `2dd36e64` (`bevy_app/src/main_schedule.rs`, the multi-threaded executor,
  `bevy_time/src/fixed.rs`, `bevy_ecs/src/lifecycle.rs`).
- Gregory, *Game Engine Architecture* (2009), section 14.6, pages 757 to 772.
- Bend: `../bend/guide/GUIDE.md` at `e715442a`.

## Unreal

Base URL: https://dev.epicgames.com/documentation/en-us/unreal-engine

- Order of initialization, from the class comment of `AActor` (`/API/Runtime/Engine/AActor`) and
  the guide (`/unreal-engine-actor-lifecycle`): `PostInitProperties`, then
  `PreInitializeComponents`, each component's `Activate` (only with `bAutoActivate`) and
  `InitializeComponent`, `PostInitializeComponents`, `BeginPlay`.
- A whole level initializes before anything begins play: "All Components in the level will be
  Initialized on load before any Actor/Component gets BeginPlay"
  (`UActorComponent::InitializeComponent`).
- An actor spawned during play runs the same steps at once; `BeginPlay` "can be delayed for
  networked or child actors". Actors do not tick before `BeginPlay`
  (`bAllowTickBeforeBeginPlay`).
- Tick groups, in order (`/API/Runtime/Engine/ETickingGroup`): `TG_PrePhysics`,
  `TG_StartPhysics`, `TG_DuringPhysics`, `TG_EndPhysics`, `TG_PostPhysics`, `TG_PostUpdateWork`,
  `TG_LastDemotable`, `TG_NewlySpawned`. "Each tick group will finish ticking every actor and
  component assigned to it before the next tick group begins"
  (`/actor-ticking-in-unreal-engine`). Between `TG_PostPhysics` and `TG_PostUpdateWork` the
  engine processes latent actions, timers, cameras and level streaming. After the last group:
  "Handle deferred spawning of actors created earlier in the frame."
- A tick is a registered `FTickFunction` (`/API/Runtime/Engine/FTickFunction`): `TickGroup`
  ("the first tick group where this function can be executed"), `EndTickGroup`, `TickInterval`
  ("If less than or equal to 0 then it will tick every frame"), `SetTickFunctionEnable`,
  `AddPrerequisite` ("TargetTickFunction is called before this tick function"; it "will not
  affect the current tick frame"), `bHighPriority` ("Run this tick first within the tick
  group"), `bRunOnAnyThread`. Tick is off by default (`bCanEverTick`).
- A prerequisite may push a tick into a later group: "Given prerequisites, the tick may be
  delayed." Why a prerequisite and not a group: "many actors can be updated in parallel if
  they're in the same group".
- One object may have several tick functions, "including ticking in different groups and with
  individual dependencies per tick function" (the guide's "Advanced Ticking Functionality").
- Built-in order: a component ticks after its actor (`SetupActorComponentTickFunction`); "All
  child actors are ticked after their owners have been ticked" (`UWorld::Tick`).
- Interval ticks wait in a "cooling down list" (`FTickFunction::FInternalData`).
- The end: `Destroy` is latent ("It occurs at the end of the tick"). `EndPlay` receives a
  reason (`/API/Runtime/Engine/EEndPlayReason__Type`): `Destroyed`, `LevelTransition`,
  `EndPlayInEditor`, `RemovedFromWorld`, `Quit`. `Destroyed()` is "not called during level
  streaming or gameplay ending"; the guide calls it legacy and points to `EndPlay`. An actor
  whose level is streamed out and back "may be 'resurrected'" with its variables as they were.
- Activation is a switch per component with hooks (`Activate`, `Deactivate`, `bAutoActivate`).
- Physics: the frame's time is variable; sub-stepping "is completely hidden from the user"
  (`/physics-sub-stepping-in-unreal-engine`). The hook at the physics step is
  `AsyncPhysicsTickActor(DeltaTime, SimTime)`; enabling it "will cause both threads to halt".
- Hit carries the other actor, `bSelfMoved`, a location, a normal and an impulse
  (`AActor::NotifyHit`). Overlap carries the other actor; the end of an overlap also fires "if
  one is destroyed" (`/events-in-unreal-engine`).
- `PostEditChangeProperty` receives the property that changed (`FPropertyChangedEvent`).
- Throttling: the interval is the only built-in one. The Significance Manager "does not actually
  improve performance; rather, it provides a system" for the game to decide
  (`/significance-manager-in-unreal-engine`). The Animation Budget Allocator holds a budget in
  milliseconds for skeletal meshes only (`/animation-budget-allocator-in-unreal-engine`). No
  page read describes a time budget for ordinary ticks.

UNVERIFIED (needs the source): the defaults of `FTickFunction`'s fields; what `DeltaTime` an
interval tick receives and when its first run is; whether `Deactivate()` turns the component's
tick off; the order of `Destroyed()` and `EndPlay()` in an explicit destroy; where in the frame
physics hits are dispatched; that `PostEditChangeProperty` is editor-only; the order of two
ticks of one group with no prerequisite.

## Unity

Base URL: https://docs.unity.com/en-us/engine/6000.7

- Order: `Awake`, `OnEnable`, `Start`, then per frame `FixedUpdate` (zero, one or several
  times), `Update`, `LateUpdate`; at the end `OnDisable`, `OnDestroy`
  (`/manual/scripting/managing-update-order/execution-order`).
- "`Start` is not called on any object until `Awake` has been called on every object in the
  scene." The order of `Awake` across objects "is not deterministic".
- `Awake` runs on a disabled component of an active GameObject, and not on an inactive one.
- A disabled component still receives `Awake`, `OnDestroy` and collision and trigger events.
- `OnTriggerExit` and `OnCollisionExit` are not sent when one side is deactivated or destroyed.
- `Time.fixedDeltaTime` is 0.02 s by default; `Time.maximumDeltaTime` 0.3333333 s.
- Order between objects: an integer per script class; "You can't specify the order in which an
  event function is called for different instances of the same MonoBehaviour script."
- No interval, no dependency between two objects and no parallel run on the callbacks: each
  needs another API (`InvokeRepeating` or a coroutine, the PlayerLoop, the Job System, Entities'
  system groups with `[UpdateBefore]` and `[UpdateAfter]`).
- `OnApplicationQuit`: "The Web platform doesn't support `OnApplicationQuit` because of the way
  browser tabs close."

## Godot and Bevy

- Godot (`main/main.cpp`, `Main::iteration`): up to 8 physics steps, each running the nodes'
  `_physics_process` and then the physics server; then `_process` once, with the frame's time.
  `queue_free` deletes at the end of a physics step or of the frame. Order comes from
  `process_priority`, then the tree. Parallel work is per process group
  (`PROCESS_THREAD_GROUP_SUB_THREAD`), with nodes of one group in sequence.
- Bevy (`main_schedule.rs`): `First`, `PreUpdate`, `RunFixedMainLoop` (the fixed schedules, zero
  to many times), `Update`, `SpawnScene`, `PostUpdate`, `Last`. Order is a graph (`before`,
  `after`); systems whose access does not conflict run in parallel; an interval is a run
  condition (`on_timer`). On Wasm the executor is single-threaded.

All four engines run a per-frame update with the frame's time and a fixed step inside the frame.
This engine runs everything in the fixed step today (`Engine/Source/Runtime/Play/tick.bend`).

## Gregory, 14.6

- 14.6.2, batched updates: subsystems are updated by the loop, not from each object's update.
- 14.6.3.1, phased updates: an object may update at several points of the frame, and the engine
  keeps one list per phase, so it never visits an object that has no interest in a phase.
- 14.6.3.2, bucketed updates: dependencies between objects form a forest; each depth is a bucket
  updated whole before the next. His example has three: platforms and vehicles, characters, and
  the weapons in the characters' hands.
- 14.6.3.3: "The states of all game objects are consistent before and after the update loop,
  but they may be inconsistent during it."
- 14.6.3.4, state caching: an object reads the others' previous state while it writes its new
  one. `Engine/Source/Runtime/Scripting/run.bend` already works this way: every script of a step
  reads the same World.
- 14.6.4.1: updating objects in parallel needs objects that "never peek directly into the state
  vectors of other game objects" and talk by messages. Scripts here already do.

## Bend

- A parallel call (`a b = f(x) g(y)`) promises independent work of about the same length; the
  scheduler is a binary fork-join. "The JavaScript target ignores all that and just runs
  sequentially." So ticks split in a balanced tree run in parallel in a native build, and one
  after the other in the browser.

## Decided (2026-12-18)

- Unity's names, Unreal's behavior: `on_create`, `awake`, `on_enable`, `start`, `fixed_update`,
  `update`, `late_update`, `on_disable`, `on_destroy` with a reason, `on_collision_enter`,
  `on_trigger_enter`, `on_trigger_exit`, `on_validate`. The names are written in Bend's case
  (`on_enable`, not `OnEnable`): a capitalized name reads as a type (`Engine/Docs/syntax.html`).
- One deliberate difference from Unreal: `on_enable` comes after `awake`, as in Unity (Unreal
  activates a component before `InitializeComponent`).
- `update` and `late_update` run once a frame, with the frame's time, as in the four engines
  read; `fixed_update` runs in the fixed step of 60 Hz that the engine already had.
- A tick is data: a group, an interval, on or off, high priority, a range in meters. A script
  with no declaration gets Unity's two, each in its default group.
- A dependency is Gregory's bucket: the dependent runs after, and reads what the other wrote.
- The frame's budget follows `Engine/Source/Runtime/Play/authority.bend`: only when a frame takes
  longer than a tick, and only for what is far from the player.
- Collision and overlap: only their names and shapes are fixed now. Nothing calls them until
  `Physics/` reports contacts.
- `on_application_quit` is not there: an object's end has a reason (`Quit`), and Unity says "The
  Web platform doesn't support OnApplicationQuit".
