# Numerical tests of Engine/Source/Runtime/Physics/solid.bend and walk.bend: a capsule as wide and tall as the
# mannequin's, walking at its walk's speed against boxes, stairs, ramps and edges, and over the
# hills of a Landscape.
#
# Limits now:
# - Places after a number of ticks, not every place on the way.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Physics/solid.bend as So
import ../../Engine/Source/Runtime/Physics/walk.bend as W
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.01)

def up() -> V.Vector: V.Vector{0.0, 1.0, 0.0}
def right() -> V.Vector: V.Vector{1.0, 0.0, 0.0}

# An upright box, by the middle of its floor and its sides.
def block(+x: F32, +z: F32, +wide: F32, +tall: F32, +deep: F32) -> So.Solid:
  So.Solid{V.Vector{x, (tall / 2.0 : F32), z}, right(), up(), V.Vector{0.0, 0.0, 1.0}, V.Vector{(wide / 2.0 : F32), (tall / 2.0 : F32), (deep / 2.0 : F32)}, 0.0}

# A slab 4 m long through the ground at z = 2, rising ahead by `angle` radians.
def ramp(+angle: F32) -> So.Solid:
  +c = F32.cos(angle)
  +s = F32.sin(angle)
  So.Solid{V.Vector{0.0, 0.0, 2.0}, right(), V.Vector{0.0, c, (0.0 - s : F32)}, V.Vector{0.0, s, c}, V.Vector{2.0, 0.1, 2.0}, 0.0}

def ball(+x: F32, +z: F32, +r: F32) -> So.Solid:
  So.Solid{V.Vector{x, r, z}, right(), up(), V.Vector{0.0, 0.0, 1.0}, V.Vector{0.0, 0.0, 0.0}, r}

def at(+x: F32, +y: F32, +z: F32) -> W.Stand:
  W.Stand{So.Capsule{V.Vector{x, y, z}, 0.24, 1.66}, 0.0}

def dt() -> F32: 0.016666668

# n ticks of the same move, in m/s along X and Z.
def go(n: Nat, +ss: List<&2, So.Solid>, +m: W.Stand, +vx: F32, +vz: F32) -> W.Stand:
  match n:
    case 0n:
      m
    case 1n+k:
      go(k, ss, W.walk(ss, Hi.flat(), m, V.Vector{(vx * dt() : F32), 0.0, (vz * dt() : F32)}, 1.3, dt()), vx, vz)

def feet(+m: W.Stand) -> V.Vector:
  So.foot(W.capsule(m))

def stands(+m: W.Stand, +x: F32, +y: F32, +z: F32) -> Bool:
  +p = feet(m)
  (close(V.x(p), x) && close(V.y(p), y) && close(V.z(p), z))

