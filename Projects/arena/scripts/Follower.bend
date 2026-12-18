# The script Follower: its actor walks to its target (a direct reference, set in the Inspector or
# by name in the scene's code) at its speed, and sends the target a Hit each second it is there.
# A target that is gone (or no target) leaves the actor where it is.
#
# Limits now:
# - It walks in a straight line, through anything in the way, and does not turn to face the way
#   it goes.
# - The second between two Hits is written here, not a field of the script.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../../Engine/Source/Runtime/Scripting/world.bend as World
import ../../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../../Engine/Source/Runtime/Core/vector.bend as V
import ../messages.bend as Msg
import ../messages_generated.bend as Mail

type State is Data:
  State{target: Id.Id, speed: F32, wait: F32}

def initial() -> State:
  State{GameObject.nobody(), 1.5, 0.0}

def runs() -> Script.Runs:
  Script.both()

def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, s)

# How much of the way to go in this tick: all of it when it is shorter than a step.
def Follower.part(+far: F32, +step: F32) -> F32:
  F32.min(1.0, (step / F32.max(far, step) : F32))

def Follower.hit(due: Bool, +game_object: GameObject.GameObject, +script: Script.Script, +target: Id.Id, +speed: F32, +wait: F32) -> GameObject.GameObject & Script.Script & State:
  match due:
    case True{}:
      (Mail.send(game_object, target, Msg.Hit{speed}), script, State{target, speed, 1.0})
    case False{}:
      (game_object, script, State{target, speed, wait})

def Follower.there(near: Bool, +game_object: GameObject.GameObject, +script: Script.Script, +target: Id.Id, +speed: F32, +wait: F32, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  match near:
    case True{}:
      Follower.hit(F32.is_le(wait, 0.0), game_object, script, target, speed, (wait - dt : F32))
    case False{}:
      (game_object, script, State{target, speed, wait})

def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  State{target, speed, wait} = s
  +here = GameObject.position(game_object)
  +to = World.position_of(GameObject.world(game_object), target, here)
  +far = V.dist(here, to)
  +moved = GameObject.moved(game_object, V.scale(V.sub(to, here), Follower.part(far, (speed * dt : F32))))
  Follower.there((World.exists(GameObject.world(game_object), target) && F32.is_le(far, (speed * dt : F32))), moved, script, target, speed, wait, dt)
