# Helpers: the rules that move Twist and Support bones.
#
# Clips animate Deform bones only. After the clip (and the blend), every
# helper bone takes part of a Deform bone's motion, by its rule:
#
#   Rule{bone, driver, part, amount}
#     part Roll   the driver's turn around its own length (its local Y),
#                 as forearm and thigh twist bones need
#     part Full   the driver's whole turn, as joint supports need (an
#                 elbow or knee bone that turns half as much as the joint)
#     part Hold   nothing: the bone stays at rest relative to its parent
#   amount        how much of it: 0.5 is half, -0.5 is half the other way
#
# The driver's motion is measured from its rest pose, carried from the
# driver's frame into the helper's (both at rest), scaled by `amount`, and
# applied on top of the helper's rest. This is stage 4 of Gregory's
# pipeline ("post-processing"), what Unity's Twist Correction constraint
# does, and what the game the mannequin's rig comes from computed at runtime for
# its " spo" bones (the file carries no rules, so these are ours).
#
# The law that comes with it: every Twist and Support bone has exactly one
# rule, so no helper is ever forgotten (helpers_cover in this file).
#
# Limits now:
# - The amounts are set by eye, not measured on the mesh.
# - A Full rule scales the joint's turn as one rotation; joints that bend
#   and twist at once (a shoulder) may need a rule per axis.
# - Rules run in list order, last in the pose (after the clip, the blend,
#   the grip and the IK), and read Deform bones only, so a helper cannot
#   drive another helper.

import Base
import ../core/vector.bend as V
import ../core/quat.bend as Q
import ../core/transform.bend as Tr
import ./skeleton.bend as Sk
import ./pose.bend as P

type Part is Data:
  Roll{}
  Full{}
  Hold{}

type Rule is Data:
  Rule{bone: U32, driver: U32, part: Part, amount: F32}

# A rule made ready for a skeleton: the rest rotations it needs, computed
# once (the helper's local rest, the driver's local rest, and `frame`: from
# the driver's rest frame to the helper's parent's rest frame), and the
# driver's place among the drivers.
type Prepared is Data:
  Prepared{bone: U32, seat: U32, part: Part, amount: F32, rest: Q.Quat, driver_rest: Q.Quat, frame: Q.Quat}

# The rules of a skeleton made ready, and the bones that drive them, each once. Both are in the
# skeleton's order, so a pose is walked once to read the drivers and once to turn the helpers.
type Rules is Data:
  Rules{drivers: List<&2, U32>, rules: List<&2, Prepared>}

def rule_bone(r: Rule) -> U32:
  Rule{b, _, _, _} = r
  b

def local_rest(+s: Sk.Skeleton, +i: U32) -> Q.Quat:
  Tr.rotation(Sk.rest(Sk.at(s, i)))

def Helpers.driver(r: Rule) -> U32:
  Rule{_, d, _, _} = r
  d

def Helpers.drivers_go(rs: List<&2, Rule>) -> List<&2, U32>:
  match rs:
    case Nil{}:
      Nil{}
    case h <> t:
      Helpers.driver(h) <> Helpers.drivers_go(t)

def Helpers.below(a: U32, b: U32) -> Bool:
  U32.is_le(a, b)

def Helpers.add(+h: U32, rest: List<&2, U32>) -> List<&2, U32>:
  match rest:
    case Nil{}:
      [h]
    case +g <> +t:
      Bool.pick(List<&2, U32>, U32.is_eq(h, g), g <> t, h <> g <> t)

# A sorted list with what repeats left out.
def Helpers.once(xs: List<&2, U32>) -> List<&2, U32>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Helpers.add(h, Helpers.once(t))

def Helpers.drivers(rs: List<&2, Rule>) -> List<&2, U32>:
  Helpers.once(List.sort(~U32, ~Helpers.below, Helpers.drivers_go(rs)))

# The place of a driver in the list of them.
def Helpers.seat(xs: List<&2, U32>, +want: U32) -> U32:
  match xs:
    case Nil{}:
      0
    case h <> t:
      Bool.pick(U32, U32.is_eq(h, want), 0, (1 + Helpers.seat(t, want) : U32))

def prepare_one(+s: Sk.Skeleton, +ds: List<&2, U32>, r: Rule) -> Prepared:
  Rule{+b, +d, p, +a} = r
  +gp = P.rest_rotation(s, Sk.parent_of(s, b))
  +gd = P.rest_rotation(s, d)
  Prepared{b, Helpers.seat(ds, d), p, a, local_rest(s, b), local_rest(s, d), Q.mul(Q.conj(gp), gd)}

