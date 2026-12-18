# Numerical tests of Engine/Source/Runtime/Landscape/height.bend, patch.bend and land.bend: the ground of a new
# Landscape, its border, its triangles, and that a place of the World has the same hill whatever
# Landscape shows it.
#
# Limits now:
# - The look of the hills is not tested: it is judged by eye. Checked: how high, how steep, how
#   even, and that they stay where they are.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Physics/solid.bend as So
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Source/Runtime/Landscape/patch.bend as Pa

type Check is Data:
  Check{name: String, ok: Bool}

def within(+a: F32, +b: F32, +gap: F32) -> Bool:
  F32.is_le(F32.abs((a - b : F32)), gap)

def neg(+x: F32) -> F32: (0.0 - x : F32)

def place(+x: F32, +z: F32) -> Pl.Place:
  Pl.at(V.Vector{x, 0.0, z})

# A Landscape whose actor is at (x, y, z) meters from the World's origin.
def land_at(+x: F32, +y: F32, +z: F32, +l: Ls.Landscape) -> Hi.Ground:
  Hi.Ground.Hills{Hi.area(Pl.at(V.Vector{x, y, z}), l)}

def new() -> Hi.Ground:
  land_at(0.0, 0.0, 0.0, Ls.Landscape{256.0, 12.0, 128.0, False{}})

def height(+g: Hi.Ground, +x: F32, +z: F32) -> F32:
  Hi.at(g, place(x, z))

# ---------- The whole of a new Landscape ----------

# Its lowest and highest ground, and its steepest triangle: how much it rises in a meter, squared.
type Span is Data:
  Span{low: F32, high: F32, steep: F32}

def sq(+x: F32) -> F32: (x * x : F32)

def seen(+s: Span, +a: F32, +b: F32, +d: F32) -> Span:
  Span{l, h, m} = s
  Span{F32.min(l, a), F32.max(h, a), F32.max(m, (sq((b - a : F32)) + sq((d - a : F32)) : F32))}

def scan(n: Nat, +k: U32, +a: Hi.Area, +s: Span) -> Span:
  match n:
    case 0n:
      s
    case 1n+m:
      Hi.Area{+u0, +v0, +side, _, _, _, _} = a
      +u = (u0 + k % side : U32)
      +v = (v0 + k / side : U32)
      scan(m, (k + 1 : U32), a, seen(s, Hi.rise(a, u, v), Hi.rise(a, (u + 1 : U32), v), Hi.rise(a, u, (v + 1 : U32))))

def whole() -> Span:
  scan(65536n, 0, Hi.area(Pl.origin(), Ls.Landscape{256.0, 12.0, 128.0, False{}}), Span{0.0, 0.0, 0.0})

def low(+s: Span) -> F32:
  Span{l, _, _} = s
  l

def high(+s: Span) -> F32:
  Span{_, h, _} = s
  h

# The cosine squared of the steepest triangle's slope.
def upright(+s: Span) -> F32:
  Span{_, _, m} = s
  (1.0 / (1.0 + m) : F32)

# ---------- Along lines ----------

