# Click the attached entity to turn the referenced pivot. Its child follows.
#
# Limits now:
# - The script changes one rotation per click and has no automated motion.

import Base
import ../../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../../Engine/Source/Runtime/Core/vector.bend as V
import ../../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../../Engine/Source/Runtime/Scripting/transform.bend as transform

type State is Data:
  State{target: Id.Id, angle: F32}

def initial() -> State:
  State{Id.none(), 0.0}

def runs() -> Script.Runs:
  Script.both()

def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, s)

def TurnPivot.clicked(clicked: Bool, +game_object: GameObject.GameObject, +script: Script.Script, s: State) -> GameObject.GameObject & Script.Script & State:
  match clicked:
    case False{}:
      (game_object, script, s)
    case True{}:
      State{+target, angle} = s
      +next = (angle + 90.0 : F32)
      (transform.setRotationOf(game_object, target, Q.from_degrees(V.Vector{0.0, next, 0.0})), script, State{target, next})

def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  TurnPivot.clicked(GameObject.clicked(game_object), game_object, script, s)
