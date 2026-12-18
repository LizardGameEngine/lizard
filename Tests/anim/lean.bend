# Numerical tests of Engine/Source/Runtime/Animation/lean.bend: the standard character's trunk on flat ground and on the
# hills of a Landscape.
#
# Limits now:
# - How it looks is judged by eye. Checked: the angles of the trunk, the head and the arms.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Source/Runtime/Animation/feet.bend as Feet
import ../../Engine/Source/Runtime/Animation/lean.bend as Lean
import ../../Engine/Source/Runtime/Animation/pose.bend as P
import ../../Engine/Source/Runtime/Animation/skeleton.bend as Sk
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Engine/Scene/spatial.bend as Sp
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Content/Mannequin/scene.bend as Mannequin
import ../../Projects/character/arm.bend as Arm

type Check is Data:
  Check{name: String, ok: Bool}

def within(+a: F32, +b: F32, +gap: F32) -> Bool:
  F32.is_le(F32.abs((a - b : F32)), gap)

def neg(+x: F32) -> F32:
  (0.0 - x : F32)

# Hills 20 m high and 96 m wide. From (48, -18) toward -X they rise 9 degrees, from (-84, -66)
# toward X about 20.
def hills() -> Hi.Ground:
  Hi.Ground.Hills{Hi.area(Pl.origin(), Ls.Landscape{256.0, 20.0, 96.0, False{}})}

# The floor at (x, z), `over` meters above the hills, for a character that faces `turn`.
def floor(+x: F32, +z: F32, +over: F32, +turn: F32) -> Feet.Floor:
  +p : V.Vector = V.Vector{x, (Hi.at(hills(), Pl.at(V.Vector{x, 0.0, z})) + over : F32), z}
  Feet.floor(hills(), Sp.root(Pl.at(p), Tr.with_rotation(Tr.at(p), Q.axis_angle(V.Vector{0.0, 1.0, 0.0}, turn))))

def figure(+base: Fig.Figure, +speed: F32, +time: F32) -> Fig.Figure:
  Fig.set_param(Fig.set_param(base, "speed", speed), "time", time)

def bone(+f: Fig.Figure, +at: Feet.Floor, +slot: String) -> V.Matrix:
  P.m4_at(P.model(Fig.skeleton(f), Fig.pose_on(f, at)), Sk.find_slot(Fig.skeleton(f), slot))

# How far ahead of the vertical the line from `low` up to `top` is, in degrees.
def line(+low: V.Vector, +top: V.Vector) -> F32:
  Q.to_deg(F32.atan(((V.z(top) - V.z(low)) / (V.y(top) - V.y(low)) : F32)))

# The line that was measured: from the hip joints to the neck.
def trunk(+f: Fig.Figure, +at: Feet.Floor) -> F32:
  line(V.scale(V.add(P.head(bone(f, at, "upper_leg.L")), P.head(bone(f, at, "upper_leg.R"))), 0.5), P.head(bone(f, at, "neck")))

# How much more it leans than standing.
def more(+base: Fig.Figure, +at: Feet.Floor, +time: F32) -> F32:
  (trunk(figure(base, 1.3, time), at) - trunk(figure(base, 0.0, 0.0), Feet.level()) : F32)

# How the head points: its own Y, ahead of the vertical.
def eyes(+f: Fig.Figure, +at: Feet.Floor) -> F32:
  +m = bone(f, at, "head")
  line(P.head(m), P.at_point(m, 0.0, 1.0, 0.0))

# How far ahead of its shoulder an upper arm's end is.
def arm(+f: Fig.Figure, +at: Feet.Floor) -> F32:
  (V.z(P.head(bone(f, at, "lower_arm.L"))) - V.z(P.head(bone(f, at, "upper_arm.L"))) : F32)

def checks() -> List<&2, Check>:
  +base = Mannequin.figure()
  +step = figure(base, 1.3, 0.25)
  +still = figure(base, 0.0, 0.0)
  +flat = Feet.level()
  +up = floor(46.0, neg(18.0), 0.0, neg(1.5707964))
  +down = floor(42.0, neg(18.0), 0.0, 1.5707964)
  +steep = floor(neg(80.0), neg(66.0), 0.0, 1.5707964)
  [Check{"the lean is within 1.2 degrees of what was measured from -9 to 9 degrees",
     (within(Lean.trunk(neg(9.0)), neg(0.4), 1.2) && within(Lean.trunk(neg(6.0)), neg(1.1), 1.2) && within(Lean.trunk(neg(3.0)), 0.2, 1.2) && within(Lean.trunk(0.0), 3.4, 1.2)
       && within(Lean.trunk(3.0), 6.7, 1.2) && within(Lean.trunk(6.0), 8.2, 1.2) && within(Lean.trunk(9.0), 10.8, 1.2))},
   Check{"it never passes its ceiling nor goes behind the vertical", (within(Lean.trunk(44.0), 20.0, 0.001) && within(Lean.trunk(neg(44.0)), 0.0, 0.001))},
   Check{"walking on flat ground the line from the hips to the neck leans by it", (within(more(base, flat, 0.0), 3.4, 0.3) && within(more(base, flat, 0.5), 3.4, 0.3))},
   Check{"up a slope of 9 degrees too", within(more(base, up, 0.0), 10.6, 1.5)},
   Check{"down the same slope it is upright", within(more(base, down, 0.0), 0.0, 1.5)},
   Check{"up a steep one it leans more", (F32.is_gt(more(base, steep, 0.0), 15.0) && F32.is_lt(more(base, steep, 0.0), 20.5))},
   Check{"the head does not nod with the slope", (within(eyes(step, up), eyes(step, flat), 0.5) && within(eyes(step, steep), eyes(step, flat), 0.5))},
   Check{"the arms hang as on flat ground", (within(arm(step, up), arm(step, flat), 0.005) && within(arm(step, steep), arm(step, flat), 0.005))},
   Check{"standing on a slope it does not lean", within(trunk(still, steep), trunk(still, flat), 0.01)},
   Check{"on a box over the slope it walks as on flat ground", within(trunk(step, floor(neg(80.0), neg(66.0), 1.0, 1.5707964)), trunk(step, flat), 0.01)},
   Check{"a skeleton without a spine has nothing to lean", U32.is_eq(U32.from_nat(List.length(&2, Lean.Turn, Lean.turns(Arm.skeleton(), P.model(Arm.skeleton(), P.rest(Arm.skeleton()))))), 0)}]
