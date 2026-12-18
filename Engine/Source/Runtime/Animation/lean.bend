# Lean: a walking character's trunk on a slope.
#
# People walk with the trunk a little ahead of the vertical, bend it more uphill, and straighten it
# downhill. A clip is made for flat ground, so this is added to it, as an additive pose is: the hips
# take half of the turn, the bones of the back share the other half, and what must not turn with them
# is turned back:
#
#   the legs      back by the hips' share: Engine/Source/Runtime/Animation/feet.bend puts the feet on the ground after this;
#   the neck and  back by all of it, half each: the eyes stay on the way ahead;
#   the head
#   the arms      back by all of it: they hang from the shoulders and swing around the vertical.
#
# How much is from a measurement (Dewolf and others, 2018: people at 1.39 m/s on slopes of 9 degrees
# down to 9 up), where the mean lean is close to a straight line that stops at the vertical:
#
#   slope, in degrees     -9     -6     -3      0      3      6      9
#   measured            -0.4   -1.1    0.2    3.4    6.7    8.2   10.8
#   here                 0.0    0.0    1.0    3.4    5.8    8.2   10.6
#
# The thighs need nothing: a foot that lands higher or lower already swings them as far as people's
# (Engine/Docs/references/feet.md has the numbers).
#
# It is the line from the hip joints to the neck that was measured and that turns by this.
#
# The slope is the mean one between a step behind the body and a step ahead of it, so a bump shorter
# than a step does not nod the trunk, and where the ground changes the trunk takes a step's time to
# follow. It is a function of the place alone: nothing is remembered between frames.
#
# References: Engine/Docs/references/feet.md.
#
# Limits now:
# - The half of the hips is judged by eye: less of it and the back is hunched.
# - Over 9 degrees nothing was measured: the same line goes on to a ceiling (most()).
# - Only the walk leans. Standing and a clip shown alone do not, and on a box or in the air the walk
#   leans as on flat ground.
# - Speed does not change it: the walk has one speed. People lean more the faster they go.
# - A slope across the way does not tilt the body to the side.
# - The walk is as fast uphill and downhill as on flat ground.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ./skeleton.bend as Sk
import ./pose.bend as P
import ./clip.bend as C
import ./feet.bend as Feet

# ---------- How much ----------

# In degrees: the lean on flat ground, what a degree of slope adds, and the most it gets to, which is
# the most that was measured (19.5, walking fast up 9 degrees).
def level() -> F32: 3.4
def each() -> F32: 0.8
def most() -> F32: 20.0

# How much of the lean is in the hips; the back has the rest.
def hips() -> F32: 0.5

# The trunk's lean ahead, in degrees, on a slope in degrees (uphill is more than 0).
def trunk(+slope: F32) -> F32:
  F32.clamp((level() + each() * slope : F32), 0.0, most())

# ---------- Which bones ----------

# A bone that turns: its character's X axis as its parent has it, and how much of the lean it takes.
type Turn is Data:
  Turn{bone: U32, axis: V.Vector, share: F32}

def Lean.turn_if(has: Bool, +s: Sk.Skeleton, +bone: U32, +share: F32) -> List<&2, Turn>:
  match has:
    case True{}:
      [Turn{bone, Q.rotate(Q.conj(P.rest_rotation(s, Sk.parent_of(s, bone))), V.Vector{1.0, 0.0, 0.0}), share}]
    case False{}:
      Nil{}

def Lean.turns(slots: List<&2, String>, +s: Sk.Skeleton, +share: F32) -> List<&2, Turn>:
  match slots:
    case Nil{}:
      Nil{}
    case +slot <> t:
      +bone = Sk.find_slot(s, slot)
      List.append(&2, Turn, Lean.turn_if(U32.is_lt(bone, Sk.count(s)), s, bone, share), Lean.turns(t, s, share))

# How many of these slots the skeleton has.
def Lean.count(slots: List<&2, String>, +s: Sk.Skeleton) -> F32:
  match slots:
    case Nil{}:
      0.0
    case slot <> t:
      (Bool.pick(F32, Feet.found(s, slot), 1.0, 0.0) + Lean.count(t, s) : F32)

# `whole` shared equally by the slots the skeleton has.
def Lean.shared(+slots: List<&2, String>, +s: Sk.Skeleton, +whole: F32) -> List<&2, Turn>:
  Lean.turns(slots, s, (whole / F32.max(Lean.count(slots, s), 1.0) : F32))

def Lean.back() -> List<&2, String>:
  ["spine", "chest", "upper_chest"]

# How high a slot's bone starts, at rest.
def Lean.high(+s: Sk.Skeleton, +rest: List<&2, V.Matrix>, +slot: String) -> F32:
  V.y(P.head(P.m4_at(rest, Sk.find_slot(s, slot))))

