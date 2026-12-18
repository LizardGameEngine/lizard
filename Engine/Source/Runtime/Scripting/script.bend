# What is the script's own, and not its game object's (Engine/Source/Runtime/Scripting/game_object.bend): whether it
# is on, and its tick functions. In Unity it is what a MonoBehaviour reaches as `this` (enabled);
# in Unreal, a component's own members (SetComponentTickEnabled, SetComponentTickInterval,
# AddTickPrerequisiteActor). A Bend function has no `this`, so the engine hands the script to each
# of its functions, and the function gives it back, changed:
#
#   def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
#     (game_object, Script.set_enabled(script, False{}), s)
#
#   enabled(script)                           is this script on?
#   set_enabled(script, on)                   turns this script on or off: its game object and the
#                                             other scripts on it go on (Unity's enabled)
#   set_tick_enabled(script, name, on)        one of its tick functions, by name
#   set_tick_interval(script, name, seconds)  how often that one runs from now on (0: every frame)
#   tick_after(script, name, other)           that one runs after the tick functions of the actor
#                                             `other`, in each frame
#
# A name is the function's, as ticks() declares it (Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend);
# "update" and "late_update" when the script has no ticks().
#
# Where a script runs in a game served over a network is the script's too: on the server (what
# decides: damage, an inventory, a quest), on each player's machine (what is only seen: effects,
# the camera), or on both (movement, predicted where the player is and decided on the server). A
# script says it with runs():
#
#   def runs() -> Script.Runs:
#     Script.both()
#
# Limits now:
# - Today every script runs where the game runs: Runs is the mark a server will read.
# - A name that is no tick function of the script changes nothing, and nothing says so.
# - A script reaches only itself: not the other scripts on its game object.

import Base
import ../Engine/Scene/id.bend as Id
import ../Engine/Lifecycle/tick_function.bend as Tick

type Script is Data:
  Script{enabled: Bool, ticks: List<&2, Tick.Running>}

# The script as the engine hands it to one call.
def of(+enabled: Bool, +ticks: List<&2, Tick.Running>) -> Script:
  Script{enabled, ticks}

def enabled(+script: Script) -> Bool:
  Script{e, _} = script
  e

def ticks(+script: Script) -> List<&2, Tick.Running>:
  Script{_, t} = script
  t

def set_enabled(+script: Script, +on: Bool) -> Script:
  Script{_, t} = script
  Script{on, t}

def set_tick_enabled(+script: Script, +name: String, +on: Bool) -> Script:
  Script{e, t} = script
  Script{e, Tick.set_enabled(t, name, on)}

def set_tick_interval(+script: Script, +name: String, +seconds: F32) -> Script:
  Script{e, t} = script
  Script{e, Tick.set_interval(t, name, seconds)}

def tick_after(+script: Script, +name: String, +other: Id.Id) -> Script:
  Script{e, t} = script
  Script{e, Tick.set_after(t, name, other)}

# ---------- Where it runs ----------

type Runs is Data:
  Runs.Server{}
  Runs.Client{}
  Runs.Both{}

def server() -> Runs:
  Runs.Server{}

def client() -> Runs:
  Runs.Client{}

def both() -> Runs:
  Runs.Both{}

def runs_name(+r: Runs) -> String:
  match r:
    case Runs.Server{}:
      "Server"
    case Runs.Client{}:
      "Client"
    case Runs.Both{}:
      "Server and client"
