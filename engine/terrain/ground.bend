# Ground: the ground of a scene, for whoever asks where it is (engine/physics/, engine/play/, the
# renderer).
#
#   part_of(t)         a thing's Terrain, if it has one
#   holder(s)          the thing whose Terrain is the scene's ground
#   of(s)              that ground: its hills, or the World's plane y = 0
#   under(s, origin)   the same measured from a Place
#
# A World has one ground: the first thing of the scene that is enabled and has a Terrain
# (engine/scene/part.bend) gives it. The thing's place moves the square the hills are seen in, not
# the hills: they belong to the World's own places (engine/terrain/height.bend). Its height raises
# them. Its turn and its scale change nothing, as in Unity.
#
# Limits now:
# - A second Terrain in a scene is ignored.

import Base
import ../scene/scene.bend as S
import ../scene/part.bend as Part
import ../scene/place.bend as Pl
import ../scene/hierarchy.bend as H
import ../scene/spatial.bend as Sp
import ./land.bend as Ld
import ./height.bend as Hi

def Ground.in_parts(ps: List<&2, Part.Part>) -> Maybe<&2, Ld.Land>:
  match ps:
    case Nil{}:
      None{}
    case Con{Part.Part.Terrain{l}, _}:
      Some{l}
    case Con{_, t}:
      Ground.in_parts(t)

def part_of(+t: S.Thing) -> Maybe<&2, Ld.Land>:
  Ground.in_parts(S.parts(t))

# A thing and its Terrain.
type Holder is Data:
  Holder{thing: S.Thing, land: Ld.Land}

def Ground.held_if(there: Bool, +h: Holder, rest: Maybe<&2, Holder>) -> Maybe<&2, Holder>:
  match there:
    case True{}:
      Some{h}
    case False{}:
      rest

def Ground.hold(l: Maybe<&2, Ld.Land>, +s: S.Scene, +t: S.Thing, rest: Maybe<&2, Holder>) -> Maybe<&2, Holder>:
  match l:
    case None{}:
      rest
    case Some{+x}:
      Ground.held_if(H.enabled(s, t), Holder{t, x}, rest)

def Ground.first(xs: List<&2, S.Thing>, +s: S.Scene) -> Maybe<&2, Holder>:
  match xs:
    case Nil{}:
      None{}
    case Con{+h, t}:
      Ground.hold(part_of(h), s, h, Ground.first(t, s))

def holder(+s: S.Scene) -> Maybe<&2, Holder>:
  Ground.first(S.things(s), s)

# Does any thing have a Terrain, enabled or not?
def Ground.any(xs: List<&2, S.Thing>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Part.has(S.parts(h), "Terrain") || Ground.any(t))

def has(+s: S.Scene) -> Bool:
  Ground.any(S.things(s))

def Ground.of_holder(h: Maybe<&2, Holder>, +s: S.Scene) -> Hi.Ground:
  match h:
    case None{}:
      Hi.Ground.Flat{}
    case Some{Holder{+t, l}}:
      Hi.Ground.Hills{Hi.area(Sp.position(H.world(s, t)), l)}

def of(+s: S.Scene) -> Hi.Ground:
  Ground.of_holder(holder(s), s)

def under(+s: S.Scene, +origin: Pl.Place) -> Hi.Under:
  Hi.Under{of(s), origin}
