# Tests of the ground's levels (Engine/Source/Runtime/Landscape/lod.bend) and of the squares that are drawn
# (Engine/Source/Runtime/Renderer/frame/land.bend): every point of the ground is under one square, and two levels have
# the same ground where they meet.
#
# Limits now:
# - The picture itself, the sliding between two levels in movement too, is looked at by hand.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Source/Runtime/Landscape/lod.bend as Lod
import ../../Engine/Source/Runtime/Landscape/patch.bend as Pa
import ../../Engine/Source/Runtime/Renderer/frame/land.bend as Land

type Check is Data:
  Check{name: String, ok: Bool}

def neg(+x: F32) -> F32: (0.0 - x : F32)

def near(+a: F32, +b: F32, +gap: F32) -> Bool:
  F32.is_le(F32.abs((a - b : F32)), gap)

def both(a: Array<F32> & Array<U32>) -> Array<U32>:
  (_, v) = a
  v

def cell(r: Array<F32> & F32) -> F32:
  (_, x) = r
  x

def cell_u(r: Array<U32> & U32) -> U32:
  (_, x) = r
  x

# ---------- The squares drawn ----------

def endless() -> Hi.Area:
  Hi.area(Pl.origin(), Ls.new())

def sized() -> Hi.Area:
  Hi.area(Pl.origin(), Ls.Landscape{300.0, 12.0, 128.0, False{}})

# n frames from the same eye.
def frames(n: Nat, +l: Land.Loaded, +a: Hi.Area, +f: Lod.From) -> Land.Loaded:
  match n:
    case 0n:
      l
    case 1n+m:
      frames(m, Land.turned(l, Some{a}, f), a, f)

# How many frames it takes until nothing is missing, at most n.
def until(n: Nat, +l: Land.Loaded, +a: Hi.Area, +f: Lod.From, +done: U32) -> U32:
  match n:
    case 0n:
      done
    case 1n+m:
      +next = Land.turned(l, Some{a}, f)
      Bool.pick(U32, Land.loading(next), until(m, next, a, f, (done + 1 : U32)), done)

# The ready squares of every level, the coarsest first.
def masks(+l: Land.Loaded, +a: Hi.Area, +f: Lod.From) -> List<&2, Lod.Mask>:
  Land.Loaded{ls, _} = l
  Land.ready(ls, f, a, Lod.nothing())

def head(ms: List<&2, Lod.Mask>) -> Lod.Mask:
  match ms:
    case Nil{}:
      Lod.nothing()
    case h <> _:
      h

# The quarter of a square of level k that meter (u, v) is in.
def quarter(+k: U32, +u: U32, +v: U32) -> U32:
  +half = (Pa.wide(k) / 2 : U32)
  (((u / half : U32) .&. 1) + ((v / half : U32) .&. 1) * 2 : U32)

# Is meter (u, v) on ground that level k draws?
def on(+own: Lod.Mask, +down: Lod.Mask, +f: Lod.From, +k: U32, +u: U32, +v: U32) -> Bool:
  +px = Pa.of_meter(k, u)
  +pz = Pa.of_meter(k, v)
  (Lod.reaches(f, k, px, pz) && Lod.has_bit(own, Lod.place(px, pz)) && Bool.not(Lod.finer(f, down, k, px, pz, quarter(k, u, v))))

# How many levels draw meter (u, v), from level k down.
def layers(ms: List<&2, Lod.Mask>, +k: U32, +f: Lod.From, +u: U32, +v: U32) -> U32:
  match ms:
    case Nil{}:
      0
    case Con{own, +t}:
      (Bool.pick(U32, on(own, head(t), f, k, u, v), 1, 0) + layers(t, (k - 1 : U32), f, u, v) : U32)

def shifted(+o: U32, +x: F32) -> U32:
  Bool.pick(U32, F32.is_ge(x, 0.0), (o + F32.to_u32(x) : U32), (o - F32.to_u32((0.0 - x : F32)) : U32))

