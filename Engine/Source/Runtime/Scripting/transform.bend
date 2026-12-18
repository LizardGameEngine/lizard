# The Transform component API for Bend scripts. Import this module as `transform`.
# Positions in world space are Places. Local positions are offsets in meters.
# A referenced transform reads the start-of-tick scene. Writes to a reference
# take effect at the end of the tick, even if the target has no scripts.
#
# Limits now:
# - World scale is read-only. Only positive local scale is accepted by the setter.
# - World space X and Z use cells. World height keeps Place's F32 precision.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ../Core/place.bend as Pl
import ../Engine/Scene/scene.bend as S
import ../Engine/Scene/id.bend as Id
import ../Engine/Scene/hierarchy.bend as H
import ../Engine/Scene/spatial.bend as Sp
import ./me.bend as M
import ./world.bend as W
import ./transform_command.bend as Tx

def Transform.scene(+me: M.Me) -> S.Scene:
  W.scene(M.world(me))

def Transform.pose(+me: M.Me) -> Sp.Pose:
  H.world(Transform.scene(me), M.actor(me))

def position(+me: M.Me) -> Pl.Place:
  Sp.position(Transform.pose(me))

def localPosition(+me: M.Me) -> V.Vector:
  Tr.position(M.place(me))

def rotation(+me: M.Me) -> Q.Quat:
  Sp.rotation(Transform.pose(me))

def localRotation(+me: M.Me) -> Q.Quat:
  Tr.rotation(M.place(me))

def rotationDegrees(+me: M.Me) -> V.Vector:
  Q.to_degrees(rotation(me))

def localRotationDegrees(+me: M.Me) -> V.Vector:
  Q.to_degrees(localRotation(me))

def degreesToRadians(+x: F32) -> F32:
  Q.to_radians(x)

def radiansToDegrees(+x: F32) -> F32:
  Q.to_deg(x)

def scale(+me: M.Me) -> V.Vector:
  Sp.scale(Transform.pose(me))

def localScale(+me: M.Me) -> V.Vector:
  Tr.scale(M.place(me))

def right(+me: M.Me) -> V.Vector:
  Q.rotate(rotation(me), V.Vector{1.0, 0.0, 0.0})

def left(+me: M.Me) -> V.Vector:
  V.scale(right(me), (0.0 - 1.0 : F32))

def up(+me: M.Me) -> V.Vector:
  Q.rotate(rotation(me), V.Vector{0.0, 1.0, 0.0})

def down(+me: M.Me) -> V.Vector:
  V.scale(up(me), (0.0 - 1.0 : F32))

def forward(+me: M.Me) -> V.Vector:
  Q.rotate(rotation(me), V.Vector{0.0, 0.0, 1.0})

def backward(+me: M.Me) -> V.Vector:
  V.scale(forward(me), (0.0 - 1.0 : F32))

def Transform.change(+me: M.Me, +w: Tx.Write) -> M.Me:
  M.with_actor(me, Tx.change(w, Transform.scene(me), M.actor(me)))

def setPosition(+me: M.Me, +p: Pl.Place) -> M.Me:
  Transform.change(me, Tx.Write.Position{p})

def setLocalPosition(+me: M.Me, +p: V.Vector) -> M.Me:
  Transform.change(me, Tx.Write.LocalPosition{p})

def setRotation(+me: M.Me, +q: Q.Quat) -> M.Me:
  Transform.change(me, Tx.Write.Rotation{q})

def setRotationDegrees(+me: M.Me, +angles: V.Vector) -> M.Me:
  setRotation(me, Q.from_degrees(angles))

def setLocalRotation(+me: M.Me, +q: Q.Quat) -> M.Me:
  Transform.change(me, Tx.Write.LocalRotation{q})

def setLocalRotationDegrees(+me: M.Me, +angles: V.Vector) -> M.Me:
  setLocalRotation(me, Q.from_degrees(angles))

def setLocalScale(+me: M.Me, +v: V.Vector) -> M.Me:
  Transform.change(me, Tx.Write.LocalScale{v})

# Read another entity's component. A removed or missing reference returns None.
type Reference is Data:
  Reference{local: Tr.Transform, world: Sp.Pose, parent: Id.Id}

def Transform.reference(found: Maybe<&2, S.Actor>, +s: S.Scene) -> Maybe<&2, Reference>:
  match found:
    case None{}:
      None{}
    case Some{+t}:
      Some{Reference{S.place(t), H.world(s, t), S.parent(t)}}

def reference(+me: M.Me, +id: Id.Id) -> Maybe<&2, Reference>:
  Transform.reference(S.find(Transform.scene(me), id), Transform.scene(me))

def Transform.write(+me: M.Me, +id: Id.Id, +w: Tx.Write) -> M.Me:
  M.enqueue(me, Tx.Command{id, w})

def setPositionOf(+me: M.Me, +id: Id.Id, +p: Pl.Place) -> M.Me:
  Transform.write(me, id, Tx.Write.Position{p})

def setLocalPositionOf(+me: M.Me, +id: Id.Id, +p: V.Vector) -> M.Me:
  Transform.write(me, id, Tx.Write.LocalPosition{p})

def setRotationOf(+me: M.Me, +id: Id.Id, +q: Q.Quat) -> M.Me:
  Transform.write(me, id, Tx.Write.Rotation{q})

def setLocalRotationOf(+me: M.Me, +id: Id.Id, +q: Q.Quat) -> M.Me:
  Transform.write(me, id, Tx.Write.LocalRotation{q})

def setLocalScaleOf(+me: M.Me, +id: Id.Id, +v: V.Vector) -> M.Me:
  Transform.write(me, id, Tx.Write.LocalScale{v})

def setParentOf(+me: M.Me, +id: Id.Id, +parent: Id.Id) -> M.Me:
  Transform.write(me, id, Tx.Write.Parent{parent})

def detach(+me: M.Me, +id: Id.Id) -> M.Me:
  setParentOf(me, id, Id.none())

def setParent(+me: M.Me, +parent: Id.Id) -> M.Me:
  setParentOf(me, M.id(me), parent)

def worldPointNoScale(+me: M.Me, +p: V.Vector) -> Pl.Place:
  Pl.move(position(me), Q.rotate(rotation(me), p))

def localPointNoScale(+me: M.Me, +p: Pl.Place) -> V.Vector:
  Q.rotate(Q.conj(rotation(me)), Pl.delta(position(me), p))

def relativeTo(+me: M.Me, other: Reference) -> Maybe<&2, Tr.Transform>:
  Reference{_, pose, _} = other
  Sp.relative(Transform.pose(me), pose)
