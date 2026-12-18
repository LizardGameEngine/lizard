# Saved by the editor for the scene "Animation" of the project "animation"
# (Engine/Source/Runtime/Engine/Scene/save.bend). Do not edit by hand: Save in the editor writes it again. places()
# are the places that differ from Animation.bend's, made() the actors made in the editor,
# removed() the actors of the code deleted, when has_rules() is True, rules() are the
# scene's rules in place of the code's, tagged() the tags that differ from the code's, and
# attached() every script attached to an actor, with its fields.

import Base
import ../../../../Engine/Source/Runtime/Core/vector.bend as V
import ../../../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../../../Engine/Source/Runtime/Renderer/primitives.bend as Prim
import ../../../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../../../Engine/Source/Runtime/Engine/Components/collider.bend as Col
import ../../../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../../prefabs.bend as Pre

def places() -> List<&2, Save.Placed>:
  [Save.Placed{"Mannequin", Tr.Transform{V.Vector{(0.0 - 2.5337763 : F32), (0.0 - 0.3208131 : F32), 0.21152127}, Q.Quat{0.0, 0.0, 0.0, 1.0}, V.Vector{1.0, 1.0, 1.0}}},
   Save.Placed{"Box", Tr.Transform{V.Vector{0.0, 0.0, 0.0}, Q.Quat{0.0, 0.0, 0.0, 1.0}, V.Vector{1.0, 1.0, 1.0}}},
   Save.Placed{"Box (1)", Tr.Transform{V.Vector{(0.0 - 1.1981201 : F32), 0.0, 0.0}, Q.Quat{0.0, 0.0, 0.0, 1.0}, V.Vector{1.0, 1.0, 1.0}}}]

def made() -> List<&2, Pre.Made>:
  [Pre.Made{"Box", Pre.Prefab.Mesh{Prim.Primitive.Cube{}}, Tr.Transform{V.Vector{0.0, 0.0, 0.0}, Q.Quat{0.0, 0.0, 0.0, 1.0}, V.Vector{1.0, 1.0, 1.0}}},
   Pre.Made{"Box (1)", Pre.Prefab.Mesh{Prim.Primitive.Cube{}}, Tr.Transform{V.Vector{(0.0 - 1.1981201 : F32), 0.0, 0.0}, Q.Quat{0.0, 0.0, 0.0, 1.0}, V.Vector{1.0, 1.0, 1.0}}}]

def removed() -> List<&2, String>:
  []

def has_rules() -> Bool: False{}

def rules() -> List<&2, R.Rule>:
  [R.Rule{"Mannequin", R.Trigger.Clicked{}, R.Response.Turn{1.5707964}}]

def tagged() -> List<&2, Save.Tagged>:
  []

def attached() -> List<&2, Save.Attachment>:
  []

def parted() -> List<&2, Save.Parted>:
  [Save.Parted{"Mannequin", [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.8281271, 0.0}, Sh.Shape.Capsule{0.2446191, 1.6562542}}}]},
   Save.Parted{"Box (1)", [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}}}]}]

def spatial() -> List<&2, Save.SpatialRow>:
  [Save.SpatialRow{0, "Mannequin", 3, "", Pl.Place{2147483647, 2147483648, V.Vector{1021.4664, (0.0 - 0.3208131 : F32), 0.21151519}}, True{}},
   Save.SpatialRow{1, "Box", 3, "", Pl.Place{2147483648, 2147483648, V.Vector{0.0, 0.0, 0.0}}, True{}},
   Save.SpatialRow{2, "Box (1)", 3, "", Pl.Place{2147483647, 2147483648, V.Vector{1022.8019, 0.0, 0.0}}, True{}}]
