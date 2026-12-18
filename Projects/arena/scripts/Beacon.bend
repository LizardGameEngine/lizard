# The script Beacon: every `every` seconds it sends a Ping to every actor tagged "crowd".
#
# Limits now:
# - The tag is written here ("crowd"), not a field of the script.
# - A tick longer than `every` sends one Ping, not one for each period that went by.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../messages.bend as Msg
import ../messages_generated.bend as Mail

type State is Data:
  State{every: F32, left: F32}

def initial() -> State:
  State{1.0, 1.0}

def runs() -> Script.Runs:
  Script.server()

def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, s)

def Beacon.tick(due: Bool, +game_object: GameObject.GameObject, +script: Script.Script, +every: F32, +left: F32) -> GameObject.GameObject & Script.Script & State:
  match due:
    case True{}:
      (Mail.broadcast(game_object, "crowd", Msg.Ping{}), script, State{every, every})
    case False{}:
      (game_object, script, State{every, left})

def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  State{every, left} = s
  +now = (left - dt : F32)
  Beacon.tick(F32.is_le(now, 0.0), game_object, script, every, now)
