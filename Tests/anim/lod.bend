# How often a character takes a pose (Engine/Source/Runtime/Animation/lod.bend): its size, its level, the biggest ones, and
# which clips are quick.
#
# Limits now:
# - What the levels look like is measured on the frame's numbers in Tests/render/crowd.bend.

import Base
import ../../Engine/Source/Runtime/Animation/lod.bend as Lod
import ../../Engine/Source/Runtime/Animation/clip.bend as C
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Content/Library/catalog.bend as Catalog
import ../../Engine/Content/Library/quaternius/gen/motions.bend as Ual
import ../../Engine/Content/Mannequin/scene.bend as M

type Check is Data:
  Check{name: String, ok: Bool}

def person(+far: F32) -> F32:
  Lod.size(1.7, far)

def is_level(+size: F32, +quick: Bool, +want: U32) -> Bool:
  U32.is_eq(Lod.level(size, quick), want)

# A size that goes a little under and over the border n times: how often the level changes.
def flickers(n: Nat, +level: U32, +count: U32) -> U32:
  match n:
    case 0n:
      count
    case 1n++m:
      +by = Bool.pick(F32, U32.is_eq((U32.from_nat(m) % 2 : U32), 0), 0.97, 1.03)
      +next = Lod.next_level(level, (Lod.big() * by : F32), False{})
      flickers(m, next, (count + Bool.pick(U32, U32.is_eq(next, level), 0, 1) : U32))

# n characters, each a little bigger than the one before.
def ranked(n: Nat, +k: U32, b: Lod.Biggest) -> Lod.Biggest:
  match n:
    case 0n:
      b
    case 1n++m:
      ranked(m, (k + 1 : U32), Lod.rank(b, U32.to_f32(k)))

# n characters as small as people 70 to 140 m away.
def far_off(n: Nat, b: Lod.Biggest) -> Lod.Biggest:
  match n:
    case 0n:
      b
    case 1n++m:
      far_off(m, Lod.rank(b, (0.012 + U32.to_f32(U32.from_nat(m)) * 0.0002 : F32)))

def backwards(n: Nat, b: Lod.Biggest) -> Lod.Biggest:
  match n:
    case 0n:
      b
    case 1n++m:
      backwards(m, Lod.rank(b, (U32.to_f32(U32.from_nat(m)) + 1.0 : F32)))

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.0001)

# How many of the first n first waits are in the first half of the wait.
def early(n: Nat) -> U32:
  match n:
    case 0n:
      0
    case 1n++m:
      (Bool.pick(U32, F32.is_lt(Lod.stagger(U32.from_nat(m)), 0.5), 1, 0) + early(m) : U32)

# The number of the library's clip with this name, from n - 1 down.
def named(n: Nat, +want: String) -> C.Clip:
  match n:
    case 0n:
      Fig.walk(M.figure())
    case 1n++m:
      Bool.pick(C.Clip, String.eq(Ual.name(U32.from_nat(m)), want), Catalog.clip(Fig.skeleton(M.figure()), 0, U32.from_nat(m), False{}), named(m, want))

def checks() -> List<&2, Check>:
  +over = (Lod.full() + 30 : U32)
  [Check{"a person as tall as half the picture has the size 0.5", close(person((1.7 / F32.tan(0.5235988) : F32)), 0.5)},
   Check{"close() is a person at 10 m", F32.is_lt(F32.abs((person(10.0) - Lod.close() : F32)), 0.001)},
   Check{"the levels change at 16 m, 22 m and 60 m for a person", (is_level(person(9.0), False{}, 2) && is_level(person(15.9), False{}, 2) && is_level(person(16.2), False{}, 3) && is_level(person(21.8), False{}, 3) && is_level(person(22.2), False{}, 4) && is_level(person(59.5), False{}, 4) && is_level(person(60.5), False{}, 5))},
   Check{"a quick clip has a pose in every frame to 22 m and 30 a second from there", (is_level(person(21.8), True{}, 0) && is_level(person(90.0), True{}, 1) && close(Lod.wait(1), (1.0 / 30.0 : F32)))},
   Check{"a farther level never waits less", (F32.is_lt(Lod.wait(0), Lod.wait(1)) && F32.is_lt(Lod.wait(1), Lod.wait(2)) && F32.is_lt(Lod.wait(2), Lod.wait(3)) && F32.is_lt(Lod.wait(3), Lod.wait(4)) && F32.is_lt(Lod.wait(4), Lod.wait(5)))},
   Check{"the coarsest is the last", (U32.is_eq(Lod.level(0.0001, False{}), Lod.coarsest()) && close(Lod.wait(Lod.coarsest()), 0.2))},
   Check{"at a border the level does not go back and forth", U32.is_le(flickers(40n, 3, 0), 1)},
   Check{"well over the border it goes to the finer level", U32.is_eq(Lod.next_level(4, 0.2, False{}), 2)},
   Check{"and under it to the coarser one at once", U32.is_eq(Lod.next_level(2, 0.05, False{}), 4)},
   Check{"with room for all, all are the biggest", close(Lod.bar(ranked(U32.to_nat((Lod.full() - 1 : U32)), 1, Lod.none())), 0.0)},
   Check{"so with room for all, all have a pose in every frame however far", close(Lod.bar(far_off(U32.to_nat(Lod.full()), Lod.none())), 0.0)},
   Check{"in a crowd, only those as big as close() at least", close(Lod.bar(far_off(U32.to_nat(over), Lod.none())), Lod.close())},
   Check{"the bar leaves as many over it as there is room for", close(Lod.bar(ranked(U32.to_nat(over), 1, Lod.none())), 31.0)},
   Check{"in whatever order they come", close(Lod.bar(backwards(U32.to_nat(over), Lod.none())), 31.0)},
   Check{"half of the characters wait less than half of the first wait", (U32.is_gt(early(40n), 17) && U32.is_lt(early(40n), 23))},
   Check{"the walk is not quick", Bool.not(Lod.quick(Fig.walk(M.figure())))},
   Check{"nor is standing", Bool.not(Lod.quick(Fig.idle(M.figure())))},
   Check{"the library's roll is", Lod.quick(named(U32.to_nat(Ual.count()), "Roll"))}]
