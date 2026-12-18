# Two nested planes and a control to exercise the Transform component.
# In Play, click Control to turn Pivot. Arm follows its parent's pose.
#
# Limits now:
# - This scene uses simple grids of planes to make the hierarchy easy to see.

import Base
import ../../../engine/core/vector.bend as V
import ../../../engine/core/transform.bend as Tr
import ../../../engine/scene/scene.bend as S
import ../../../engine/scene/hierarchy.bend as H
import ../../../engine/script/attach.bend as At
import ../../../engine/script/value.bend as Val
import ../../../engine/render/mesh.bend as Mesh
import ../../../engine/script/rule.bend as R
import ../../water/water.bend as Water

def TransformDemo.tile(+name: String, +x: F32, +z: F32, +size: F32) -> S.Actor:
  S.actor(name, Tr.at(V.Vector{x, 0.0, z}), S.Shown{Mesh.plane(size, 1), Water.material()})

def start() -> S.Scene:
  +control = S.with_scripts(TransformDemo.tile("Control", (0.0 - 3.0 : F32), 0.0, 1.5), [At.Attached{"TurnPivot", Val.Value.Rec{["target"], [Val.Value.Named{"Pivot"}]}}])
  +s = S.scene([TransformDemo.tile("Pivot", 0.0, 0.0, 1.0), TransformDemo.tile("Arm", 1.5, 0.0, 1.0), control])
  H.reparent(s, S.id(S.at(s, 1)), S.id(S.at(s, 0)))

def rules() -> List<&2, R.Rule>:
  []
