# The script Target: counts the Hits its actor receives, and adds up their power.
#
# Limits now:
# - It only counts: nothing happens to its actor, whatever the count.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../messages.bend as Msg
import ../messages_generated.bend as Mail

type State is Data:
  State{hits: U32, power: F32}

def initial() -> State:
  State{0, 0.0}

def runs() -> Script.Runs:
  Script.server()

def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, s)

def Target.hit(+s: State, +p: F32) -> State:
  State{hits, power} = s
  State{(hits + 1 : U32), (power + p : F32)}

def Target.add(+m: Msg.Message, +s: State) -> State:
  match m:
    case Msg.Hit{p}:
      Target.hit(s, p)
    case _:
      s

def Target.all(gs: List<&2, Mail.Got>, +s: State) -> State:
  match gs:
    case Nil{}:
      s
    case Con{+h, t}:
      Target.all(t, Target.add(Mail.message(h), s))

def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Target.all(Mail.received(game_object), s))