# Around a spiral of n points from the eye, each a little farther, is every one drawn `times` times?
def spiral(n: Nat, +i: F32, +ms: List<&2, Lod.Mask>, +f: Lod.From, +times: U32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      Lod.From{+u, +v, +e, _} = f
      +r = (2.0 * F32.exp((i * 0.0042 : F32)) : F32)
      +x = (V.x(e) + F32.cos((i * 2.4 : F32)) * r : F32)
      +z = (V.z(e) + F32.sin((i * 2.4 : F32)) * r : F32)
      (U32.is_eq(layers(ms, Lod.top(), f, shifted(u, x), shifted(v, z)), times) && spiral(m, (i + 1.0 : F32), ms, f, times))

# 2,000 points, to 8.8 km: the coarsest level reaches 10,240 m.
def covered(+a: Hi.Area, +f: Lod.From) -> Bool:
  spiral(2000n, 0.0, masks(frames(400n, Land.none(), a, f), a, f), f, 1)

def from(+o: Pl.Place, +x: F32, +y: F32, +z: F32) -> Lod.From:
  Lod.from(o, V.Vector{x, y, z}, endless())

# 2,000 km east of the origin.
def away() -> Pl.Place:
  Pl.Place{(Pl.center() + 1953 : U32), Pl.center(), V.Vector{0.0, 0.0, 0.0}}

# After a walk: the squares of one place, then those missing 900 m farther.
def walked() -> Bool:
  +a = endless()
  +f = from(Pl.origin(), 900.0, 2.0, neg(333.0))
  spiral(2000n, 0.0, masks(frames(400n, frames(400n, Land.none(), a, from(Pl.origin(), 0.0, 2.0, 0.0)), a, f), a, f), f, 1)

# In each of the first n frames, is the ground under the eye there, and nowhere twice?
def once(n: Nat, +l: Land.Loaded, +a: Hi.Area, +f: Lod.From) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      +next = Land.turned(l, Some{a}, f)
      (spiral(3n, 0.0, masks(next, a, f), f, 1) && once(m, next, a, f))

# How many draws a frame makes: the sum of its cells, with the array that holds them.
def added(r: Array<U32> & U32, +sum: U32) -> Array<U32> & U32:
  (v, x) = r
  (v, (sum + x : U32))

def with_cell(acc: Array<U32> & U32, +i: U32) -> Array<U32> & U32:
  (v, +sum) = acc
  added(Array.get(U32, v, i), sum)

def count(n: Nat, +i: U32, acc: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      acc
    case 1n+m:
      count(m, (i + 1 : U32), with_cell(acc, i))

def drawn(+a: Hi.Area, +f: Lod.From, +sides: List<&2, V.Vector>) -> U32:
  cell_u(count(U32.to_nat(Land.cells()), 0, (both(Land.numbers(frames(400n, Land.none(), a, f), Some{a}, f, sides, 0, (Array.new(F32, 13n, 0.0), Array.new(U32, 12n, 0)))), 0)))

# ---------- Two levels where they meet ----------

def number(+k: U32, +px: U32, +pz: U32, +i: U32, +j: U32) -> F32:
  cell(Array.get(F32, Pa.fill(128, k, px, pz, 0, Array.new(F32, 13n, 0.0)), ((j + Pa.ring()) * Pa.points() + i + Pa.ring() : U32)))

# Corner (2i, 2j) of a square of level k and corner (i, j) of the one it is the first quarter of.
def same(+k: U32, +i: U32, +j: U32) -> Bool:
  +px = (Pa.of_meter((k + 1 : U32), Hi.zero()) + 1 : U32)
  F32.is_eq(number(k, (px * 2 : U32), (px * 2 : U32), (i * 2 : U32), (j * 2 : U32)), number((k + 1 : U32), px, px, i, j))

# The depth a lens gives w meters ahead.
def depth(+l: Cam.Lens, +w: F32) -> F32:
  (Cam.lens_p(l) + Cam.lens_q(l) / w : F32)

def checks() -> List<&2, Check>:
  +here = from(Pl.origin(), 0.0, 2.0, 0.0)
  +cam = Cam.close_up()
  +steps = until(600n, Land.none(), endless(), here, 0)
  [Check{"a level is wide enough for the next one not to have begun to slide where it ends",
     F32.is_ge((Lod.range(0) * 0.6 : F32), (U32.to_f32(Pa.wide(0)) * F32.sqrt(2.0) : F32))},
   Check{"around the origin every point is drawn once, to 8 km", covered(endless(), here)},
   Check{"the same beside the border of a cell, where squares of every level meet", covered(endless(), from(Pl.origin(), 1023.9, 2.0, neg(0.1)))},
   Check{"the same from 400 m above", covered(endless(), from(Pl.origin(), 130.0, 412.0, 77.0))},
   Check{"the same 2,000 km away", covered(endless(), from(away(), 511.5, 2.0, 200.25))},
   Check{"the same after a walk, with the squares of before still there", walked()},
   Check{"from the first frame on there is ground under the eye, and never twice", once(40n, Land.none(), endless(), from(Pl.origin(), 30.0, 2.0, 30.0))},
   Check{"the whole ground takes between 200 and 260 squares, one a frame", (U32.is_gt(steps, 200) && U32.is_lt(steps, 260))},
   Check{"standing still asks for nothing more", Bool.not(Land.loading(frames(1n, frames(400n, Land.none(), endless(), here), endless(), here)))},
   Check{"a Landscape with a side asks only for the squares it covers", U32.is_lt(until(600n, Land.none(), sized(), here, 0), 80)},
   Check{"less than half of the ground is in the picture of a camera beside a character, and some is",
     (U32.is_lt((drawn(endless(), Lod.from(Pl.origin(), Cam.eye(cam), endless()), Cam.sides(cam, 1.6)) * 2 : U32), drawn(endless(), Lod.from(Pl.origin(), Cam.eye(cam), endless()), [])) &&
      U32.is_gt(drawn(endless(), Lod.from(Pl.origin(), Cam.eye(cam), endless()), Cam.sides(cam, 1.6)), 20))},
   Check{"two levels have the same number on the same meter",
     (same(0, 0, 0) && same(0, 7, 31) && same(1, 32, 5) && same(3, 12, 19) && same(5, 31, 32))},
   Check{"actors have the depths from -1 to 0.875, and the far ground those from there to 1",
     (near(depth(Cam.lens(), Cam.near()), neg(1.0), 0.0001) && near(depth(Cam.lens(), Cam.far()), 0.875, 0.0001) &&
      near(depth(Cam.ground_lens(), Cam.ground_near()), 0.875, 0.0001) && near(depth(Cam.ground_lens(), Cam.ground_far()), 1.0, 0.0001))},
   Check{"no far ground is nearer than its lens begins, nor farther than it ends",
     (F32.is_ge((Lod.range(3) / 4.0 : F32), Cam.ground_near()) && Lod.is_far(4) && Bool.not(Lod.is_far(3)) &&
      F32.is_lt((Lod.range(Lod.top()) + U32.to_f32(Pa.wide(Lod.top())) * F32.sqrt(2.0) : F32), Cam.ground_far()))}]
