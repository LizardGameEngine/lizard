# One tick of a game: what the World does in 1/60 s (Engine/Source/Runtime/Play/tick.bend's step).
#
# The order is fixed, as Unreal's tick groups and Bevy's schedules fix theirs: first the input
# moves the characters (Engine/Source/Runtime/Animation/locomotion.bend), then the rules answer what happened
# (Engine/Source/Runtime/Scripting/respond.bend: a click, Play starting), then the project's systems run, then the
# fixed_update of the scripts attached to actors (Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend's stepped),
# then every figure's clock moves on, so the pose drawn is the one for where the character stands
# now.
#
# A tick is the fixed step inside a frame: the frame's other calls on the scripts (awake, start,
# update and the other tick functions, the end) are the scheduler's, and Play makes them around
# the ticks (Engine/Source/Runtime/Play/play.bend). frame_with is a whole frame one tick long: what Step runs, and
# what a test of scripts runs.
#
# Pressing Play is motion asked for, as pressing Play on a clip is (Engine/Source/Runtime/Animation/figure.bend's
# play): a tick moves the figures with reduce motion on too. What reduce motion changes in Play
# is the camera's (Engine/Source/Runtime/Play/follow.bend).
#
# A project's systems (Projects/<name>/systems/) run after the rules: their start once, on the tick
# that answers Play starting (Unity's Start, Godot's _ready, Bevy's Startup), and their update on
# every tick (Unity's Update, Godot's _process, Bevy's Update), with the tick's length; each sees
# the whole scene. Then the scripts attached to actors (Projects/<name>/scripts/), each seeing its
# own game object (Engine/Source/Runtime/Scripting/game_object.bend). Both are passed in as templates (~start,
# ~update for the systems; ~call, ~declared for the attached scripts, from the project's registry):
# compiled code, chosen when the project is built, as Bevy's systems are added to its App before it
# runs. tick() is a tick with neither.
#
# A tick is given two lists of what happened: `hs` for the rules and the systems, answered by one
# tick, and `cl`, the frame's clicks, which a script sees in every call of the frame
# (GameObject.clicked). `f` is the frame's (the scheduler's Frame).
#
# Limits now:
# - Every character reads the same input. In Play, when the machine falls behind, characters far
#   from the first walk less often (Engine/Source/Runtime/Play/authority.bend).
# - A system sees the whole scene and finds its actors by name or id.
# - A system's update still runs in every tick, not once a frame as a script's does.

import Base
import ../Engine/Scene/scene.bend as S
import ../Animation/locomotion.bend as Loco
import ./tick.bend as Tick
import ./authority.bend as Auth
import ../Scripting/rule.bend as R
import ../Scripting/respond.bend as Resp
import ../Engine/Lifecycle/scheduler.bend as Sched
import ../Engine/Lifecycle/lifecycle.bend as Life
import ../Scripting/game_object.bend as GameObject
import ../Scripting/script.bend as Sc
import ../Scripting/value.bend as Val

def Game.is_start(+h: R.Happening) -> Bool:
  match h:
    case R.Happening.Started{}:
      True{}
    case R.Happening.Clicked{_}:
      False{}

# Did Play start in this tick?
def Game.starts(hs: List<&2, R.Happening>) -> Bool:
  match hs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Game.is_start(h) || Game.starts(t))

def Game.started(~start: @+s: S.Scene -> S.Scene, go: Bool, s: S.Scene) -> S.Scene:
  match go:
    case True{}:
      start(s)
    case False{}:
      s

def Game.advanced(r: S.Scene & Sched.Frame) -> S.Scene & Sched.Frame:
  (s, f) = r
  (S.advance(s, Tick.step(), False{}), f)

# What a tick does after the characters walked.
def Game.after(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +walked: S.Scene, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>, +cl: List<&2, R.Happening>, f: Sched.Frame) -> S.Scene & Sched.Frame:
  Game.advanced(Sched.stepped(~call, ~declared, update(Game.started(~start, Game.starts(hs), Resp.respond(walked, rs, hs)), Tick.step()), cl, Tick.step(), f))

# A tick where every character walks, as one machine that runs everything at the game's rate does.
def tick_with(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>, +cl: List<&2, R.Happening>, f: Sched.Frame) -> S.Scene & Sched.Frame:
  Game.after(~start, ~update, ~call, ~declared, Loco.drive(s, i, Tick.step()), rs, hs, cl, f)

# A tick of Play: every character walks, unless the machine fell behind; then far ones walk less
# often (Engine/Source/Runtime/Play/authority.bend).
def tick_at(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>, +cl: List<&2, R.Happening>, +v: Auth.Server, f: Sched.Frame) -> S.Scene & Sched.Frame:
  Game.after(~start, ~update, ~call, ~declared, Auth.drive(s, i, v), rs, hs, cl, f)

def Game.simulated(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +before: S.Scene, r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene & Sched.Frame:
  (+s, f) = r
  Sched.simulated(~call, ~declared, before, s, hs, f)

def Game.ticked(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Sched.Frame, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>) -> S.Scene & Sched.Frame:
  (+s, f) = r
  Game.simulated(~call, ~declared, s, tick_with(~start, ~update, ~call, ~declared, s, i, rs, hs, hs, f), hs)

def Game.late(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene & Sched.Frame:
  (+s, f) = r
  Sched.late(~call, ~declared, s, hs, f)

def Game.closed(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene:
  (+s, f) = r
  Sched.closed(~call, ~declared, s, hs, f)

# A whole frame one tick long, from its start to its end: the scripts wake and start, PrePhysics,
# the tick, the groups after it, and the end of the frame.
def frame_with(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>) -> S.Scene:
  Game.closed(~call, ~declared, Game.late(~call, ~declared, Game.ticked(~start, ~update, ~call, ~declared, Sched.opened(~call, ~declared, s, hs, Tick.step(), 1, Sched.none()), i, rs, hs), hs), hs)

def Game.no_start(+s: S.Scene) -> S.Scene:
  s

def Game.no_update(+s: S.Scene, +dt: F32) -> S.Scene:
  s

def Game.scene(r: S.Scene & Sched.Frame) -> S.Scene:
  (s, f) = r
  s

def tick(+s: S.Scene, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>) -> S.Scene:
  Game.scene(tick_with(~Game.no_start, ~Game.no_update, ~Sched.no_call, ~Sched.no_declared, s, i, rs, hs, [], Sched.none()))
