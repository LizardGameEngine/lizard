# Two nested planes and a control to exercise the Transform component.
# In Play, click Control to turn Pivot. Arm follows its parent's pose.
#
# Limits now:
# - This scene uses simple grids of planes to make the hierarchy easy to see.

import Base
import ../../../Engine/Source/Runtime/Core/vector.bend as V
import ../../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../../Engine/Source/Runtime/Engine/Scene/hierarchy.bend as H
import ../../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../../Engine/Source/Runtime/Renderer/mesh.bend as Mesh
import ../../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../water/water.bend as Water

def TransformDemo.tile(+name: String, +x: F32, +z: F32, +size: F32) -> S.Actor:
  S.actor(name, Tr.at(V.Vector{x, 0.0, z}), S.Shown{Mesh.plane(size, 1), Water.material()})

def start() -> S.Scene:
  +control = S.with_scripts(TransformDemo.tile("Control", (0.0 - 3.0 : F32), 0.0, 1.5), [At.Attached{"TurnPivot", Val.Value.Rec{["target"], [Val.Value.Named{"Pivot"}]}}])
  +s = S.scene([TransformDemo.tile("Pivot", 0.0, 0.0, 1.0), TransformDemo.tile("Arm", 1.5, 0.0, 1.0), control])
  H.reparent(s, S.id(S.at(s, 1)), S.id(S.at(s, 0)))

def rules() -> List<&2, R.Rule>:
  []
