# Collider: the actor is solid. A shape (Engine/Source/Runtime/Physics/shape.bend) with its middle at `center`, both
# in the actor's own meters (the World's unit).
#
#   center   the middle of the shape, from the actor's origin
#   shape    Box{size}, Sphere{radius} or Capsule{radius, height}
#
# Unreal has one component for each shape (UBoxComponent, USphereComponent, UCapsuleComponent, all
# of them a UShapeComponent); here one component holds any of the three, so the Inspector changes the
# shape in place. Unity's are also one per shape (BoxCollider, SphereCollider, CapsuleCollider).
#
# Who reads it: Engine/Source/Runtime/Physics/bodies.bend (the solids of a scene). Its panel:
# Engine/Source/Editor/inspector/collider.bend, which also fits a new one around what the actor looks like.
#
# Limits now:
# - One per actor: an actor with two colliders is two actors, one the child of the other.
# - Only characters are stopped by it (Engine/Source/Runtime/Physics/): nothing else moves by itself.

import Base
import ../../Core/vector.bend as V
import ../../Physics/shape.bend as Sh

type Collider is Data:
  Collider{center: V.Vector, shape: Sh.Shape}