def Helpers.prepared(+s: Sk.Skeleton, +ds: List<&2, U32>, rs: List<&2, Rule>) -> List<&2, Prepared>:
  match rs:
    case Nil{}:
      Nil{}
    case h <> t:
      prepare_one(s, ds, h) <> Helpers.prepared(s, ds, t)

def ready_bone(r: Prepared) -> U32:
  Prepared{b, _, _, _, _, _, _} = r
  b

def Helpers.before(a: Prepared, b: Prepared) -> Bool:
  U32.is_le(ready_bone(a), ready_bone(b))

def prepare(+s: Sk.Skeleton, +rs: List<&2, Rule>) -> Rules:
  +ds = Helpers.drivers(rs)
  Rules{ds, List.sort(~Prepared, ~Helpers.before, Helpers.prepared(s, ds, rs))}

# Turning
# =======

# The turn around the local Y axis inside a rotation (swing-twist).
def twist_y(q: Q.Quat) -> Q.Quat:
  Q.Quat{_, y, _, w} = q
  Q.normalize(Q.Quat{0.0, y, 0.0, w})

def pick_q(c: Bool, a: Q.Quat, b: Q.Quat) -> Q.Quat:
  match c:
    case True{}:
      a
    case False{}:
      b

# A rotation scaled: the same axis, `k` times the angle.
def times_far(+q: Q.Quat, +k: F32) -> Q.Quat:
  +c = Q.near(Q.identity(), q)
  +angle = (2.0 * F32.acos(F32.clamp(Q.w_part(c), (0.0 - 1.0 : F32), 1.0)) : F32)
  Q.axis_angle(Q.axis_part(c), (angle * k : F32))

def times(+q: Q.Quat, +k: F32) -> Q.Quat:
  pick_q(F32.is_gt(F32.abs(Q.w_part(q)), 0.99999), Q.identity(), times_far(q, k))

def chosen(p: Part, +delta: Q.Quat) -> Q.Quat:
  match p:
    case Roll{}:
      twist_y(delta)
    case Full{}:
      delta
    case Hold{}:
      Q.identity()

# The helper's local rotation, given its driver's local rotation now.
def turn(r: Prepared, +driver_now: Q.Quat) -> Q.Quat:
  Prepared{_, _, p, +a, +rest, +drest, +frame} = r
  +part = times(chosen(p, Q.mul(Q.conj(drest), driver_now)), a)
  Q.normalize(Q.mul(Q.mul(frame, Q.mul(part, Q.conj(frame))), rest))

def Helpers.seat_of(r: Prepared) -> U32:
  Prepared{_, d, _, _, _, _, _} = r
  d

def Helpers.at(qs: List<&2, Q.Quat>, +k: U32) -> Q.Quat:
  match qs:
    case Nil{}:
      Q.identity()
    case h <> t:
      match k:
        case 0:
          h
        case _:
          Helpers.at(t, (k - 1 : U32))

# `now` is how the drivers are turned.
def Helpers.turns(rs: List<&2, Prepared>, +now: List<&2, Q.Quat>) -> List<&2, P.Turned>:
  match rs:
    case Nil{}:
      Nil{}
    case +h <> t:
      P.Turned{ready_bone(h), turn(h, Helpers.at(now, Helpers.seat_of(h)))} <> Helpers.turns(t, now)

# The pose after every helper took its part. They all read the pose as it came: no helper drives
# another.
def apply(r: Rules, +p: P.Pose) -> P.Pose:
  Rules{ds, rs} = r
  P.turn_all(p, Helpers.turns(rs, P.rotations(p, ds)))

# The law's check
# ===============

def pick_u32(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def rules_for(rs: List<&2, Rule>, +i: U32) -> U32:
  match rs:
    case Nil{}:
      0
    case +h <> t:
      (pick_u32(U32.is_eq(rule_bone(h), i), 1, 0) + rules_for(t, i) : U32)

def is_helper(r: Sk.Role) -> Bool:
  match r:
    case Sk.Twist{}:
      True{}
    case Sk.Support{}:
      True{}
    case _:
      False{}

# Bone i has one rule when it is a helper, none otherwise.
def covered_one(+b: Sk.Bone, +rs: List<&2, Rule>, +i: U32) -> Bool:
  U32.is_eq(rules_for(rs, i), pick_u32(is_helper(Sk.role(b)), 1, 0))

def covers_go(bs: List<&2, Sk.Bone>, +rs: List<&2, Rule>, +i: U32) -> Bool:
  match bs:
    case Nil{}:
      True{}
    case +h <> t:
      (covered_one(h, rs, i) && covers_go(t, rs, (i + 1 : U32)))

# Every Twist and Support bone has exactly one rule, and no other bone has any.
def helpers_cover(+s: Sk.Skeleton, +rs: List<&2, Rule>) -> Bool:
  covers_go(Sk.bones(s), rs, 0)
