# Numerical tests of Engine/Source/Runtime/Animation/feet.bend: the standard character's feet and hips on flat ground and
# on the hills of a Landscape, standing and walking.
#
# Limits now:
# - How the walk looks on a slope is judged by eye. Checked: where the ankles, toes and hips are.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Source/Runtime/Animation/feet.bend as Feet
import ../../Engine/Source/Runtime/Animation/locomotion.bend as Loco
import ../../Engine/Source/Runtime/Animation/pose.bend as P
import ../../Engine/Source/Runtime/Animation/skeleton.bend as Sk
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Engine/Scene/spatial.bend as Sp
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Content/Mannequin/scene.bend as Mannequin

type Check is Data:
  Check{name: String, ok: Bool}

def within(+a: F32, +b: F32, +gap: F32) -> Bool:
  F32.is_le(F32.abs((a - b : F32)), gap)

# Hills 20 m high and 96 m wide, steeper than a new Landscape's.
def hills() -> Hi.Ground:
  Hi.Ground.Hills{Hi.area(Pl.origin(), Ls.Landscape{256.0, 20.0, 96.0, False{}})}

def height(+x: F32, +z: F32) -> F32:
  Hi.at(hills(), Pl.at(V.Vector{x, 0.0, z}))

# Where the character stands: on the hills at (x, z), `over` meters above them, facing `turn`.
def stood(+x: F32, +z: F32, +over: F32, +turn: F32) -> Sp.Pose:
  +p : V.Vector = V.Vector{x, (height(x, z) + over : F32), z}
  Sp.root(Pl.at(p), Tr.with_rotation(Tr.at(p), Loco.facing(turn)))

# Lying on its side.
def tipped() -> Q.Quat:
  Q.axis_angle(V.Vector{0.0, 0.0, 1.0}, 1.5707964)

def figure(+base: Fig.Figure, +speed: F32, +time: F32) -> Fig.Figure:
  Fig.set_param(Fig.set_param(base, "speed", speed), "time", time)

# A bone in a pose, from the character's origin.
def bone(+f: Fig.Figure, +p: P.Pose, +slot: String) -> V.Vector:
  P.head(P.m4_at(P.model(Fig.skeleton(f), p), Sk.find_slot(Fig.skeleton(f), slot)))

# How high a bone is over the ground under it.
def over(+f: Fig.Figure, +at: Sp.Pose, +slot: String) -> F32:
  +b = bone(f, Fig.pose_on(f, Feet.floor(hills(), at)), slot)
  +w = Sp.vector(Sp.basis(at), b)
  +o = Pl.local(Sp.position(at))
  (V.y(o) + V.y(w) - height((V.x(o) + V.x(w) : F32), (V.z(o) + V.z(w) : F32)) : F32)

# And over its own flat floor.
def flat(+f: Fig.Figure, +slot: String) -> F32:
  V.y(bone(f, Fig.pose(f), slot))

# In n moments of the walk, walking on from (x, z): are the toes as high over the hills as over a
# flat floor, within `gap`, and never in the ground?
def toes_follow(n: Nat, +base: Fig.Figure, +x: F32, +z: F32, +time: F32, +gap: F32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      +f = figure(base, 1.3, time)
      +at = stood(x, z, 0.0, 0.0)
      +l = over(f, at, "toes.L")
      +r = over(f, at, "toes.R")
      ((within(l, flat(f, "toes.L"), gap) && within(r, flat(f, "toes.R"), gap) && F32.is_gt(F32.min(l, r), 0.0))
        && toes_follow(m, base, x, (z + 0.13 : F32), (time + 0.1 : F32), gap))

# How far the hills bring the hips down, at (30, z).
def drop(+base: Fig.Figure, +z: F32, +time: F32) -> F32:
  +f = figure(base, 1.3, time)
  (V.y(bone(f, Fig.pose_on(f, Feet.floor(hills(), stood(30.0, z, 0.0, 0.0))), "hips")) - V.y(bone(f, Fig.pose(f), "hips")) : F32)

# Do the hips stay as low for all the walk's moments in one place?
def steady(n: Nat, +base: Fig.Figure, +want: F32, +time: F32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      (within(drop(base, 36.0, time), want, 0.0005) && steady(m, base, want, (time + 0.083 : F32)))

def same(+a: V.Vector, +b: V.Vector) -> Bool:
  F32.is_lt(V.dist(a, b), 0.0001)

def checks() -> List<&2, Check>:
  +base = Mannequin.figure()
  +still = figure(base, 0.0, 0.0)
  +step = figure(base, 1.3, 0.25)
  +slope = stood(40.0, 40.0, 0.0, 0.6)
  +air = Feet.floor(hills(), stood(40.0, 40.0, 1.0, 0.0))
  +turned = Feet.floor(hills(), Sp.root(Pl.at(V.Vector{40.0, height(40.0, 40.0), 40.0}), Tr.with_rotation(Tr.identity(), tipped())))
  [Check{"on flat ground a foot the walk puts under the floor is lifted onto it", (within(flat(step, "foot.L"), 0.154, 0.001) && within(flat(step, "toes.L"), 0.084, 0.02))},
   Check{"standing on flat ground nothing moves", same(bone(still, Fig.pose(still), "hips"), P.head(P.m4_at(Fig.rest_model(still), Sk.find_slot(Fig.skeleton(still), "hips"))))},
   Check{"standing on a slope both feet are on the ground", (within(over(still, slope, "toes.L"), flat(still, "toes.L"), 0.02) && within(over(still, slope, "toes.R"), flat(still, "toes.R"), 0.02)
     && within(over(still, slope, "foot.L"), 0.16, 0.025) && within(over(still, slope, "foot.R"), 0.16, 0.025))},
   Check{"walking over the hills the toes follow them and are never in the ground", toes_follow(40n, base, 30.0, 30.0, 0.0, 0.03)},
   Check{"on a slope the hips come down, and less than 15 cm", (F32.is_lt(drop(base, 36.0, 0.0), (0.0 - 0.005 : F32)) && F32.is_gt(drop(base, 36.0, 0.0), (0.0 - 0.15 : F32)))},
   Check{"they do not go up and down with each step", steady(12n, base, drop(base, 36.0, 0.0), 0.0)},
   Check{"a body in the air or on a box over the hills has its feet as on a flat floor", same(bone(step, Fig.pose_on(step, air), "foot.L"), bone(step, Fig.pose(step), "foot.L"))},
   Check{"so does one that is turned over", same(bone(step, Fig.pose_on(step, turned), "foot.L"), bone(step, Fig.pose(step), "foot.L"))}]
