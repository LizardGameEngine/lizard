# Resolve and edit local transforms through scene entity references.
#
# Limits now:
# - The scene stores a flat list. Lookups along a parent chain use entity IDs.
# - An unrepresentable local pose leaves the actor at the root, with a TRS approximation.

import Base
import ../../Core/vector.bend as V
import ../../Core/quat.bend as Q
import ../../Core/transform.bend as Tr
import ./id.bend as Id
import ./scene.bend as S
import ../../Core/place.bend as Pl
import ./spatial.bend as Sp

def root(+t: S.Actor) -> Sp.Pose:
  Sp.root(S.root_position(t), S.place(t))

def Hierarchy.up(n: Nat, +s: S.Scene, +t: S.Actor, parent: Maybe<&2, S.Actor>) -> Sp.Pose:
  match n:
    case 0n:
      root(t)
    case 1n+p:
      match parent:
        case None{}:
          root(t)
        case Some{+a}:
          Sp.child(Hierarchy.up(p, s, a, S.find(s, S.parent(a))), S.place(t))

def Hierarchy.world_child(child: Bool, +s: S.Scene, +t: S.Actor) -> Sp.Pose:
  match child:
    case True{}:
      Hierarchy.up(S.count(s), s, t, S.find(s, S.parent(t)))
    case False{}:
      root(t)

def world(+s: S.Scene, +t: S.Actor) -> Sp.Pose:
  Hierarchy.world_child(Bool.not(Id.is_none(S.parent(t))), s, t)

def Hierarchy.enabled_above(n: Nat, +s: S.Scene, +t: S.Actor, parent: Maybe<&2, S.Actor>) -> Bool:
  match n:
    case 0n:
      False{}
    case 1n+p:
      match parent:
        case None{}:
          S.enabled(t)
        case Some{+a}:
          (S.enabled(t) && Hierarchy.enabled_above(p, s, a, S.find(s, S.parent(a))))

def Hierarchy.enabled_child(child: Bool, +s: S.Scene, +t: S.Actor) -> Bool:
  match child:
    case True{}:
      Hierarchy.enabled_above(S.count(s), s, t, S.find(s, S.parent(t)))
    case False{}:
      S.enabled(t)

def enabled(+s: S.Scene, +t: S.Actor) -> Bool:
  Hierarchy.enabled_child(Bool.not(Id.is_none(S.parent(t))), s, t)

def Hierarchy.matrix_if(c: Bool, +s: S.Scene, +t: S.Actor, +origin: Pl.Place) -> Maybe<&2, V.Matrix>:
  match c:
    case True{}:
      Some{Sp.matrix(world(s, t), origin)}
    case False{}:
      None{}

# The matrix an actor is drawn with, seen from the camera's render origin (Engine/Source/Runtime/Engine/Scene/camera.bend);
# none when it is not drawn: it has nothing to show, or it or an actor above it is disabled.
def drawn(+s: S.Scene, +t: S.Actor, +origin: Pl.Place) -> Maybe<&2, V.Matrix>:
  Hierarchy.matrix_if((enabled(s, t) && (S.is_shown(t) || S.is_rigged(t))), s, t, origin)

def Hierarchy.depth(n: Nat, +s: S.Scene, p: Maybe<&2, S.Actor>) -> U32:
  match n:
    case 0n:
      0
    case 1n+rest:
      match p:
        case None{}:
          0
        case Some{a}:
          (1 + Hierarchy.depth(rest, s, S.find(s, S.parent(a))) : U32)

def depth(+s: S.Scene, +t: S.Actor) -> U32:
  Hierarchy.depth(S.count(s), s, S.find(s, S.parent(t)))

def Hierarchy.replace(+s: S.Scene, +t: S.Actor) -> S.Scene:
  S.put(s, S.index_of(s, S.id(t)), t)

