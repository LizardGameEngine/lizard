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
import ./game_object.bend as M
import ./world.bend as W
import ./transform_command.bend as Tx

def Transform.scene(+game_object: M.GameObject) -> S.Scene:
  W.scene(M.world(game_object))

def Transform.pose(+game_object: M.GameObject) -> Sp.Pose:
  H.world(Transform.scene(game_object), M.actor(game_object))

def position(+game_object: M.GameObject) -> Pl.Place:
  Sp.position(Transform.pose(game_object))

def localPosition(+game_object: M.GameObject) -> V.Vector:
  Tr.position(M.place(game_object))

def rotation(+game_object: M.GameObject) -> Q.Quat:
  Sp.rotation(Transform.pose(game_object))

def localRotation(+game_object: M.GameObject) -> Q.Quat:
  Tr.rotation(M.place(game_object))

def rotationDegrees(+game_object: M.GameObject) -> V.Vector:
  Q.to_degrees(rotation(game_object))

def localRotationDegrees(+game_object: M.GameObject) -> V.Vector:
  Q.to_degrees(localRotation(game_object))

def degreesToRadians(+x: F32) -> F32:
  Q.to_radians(x)

def radiansToDegrees(+x: F32) -> F32:
  Q.to_deg(x)

def scale(+game_object: M.GameObject) -> V.Vector:
  Sp.scale(Transform.pose(game_object))

def localScale(+game_object: M.GameObject) -> V.Vector:
  Tr.scale(M.place(game_object))

def right(+game_object: M.GameObject) -> V.Vector:
  Q.rotate(rotation(game_object), V.Vector{1.0, 0.0, 0.0})

def left(+game_object: M.GameObject) -> V.Vector:
  V.scale(right(game_object), (0.0 - 1.0 : F32))

def up(+game_object: M.GameObject) -> V.Vector:
  Q.rotate(rotation(game_object), V.Vector{0.0, 1.0, 0.0})

def down(+game_object: M.GameObject) -> V.Vector:
  V.scale(up(game_object), (0.0 - 1.0 : F32))

def forward(+game_object: M.GameObject) -> V.Vector:
  Q.rotate(rotation(game_object), V.Vector{0.0, 0.0, 1.0})

def backward(+game_object: M.GameObject) -> V.Vector:
  V.scale(forward(game_object), (0.0 - 1.0 : F32))

def Transform.change(+game_object: M.GameObject, +w: Tx.Write) -> M.GameObject:
  M.with_actor(game_object, Tx.change(w, Transform.scene(game_object), M.actor(game_object)))

def setPosition(+game_object: M.GameObject, +p: Pl.Place) -> M.GameObject:
  Transform.change(game_object, Tx.Write.Position{p})

def setLocalPosition(+game_object: M.GameObject, +p: V.Vector) -> M.GameObject:
  Transform.change(game_object, Tx.Write.LocalPosition{p})

def setRotation(+game_object: M.GameObject, +q: Q.Quat) -> M.GameObject:
  Transform.change(game_object, Tx.Write.Rotation{q})

def setRotationDegrees(+game_object: M.GameObject, +angles: V.Vector) -> M.GameObject:
  setRotation(game_object, Q.from_degrees(angles))

def setLocalRotation(+game_object: M.GameObject, +q: Q.Quat) -> M.GameObject:
  Transform.change(game_object, Tx.Write.LocalRotation{q})

def setLocalRotationDegrees(+game_object: M.GameObject, +angles: V.Vector) -> M.GameObject:
  setLocalRotation(game_object, Q.from_degrees(angles))

def setLocalScale(+game_object: M.GameObject, +v: V.Vector) -> M.GameObject:
  Transform.change(game_object, Tx.Write.LocalScale{v})

# Read another entity's component. A removed or missing reference returns None.
type Reference is Data:
  Reference{local: Tr.Transform, world: Sp.Pose, parent: Id.Id}

def Transform.reference(found: Maybe<&2, S.Actor>, +s: S.Scene) -> Maybe<&2, Reference>:
  match found:
    case None{}:
      None{}
    case Some{+t}:
      Some{Reference{S.place(t), H.world(s, t), S.parent(t)}}

def reference(+game_object: M.GameObject, +id: Id.Id) -> Maybe<&2, Reference>:
  Transform.reference(S.find(Transform.scene(game_object), id), Transform.scene(game_object))

def Transform.write(+game_object: M.GameObject, +id: Id.Id, +w: Tx.Write) -> M.GameObject:
  M.enqueue(game_object, Tx.Command{id, w})

def setPositionOf(+game_object: M.GameObject, +id: Id.Id, +p: Pl.Place) -> M.GameObject:
  Transform.write(game_object, id, Tx.Write.Position{p})

def setLocalPositionOf(+game_object: M.GameObject, +id: Id.Id, +p: V.Vector) -> M.GameObject:
  Transform.write(game_object, id, Tx.Write.LocalPosition{p})

def setRotationOf(+game_object: M.GameObject, +id: Id.Id, +q: Q.Quat) -> M.GameObject:
  Transform.write(game_object, id, Tx.Write.Rotation{q})

def setLocalRotationOf(+game_object: M.GameObject, +id: Id.Id, +q: Q.Quat) -> M.GameObject:
  Transform.write(game_object, id, Tx.Write.LocalRotation{q})

def setLocalScaleOf(+game_object: M.GameObject, +id: Id.Id, +v: V.Vector) -> M.GameObject:
  Transform.write(game_object, id, Tx.Write.LocalScale{v})

def setParentOf(+game_object: M.GameObject, +id: Id.Id, +parent: Id.Id) -> M.GameObject:
  Transform.write(game_object, id, Tx.Write.Parent{parent})

def detach(+game_object: M.GameObject, +id: Id.Id) -> M.GameObject:
  setParentOf(game_object, id, Id.none())

def setParent(+game_object: M.GameObject, +parent: Id.Id) -> M.GameObject:
  setParentOf(game_object, M.id(game_object), parent)

def worldPointNoScale(+game_object: M.GameObject, +p: V.Vector) -> Pl.Place:
  Pl.move(position(game_object), Q.rotate(rotation(game_object), p))

def localPointNoScale(+game_object: M.GameObject, +p: Pl.Place) -> V.Vector:
  Q.rotate(Q.conj(rotation(game_object)), Pl.delta(position(game_object), p))

def relativeTo(+game_object: M.GameObject, other: Reference) -> Maybe<&2, Tr.Transform>:
  Reference{_, pose, _} = other
  Sp.relative(Transform.pose(game_object), pose)
