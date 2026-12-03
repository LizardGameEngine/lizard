# The things the editor can create in a scene (the Hierarchy's Create), as Unity's GameObject menu
# (Create Empty, 3D Object, Character) and Godot's Add Node do. A thing created in the editor is
# saved by kind, name and place in the scene's saved file (engine/scene/save.bend), and made again
# from its kind when the scene opens.
#
#   Empty      a thing with a place and nothing drawn (Unity's Create Empty)
#   Plane      a 10 m square, the World's strong grid step (docs/world.txt), with the Water
#              project's material (projects/water/water.bend)
#   Character  the standard character (mannequin/), with the engine's locomotion
#   Mesh       one of the engine's standard meshes, with a neutral material
#
# Limits now:
# - A project cannot register custom entries yet.

import Base
import ../engine/scene/scene.bend as S
import ../engine/scene/world.bend as World
import ../engine/core/transform.bend as Tr
import ../engine/core/color.bend as Color
import ../engine/core/vec.bend as V
import ../engine/render/mesh.bend as M
import ../engine/render/primitives.bend as Prim
import ../engine/render/material.bend as Material
import ../engine/render/shader/node.bend as Shader
import ../engine/scene/save.bend as Save
import ../mannequin/scene.bend as Mannequin
import ./water/water.bend as Water

type Prefab is Data:
  Prefab.Empty{}
  Prefab.Plane{}
  Prefab.Character{}
  Prefab.Mesh{shape: Prim.Primitive}

# A thing made in the editor: its name, its kind and its place.
type Made is Data:
  Made{name: String, kind: Prefab, place: Tr.Transform}

def mesh_material() -> Material.Material:
  +c = Color.rgb(World.primitive_tone())
  Material.Material{Shader.Rgb{V.x(c), V.y(c), V.z(c)}, Nil{}}

def look(+k: Prefab) -> S.Look:
  match k:
    case Prefab.Empty{}:
      S.Hidden{}
    case Prefab.Plane{}:
      S.Shown{M.plane(10.0, 1), Water.material()}
    case Prefab.Character{}:
      S.Rigged{Mannequin.figure()}
    case Prefab.Mesh{shape}:
      S.Shown{Prim.mesh(shape), mesh_material()}

def thing(+m: Made) -> S.Thing:
  Made{n, k, p} = m
  S.thing(n, p, look(k))

def name_of(+m: Made) -> String:
  Made{n, _, _} = m
  n

def kind_of(+m: Made) -> Prefab:
  Made{_, k, _} = m
  k

def things(ms: List<&2, Made>) -> List<&2, S.Thing>:
  match ms:
    case Nil{}:
      Nil{}
    case +h <> t:
      thing(h) <> things(t)

def Pre.added(xs: List<&2, S.Thing>, +s: S.Scene) -> S.Scene:
  match xs:
    case Nil{}:
      s
    case Con{+h, t}:
      Pre.added(t, S.add(s, h))

# The scene with the things made in the editor, after its own, each with a new id from the scene.
def add(+s: S.Scene, +ms: List<&2, Made>) -> S.Scene:
  Pre.added(things(ms), s)

def kind_text(+k: Prefab) -> String:
  match k:
    case Prefab.Empty{}:
      "Pre.Prefab.Empty{}"
    case Prefab.Plane{}:
      "Pre.Prefab.Plane{}"
    case Prefab.Character{}:
      "Pre.Prefab.Character{}"
    case Prefab.Mesh{shape}:
      "Pre.Prefab.Mesh{Prim.Primitive." ++ Prim.name(shape) ++ "{}}"

def kind_name(+k: Prefab) -> String:
  match k:
    case Prefab.Empty{}:
      "Empty"
    case Prefab.Plane{}:
      "Plane"
    case Prefab.Character{}:
      "Character"
    case Prefab.Mesh{shape}:
      Prim.name(shape)

def menu_name(kind: Prefab) -> String:
  match kind:
    case Prefab.Mesh{shape}:
      "Mesh " ++ Prim.name(shape)
    case _:
      kind_name(kind)

def mesh_kinds(shapes: List<&2, Prim.Primitive>) -> List<&2, Prefab>:
  match shapes:
    case Nil{}:
      Nil{}
    case h <> t:
      Prefab.Mesh{h} <> mesh_kinds(t)

def kinds() -> List<&2, Prefab>:
  Prefab.Empty{} <> Prefab.Plane{} <> Prefab.Character{} <> mesh_kinds(Prim.kinds())

# One thing made, as Bend reads it back (the saved file's made()).
def text(+m: Made) -> String:
  Made{n, k, p} = m
  "Pre.Made{" ++ String.quote(n) ++ ", " ++ kind_text(k) ++ ", " ++ Save.place_text(p) ++ "}"

def Pre.sep(+t: List<&2, Made>) -> String:
  match t:
    case Nil{}:
      ""
    case Con{_, _}:
      ",\n"

# Every thing made, one per line, for engine/scene/save.bend's text.
def lines(ms: List<&2, Made>) -> String:
  match ms:
    case Nil{}:
      ""
    case Con{+h, +t}:
      String.concat(["   ", text(h), Pre.sep(t), lines(t)])
