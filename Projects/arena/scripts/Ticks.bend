# The script Ticks: a log of its tick functions, one letter a call. It is here for the tests
# (Tests/script/lifecycle.bend), and to read: a script that declares its tick functions in ticks(),
# each with the group of the frame it runs in.
#
#   p steer    PrePhysics: the start of the frame
#   d drift    DuringPhysics: while the fixed steps run
#   o settle   PostPhysics: the frame's fixed steps are done
#   w report   PostUpdateWork: after the camera moved; once each 0.24 s, not every frame
#   a alarm    PrePhysics, and off: it runs when something turns it on
#
# With `arms` on, steer turns alarm on; with `slows` on, it gives settle an interval of 0.24 s.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../../Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend as Tick

type State is Data:
  State{log: String, arms: Bool, slows: Bool}

def initial() -> State:
  State{"", False{}, False{}}

def runs() -> Script.Runs:
  Script.both()

def ticks() -> List<&2, Tick.Function>:
  [Tick.pre_physics("steer"), Tick.during_physics("drift"), Tick.post_physics("settle"), Tick.every(Tick.post_update_work("report"), 0.24), Tick.off(Tick.pre_physics("alarm"))]

def Ticks.logged(+s: State, +x: String) -> State:
  State{log, arms, slows} = s
  State{log ++ x, arms, slows}

def Ticks.armed(arms: Bool, +script: Script.Script) -> Script.Script:
  match arms:
    case True{}:
      Script.set_tick_enabled(script, "alarm", True{})
    case False{}:
      script

def Ticks.slowed(slows: Bool, +script: Script.Script) -> Script.Script:
  match slows:
    case True{}:
      Script.set_tick_interval(script, "settle", 0.24)
    case False{}:
      script

def steer(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  State{log, +arms, +slows} = s
  (game_object, Ticks.slowed(slows, Ticks.armed(arms, script)), State{log ++ "p", arms, False{}})

def drift(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Ticks.logged(s, "d"))

def settle(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Ticks.logged(s, "o"))

def report(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Ticks.logged(s, "w"))

def alarm(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Ticks.logged(s, "a"))
