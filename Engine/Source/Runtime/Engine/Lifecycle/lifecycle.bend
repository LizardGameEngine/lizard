# The life of a script on an actor, in Play: what was already called on it, and what the engine
# calls next. The names a script writes are Unity's; when each is called is Unreal's
# (Engine/Docs/references/lifecycle.md):
#
#   on_create(s)                               its fields exist, and nothing else
#                                              (PostInitProperties)
#   awake(game_object, script, s)              its actor and its components exist; other actors
#                                              may not have woken (PostInitializeComponents)
#   on_enable(game_object, script, s)          it was turned on (Activate)
#   start(game_object, script, s)              every actor of the scene has woken (BeginPlay)
#   fixed_update(game_object, script, s, dt)   each fixed step (AsyncPhysicsTickActor)
#   update(game_object, script, s, dt)         each frame (Tick), and every other tick function
#                                              (Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend)
#   late_update(game_object, script, s, dt)    each frame, after the camera moved (Tick, in
#                                              TG_PostUpdateWork)
#   on_disable(game_object, script, s)         it was turned off (Deactivate)
#   on_destroy(game_object, script, s, why)    its end, and why (EndPlay and its EEndPlayReason)
#   on_validate(s, field)                      in the editor, after one of its fields was edited
#                                              (PostEditChangeProperty). It is not a Call of Play:
#                                              Engine/Source/Runtime/Scripting/attach.bend's validated
#
# A script is given two things, as in both engines: its game object
# (Engine/Source/Runtime/Scripting/game_object.bend: Unity's gameObject, Unreal's GetOwner()) and itself
# (Engine/Source/Runtime/Scripting/script.bend: `this`), besides its fields.
#
# Every one is optional: a script writes the ones it needs.
#
# An attachment (Engine/Source/Runtime/Scripting/attach.bend) carries a Status. It goes through three stages, each
# for the whole scene before the next: Made (a scene as it is edited, or an actor just spawned),
# Woken, Started. Only a started script that is on ticks. A script is on when it is enabled itself
# (Script.set_enabled) and its actor is (the hierarchy's checkbox).
#
# The engine tells a script what to do with a Call; the project's registry turns the Call into the
# script's own function (Engine/Source/Programs/script/shape.js writes that code), and says what a script declares
# (Declared).
#
# One difference from Unreal, decided by the project's owner: on_enable comes after awake, as in
# Unity. Unreal activates a component before it initializes it.
#
# Limits now:
# - Only Destroyed is given: Stop drops the copy of the scene, and with it anything on_destroy
#   could change, and Play has no scene change, no streaming and no quit yet. SceneChanged,
#   PlayStopped, Unloaded and Quit are the names they will have.
# - on_collision_enter, on_trigger_enter and on_trigger_exit are not called: Engine/Source/Runtime/Physics/
#   reports no contact yet.
# - awake and start are called on a script that is off too, as Unreal initializes and begins
#   play whatever is active; Unity would wait.

import Base
import ./tick_function.bend as Tick

type Reason is Data:
  Destroyed{}       # GameObject.destroy
  SceneChanged{}    # another scene was opened
  PlayStopped{}     # Stop, in the editor
  Unloaded{}        # its part of the world was streamed out
  Quit{}            # the game is closing

type Stage is Data:
  Made{}        # its fields exist; nothing was called
  Woken{}       # on_create and awake were called
  Started{}     # start was called

type Call is Data:
  Create{}
  Awake{}
  Enable{}
  Start{}
  Disable{}
  Destroy{why: Reason}
  Fixed{dt: F32}
  Frame{slot: U32, dt: F32}

# What a script declares: its tick functions, and whether it has a fixed_update.
type Declared is Data:
  Declared{ticks: List<&2, Tick.Running>, fixed: Bool}

#   enabled   the script's own switch (Script.set_enabled)
#   active    on_enable was called, and on_disable was not since
#   fixed     it has a fixed_update
type Status is Data:
  Status{stage: Stage, enabled: Bool, active: Bool, fixed: Bool, ticks: List<&2, Tick.Running>}

# An attachment nothing was called on: enabled, and not woken yet.
def fresh() -> Status:
  Status{Made{}, True{}, False{}, False{}, []}

def stage(+x: Status) -> Stage:
  Status{s, _, _, _, _} = x
  s

def enabled(+x: Status) -> Bool:
  Status{_, e, _, _, _} = x
  e

def active(+x: Status) -> Bool:
  Status{_, _, a, _, _} = x
  a

def fixed(+x: Status) -> Bool:
  Status{_, _, _, f, _} = x
  f

def ticks(+x: Status) -> List<&2, Tick.Running>:
  Status{_, _, _, _, t} = x
  t

def Life.step(s: Stage) -> U32:
  match s:
    case Made{}:
      0
    case Woken{}:
      1
    case Started{}:
      2

def is_made(+x: Status) -> Bool:
  U32.is_eq(Life.step(stage(x)), 0)

def is_woken(+x: Status) -> Bool:
  U32.is_eq(Life.step(stage(x)), 1)

def is_started(+x: Status) -> Bool:
  U32.is_eq(Life.step(stage(x)), 2)

# After on_create and awake: it has what its script declares.
def woken(+x: Status, d: Declared) -> Status:
  Status{_, e, a, _, _} = x
  Declared{t, f} = d
  Status{Woken{}, e, a, f, t}

# After start.
def started(+x: Status) -> Status:
  Status{_, e, a, f, t} = x
  Status{Started{}, e, a, f, t}

def with_enabled(+x: Status, +to: Bool) -> Status:
  Status{s, _, a, f, t} = x
  Status{s, to, a, f, t}

def with_active(+x: Status, +to: Bool) -> Status:
  Status{s, e, _, f, t} = x
  Status{s, e, to, f, t}

def with_ticks(+x: Status, +t: List<&2, Tick.Running>) -> Status:
  Status{s, e, a, f, _} = x
  Status{s, e, a, f, t}

# Is it on, with its actor on or off (`on`)?
def wants(+x: Status, +on: Bool) -> Bool:
  (enabled(x) && on)

# Does it tick: started, and told it is on?
def ticking(+x: Status) -> Bool:
  (is_started(x) && active(x))
