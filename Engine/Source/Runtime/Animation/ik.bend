# IK: inverse kinematics for a chain of two bones (thigh and shin, upper
# arm and forearm).
#
# Forward kinematics (Engine/Source/Runtime/Animation/pose.bend) goes from rotations to positions.
# IK goes back: "put the ankle there", and it finds the rotations. With two
# bones there is an exact answer, the law of cosines, with no iterations:
#
#   1. the knee opens or closes until hip-to-ankle is as long as
#      hip-to-target (the triangle hip, knee, ankle with sides a, b, d);
#   2. the thigh turns so hip-to-ankle points at the target.
#
# The knee bends in the plane it already bends in, so a straight leg keeps
# bending forward (its own X axis). This is Unreal's Two Bone IK and the
# first solver of the study's step 11.
#
# Engine/Source/Runtime/Animation/feet.bend uses it to put the feet on the ground.
#
# Limits now:
# - A target out of reach stretches the leg straight toward it, short by
#   0.1 mm; the bones never stretch.
# - No pole target: the knee's direction comes from the pose.
# - The end (hand or foot) keeps its rotation relative to the lower bone, so
#   it turns with it.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ./skeleton.bend as Sk
import ./pose.bend as P

def len(+v: V.Vector) -> F32:
  F32.sqrt(V.dot(v, v))

def pick_q(c: Bool, a: Q.Quat, b: Q.Quat) -> Q.Quat:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_v(c: Bool, a: V.Vector, b: V.Vector) -> V.Vector:
  match c:
    case True{}:
      a
    case False{}:
      b

# The shortest turn taking direction u to direction v.
def from_to(+u: V.Vector, +v: V.Vector) -> Q.Quat:
  +c = V.cross(u, v)
  Q.normalize(Q.Quat{V.x(c), V.y(c), V.z(c), (len(u) * len(v) + V.dot(u, v) : F32)})

# The angle at the knee of a triangle with sides a, b and d (d opposite it).
def corner(+a: F32, +b: F32, +d: F32) -> F32:
  F32.acos(F32.clamp(((a * a + b * b - d * d) / F32.max((2.0 * a * b : F32), 0.000001) : F32), (0.0 - 1.0 : F32), 1.0))

# Bone i's rotation in a pose, measured from the character's origin.
def model_rotation_go(fuel: Nat, +s: Sk.Skeleton, +p: P.Pose, +i: U32) -> Q.Quat:
  match fuel:
    case 0n:
      Q.identity()
    case 1n+f:
      +own = Tr.rotation(P.local_at(p, i))
      pick_q(U32.is_eq(i, 0), own, Q.mul(model_rotation_go(f, s, p, Sk.parent_of(s, i)), own))

def model_rotation(+s: Sk.Skeleton, +p: P.Pose, +i: U32) -> Q.Quat:
  model_rotation_go(64n, s, p, i)

def head_of(+ms: List<&2, V.Matrix>, +i: U32) -> V.Vector:
  P.head(P.m4_at(ms, i))

# The two bones' rotations, from the character's origin, after they bent.
type Bent is Data:
  Bent{upper: Q.Quat, lower: Q.Quat}

# From where the three joints are and how the two bones are turned, the turns that put the ankle on
# `target`. The knee's bend is a turn of the shin around `across`, from the thigh's line: the more it
# turns, the smaller the corner between the two, so it turns by what the corner loses.
def bend(+hip: V.Vector, +knee: V.Vector, +ankle: V.Vector, +gu: Q.Quat, +gl: Q.Quat, +target: V.Vector) -> Bent:
  +a = len(V.sub(knee, hip))
  +b = len(V.sub(ankle, knee))
  +d = F32.min(len(V.sub(target, hip)), (a + b - 0.0001 : F32))
  +across = V.cross(V.sub(knee, hip), V.sub(ankle, knee))
  +axis = pick_v(F32.is_lt(len(across), 0.000001), Q.rotate(gu, V.Vector{1.0, 0.0, 0.0}), V.norm(across))
  +ds = Q.axis_angle(axis, (corner(a, b, len(V.sub(ankle, hip))) - corner(a, b, d) : F32))
  +ankle2 = V.add(knee, Q.rotate(ds, V.sub(ankle, knee)))
  +dt = from_to(V.sub(ankle2, hip), V.sub(target, hip))
  Bent{Q.normalize(Q.mul(dt, gu)), Q.normalize(Q.mul(dt, Q.mul(ds, gl)))}

def Ik.set(+s: Sk.Skeleton, +p: P.Pose, +upper: U32, +lower: U32, x: Bent) -> P.Pose:
  Bent{+gu, +gl} = x
  +gparent = model_rotation(s, p, Sk.parent_of(s, upper))
  +p1 = P.set(p, upper, Tr.with_rotation(P.local_at(p, upper), Q.normalize(Q.mul(Q.conj(gparent), gu))))
  P.set(p1, lower, Tr.with_rotation(P.local_at(p1, lower), Q.normalize(Q.mul(Q.conj(gu), gl))))

# Two-bone IK: bones `upper` and `lower` (its child), so that the head of
# `end` (the lower bone's child) reaches `target` (character's space).
def two_bone(+s: Sk.Skeleton, +p: P.Pose, +upper: U32, +lower: U32, +end: U32, +target: V.Vector) -> P.Pose:
  +ms = P.model(s, p)
  Ik.set(s, p, upper, lower, bend(head_of(ms, upper), head_of(ms, lower), head_of(ms, end), model_rotation(s, p, upper), model_rotation(s, p, lower), target))
