# The script Walker: its actor walks along X at its speed, and counts the Pings it receives.
# The same script on two actors walks each at its own speed (each has its own State).
#
# Limits now:
# - It walks along the World's X for ever: it never turns and never stops.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../../Engine/Source/Runtime/Core/vector.bend as V
import ../messages.bend as Msg
import ../messages_generated.bend as Mail

# This script's fields: each actor it is on has its own.
type State is Data:
  State{speed: F32, pings: U32}

def initial() -> State:
  State{1.0, 0}

def runs() -> Script.Runs:
  Script.both()

def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, s)

def Walker.is_ping(+m: Msg.Message) -> U32:
  match m:
    case Msg.Ping{}:
      1
    case _:
      0

def Walker.pings(gs: List<&2, Mail.Got>) -> U32:
  match gs:
    case Nil{}:
      0
    case Con{+h, t}:
      (Walker.is_ping(Mail.message(h)) + Walker.pings(t) : U32)

def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  State{speed, pings} = s
  (GameObject.moved(game_object, V.Vector{(speed * dt : F32), 0.0, 0.0}), script, State{speed, (pings + Walker.pings(Mail.received(game_object)) : U32)})
