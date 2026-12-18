# One tick of a game: what the World does in 1/60 s (Engine/Source/Runtime/Play/tick.bend's step).
#
# The order is fixed, as Unreal's tick groups and Bevy's schedules fix theirs: first the input
# moves the characters (Engine/Source/Runtime/Animation/locomotion.bend), then the rules answer what happened
# (Engine/Source/Runtime/Scripting/respond.bend: a click, Play starting), then the project's systems run, then the
# scripts attached to actors (Engine/Source/Runtime/Scripting/run.bend), then every figure's clock moves on, so the
# pose drawn is the one for where the character stands now.
#
# Pressing Play is motion asked for, as pressing Play on a clip is (Engine/Source/Runtime/Animation/figure.bend's
# play): a tick moves the figures with reduce motion on too. What reduce motion changes in Play
# is the camera's (Engine/Source/Runtime/Play/follow.bend).
#
# A project's systems (Projects/<name>/systems/) run after the rules: their start once, on the tick
# that answers Play starting (Unity's Start, Godot's _ready, Bevy's Startup), and their update on
# every tick (Unity's Update, Godot's _process, Bevy's Update), with the tick's length; each sees
# the whole scene. Then the scripts attached to actors (Projects/<name>/scripts/), each seeing its
# own actor (Engine/Source/Runtime/Scripting/game_object.bend): start and update on the first tick, update after. Both are
# passed in as templates (~start, ~update for the systems, ~run for the attached scripts): compiled
# code, chosen when the project is built, as Bevy's systems are added to its App before it runs.
# tick() is a tick with neither.
#
# Limits now:
# - Every character reads the same input. In Play, when the machine falls behind, characters far
#   from the first walk less often (Engine/Source/Runtime/Play/authority.bend).
# - A system sees the whole scene and finds its actors by name or id.

import Base
import ../Engine/Scene/scene.bend as S
import ../Animation/locomotion.bend as Loco
import ./tick.bend as Tick
import ./authority.bend as Auth
import ../Scripting/rule.bend as R
import ../Scripting/respond.bend as Resp
import ../Scripting/run.bend as Run
import ../Scripting/game_object.bend as GameObject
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

# What a tick does after the characters walked.
def Game.after(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, +walked: S.Scene, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>) -> S.Scene:
  S.advance(Run.step(~run, update(Game.started(~start, Game.starts(hs), Resp.respond(walked, rs, hs)), Tick.step()), hs, Game.starts(hs), Tick.step()), Tick.step(), False{})

# A tick where every character walks, as one machine that runs everything at the game's rate does.
def tick_with(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, +s: S.Scene, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>) -> S.Scene:
  Game.after(~start, ~update, ~run, Loco.drive(s, i, Tick.step()), rs, hs)

# A tick of Play: every character walks, unless the machine fell behind; then far ones walk less
# often (Engine/Source/Runtime/Play/authority.bend).
def tick_at(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, +s: S.Scene, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>, +v: Auth.Server) -> S.Scene:
  Game.after(~start, ~update, ~run, Auth.drive(s, i, v), rs, hs)

def Game.no_start(+s: S.Scene) -> S.Scene:
  s

def Game.no_update(+s: S.Scene, +dt: F32) -> S.Scene:
  s

def tick(+s: S.Scene, +i: Loco.Input, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>) -> S.Scene:
  tick_with(~Game.no_start, ~Game.no_update, ~Run.none, s, i, rs, hs)
