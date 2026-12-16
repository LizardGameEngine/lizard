# Parts: the components a thing may have or not have, as the components of a Unity GameObject.
#
# What every thing has (its id, name, place, tags) is a field of Thing (engine/scene/scene.bend).
# What only some things have is a part, in the thing's list of parts: a new component of the engine
# is one more constructor here, and no thing changes. A thing has at most one part of each kind.
#
#   Collider{center, shape}   the thing is solid: a shape (engine/physics/shape.bend) with its
#                             middle at `center`, both in the thing's own meters
#   Terrain{land}             hills (engine/terrain/land.bend) in place of the World's flat ground, in
#                             a square around the thing
#   Motion{pace, fall}        how a character is moving now, in m/s: the speed it is asked for
#                             (below 0 walking back) and how fast it falls. Play puts it there
#                             (engine/anim/locomotion.bend); an edited scene never has one
#
# The scene keeps parts as a list because a scene is a value that is copied (Play's Stop gives back
# the scene as it was), and a Bend Array has one owner. A system with many things to go through
# copies the numbers it needs into an Array at the start of its tick. Unity does the same once, in
# its editor: GameObjects are baked into the columns of Entities.
#
# A project's own components are its scripts (engine/script/attach.bend), not parts.
#
# Limits now:
# - One part of each kind: a thing with two colliders is two things, one the child of the other.
# - What a thing looks like and its scripts are still fields of Thing.
# - Only characters are stopped by a Collider (engine/physics/): nothing else moves by itself.

import Base
import ../core/vec.bend as V
import ../physics/shape.bend as Sh
import ../terrain/land.bend as Ld

type Part is Data:
  Part.Collider{center: V.V3, shape: Sh.Shape}
  Part.Terrain{land: Ld.Land}
  Part.Motion{pace: F32, fall: F32}

# A part's kind, by name: the title the editor shows.
def name(p: Part) -> String:
  match p:
    case Part.Collider{_, _}:
      "Collider"
    case Part.Terrain{_}:
      "Terrain"
    case Part.Motion{_, _}:
      "Motion"

def Part.keep(gone: Bool, +h: Part, rest: List<&2, Part>) -> List<&2, Part>:
  match gone:
    case True{}:
      rest
    case False{}:
      h <> rest

# The parts without the one of this kind.
def without(ps: List<&2, Part>, +kind: String) -> List<&2, Part>:
  match ps:
    case Nil{}:
      []
    case Con{+h, t}:
      Part.keep(String.eq(name(h), kind), h, without(t, kind))

def has(ps: List<&2, Part>, +kind: String) -> Bool:
  match ps:
    case Nil{}:
      False{}
    case Con{h, t}:
      (String.eq(name(h), kind) || has(t, kind))

def Part.swap(here: Bool, +p: Part, +h: Part, rest: List<&2, Part>) -> List<&2, Part>:
  match here:
    case True{}:
      p <> rest
    case False{}:
      h <> rest

def Part.replace(ps: List<&2, Part>, +p: Part) -> List<&2, Part>:
  match ps:
    case Nil{}:
      []
    case Con{+h, t}:
      Part.swap(String.eq(name(h), name(p)), p, h, Part.replace(t, p))

def Part.put_if(there: Bool, +ps: List<&2, Part>, +p: Part) -> List<&2, Part>:
  match there:
    case True{}:
      Part.replace(ps, p)
    case False{}:
      List.append(&2, Part, ps, [p])

# The parts with p: in the place of the one of its kind, or last.
def put(+ps: List<&2, Part>, +p: Part) -> List<&2, Part>:
  Part.put_if(has(ps, name(p)), ps, p)
