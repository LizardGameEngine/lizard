# The short answer of a solid that is out of reach (Engine/Source/Runtime/Physics/solid.bend's Solid.off), against looking for the
# nearest point every time: the same push and the same floor.
#
# Limits now:
# - 4000 solids by a fixed rule, boxes, balls and capsules turned any way, beside one capsule; not proven for all.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Physics/solid.bend as So

type Check is Data:
  Check{name: String, ok: Bool}

# A number from 0 to 1 that looks like chance and is the same on every run.
def chance(+i: U32, +k: U32) -> F32:
  (U32.to_f32((((i * 7919 + k * 104729 + i * i * 31) * 2654435 : U32) % 1000 : U32)) / 1000.0 : F32)

def between(+i: U32, +k: U32, +lo: F32, +hi: F32) -> F32:
  (lo + (hi - lo) * chance(i, k) : F32)

def solid(+i: U32) -> So.Solid:
  +q = Q.axis_angle(V.norm(V.Vector{(chance(i, 1) - 0.5 : F32), (chance(i, 2) + 0.01 : F32), (chance(i, 3) - 0.5 : F32)}), between(i, 4, 0.0, 6.0))
  +kind = (i % 3 : U32)
  +half = Bool.pick(V.Vector, U32.is_eq(kind, 0), V.Vector{between(i, 5, 0.05, 0.6), between(i, 6, 0.05, 0.6), between(i, 7, 0.05, 0.6)},
    Bool.pick(V.Vector, U32.is_eq(kind, 1), V.Vector{0.0, 0.0, 0.0}, V.Vector{0.0, between(i, 6, 0.0, 0.7), 0.0}))
  So.Solid{V.Vector{between(i, 8, (0.0 - 1.0 : F32), 1.0), between(i, 9, 0.0, 1.8), between(i, 10, (0.0 - 1.0 : F32), 1.0)},
    Q.rotate(q, V.Vector{1.0, 0.0, 0.0}), Q.rotate(q, V.Vector{0.0, 1.0, 0.0}), Q.rotate(q, V.Vector{0.0, 0.0, 1.0}),
    half, Bool.pick(F32, U32.is_eq(kind, 0), 0.0, between(i, 11, 0.05, 0.4))}

def person() -> So.Capsule:
  So.Capsule{V.Vector{0.0, 0.0, 0.0}, 0.2, 1.7}

# A push as numbers: which it is, and how far.
def told(p: So.Push) -> List<&2, F32>:
  match p:
    case So.Push.None{}:
      [0.0]
    case So.Push.Aside{+by}:
      [1.0, V.x(by), V.y(by), V.z(by)]
    case So.Push.Up{by}:
      [2.0, by]
    case So.Push.Head{}:
      [3.0]

def floor_told(m: Maybe<&2, F32>) -> List<&2, F32>:
  match m:
    case Some{x}:
      [1.0, x]
    case None{}:
      [0.0]

def same(a: List<&2, F32>, b: List<&2, F32>) -> Bool:
  match a:
    case Nil{}:
      List.is_empty(&2, F32, b)
    case x <> s:
      match b:
        case Nil{}:
          False{}
        case y <> t:
          (F32.is_eq(x, y) && same(s, t))

def pushes_agree(n: Nat) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n++m:
      +s = solid(U32.from_nat(m))
      (same(told(So.push(s, person())), told(So.Solid.push_if(False{}, s, person()))) && pushes_agree(m))

def floors_agree(n: Nat, +up: F32, +down: F32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n++m:
      +s = solid(U32.from_nat(m))
      (same(floor_told(So.land(s, person(), up, down)), floor_told(So.Solid.land_if(False{}, s, V.Vector{0.0, 0.0, 0.0}, 0.2, up, down))) && floors_agree(m, up, down))

def is_off(+s: So.Solid) -> Bool:
  So.Solid.off(s, 0.0, 0.0, (0.2 + So.round(s) : F32))

def offs(n: Nat) -> U32:
  match n:
    case 0n:
      0
    case 1n++m:
      (Bool.pick(U32, is_off(solid(U32.from_nat(m))), 1, 0) + offs(m) : U32)

def pushed(n: Nat) -> U32:
  match n:
    case 0n:
      0
    case 1n++m:
      (Bool.pick(U32, same(told(So.push(solid(U32.from_nat(m)), person())), [0.0]), 0, 1) + pushed(m) : U32)

def checks() -> List<&2, Check>:
  [Check{"a solid out of reach pushes as it would if it were looked at", pushes_agree(4000n)},
   Check{"and holds the feet as it would", floors_agree(4000n, 0.4, 0.5)},
   Check{"also for someone who falls", floors_agree(4000n, 0.0, 0.2)},
   Check{"over a thousand of the 4000 are out of reach", U32.is_gt(offs(4000n), 1000)},
   Check{"and over a thousand push", U32.is_gt(pushed(4000n), 1000)}]
