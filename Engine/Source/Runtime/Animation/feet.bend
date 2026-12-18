# Feet: a character's feet on the ground it stands on.
#
# A clip is made on a flat floor. Where the ground goes up or down, each foot takes its own height
# and tilts with the ground, the hips come down so both legs reach, and the knees bend for the rest.
# In this order, as ozz-animation's foot IK sample does it:
#
#   1. under each ankle: how high the ground is, and how it slopes;
#   2. the place of the ankle: as high over that ground as the clip has it over the floor;
#   3. a leg that cannot reach its place, behind a body that walks, first lifts its heel, with the
#      toes still on the ground; then the hips come down for what is left (Unreal's Foot Placement
#      has both, and a number between them: its heel lift ratio);
#   4. each leg bends to its place (Engine/Source/Runtime/Animation/ik.bend);
#   5. each foot turns with the ground's slope, keeping what the clip does with it.
#
# On flat ground nothing moves but a foot the clip puts under the floor, which is lifted onto it.
#
# The hips do not follow each step. Were they to come down for the leg behind and up again when the
# feet pass each other, they would go 10 cm up and down twice a second on a slope of 28 degrees. So
# they look at all the places the feet go in one turn of the walk (tread, worked out once for a
# skeleton) and stay as low as the farthest of them asks.
#
# All of it is a pure function of the pose and the ground: nothing is remembered from the frame
# before, so nothing has to settle, and a networked game makes the same feet from the same numbers.
#
# References: Engine/Docs/references/feet.md.
#
# Limits now:
# - Only the ground (Engine/Source/Runtime/Landscape/) is followed. On a Collider (a box, a ramp, stairs) the feet are
#   as on a flat floor at the height of the body, because at an edge they would need a memory to not
#   jump from one height to the other.
# - A foot that touches the ground is not held in place: it slides as much as the clip does.
# - The toes do not bend with the ground.
# - A character turned over (its own Y away from the World's) has its feet as on a flat floor.
# - Two legs, by their slots. Four-legged characters need their own slots first.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ../Core/place.bend as Pl
import ../Engine/Scene/spatial.bend as Sp
import ../Landscape/height.bend as Hi
import ./skeleton.bend as Sk
import ./pose.bend as P
import ./clip.bend as C
import ./ik.bend as IK