# Is every one of n points, 1 m apart from (x, z) along X, as high as `want`?
def level(n: Nat, +g: Hi.Ground, +x: F32, +z: F32, +want: F32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      (within(height(g, x, z), want, 0.0) && level(m, g, (x + 1.0 : F32), z, want))

# Do two grounds agree on n points, 1.37 m apart on both axes?
def agree(n: Nat, +a: Hi.Ground, +b: Hi.Ground, +x: F32, +z: F32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      (within(height(a, x, z), height(b, x, z), 0.001) && agree(m, a, b, (x + 1.37 : F32), (z + 1.37 : F32)))

# The most the ground steps in 1 cm, over n centimeters from (x, z).
def step(n: Nat, +g: Hi.Ground, +x: F32, +z: F32, +dx: F32, +dz: F32, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+m:
      +x1 = (x + dx : F32)
      +z1 = (z + dz : F32)
      step(m, g, x1, z1, dx, dz, F32.max(most, F32.abs((height(g, x1, z1) - height(g, x, z) : F32))))

# ---------- Far away ----------

# 2,000 km east of the origin, on a whole cell.
def far() -> Pl.Place:
  Pl.Place{(Pl.center() + 1953 : U32), Pl.center(), V.Vector{0.0, 0.0, 0.0}}

def far_span() -> Span:
  scan(65536n, 0, Hi.area(far(), Ls.Landscape{256.0, 12.0, 128.0, False{}}), Span{0.0, 0.0, 0.0})

# ---------- Patches ----------

def cell(r: Array<F32> & F32) -> F32:
  (_, x) = r
  x

# Number (i, j) of a patch; 8192 cells hold its 69 x 69.
def of_patch(+px: U32, +pz: U32, +i: U32, +j: U32) -> F32:
  cell(Array.get(F32, Pa.fill(128, 0, px, pz, 0, Array.new(F32, 13n, 0.0)), (j * Pa.points() + i : U32)))

def here() -> U32: Pa.of_meter(0, Hi.zero())

def checks() -> List<&2, Check>:
  +g = new()
  +all = whole()
  +away = far_span()
  +wide = land_at(0.0, 0.0, 0.0, Ls.Landscape{512.0, 12.0, 128.0, False{}})
  +moved = land_at(40.0, 0.0, neg(24.0), Ls.Landscape{512.0, 12.0, 128.0, False{}})
  +endless = land_at(0.0, 0.0, 0.0, Ls.new())
  +raised = land_at(0.0, 3.0, 0.0, Ls.Landscape{512.0, 12.0, 128.0, False{}})
  [Check{"the meter at the World's origin is the middle of what a U32 counts", U32.is_eq(Hi.meter(Pl.center(), 0.0), Hi.zero())},
   Check{"the meter before the origin is one less, not the same", U32.is_eq(Hi.meter((Pl.center() - 1 : U32), 1023.5), (Hi.zero() - 1 : U32))},
   Check{"a new Landscape leaves the ground around the World's origin as it was: what stands there is not buried",
     (level(17n, g, neg(8.0), 0.0, 0.0) && level(11n, g, neg(5.0), 5.0, 0.0) && level(11n, g, neg(5.0), neg(5.0), 0.0))},
   Check{"a new Landscape's ground is between 0 and its height, and reaches most of it",
     (F32.is_ge(low(all), 0.0) && F32.is_le(high(all), 12.0) && F32.is_gt(high(all), 9.0))},
   Check{"nowhere on a new Landscape is the ground too steep to walk", F32.is_gt(upright(all), sq(So.steepest()))},
   Check{"the border is at the World's ground, on the four sides",
     (level(257n, g, neg(128.0), neg(128.0), 0.0) && level(257n, g, neg(128.0), 128.0, 0.0) && F32.is_eq(height(g, neg(128.0), 37.5), 0.0) && F32.is_eq(height(g, 128.0, 37.5), 0.0))},
   Check{"outside it the ground is the World's", (F32.is_eq(height(g, 300.0, 0.0), 0.0) && F32.is_eq(height(g, neg(129.0), neg(5000.0)), 0.0))},
   Check{"a place has the same hill whichever Landscape shows it", agree(80n, wide, moved, neg(60.0), neg(60.0))},
   Check{"the height of its actor raises the hills", within((height(raised, 40.0, 40.0) - height(wide, 40.0, 40.0) : F32), 3.0, 0.001)},
   Check{"the ground has no step: in 1 cm it never changes by more than 1 cm, along and across its triangles",
     (F32.is_lt(step(2000n, g, 30.0, 40.3, 0.01, 0.0, 0.0), 0.01) && F32.is_lt(step(2000n, g, 40.3, 30.0, 0.0, 0.01, 0.0), 0.01) && F32.is_lt(step(1400n, g, 30.2, 40.1, 0.007, 0.007, 0.0), 0.01))},
   Check{"a square is cut from its corner along Z to its corner along X, as the drawn one is",
     within(height(g, 50.5, 40.5), ((height(g, 51.0, 40.0) + height(g, 50.0, 41.0)) / 2.0 : F32), 0.001)},
   Check{"a place said from another cell is the same place", within(Hi.at(wide, Pl.Place{(Pl.center() - 1 : U32), Pl.center(), V.Vector{1074.5, 0.0, 40.25}}), height(wide, 50.5, 40.25), 0.0)},
   Check{"2,000 km from the origin the hills are as high and as even", (F32.is_gt(high(away), 4.0) && F32.is_le(high(away), 12.0) && F32.is_gt(upright(away), sq(So.steepest())))},
   Check{"a patch has the shape of the hills, from two meters before it",
     (F32.is_eq(of_patch(here(), here(), 42, 52), Hi.noise(128, (Hi.zero() + 40 : U32), (Hi.zero() + 50 : U32))) && F32.is_eq(of_patch(here(), here(), 0, 0), Hi.noise(128, (Hi.zero() - 2 : U32), (Hi.zero() - 2 : U32))))},
   Check{"two patches have the same numbers where they meet",
     (F32.is_eq(of_patch(here(), here(), 65, 20), of_patch((here() + 1 : U32), here(), 1, 20)) && F32.is_eq(of_patch(here(), here(), 66, 33), of_patch((here() + 1 : U32), here(), 2, 33)))},
   Check{"endless ground has the same hills, with no border and nothing past it at the World's height",
     (agree(80n, endless, wide, neg(60.0), neg(60.0)) && F32.is_gt(height(endless, 5040.0, 4040.0), 0.5) && F32.is_gt(height(endless, 128.0, 37.5), 0.0))},
   Check{"a number out of its limits is brought to the nearest, and sides are whole meters",
     (F32.is_eq(Ls.size(Ls.with_number(Ls.new(), 0, 9999.0)), 512.0) && F32.is_eq(Ls.size(Ls.with_number(Ls.new(), 0, 100.4)), 100.0) &&
      F32.is_eq(Ls.height(Ls.with_number(Ls.new(), 1, neg(5.0))), 0.0) && F32.is_eq(Ls.height(Ls.with_number(Ls.new(), 1, 7.5)), 7.5) && F32.is_eq(Ls.hill(Ls.with_number(Ls.new(), 2, 1.0)), 16.0))}]
