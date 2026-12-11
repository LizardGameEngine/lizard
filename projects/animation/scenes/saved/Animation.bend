# Saved by the editor for the scene "Animation" of the project "animation"
# (engine/scene/save.bend). Do not edit by hand: Save in the editor writes it again. places()
# are the places that differ from Animation.bend's, made() the things made in the editor,
# removed() the things of the code deleted, when has_rules() is True, rules() are the
# scene's rules in place of the code's, tagged() the tags that differ from the code's, and
# attached() every script attached to a thing, with its fields.

import Base
import ../../../../engine/core/vec.bend as V
import ../../../../engine/core/quat.bend as Q
import ../../../../engine/core/transform.bend as Tr
import ../../../../engine/render/primitives.bend as Prim
import ../../../../engine/scene/place.bend as Pl
import ../../../../engine/scene/save.bend as Save
import ../../../../engine/script/rule.bend as R
import ../../../../engine/script/value.bend as Val
import ../../../prefabs.bend as Pre

def places() -> List<&2, Save.Placed>:
  [Save.Placed{"Box", Tr.Transform{V.V3{0.0, 0.0, 0.0}, Q.Q{0.0, 0.0, 0.0, 1.0}, V.V3{1.0, 1.0, 1.0}}},
   Save.Placed{"Box (1)", Tr.Transform{V.V3{(0.0 - 1.1981201 : F32), 0.0, 0.0}, Q.Q{0.0, 0.0, 0.0, 1.0}, V.V3{1.0, 1.0, 1.0}}}]

def made() -> List<&2, Pre.Made>:
  [Pre.Made{"Box", Pre.Prefab.Mesh{Prim.Primitive.Cube{}}, Tr.Transform{V.V3{0.0, 0.0, 0.0}, Q.Q{0.0, 0.0, 0.0, 1.0}, V.V3{1.0, 1.0, 1.0}}},
   Pre.Made{"Box (1)", Pre.Prefab.Mesh{Prim.Primitive.Cube{}}, Tr.Transform{V.V3{(0.0 - 1.1981201 : F32), 0.0, 0.0}, Q.Q{0.0, 0.0, 0.0, 1.0}, V.V3{1.0, 1.0, 1.0}}}]

def removed() -> List<&2, String>:
  []

def has_rules() -> Bool: False{}

def rules() -> List<&2, R.Rule>:
  [R.Rule{"Mannequin", R.Trigger.Clicked{}, R.Response.Turn{1.5707964}}]

def tagged() -> List<&2, Save.Tagged>:
  []

def attached() -> List<&2, Save.Attachment>:
  []

def spatial() -> List<&2, Save.SpatialRow>:
  [Save.SpatialRow{0, "Mannequin", 3, "", Pl.Place{2147483648, 2147483648, V.V3{0.0, 0.0, 0.0}}, True{}},
   Save.SpatialRow{1, "Box", 3, "", Pl.Place{2147483648, 2147483648, V.V3{0.0, 0.0, 0.0}}, True{}},
   Save.SpatialRow{2, "Box (1)", 3, "", Pl.Place{2147483647, 2147483648, V.V3{1022.8019, 0.0, 0.0}}, True{}}]
