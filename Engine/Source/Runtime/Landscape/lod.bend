# Lod: which squares of the ground (patch.bend) are drawn, so it is fine near the camera, coarse far
# away, and reaches as far as the eye does. "Level of detail", as in Unreal's and Unity's terrains.
#
# The way is Filip Strugar's CDLOD (Continuous Distance-Dependent Level of Detail):
#
#   - Level k reaches `range(k)` meters from the eye, twice as far as the level below it. A square of
#     level k is used when some of it is in that range, and is drawn where no finer square is.
#   - In the last fifth of its range (the paper says 15% to 30%) a square's points slide until every
#     second one lies on its neighbor, and the square is the next level's shape. So where two levels
#     meet they are the same, with no hole between them, and a level never pops into another. Unreal
#     does the same in its vertex program, by a blend of two heights.
#
# Where a hole could open: at the border of two levels the coarser one must not have begun to slide.
# A point there is at most a range and the diagonal of a square from the eye: R + D <= 2R x 0.8, so
# R >= D / 0.6, 151 m for a square 64 m wide. 160 m is the first multiple of 10 above it.
#
#   from(origin, eye, a)      where the eye is, for everything below
#   far(f, k, px, pz)         meters from the eye to a square, 0 when it is over or under it
#   used(f, a, k, px, pz)     is it in the range of its level, and does the Landscape cover any of it?
#
# A level is at most 6 squares across, so its squares have 8 x 8 places that repeat over the World, as
# the textures of geometry clipmaps wrap around: a square always goes to the same place, the place
# says which square it wants now, and none is ever searched for.
#
#   wants(f, k, n)            the square place n of level k is for, as (px, pz)
#   place(px, pz)             the place of a square
#
# Distances are to the box a square's hills can fill, and all boxes are as high, so along any line of
# sight the levels never go back to a finer one.
#
# References: Engine/Docs/references/terrain-lod.md.
#
# Limits now:
# - The ranges are the same on every machine: a slow phone draws as much ground as a fast desktop.
# - The sea of air is not there: far ground only fades into the sky at the end of the last level
#   (Engine/Source/Runtime/Renderer/shader/builtin.bend).
# - The ground is flat: 10 km away the Earth has gone down 8 m, and this one has not.

import Base
import ../Core/vector.bend as V
import ../Core/place.bend as Pl
import ./height.bend as Hi
import ./patch.bend as Pa

def levels() -> U32: 7

# The coarsest level.
def top() -> U32: (levels() - 1 : U32)

# The places of a level on a side, and all of them.
def across() -> U32: 8
def places() -> U32: 64

def range(+k: U32) -> F32:
  (160.0 * U32.to_f32(Pa.spacing(k)) : F32)

# Where the points of level k begin to slide. Those of the coarsest have nowhere to go.
def slides_from(+k: U32) -> F32:
  (range(k) * Bool.pick(F32, U32.is_eq(k, top()), 2.0, 0.8) : F32)

def slides_to(+k: U32) -> F32:
  (range(k) * Bool.pick(F32, U32.is_eq(k, top()), 4.0, 1.0) : F32)

# The end of the ground, and where it begins to fade into the sky: the last fifth, as above.
def end() -> F32:
  range(top())

def fades_from() -> F32:
  (end() * 0.8 : F32)

# The levels that are far ground for the depth buffer (Engine/Source/Runtime/Engine/Scene/camera.bend's ground_lens): they
# begin where level 3 ends, at 1,280 m, so the nearer ones hide and are hidden by actors.
def is_far(+k: U32) -> Bool:
  U32.is_gt(k, 3)

# ---------- The eye ----------

# The meters the render origin is at, the eye from it, and how far above or below all the hills it is.
type From is Data:
  From{u: U32, v: U32, eye: V.Vector, gap: F32}

def from(+o: Pl.Place, +eye: V.Vector, +a: Hi.Area) -> From:
  From{Hi.meter(Pl.cell_x(o), 0.0), Hi.meter(Pl.cell_z(o), 0.0), eye,
    F32.max(F32.max((Hi.low(a) - V.y(eye) : F32), (V.y(eye) - Hi.top(a) : F32)), 0.0)}

def gap(+f: From) -> F32:
  From{_, _, _, g} = f
  g

# Meters from meter `from` to meter `to`.
def meters(+from: U32, +to: U32) -> F32:
  Bool.pick(F32, U32.is_ge(to, from), U32.to_f32((to - from : U32)), (0.0 - U32.to_f32((from - to : U32)) : F32))

# A square's first corner from the eye, on X and on Z.
def west(+f: From, +k: U32, +px: U32) -> F32:
  From{u, _, e, _} = f
  (meters(u, Pa.first(k, px)) - V.x(e) : F32)

