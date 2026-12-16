# The things the editor can create in a scene (the Hierarchy's Create), as Unity's GameObject menu
# (Create Empty, 3D Object, Character) and Godot's Add Node do. A thing created in the editor is
# saved by kind, name and place. Copies of authored objects use the authored look instead of
# storing the geometry, material and rig again. The scene save holds the rest of their components.
#
#   Empty      a thing with a place and nothing drawn (Unity's Create Empty)
#   Plane      a 10 m square, the World's strong grid step (docs/world.txt), with the Water
#              project's material (projects/water/water.bend)
#   Character  the standard character (mannequin/), with the engine's locomotion
#   Mesh       one of the engine's standard meshes, with a neutral material
#   Terrain    the ground of the scene: an Empty that begins with a new Terrain
#              (engine/terrain/land.bend), as Unity's GameObject > 3D Object > Terrain. Its part is
#              saved with the scene's other parts, so the saved thing is an Empty
#
# Limits now:
# - A project cannot register custom entries yet.
# - If a copy's source disappears from the scene code, the copy opens without a look.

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
import ../engine/scene/part.bend as Part
import ../engine/terrain/land.bend as Ld
import ../mannequin/scene.bend as Mannequin
import ./water/water.bend as Water

type Prefab is Data:
  Prefab.Empty{}
  Prefab.Plane{}
  Prefab.Character{}
  Prefab.Mesh{shape: Prim.Primitive}
  Prefab.Terrain{}

# The parts a thing is created with.
def parts(+k: Prefab) -> List<&2, Part.Part>:
  match k:
    case Prefab.Terrain{}:
      [Part.Part.Terrain{Ld.new()}]
    case _:
      []

# The kind a created thing is saved as.
def saved(+k: Prefab) -> Prefab:
  match k:
    case Prefab.Terrain{}:
      Prefab.Empty{}
    case _:
      k

def is_ground(+k: Prefab) -> Bool:
  match k:
    case Prefab.Terrain{}:
      True{}
    case _:
      False{}

# An editor-created object and the source of its look.
type Made is Data:
  Made{name: String, kind: Prefab, place: Tr.Transform}
  Copied{name: String, source_index: U32, source_name: String, place: Tr.Transform}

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
    case Prefab.Terrain{}:
      S.Hidden{}

def Pre.find_look(xs: List<&2, S.Thing>, hit: Bool, +h: S.Thing, +name: String) -> S.Look:
  match xs hit:
    case _ True{}:
      S.look(h)
    case Nil{} False{}:
      S.Hidden{}
    case Con{+next, t} False{}:
      Pre.find_look(t, String.eq(S.name(next), name), next, name)

def thing(m: Made, +base: S.Scene) -> S.Thing:
  match m:
    case Made{n, k, p}:
      S.thing(n, p, look(k))
    case Copied{n, i, +name, p}:
      +t = S.at(base, i)
      S.thing(n, p, Pre.find_look(S.things(base), String.eq(S.name(t), name), t, name))

def name_of(m: Made) -> String:
  match m:
    case Made{n, _, _}:
      n
    case Copied{n, _, _, _}:
      n

def place_of(m: Made) -> Tr.Transform:
  match m:
    case Made{_, _, p}:
      p
    case Copied{_, _, _, p}:
      p

def with_name(m: Made, +n: String) -> Made:
  match m:
    case Made{_, k, p}:
      Made{n, k, p}
    case Copied{_, i, source, p}:
      Copied{n, i, source, p}

def with_place(m: Made, +p: Tr.Transform) -> Made:
  match m:
    case Made{n, k, _}:
      Made{n, k, p}
    case Copied{n, i, source, _}:
      Copied{n, i, source, p}

def Pre.added(ms: List<&2, Made>, +s: S.Scene, +base: S.Scene) -> S.Scene:
  match ms:
    case Nil{}:
      s
    case Con{h, t}:
      Pre.added(t, S.add(s, thing(h, base)), base)

# The unedited base supplies authored looks even when their objects were deleted in the editor.
def add(+s: S.Scene, +base: S.Scene, +ms: List<&2, Made>) -> S.Scene:
  Pre.added(ms, s, base)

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
    case Prefab.Terrain{}:
      "Pre.Prefab.Terrain{}"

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
    case Prefab.Terrain{}:
      "Terrain"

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

# The Terrain comes last, after the meshes, as in Unity's 3D Object menu.
def kinds() -> List<&2, Prefab>:
  Prefab.Empty{} <> Prefab.Plane{} <> Prefab.Character{} <> List.append(&2, Prefab, mesh_kinds(Prim.kinds()), [Prefab.Terrain{}])

# One thing made, as Bend reads it back (the saved file's made()).
def text(m: Made) -> String:
  match m:
    case Made{n, k, p}:
      "Pre.Made{" ++ String.quote(n) ++ ", " ++ kind_text(k) ++ ", " ++ Save.place_text(p) ++ "}"
    case Copied{n, i, source, p}:
      "Pre.Copied{" ++ String.quote(n) ++ ", " ++ U32.show(i) ++ ", " ++ String.quote(source) ++ ", " ++ Save.place_text(p) ++ "}"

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
