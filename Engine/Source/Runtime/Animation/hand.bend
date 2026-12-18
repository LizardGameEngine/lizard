# Hand: the fingers close by one number, grip (0 open, 1 a fist).
#
# Clips leave the fingers alone (the code-made walk animates none), so a
# hand pose goes on top of whatever the body does: each finger segment
# turns toward the palm by its share of the grip, the base joints less, the
# middle ones most, the thumb about half. Turns are given in the
# character's own axes at rest (Engine/Source/Runtime/Animation/pose.bend's turned), where the arms
# are out to the sides (the T-pose) and the palms face down: a finger
# closes by turning around the forward axis (Z), down for the left hand
# and down for the right (the opposite sign).
#
# This is the "fingers from day one" part of the rig standard: every
# character that follows it closes its hands the same way.
#
# Limits now:
# - One grip for both hands, and every finger closes together (no
#   pointing, no holding a cup): those are hand poses still to come.
# - The thumb closes across the palm by a fixed turn; it does not oppose
#   the fingers.
# - Assumes a T-pose rest with palms down, as the mannequin has.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ./skeleton.bend as Sk
import ./pose.bend as P

def pick_f(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

def side_sign(+side: String) -> F32:
  pick_f(String.eq(side, "L"), (0.0 - 1.0 : F32), 1.0)

# How far each segment turns with a full grip, in radians.
def share(+segment: U32) -> F32:
  match segment:
    case 1:
      1.1
    case 2:
      1.4
    case _:
      1.0

# A finger's segment made ready for a skeleton, worked out once: its bone, its rotation at rest, the
# axis it closes around as the bone itself sees it, and how far it turns with a full grip. Looking
# the 28 of them up by name in every frame was most of what a character cost.
type Curl is Data:
  Curl{bone: U32, rest: Q.Quat, axis: V.Vector, angle: F32}

def Hand.curl_if(found: Bool, +s: Sk.Skeleton, +i: U32, +axis: V.Vector, +angle: F32) -> List<&2, Curl>:
  match found:
    case True{}:
      [Curl{i, Tr.rotation(Sk.rest(Sk.at(s, i))), Q.rotate(Q.conj(P.rest_rotation(s, i)), axis), angle}]
    case False{}:
      Nil{}

def Hand.curl(+s: Sk.Skeleton, +slot: String, +angle: F32, +axis: V.Vector) -> List<&2, Curl>:
  +i = Sk.find_slot(s, slot)
  Hand.curl_if(U32.is_lt(i, Sk.count(s)), s, i, axis, angle)

def forward_axis() -> V.Vector: V.Vector{0.0, 0.0, 1.0}

def up_axis() -> V.Vector: V.Vector{0.0, 1.0, 0.0}

def slot(+finger: String, +segment: U32, +side: String) -> String:
  String.concat([finger, "_", U32.show(segment), ".", side])

def Hand.segment(+s: Sk.Skeleton, +name: String, +n: U32, +side: String) -> List<&2, Curl>:
  Hand.curl(s, slot(name, n, side), (side_sign(side) * share(n) : F32), forward_axis())

# One finger's three segments.
def Hand.finger(+s: Sk.Skeleton, +side: String, +name: String) -> List<&2, Curl>:
  List.concat(&2, Curl, [Hand.segment(s, name, 1, side), Hand.segment(s, name, 2, side), Hand.segment(s, name, 3, side)])

def Hand.thumb(+s: Sk.Skeleton, +side: String) -> List<&2, Curl>:
  +k = (side_sign(side) * 0.6 : F32)
  List.append(&2, Curl, Hand.curl(s, slot("thumb", 2, side), k, up_axis()), Hand.curl(s, slot("thumb", 3, side), k, up_axis()))

def Hand.side(+s: Sk.Skeleton, +side: String) -> List<&2, Curl>:
  List.concat(&2, Curl, [Hand.finger(s, side, "index"), Hand.finger(s, side, "middle"), Hand.finger(s, side, "ring"), Hand.finger(s, side, "little"), Hand.thumb(s, side)])

def Hand.bone(c: Curl) -> U32:
  Curl{b, _, _, _} = c
  b

def Hand.before(a: Curl, b: Curl) -> Bool:
  U32.is_le(Hand.bone(a), Hand.bone(b))

# The fingers of a skeleton, once for a skeleton, in its order (P.turn_all walks the pose once).
def curls(+s: Sk.Skeleton) -> List<&2, Curl>:
  List.sort(~Curl, ~Hand.before, List.append(&2, Curl, Hand.side(s, "L"), Hand.side(s, "R")))

def Hand.turns(cs: List<&2, Curl>, +g: F32) -> List<&2, P.Turned>:
  match cs:
    case Nil{}:
      Nil{}
    case Con{Curl{i, rest, axis, angle}, t}:
      P.Turned{i, Q.normalize(Q.mul(rest, Q.axis_angle(axis, (angle * g : F32))))} <> Hand.turns(t, g)

# Both hands closed by `g` (clamped to 0..1).
def grip(cs: List<&2, Curl>, p: P.Pose, +g: F32) -> P.Pose:
  P.turn_all(p, Hand.turns(cs, F32.clamp(g, 0.0, 1.0)))