# How much of the line from the hip joints (`low`) to the neck (`top`) is over the back's bones, for
# the mean one of them.
def Lean.over(slots: List<&2, String>, +s: Sk.Skeleton, +rest: List<&2, V.Matrix>, +top: F32, +low: F32) -> F32:
  match slots:
    case Nil{}:
      0.0
    case +slot <> t:
      (Bool.pick(F32, Feet.found(s, slot), ((top - Lean.high(s, rest, slot)) / F32.max((top - low : F32), 0.01) : F32), 0.0) + Lean.over(t, s, rest, top, low) : F32)

# What was measured is how the line from the hip joints to the neck turns. The hips turn all of it, a
# bone higher up only the part over itself, so a degree of that line is a little more than a degree of
# the chest: by this much.
def Lean.gain(+s: Sk.Skeleton, +rest: List<&2, V.Matrix>) -> F32:
  (1.0 / (hips() + (1.0 - hips()) * Lean.over(Lean.back(), s, rest, Lean.high(s, rest, "neck"), Lean.high(s, rest, "upper_leg.L")) / F32.max(Lean.count(Lean.back(), s), 1.0)) : F32)

def Lean.all(+s: Sk.Skeleton, +g: F32) -> List<&2, Turn>:
  List.append(&2, Turn, Lean.turns(["hips"], s, (g * hips() : F32)),
  List.append(&2, Turn, Lean.shared(Lean.back(), s, (g * (1.0 - hips()) : F32)),
  List.append(&2, Turn, Lean.turns(["upper_leg.L", "upper_leg.R"], s, (0.0 - g * hips() : F32)),
  List.append(&2, Turn, Lean.shared(["neck", "head"], s, (0.0 - g : F32)), Lean.turns(["upper_arm.L", "upper_arm.R"], s, (0.0 - g : F32))))))

def Lean.turns_if(has: Bool, +s: Sk.Skeleton, +rest: List<&2, V.Matrix>) -> List<&2, Turn>:
  match has:
    case True{}:
      Lean.all(s, Lean.gain(s, rest))
    case False{}:
      Nil{}

def Lean.bone(t: Turn) -> U32:
  Turn{b, _, _} = t
  b

def Lean.before(a: Turn, b: Turn) -> Bool:
  U32.is_le(Lean.bone(a), Lean.bone(b))

# The bones of a skeleton that lean, in its order, once for a skeleton. `rest` is its rest model pose. One without
# hips, a back bone, a neck or legs does not lean.
def turns(+s: Sk.Skeleton, +rest: List<&2, V.Matrix>) -> List<&2, Turn>:
  List.sort(~Turn, ~Lean.before, Lean.turns_if((Feet.found(s, "hips") && Feet.found(s, "neck") && Feet.found(s, "upper_leg.L") && F32.is_gt(Lean.count(Lean.back(), s), 0.0)), s, rest))

# ---------- The pose ----------

def Lean.bones(ts: List<&2, Turn>) -> List<&2, U32>:
  match ts:
    case Nil{}:
      Nil{}
    case h <> t:
      Lean.bone(h) <> Lean.bones(t)

# `now` is how each of them is turned.
def Lean.bent(ts: List<&2, Turn>, now: List<&2, Q.Quat>, +by: F32) -> List<&2, P.Turned>:
  match ts:
    case Nil{}:
      Nil{}
    case Con{Turn{i, axis, share}, t}:
      match now:
        case Nil{}:
          Nil{}
        case own <> more:
          P.Turned{i, Q.normalize(Q.mul(Q.axis_angle(axis, (share * by : F32)), own))} <> Lean.bent(t, more, by)

# Every bone turned by its share of `by`, in radians. The bones are in the skeleton's order (turns).
def bend(+ts: List<&2, Turn>, +p: P.Pose, +by: F32) -> P.Pose:
  P.turn_all(p, Lean.bent(ts, P.rotations(p, Lean.bones(ts)), by))

def Lean.walked(walks: Bool, +p: P.Pose, +ts: List<&2, Turn>, +x: Feet.Legs, +f: Feet.Floor, +step: F32, +walking: F32) -> P.Pose:
  match walks:
    case False{}:
      p
    case True{}:
      bend(ts, p, Q.to_radians((walking * trunk(Q.to_deg(F32.atan(Feet.ahead(x, f, step)))) : F32)))

# How long a step of a walk is: two of them in a turn of the clip.
def step(+walk: C.Clip) -> F32:
  F32.max((C.speed(walk) * C.seconds(walk) / 2.0 : F32), 0.01)

# The pose with its trunk as the slope asks. `walking` is how much of the walk is in the pose, 0 to 1.
def lean(+p: P.Pose, +ts: List<&2, Turn>, +x: Feet.Legs, +f: Feet.Floor, +step: F32, +walking: F32) -> P.Pose:
  Lean.walked(F32.is_gt(walking, 0.0), p, ts, x, f, step, walking)