def Hierarchy.at_root(+t: S.Actor, +p: Sp.Pose) -> S.Actor:
  S.with_spatial(t, Sp.approximate(p), S.Spatial{Id.none(), Sp.position(p), S.enabled(t)})

def Hierarchy.at_parent(+t: S.Actor, +i: Id.Id, +p: Sp.Pose, candidate: Maybe<&2, Tr.Transform>) -> S.Actor:
  match candidate:
    case None{}:
      Hierarchy.at_root(t, p)
    case Some{local}:
      S.with_spatial(t, local, S.Spatial{i, Sp.position(p), S.enabled(t)})

def at_pose(+t: S.Actor, +p: Sp.Pose, +id: Id.Id, parent: Maybe<&2, Sp.Pose>) -> S.Actor:
  match parent:
    case None{}:
      Hierarchy.at_root(t, p)
    case Some{a}:
      Hierarchy.at_parent(t, id, p, Sp.relative(p, a))

def Hierarchy.reparent_to(+s: S.Scene, +t: S.Actor, +p: Sp.Pose, parent: Maybe<&2, S.Actor>) -> S.Scene:
  match parent:
    case None{}:
      Hierarchy.replace(s, at_pose(t, p, Id.none(), None{}))
    case Some{+a}:
      Hierarchy.replace(s, at_pose(t, p, S.id(a), Some{world(s, a)}))

def Hierarchy.reparent_valid(ok: Bool, +s: S.Scene, +t: S.Actor, +i: Id.Id) -> S.Scene:
  match ok:
    case False{}:
      s
    case True{}:
      Hierarchy.reparent_to(s, t, world(s, t), S.find(s, i))

def Hierarchy.reparent_found(+s: S.Scene, +target: Id.Id, +parent: Id.Id, found: Maybe<&2, S.Actor>) -> S.Scene:
  match found:
    case None{}:
      s
    case Some{+t}:
      Hierarchy.reparent_valid((Bool.not(Id.same(S.parent(t), parent)) && (Id.is_none(parent) || Id.alive(S.ids(s), parent)) && Bool.not(S.includes_ancestor(s, target, parent))), s, t, parent)

def reparent(+s: S.Scene, +target: Id.Id, +parent: Id.Id) -> S.Scene:
  Hierarchy.reparent_found(s, target, parent, S.find(s, target))

def Hierarchy.place_child(ok: Bool, +t: S.Actor, +origin: Pl.Place, +p: Pl.Place, +i: Sp.Inverse) -> S.Actor:
  match ok:
    case False{}:
      t
    case True{}:
      S.with_place(t, Tr.with_position(S.place(t), Sp.unvector(i, Pl.delta(origin, p))))

def Hierarchy.position_in(+s: S.Scene, +t: S.Actor, +p: Pl.Place, parent: Maybe<&2, S.Actor>) -> S.Actor:
  match parent:
    case None{}:
      S.with_root_position(t, p)
    case Some{a}:
      +parent = world(s, a)
      +i = Sp.inverse(Sp.basis(parent))
      Hierarchy.place_child(Sp.invertible(i), t, Sp.position(parent), p, i)

def with_position(+s: S.Scene, +t: S.Actor, +p: Pl.Place) -> S.Actor:
  Hierarchy.position_in(s, t, p, S.find(s, S.parent(t)))

def Hierarchy.rotation_in(+s: S.Scene, +t: S.Actor, +q: Q.Quat, parent: Maybe<&2, S.Actor>) -> S.Actor:
  match parent:
    case None{}:
      S.with_place(t, Tr.with_rotation(S.place(t), Q.normalize(q)))
    case Some{a}:
      S.with_place(t, Tr.with_rotation(S.place(t), Q.normalize(Q.mul(Q.conj(Sp.rotation(world(s, a))), q))))

def with_rotation(+s: S.Scene, +t: S.Actor, +q: Q.Quat) -> S.Actor:
  Hierarchy.rotation_in(s, t, q, S.find(s, S.parent(t)))
