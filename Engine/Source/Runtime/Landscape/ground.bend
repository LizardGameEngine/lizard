# Ground: the ground of a scene, for whoever asks where it is (Engine/Source/Runtime/Physics/, Engine/Source/Runtime/Play/, the
# renderer).
#
#   component_of(t)         an actor's Landscape, if it has one
#   holder(s)          the actor whose Landscape is the scene's ground
#   of(s)              that ground: its hills, or the World's plane y = 0
#   under(s, origin)   the same measured from a Place
#
# A World has one ground: the first actor of the scene that is enabled and has a Landscape
# (Engine/Source/Runtime/Engine/Components/component.bend) gives it. The actor's place moves the square the hills are seen in, not
# the hills: they belong to the World's own places (Engine/Source/Runtime/Landscape/height.bend). Its height raises
# them. Its turn and its scale change nothing, as in Unity.
#
# Limits now:
# - A second Landscape in a scene is ignored.

import Base
import ../Engine/Scene/scene.bend as S
import ../Engine/Components/component.bend as Comp
import ../Core/place.bend as Pl
import ../Engine/Scene/hierarchy.bend as H
import ../Engine/Scene/spatial.bend as Sp
import ../Engine/Components/landscape.bend as Ls
import ./height.bend as Hi

def Ground.in_components(ps: List<&2, Comp.Component>) -> Maybe<&2, Ls.Landscape>:
  match ps:
    case Nil{}:
      None{}
    case Con{Comp.Component.Landscape{l}, _}:
      Some{l}
    case Con{_, t}:
      Ground.in_components(t)

def component_of(+t: S.Actor) -> Maybe<&2, Ls.Landscape>:
  Ground.in_components(S.components(t))

# An actor and its Landscape.
type Holder is Data:
  Holder{actor: S.Actor, land: Ls.Landscape}

def Ground.held_if(there: Bool, +h: Holder, rest: Maybe<&2, Holder>) -> Maybe<&2, Holder>:
  match there:
    case True{}:
      Some{h}
    case False{}:
      rest

def Ground.hold(l: Maybe<&2, Ls.Landscape>, +s: S.Scene, +t: S.Actor, rest: Maybe<&2, Holder>) -> Maybe<&2, Holder>:
  match l:
    case None{}:
      rest
    case Some{+x}:
      Ground.held_if(H.enabled(s, t), Holder{t, x}, rest)

def Ground.first(xs: List<&2, S.Actor>, +s: S.Scene) -> Maybe<&2, Holder>:
  match xs:
    case Nil{}:
      None{}
    case Con{+h, t}:
      Ground.hold(component_of(h), s, h, Ground.first(t, s))

def holder(+s: S.Scene) -> Maybe<&2, Holder>:
  Ground.first(S.actors(s), s)

# Does any actor have a Landscape, enabled or not?
def Ground.any(xs: List<&2, S.Actor>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Comp.has(S.components(h), "Landscape") || Ground.any(t))

def has(+s: S.Scene) -> Bool:
  Ground.any(S.actors(s))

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