# The most the feet rose or fell in one of n ticks straight ahead.
def jolt(n: Nat, +ss: List<&2, So.Solid>, +m: W.Stand, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +next = go(1n, ss, m, 0.0, 1.3)
      jolt(k, ss, next, F32.max(most, F32.abs((V.y(feet(next)) - V.y(feet(m)) : F32))))

# Hills 20 m high and 96 m wide, steeper than a new Landscape's.
def hills() -> Hi.Under:
  Hi.Under{Hi.Ground.Hills{Hi.area(Pl.origin(), Ls.Landscape{256.0, 20.0, 96.0, False{}})}, Pl.origin()}

# The most the feet are from the ground in n ticks of the same move over the hills.
def apart(n: Nat, +ss: List<&2, So.Solid>, +m: W.Stand, +vx: F32, +vz: F32, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +next = W.walk(ss, hills(), m, V.Vector{(vx * dt() : F32), 0.0, (vz * dt() : F32)}, 1.3, dt())
      +p = feet(next)
      apart(k, ss, next, vx, vz, F32.max(most, F32.abs((V.y(p) - Hi.under(hills(), V.x(p), V.z(p)) : F32))))

def over(n: Nat, +ss: List<&2, So.Solid>, +m: W.Stand, +vx: F32, +vz: F32) -> W.Stand:
  match n:
    case 0n:
      m
    case 1n+k:
      over(k, ss, W.walk(ss, hills(), m, V.Vector{(vx * dt() : F32), 0.0, (vz * dt() : F32)}, 1.3, dt()), vx, vz)

# Hills 60 m high and 32 m wide: most of their sides are steeper than 45 degrees.
def cliffs() -> Hi.Under:
  Hi.Under{Hi.Ground.Hills{Hi.area(Pl.origin(), Ls.Landscape{256.0, 60.0, 32.0, False{}})}, Pl.origin()}

# From a place, n ticks toward (vx, vz): how many of them climbed more than 45 degrees.
def scaled(n: Nat, +m: W.Stand, +vx: F32, +vz: F32, +count: U32) -> U32:
  match n:
    case 0n:
      count
    case 1n+k:
      +next = W.walk([], cliffs(), m, V.Vector{(vx * dt() : F32), 0.0, (vz * dt() : F32)}, 1.3, dt())
      +a = feet(m)
      +b = feet(next)
      +flat = F32.sqrt(((V.x(b) - V.x(a)) * (V.x(b) - V.x(a)) + (V.z(b) - V.z(a)) * (V.z(b) - V.z(a)) : F32))
      scaled(k, next, vx, vz, Bool.pick(U32, F32.is_gt((V.y(b) - V.y(a) : F32), (flat * 1.01 + 0.0001 : F32)), (count + 1 : U32), count))

# The most the feet are over the ground in n ticks.
def leaves(n: Nat, +m: W.Stand, +vx: F32, +vz: F32, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +next = W.walk([], cliffs(), m, V.Vector{(vx * dt() : F32), 0.0, (vz * dt() : F32)}, 1.3, dt())
      +p = feet(next)
      leaves(k, next, vx, vz, F32.max(most, F32.abs((V.y(p) - Hi.under(cliffs(), V.x(p), V.z(p)) : F32))))

def on_cliff(+x: F32, +z: F32) -> W.Stand:
  at(x, Hi.under(cliffs(), x, z), z)

# On the ground at (x, z).
def grounded(+x: F32, +z: F32) -> W.Stand:
  at(x, Hi.under(hills(), x, z), z)

def stairs() -> List<&2, So.Solid>:
  [block(0.0, 1.2, 4.0, 0.3, 0.4), block(0.0, 1.6, 4.0, 0.6, 0.4), block(0.0, 2.0, 4.0, 0.9, 0.4)]

def checks() -> List<&2, Check>:
  +wall : List<&2, So.Solid> = [block(0.0, 1.5, 40.0, 2.0, 1.0)]
  +corner : List<&2, So.Solid> = block(1.5, 0.0, 1.0, 2.0, 40.0) <> wall
  +low : List<&2, So.Solid> = [block(0.0, 1.5, 4.0, 0.39, 1.0)]
  +ceiling = So.carried(block(0.0, 1.5, 4.0, 0.2, 1.0), V.Vector{0.0, 1.85, 0.0})
  [Check{"nothing in the way: 1.3 m in a second", stands(go(60n, [], at(0.0, 0.0, 0.0), 0.0, 1.3), 0.0, 0.0, 1.3)},
   Check{"a wall stops the capsule at its radius", stands(go(180n, wall, at(0.0, 0.0, 0.0), 0.0, 1.3), 0.0, 0.0, 0.76)},
   Check{"walking into a wall at 45° slides along it, at the speed it has along it", stands(go(180n, wall, at(0.0, 0.0, 0.0), 0.9, 0.9), 2.7, 0.0, 0.76)},
   Check{"a corner holds it on both sides", stands(go(180n, corner, at(0.0, 0.0, 0.0), 0.9, 0.9), 0.76, 0.0, 0.76)},
   Check{"a gap narrower than the capsule is not entered", F32.is_lt(V.z(feet(go(180n, [block((0.0 - 1.2 : F32), 1.5, 2.0, 2.0, 1.0), block(1.2, 1.5, 2.0, 2.0, 1.0)], at(0.0, 0.0, 0.0), 0.0, 1.3))), 1.0)},
   Check{"it goes around a ball", F32.is_gt(V.z(feet(go(180n, [ball(0.05, 1.5, 0.5)], at(0.0, 0.0, 0.0), 0.0, 1.3))), 2.0)},
   Check{"a 39 cm step is climbed", stands(go(72n, low, at(0.0, 0.0, 0.0), 0.0, 1.3), 0.0, 0.39, 1.56)},
   Check{"a 41 cm step is a wall", stands(go(180n, [block(0.0, 1.5, 4.0, 0.41, 1.0)], at(0.0, 0.0, 0.0), 0.0, 1.3), 0.0, 0.0, 0.76)},
   Check{"stairs are climbed one after the other", close(V.y(feet(go(94n, stairs(), at(0.0, 0.0, 0.0), 0.0, 1.3))), 0.9)},
   Check{"up a step, over it and down, the feet never rise or fall more than 2.2 cm in a tick: the camera does not jolt", F32.is_lt(jolt(150n, low, at(0.0, 0.0, 0.0), 0.0), 0.022)},
   Check{"a 30° ramp is walked up", F32.is_gt(V.y(feet(go(150n, [ramp(0.5235988)], at(0.0, 0.0, 0.0), 0.0, 1.3))), 0.7)},
   Check{"a 50° ramp is a wall", close(V.y(feet(go(240n, [ramp(0.87266463)], at(0.0, 0.0, 0.0), 0.0, 1.3))), 0.0)},
   Check{"a ceiling lower than its head stops it", stands(go(180n, [So.carried(block(0.0, 1.5, 4.0, 0.4, 1.0), V.Vector{0.0, 1.3, 0.0})], at(0.0, 0.0, 0.0), 0.0, 1.3), 0.0, 0.0, 0.76)},
   Check{"a step with no headroom over it is not climbed through", F32.is_lt(V.z(feet(go(180n, [ceiling, block(0.0, 1.5, 4.0, 0.3, 1.0)], at(0.0, 0.0, 0.0), 0.0, 1.3))), 1.1)},
   Check{"with no floor it falls, faster and faster, and stops on the ground", (F32.is_gt(W.fall(go(30n, [], at(0.0, 2.0, 0.0), 0.0, 0.0)), 4.0) && stands(go(60n, [], at(0.0, 2.0, 0.0), 0.0, 0.0), 0.0, 0.0, 0.0) && F32.is_eq(W.fall(go(60n, [], at(0.0, 2.0, 0.0), 0.0, 0.0)), 0.0))},
   Check{"it lands on a box under it", stands(go(60n, [block(0.0, 0.0, 1.0, 0.5, 1.0)], at(0.0, 2.0, 0.0), 0.0, 0.0), 0.0, 0.5, 0.0)},
   Check{"put inside a low box it stands on top of it", stands(go(1n, [block(0.0, 0.0, 1.0, 0.5, 1.0)], at(0.0, 0.0, 0.0), 0.0, 0.0), 0.0, 0.5, 0.0)},
   Check{"standing still on an edge it stays", stands(go(300n, low, at(0.0, 0.39, 1.1), 0.0, 0.0), 0.0, 0.39, 1.1)},
   Check{"over the hills, up and down, the feet stay on the ground", F32.is_lt(apart(1800n, [], grounded(0.0, 0.0), 0.9, 0.9, 0.0), 0.001)},
   Check{"a hill is climbed: half a minute's walk ends higher than it began", F32.is_gt(V.y(feet(over(1800n, [], grounded(0.0, 0.0), 0.9, 0.9))), 1.0)},
   Check{"a wall on a hill stops it as on flat ground", close(V.z(feet(over(600n, [So.carried(block(40.0, 44.0, 40.0, 40.0, 1.0), V.Vector{0.0, (0.0 - 10.0 : F32), 0.0})], grounded(40.0, 40.0), 0.0, 1.3))), 43.26)},
   Check{"dropped over a hill it lands on it", F32.is_lt(apart(1n, [], over(120n, [], at(40.0, (Hi.under(hills(), 40.0, 40.0) + 2.0 : F32), 40.0), 0.0, 0.0), 0.0, 0.0, 0.0), 0.001)},
   Check{"a hillside steeper than 45 degrees is not climbed", U32.is_le((scaled(900n, on_cliff(30.0, 10.0), 1.3, 0.0, 0) + scaled(900n, on_cliff(30.0, 10.0), 0.0, 1.3, 0) + scaled(900n, on_cliff((0.0 - 30.0 : F32), 25.0), 0.9, 0.9, 0) : U32), 2)},
   Check{"down a steep hillside the feet stay on it", (F32.is_lt(leaves(900n, on_cliff(30.0, 10.0), 1.3, 0.0, 0.0), 0.001) && F32.is_lt(leaves(900n, on_cliff((0.0 - 30.0 : F32), 25.0), 0.0, 1.3, 0.0), 0.001))}]