def north(+f: From, +k: U32, +pz: U32) -> F32:
  From{_, v, e, _} = f
  (meters(v, Pa.first(k, pz)) - V.z(e) : F32)

# From 0 to the nearest of [lo, lo + wide].
def Lod.out(+lo: F32, +wide: F32) -> F32:
  F32.max(F32.max(lo, (0.0 - lo - wide : F32)), 0.0)

def far(+f: From, +k: U32, +px: U32, +pz: U32) -> F32:
  +wide = U32.to_f32(Pa.wide(k))
  +x = Lod.out(west(f, k, px), wide)
  +z = Lod.out(north(f, k, pz), wide)
  +y = gap(f)
  F32.sqrt((x * x + z * z + y * y : F32))

def reaches(+f: From, +k: U32, +px: U32, +pz: U32) -> Bool:
  F32.is_le(far(f, k, px, pz), range(k))

def used(+f: From, +a: Hi.Area, +k: U32, +px: U32, +pz: U32) -> Bool:
  (Hi.touches(a, Pa.first(k, px), Pa.first(k, pz), Pa.wide(k)) && reaches(f, k, px, pz))

# ---------- The places ----------

def place(+px: U32, +pz: U32) -> U32:
  ((px .&. 7) + (pz .&. 7) * across() : U32)

# The meter x meters from meter `o`, or the one before it.
def Lod.moved(+o: U32, +x: F32) -> U32:
  Bool.pick(U32, F32.is_ge(x, 0.0), (o + F32.to_u32(x) : U32), (o - F32.to_u32((0.0 - x : F32)) - 1 : U32))

# The first square of level k that could be in range, on one axis: `o` is the render origin's meter
# and x the eye from it.
def Lod.start(+o: U32, +x: F32, +k: U32) -> U32:
  Pa.of_meter(k, (Lod.moved(o, x) - F32.to_u32(range(k)) : U32))

# Of the 8 squares from `start` on, the one whose place on the axis is i.
def Lod.wanted(+start: U32, +i: U32) -> U32:
  (start + ((i - start : U32) .&. 7) : U32)

# The 8 x 8 squares a level can use: its first on X and on Z.
type Span is Data:
  Span{px: U32, pz: U32}

def span(+f: From, +k: U32) -> Span:
  From{u, v, +e, _} = f
  Span{Lod.start(u, V.x(e), k), Lod.start(v, V.z(e), k)}

def want_x(+w: Span, +n: U32) -> U32:
  Span{x, _} = w
  Lod.wanted(x, (n .&. 7 : U32))

def want_z(+w: Span, +n: U32) -> U32:
  Span{_, z} = w
  Lod.wanted(z, (n / across() : U32))

# ---------- The squares that are ready ----------

# One bit for each place of a level.
type Mask is Data:
  Mask{lo: U32, hi: U32}

def nothing() -> Mask:
  Mask{0, 0}

def Lod.bit(+n: U32) -> U32:
  U32.shln(1, U32.to_nat((n .&. 31 : U32)))

def with_bit(m: Mask, +n: U32) -> Mask:
  Mask{+lo, +hi} = m
  Mask{Bool.pick(U32, U32.is_lt(n, 32), (lo .|. Lod.bit(n) : U32), lo), Bool.pick(U32, U32.is_lt(n, 32), hi, (hi .|. Lod.bit(n) : U32))}

def with_bit_if(c: Bool, m: Mask, +n: U32) -> Mask:
  match c:
    case True{}:
      with_bit(m, n)
    case False{}:
      m

def has_bit(m: Mask, +n: U32) -> Bool:
  Mask{lo, hi} = m
  U32.is_ne((Bool.pick(U32, U32.is_lt(n, 32), lo, hi) .&. Lod.bit(n) : U32), 0)

# Is the square of level k + 1 that this one is a quarter of ready? The coarsest are part of none.
def parent_ready(+up: Mask, +k: U32, +px: U32, +pz: U32) -> Bool:
  (U32.is_eq(k, top()) || has_bit(up, place((px / 2 : U32), (pz / 2 : U32))))

# Is quarter q of a square of level k drawn by a finer square? `down` is the mask of level k - 1. The
# quarter must be in its range, for a place there can be another square's now.
def finer(+f: From, +down: Mask, +k: U32, +px: U32, +pz: U32, +q: U32) -> Bool:
  +x = (px * 2 + (q .&. 1) : U32)
  +z = (pz * 2 + q / 2 : U32)
  (U32.is_gt(k, 0) && has_bit(down, place(x, z)) && reaches(f, (k - 1 : U32), x, z))