def Feet.pick(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

# ---------- The floor ----------

# What a character's feet are on, seen from it: its own flat floor, or the hills around the place
# where it stands, with its turn and its scale.
type Floor is Data:
  Floor.Level{}
  Floor.Hills{ground: Hi.Ground, at: Pl.Place, basis: V.Matrix}

def level() -> Floor:
  Floor.Level{}

def Feet.up_of(b: V.Matrix) -> V.Vector:
  V.Matrix{_, y, _, _} = b
  V.xyz(y)

def Feet.upright(+y: V.Vector) -> Bool:
  (F32.is_gt(V.y(y), 0.0) && F32.is_lt(F32.max(F32.abs(V.x(y)), F32.abs(V.z(y))), (V.y(y) * 0.001 : F32)))

def Feet.floor_if(hills: Bool, +g: Hi.Ground, +p: Sp.Pose) -> Floor:
  match hills:
    case True{}:
      Floor.Hills{g, Sp.position(p), Sp.basis(p)}
    case False{}:
      Floor.Level{}

# The floor of a character that stands as `p` in the World.
def floor(+g: Hi.Ground, +p: Sp.Pose) -> Floor:
  Feet.floor_if((Bool.not(Hi.is_flat(Hi.Under{g, Pl.origin()})) && Feet.upright(Feet.up_of(Sp.basis(p)))), g, p)

# How high the ground is at (x, z), all in the character's own meters.
def Feet.ground(f: Floor, +x: F32, +z: F32) -> F32:
  match f:
    case Floor.Level{}:
      0.0
    case Floor.Hills{g, +p, +b}:
      ((Hi.at(g, Pl.move(p, Sp.vector(b, V.Vector{x, 0.0, z}))) - V.y(Pl.local(p))) / V.y(Feet.up_of(b)) : F32)

# How much of the ground the feet take: all of it while the body stands on it, none once the body is
# an ankle's height away from it, on a box or in the air.
def Feet.hold(f: Floor, +ankle: F32) -> F32:
  match f:
    case Floor.Level{}:
      0.0
    case other:
      F32.clamp((1.0 - F32.abs(Feet.ground(other, 0.0, 0.0)) / F32.max(ankle, 0.001) : F32), 0.0, 1.0)

# The ground under a point: its height, and how much it rises in a meter along X and along Z.
type Spot is Data:
  Spot{height: F32, x: F32, z: F32}

def Feet.spot_if(held: Bool, +f: Floor, +hold: F32, +x: F32, +z: F32, +reach: F32) -> Spot:
  match held:
    case False{}:
      Spot{0.0, 0.0, 0.0}
    case True{}:
      +k = (hold / (2.0 * reach) : F32)
      Spot{(hold * Feet.ground(f, x, z) : F32),
        (k * (Feet.ground(f, (x + reach : F32), z) - Feet.ground(f, (x - reach : F32), z)) : F32),
        (k * (Feet.ground(f, x, (z + reach : F32)) - Feet.ground(f, x, (z - reach : F32))) : F32)}

# The slope is the one between points a foot's length to each side: a foot lies on what is under its
# heel and its toes, and does not jump where two triangles of the ground meet.
def Feet.spot(+f: Floor, +hold: F32, +x: F32, +z: F32, +reach: F32) -> Spot:
  Feet.spot_if(F32.is_gt(hold, 0.0), f, hold, x, z, reach)

def Feet.normal(+s: Spot) -> V.Vector:
  Spot{_, x, z} = s
  V.norm(V.Vector{(0.0 - x : F32), 1.0, (0.0 - z : F32)})

# ---------- The legs of a skeleton ----------

# A bone as it is in a pose, from the character's origin.
type Joint is Data:
  Joint{turn: Q.Quat, at: V.Vector}

def Feet.turn(+j: Joint) -> Q.Quat:
  Joint{t, _} = j
  t

def Feet.at(+j: Joint) -> V.Vector:
  Joint{_, p} = j
  p

# Bone i, whose parent is `j`.
def Feet.next(+p: P.Pose, +i: U32, +j: Joint) -> Joint:
  +own = P.local_at(p, i)
  Joint{Q.normalize(Q.mul(Feet.turn(j), Tr.rotation(own))), V.add(Feet.at(j), Q.rotate(Feet.turn(j), Tr.position(own)))}

def Feet.along(bones: List<&2, U32>, +p: P.Pose, +j: Joint) -> Joint:
  match bones:
    case Nil{}:
      j
    case +i <> t:
      Feet.along(t, p, Feet.next(p, i, j))

def Feet.origin() -> Joint:
  Joint{Q.identity(), V.Vector{0.0, 0.0, 0.0}}

# A leg's bones: the ones from the root to its hip, then its own three; how high its ankle is at
# rest, and how far the toes are from it.
type Leg is Data:
  Leg{trunk: List<&2, U32>, upper: U32, lower: U32, foot: U32, ankle: F32, toes: F32}

# A place the walk takes an ankle to: where its hip is then, the ankle, how long the leg may be, and
# the ankle's height at rest and how far the toes are.
type Tread is Data:
  Tread{hip: V.Vector, ankle: V.Vector, reach: F32, rest: F32, toes: F32}

# `trunk` goes from the root to the bone that carries the hips, the hips not in it.
type Legs is Data:
  Legs{trunk: List<&2, U32>, hips: U32, legs: List<&2, Leg>, tread: List<&2, Tread>}

# The bones over bone i, the root first. A parent comes before its children, so 64 steps are enough
# for any body.
def Feet.climb(n: Nat, +s: Sk.Skeleton, +i: U32, +acc: List<&2, U32>) -> List<&2, U32>:
  match n:
    case 0n:
      acc
    case 1n+m:
      +up = Sk.parent_of(s, i)
      Feet.climb(m, s, up, Bool.pick(List<&2, U32>, U32.is_eq(i, 0), acc, up <> acc))

def Feet.over(+s: Sk.Skeleton, +i: U32) -> List<&2, U32>:
  Feet.climb(64n, s, i, Nil{})

def found(+s: Sk.Skeleton, +slot: String) -> Bool:
  U32.is_lt(Sk.find_slot(s, slot), Sk.count(s))

def Feet.flat_dist(+a: V.Vector, +b: V.Vector) -> F32:
  F32.sqrt(((V.x(a) - V.x(b)) * (V.x(a) - V.x(b)) + (V.z(a) - V.z(b)) * (V.z(a) - V.z(b)) : F32))

# A foot without toes is as long as its ankle is high.
def Feet.toes(has: Bool, +rest: List<&2, V.Matrix>, +s: Sk.Skeleton, +side: String, +foot: V.Vector) -> F32:
  match has:
    case True{}:
      F32.max(Feet.flat_dist(foot, P.head(P.m4_at(rest, Sk.find_slot(s, "toes." ++ side)))), 0.01)
    case False{}:
      F32.max(V.y(foot), 0.01)

def Feet.leg_if(has: Bool, +s: Sk.Skeleton, +rest: List<&2, V.Matrix>, +side: String) -> List<&2, Leg>:
  match has:
    case False{}:
      Nil{}
    case True{}:
      +up = Sk.find_slot(s, "upper_leg." ++ side)
      +foot = Sk.find_slot(s, "foot." ++ side)
      +at = P.head(P.m4_at(rest, foot))
      [Leg{Feet.over(s, up), up, Sk.find_slot(s, "lower_leg." ++ side), foot, V.y(at), Feet.toes(found(s, "toes." ++ side), rest, s, side, at)}]

def Feet.leg(+s: Sk.Skeleton, +rest: List<&2, V.Matrix>, +side: String) -> List<&2, Leg>:
  Feet.leg_if((found(s, "hips") && found(s, "upper_leg." ++ side) && found(s, "lower_leg." ++ side) && found(s, "foot." ++ side)), s, rest, side)

def Feet.first_ankle(ls: List<&2, Leg>) -> F32:
  match ls:
    case Nil{}:
      0.0
    case Con{Leg{_, _, _, _, a, _}, _}:
      a

def Feet.first_toes(ls: List<&2, Leg>) -> F32:
  match ls:
    case Nil{}:
      0.01
    case Con{Leg{_, _, _, _, _, a}, _}:
      a

# ---------- A leg in a pose ----------

type Posed is Data:
  Posed{trunk: Joint, hip: Joint, knee: Joint, ankle: Joint}

def Feet.posed(+p: P.Pose, +l: Leg) -> Posed:
  Leg{trunk, +u, +k, +f, _, _} = l
  +t = Feet.along(trunk, p, Feet.origin())
  +hip = Feet.next(p, u, t)
  +knee = Feet.next(p, k, hip)
  Posed{t, hip, knee, Feet.next(p, f, knee)}

# How long a leg may get: nearly straight, or as straight as the clip has it. A leg that came to be
# quite straight would snap its knee (ozz-animation's soften: 0.97).
def Feet.reach(+hip: V.Vector, +knee: V.Vector, +ankle: V.Vector) -> F32:
  F32.max((0.97 * (V.dist(hip, knee) + V.dist(knee, ankle)) : F32), V.dist(hip, ankle))

def Feet.tread_of(+x: Posed, +l: Leg) -> Tread:
  Posed{_, hip, knee, ankle} = x
  Leg{_, _, _, _, rest, toes} = l
  +h = Feet.at(hip)
  +a = Feet.at(ankle)
  Tread{h, a, Feet.reach(h, Feet.at(knee), a), rest, toes}

def Feet.treads(ls: List<&2, Leg>, +p: P.Pose, rest: List<&2, Tread>) -> List<&2, Tread>:
  match ls:
    case Nil{}:
      rest
    case +l <> t:
      Feet.tread_of(Feet.posed(p, l), l) <> Feet.treads(t, p, rest)

# The moments of the walk that are looked at: two for each of its keys (Engine/Source/Runtime/Animation/gait.bend). What
# a leg asks for has a narrow peak when it passes under the hip, and between 16 of them it was missed.
def moments() -> U32: 32

def Feet.turn_of(n: Nat, +k: U32, +walk: C.Clip, +rest: P.Pose, +ls: List<&2, Leg>) -> List<&2, Tread>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      Feet.treads(ls, C.sample(walk, rest, (C.seconds(walk) * U32.to_f32(k) / U32.to_f32(moments()) : F32)), Feet.turn_of(m, (k + 1 : U32), walk, rest, ls))

def Feet.made(+ls: List<&2, Leg>, +s: Sk.Skeleton, +walk: C.Clip) -> Legs:
  +hips = Sk.find_slot(s, "hips")
  Legs{Feet.over(s, hips), hips, ls, Feet.turn_of(U32.to_nat(moments()), 0, walk, P.rest(s), ls)}

# The legs of a skeleton that walks with `walk`, once for a skeleton. `rest` is its rest model pose
# (P.model(s, P.rest(s))).
def legs(+s: Sk.Skeleton, +rest: List<&2, V.Matrix>, +walk: C.Clip) -> Legs:
  Feet.made(List.append(&2, Leg, Feet.leg(s, rest, "L"), Feet.leg(s, rest, "R")), s, walk)

# ---------- The hips ----------

# How high an ankle goes over the ground under it: what the clip lifts it by, and its height at rest
# measured straight out of the slope.
def Feet.height(+g: Spot, +ankle: F32, +rest: F32) -> F32:
  Spot{h, _, _} = g
  (h + rest / V.y(Feet.normal(g)) + F32.max((ankle - rest : F32), 0.0) : F32)

# How much higher than its hip a leg could hang from and still reach an ankle at height y: less than
# 0 when it cannot reach it.
def Feet.slack(+t: Tread, +y: F32) -> F32:
  Tread{+hip, +ankle, +reach, _, _} = t
  +side = Feet.flat_dist(hip, ankle)
  (y + F32.sqrt(F32.max((reach * reach - side * side : F32), 0.0)) - V.y(hip) : F32)

# How much a heel may rise, in meters: what turns the foot 30 degrees (its sine is a half), for a
# foot a foot's length or more behind its hip. Standing, or ahead of the body, the sole stays down.
def Feet.heel(+t: Tread, +walking: F32) -> F32:
  Tread{+hip, +ankle, _, _, +toes} = t
  (walking * 0.5 * toes * F32.clamp(((V.z(hip) - V.z(ankle)) / toes : F32), 0.0, 1.0) : F32)

# How far the hips must come down (0 or less) for a leg to reach an ankle at height y.
def Feet.down(+t: Tread, +y: F32, +walking: F32) -> F32:
  F32.min((Feet.slack(t, y) + Feet.heel(t, walking) : F32), 0.0)

def Feet.with_height(+g: Spot, +y: F32) -> Spot:
  Spot{_, x, z} = g
  Spot{y, x, z}

# `slope` is the ground's where the body stands: it is enough for the places of the walk.
def Feet.asked(ts: List<&2, Tread>, +f: Floor, +hold: F32, +slope: Spot) -> F32:
  match ts:
    case Nil{}:
      0.0
    case +h <> t:
      Tread{_, +a, _, +rest, _} = h
      F32.min(Feet.down(h, Feet.height(Feet.with_height(slope, (hold * Feet.ground(f, V.x(a), V.z(a)) : F32)), V.y(a), rest), 1.0), Feet.asked(t, f, hold, slope))

# The walk asks for its share: all of it walking, none standing.
def Feet.asked_if(held: Bool, +ls: List<&2, Leg>, +ts: List<&2, Tread>, +f: Floor, +hold: F32, +walking: F32) -> F32:
  match held:
    case False{}:
      0.0
    case True{}:
      (walking * Feet.asked(ts, f, hold, Feet.spot(f, hold, 0.0, 0.0, Feet.first_toes(ls))) : F32)

def Feet.lowered(+p: P.Pose, +i: U32, +over: Joint, +by: F32) -> P.Pose:
  +own = P.local_at(p, i)
  P.set(p, i, Tr.with_position(own, V.add(Tr.position(own), Q.rotate(Q.conj(Feet.turn(over)), V.Vector{0.0, by, 0.0}))))

def Feet.lower_if(low: Bool, +p: P.Pose, +i: U32, +over: Joint, +by: F32) -> P.Pose:
  match low:
    case True{}:
      Feet.lowered(p, i, over, by)
    case False{}:
      p

def Feet.rise(+g: Spot) -> F32:
  Spot{_, _, z} = g
  z

# How much the ground rises in a meter ahead of the body: the mean between `reach` behind it and
# `reach` ahead. As much of it as the feet take.
def ahead(+x: Legs, +f: Floor, +reach: F32) -> F32:
  Legs{_, _, ls, _} = x
  Feet.rise(Feet.spot(f, Feet.hold(f, Feet.first_ankle(ls)), 0.0, 0.0, reach))

# ---------- A foot ----------

# A leg as the clip has it, and the ground under its ankle.
type Step is Data:
  Step{leg: Leg, posed: Posed, spot: Spot}

def Feet.step(+l: Leg, +x: Posed, +f: Floor, +hold: F32) -> Step:
  Leg{_, _, _, _, _, +toes} = l
  Posed{_, _, _, ankle} = x
  +a = Feet.at(ankle)
  Step{l, x, Feet.spot(f, hold, V.x(a), V.z(a), toes)}

def Feet.steps(ls: List<&2, Leg>, +p: P.Pose, +f: Floor, +hold: F32) -> List<&2, Step>:
  match ls:
    case Nil{}:
      Nil{}
    case +l <> t:
      Feet.step(l, Feet.posed(p, l), f, hold) <> Feet.steps(t, p, f, hold)

def Feet.goal(+x: Step) -> F32:
  Step{l, p, g} = x
  Leg{_, _, _, _, +rest, _} = l
  Posed{_, _, _, ankle} = p
  Feet.height(g, V.y(Feet.at(ankle)), rest)

def Feet.needed(xs: List<&2, Step>, +walking: F32) -> F32:
  match xs:
    case Nil{}:
      0.0
    case +h <> t:
      Step{l, x, _} = h
      F32.min(Feet.down(Feet.tread_of(x, l), Feet.goal(h), walking), Feet.needed(t, walking))

# The three bones of a leg whose trunk is at `over`, with the turns they have from the origin.
def Feet.turned(+p: P.Pose, +l: Leg, +over: Q.Quat, +u: Q.Quat, +k: Q.Quat, +f: Q.Quat) -> P.Pose:
  Leg{_, +ui, +ki, +fi, _, _} = l
  +a = P.set(p, ui, Tr.with_rotation(P.local_at(p, ui), Q.normalize(Q.mul(Q.conj(over), u))))
  +b = P.set(a, ki, Tr.with_rotation(P.local_at(a, ki), Q.normalize(Q.mul(Q.conj(u), k))))
  P.set(b, fi, Tr.with_rotation(P.local_at(b, fi), Q.normalize(Q.mul(Q.conj(k), f))))

def Feet.bent(+p: P.Pose, +l: Leg, +x: Posed, +b: IK.Bent, +tilt: Q.Quat) -> P.Pose:
  Posed{over, _, _, ankle} = x
  IK.Bent{u, k} = b
  Feet.turned(p, l, Feet.turn(over), u, k, Q.normalize(Q.mul(tilt, Feet.turn(ankle))))

# How much the heel rises once the hips came down by `by`.
def Feet.risen(+x: Step, +by: F32, +walking: F32) -> F32:
  Step{+l, +c, _} = x
  +t = Feet.tread_of(c, l)
  F32.clamp((by - Feet.slack(t, Feet.goal(x)) : F32), 0.0, Feet.heel(t, walking))

# A turn of the foot around the body's X that leaves its toes on the ground with the heel up.
def Feet.on_toes(+rise: F32, +l: Leg) -> Q.Quat:
  Leg{_, _, _, _, _, toes} = l
  Q.axis_angle(V.Vector{1.0, 0.0, 0.0}, (Q.pi() / 2.0 - F32.acos((rise / toes : F32)) : F32))

# The leg's joints come down with the hips, by `by`, and its heel rises by `rise`.
def Feet.placed(moves: Bool, +p: P.Pose, +x: Step, +by: F32, +rise: F32) -> P.Pose:
  match moves:
    case False{}:
      p
    case True{}:
      Step{+l, +c, +g} = x
      Posed{_, +hip, +knee, +ankle} = c
      +d : V.Vector = V.Vector{0.0, by, 0.0}
      +a = Feet.at(ankle)
      Feet.bent(p, l, c,
        IK.bend(V.add(Feet.at(hip), d), V.add(Feet.at(knee), d), V.add(a, d), Feet.turn(hip), Feet.turn(knee), V.Vector{V.x(a), (Feet.goal(x) + rise : F32), V.z(a)}),
        Q.mul(IK.from_to(V.Vector{0.0, 1.0, 0.0}, Feet.normal(g)), Feet.on_toes(rise, l)))

# A tenth of a millimeter from its place, on level ground, a foot is there.
def Feet.off(+x: Step, +by: F32) -> Bool:
  Step{_, c, +g} = x
  Posed{_, _, _, ankle} = c
  (F32.is_gt(F32.abs((V.y(Feet.at(ankle)) + by - Feet.goal(x) : F32)), 0.0001) || F32.is_lt(V.y(Feet.normal(g)), 0.9999999))

def Feet.place_all(xs: List<&2, Step>, +p: P.Pose, +by: F32, +walking: F32) -> P.Pose:
  match xs:
    case Nil{}:
      p
    case +h <> t:
      Feet.place_all(t, Feet.placed(Feet.off(h, by), p, h, by, Feet.risen(h, by, walking)), by, walking)

# Walking, the hips are where the whole walk asks; standing, where this pose does. Between the two
# they are between the two.
def Feet.stand(+p: P.Pose, +x: Legs, +f: Floor, +hold: F32, +walking: F32) -> P.Pose:
  Legs{+trunk, +hips, +ls, +ts} = x
  +steps = Feet.steps(ls, p, f, hold)
  +by = ((1.0 - walking) * Feet.needed(steps, walking) + Feet.asked_if(F32.is_gt(hold, 0.0), ls, ts, f, hold, walking) : F32)
  Feet.place_all(steps, Feet.lower_if(F32.is_lt(by, 0.0), p, hips, Feet.along(trunk, p, Feet.origin()), by), by, walking)

# The pose with its feet on the floor. `walking` is how much of the walk is in the pose, from 0 to 1.
# A skeleton without legs is left as it is.
def stand(+p: P.Pose, +x: Legs, +f: Floor, +walking: F32) -> P.Pose:
  Legs{_, _, ls, _} = x
  Feet.stand(p, x, f, Feet.hold(f, Feet.first_ankle(ls)), walking)
