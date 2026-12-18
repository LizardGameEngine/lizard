# Height: how high the ground is at a place. One pure function answers, and everything that needs
# the ground asks it: the picture, the feet, the camera, and a server later.
#
#   noise(hill, u, v)      the shape of the hills at a point of the World, from 0 to 1
#   rise(a, u, v)          the ground's height there, in meters
#   at(g, p)               the same at any Place, between the points too
#   under(u, x, z)         the same in meters from a Place, as physics and the camera work
#   climb(u, x, z)         how much it rises in a meter along X and along Z there
#
# The World has a point of ground on every whole meter. Between four of them the ground is two
# triangles, the two that are drawn (Engine/Source/Runtime/Renderer/mesh.bend's plane cuts a square the same way), so
# what stands on the ground stands on what is seen. Jolt's HeightFieldShape::ProjectOntoSurface
# answers the same way, with its squares cut along the other diagonal.
#
# The hills are gradient noise (Perlin's), five sizes added: each is half as wide and half as high as
# the one before. They come from the World's seed (Engine/Source/Runtime/Engine/Scene/world.bend) and the point's own
# meter, and nothing else: no map is saved, and the same place gives the same hill on any machine.
# Meters are whole U32 numbers, so a hill is as exact a thousand kilometers away as at the origin.
#
# An endless Landscape has no border. Along the border of any other the ground goes down to the World's
# own (y = 0) over a quarter of its side, so it never ends in a cliff.
#
# References: Engine/Docs/references/terrain.md.
#
# Limits now:
# - One height a point: no caves, no overhangs, no bridges.
# - Changing a hill's width moves the hills, all but those at the World's origin.
# - The hills are rolling hills everywhere: no erosion, no rivers.

import Base
import ../Core/vector.bend as V
import ../Core/place.bend as Pl
import ../Engine/Scene/world.bend as W
import ../Engine/Components/landscape.bend as Ls

# ---------- Meters ----------

# The number of the meter at the World's origin: half of what a U32 holds, so it counts both ways.
def zero() -> U32: 2147483648

# The meter a coordinate is in: x meters inside a cell.
def meter(+cell: U32, +x: F32) -> U32:
  ((cell - Pl.center()) * F32.to_u32(Pl.size()) + F32.to_u32(F32.floor(x)) + zero() : U32)

def Height.pick(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

def Height.pick_u(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

# ---------- Noise ----------

# A number as good as random for a corner of the grid: the coordinates times large primes, stirred
# by MurmurHash3's last step. Whole numbers only, so it is the same on every machine.
def Height.stir(+h: U32) -> U32:
  +a = ((h .^. (h >> 16n)) * 2246822507 : U32)
  +b = ((a .^. (a >> 13n)) * 3266489909 : U32)
  (b .^. (b >> 16n) : U32)

def Height.random(+i: U32, +j: U32, +seed: U32) -> U32:
  Height.stir(((i * 2376512323) .^. (j * 3625334849) .^. (seed * 3407524639) : U32))

# The slope of a corner, from its random number, along (x, z) from that corner.
def Height.pull(+r: U32, +x: F32, +z: F32) -> F32:
  +gx = (U32.to_f32((r .&. 65535 : U32)) / 32767.5 - 1.0 : F32)
  +gz = (U32.to_f32((r >> 16n : U32)) / 32767.5 - 1.0 : F32)
  (gx * x + gz * z : F32)

# 0 to 1 with no slope and no bend at either end (Perlin's improved noise).
def Height.ease(+t: F32) -> F32:
  (t * t * t * (t * (t * 6.0 - 15.0) + 10.0) : F32)

def Height.mix(+a: F32, +b: F32, +t: F32) -> F32:
  (a + (b - a) * t : F32)

def Height.corners(+i: U32, +j: U32, +x: F32, +z: F32, +seed: U32) -> F32:
  +i1 = (i + 1 : U32)
  +j1 = (j + 1 : U32)
  +x1 = (x - 1.0 : F32)
  +z1 = (z - 1.0 : F32)
  +t = Height.ease(x)
  Height.mix(
    Height.mix(Height.pull(Height.random(i, j, seed), x, z), Height.pull(Height.random(i1, j, seed), x1, z), t),
    Height.mix(Height.pull(Height.random(i, j1, seed), x, z1), Height.pull(Height.random(i1, j1, seed), x1, z1), t),
    Height.ease(z))

# Which square of a grid `w` meters wide a meter is in, counted from the origin both ways.
def Height.square(+u: U32, +w: U32) -> U32:
  Height.pick_u(U32.is_ge(u, zero()), ((u - zero()) / w : U32), (0 - ((zero() - u) + w - 1) / w : U32))

def Height.layer(+u: U32, +v: U32, +w: U32, +seed: U32) -> F32:
  +i = Height.square(u, w)
  +j = Height.square(v, w)
  Height.corners(i, j, (U32.to_f32((u - zero() - i * w : U32)) / U32.to_f32(w) : F32), (U32.to_f32((v - zero() - j * w : U32)) / U32.to_f32(w) : F32), seed)

# Gradient noise is 0 on the corners of its grid. The first grid has the World's origin in the middle
# of a square, and each other starts 3/8 of its width farther than the one before, so their corners
# do not meet.
def Height.layers(n: Nat, +k: U32, +u: U32, +v: U32, +w: U32, +high: F32, +sum: F32) -> F32:
  match n:
    case 0n:
      sum
    case 1n+m:
      +shift = ((w * (k * 3 + 4)) / 8 : U32)
      Height.layers(m, (k + 1 : U32), u, v, U32.max((w / 2 : U32), 1), (high / 2.0 : F32),
        (sum + high * Height.layer((u + shift : U32), (v + shift : U32), w, (W.seed() + k : U32)) : F32))

def layers() -> Nat: 5n

# Round at both ends, so a top and a hollow are never cut flat.
def Height.gently(+t: F32) -> F32:
  (t * t * (3.0 - 2.0 * t) : F32)

# The shape of the hills at meter (u, v) for hills `hill` meters wide: 0 is the lowest ground and 1
# the highest. The layers add up to between -1 and 1, and rarely past half of it.
def noise(+hill: U32, +u: U32, +v: U32) -> F32:
  Height.gently(F32.clamp((Height.layers(layers(), 0, u, v, hill, 1.0, 0.0) + 0.5 : F32), 0.0, 1.0))

# ---------- The ground of a Landscape ----------

# The square a Landscape covers: its first meter on X and on Z, its side, how high its actor stands,
# and its hills. An endless one is everywhere, and its square says nothing.
type Area is Data:
  Area{u: U32, v: U32, side: U32, y: F32, height: F32, hill: U32, endless: Bool}

# The part of the side the ground takes to go down to the World's.
def border(+side: U32) -> F32:
  (U32.to_f32(side) / 4.0 : F32)

def area(+p: Pl.Place, +l: Ls.Landscape) -> Area:
  +half = (Ls.size(l) / 2.0 : F32)
  +q = Pl.move(p, V.Vector{(0.5 - half : F32), 0.0, (0.5 - half : F32)})
  +m = Pl.local(q)
  Area{meter(Pl.cell_x(q), V.x(m)), meter(Pl.cell_z(q), V.z(m)), F32.to_u32(Ls.size(l)), V.y(m), Ls.height(l), F32.to_u32(Ls.hill(l)), Ls.is_endless(l)}

# How much of the hills is left at a meter: 1 inside, 0 on the border and outside.
def Height.left_in(inside: Bool, +far: U32, +side: U32) -> F32:
  match inside:
    case True{}:
      Height.gently(F32.min((U32.to_f32(U32.min(far, (side - far : U32))) / border(side) : F32), 1.0))
    case False{}:
      0.0

def left(+u: U32, +from: U32, +side: U32) -> F32:
  +far = (u - from : U32)
  Height.left_in(U32.is_le(far, side), far, side)

def Height.raised(flat: Bool, +a: Area, +e: F32, +u: U32, +v: U32) -> F32:
  match flat:
    case True{}:
      0.0
    case False{}:
      Area{_, _, _, y, h, +w, _} = a
      (e * (y + h * noise(w, u, v)) : F32)

def Height.rise_in(endless: Bool, +a: Area, +u: U32, +v: U32) -> F32:
  match endless:
    case True{}:
      Height.raised(False{}, a, 1.0, u, v)
    case False{}:
      Area{+u0, +v0, +side, _, _, _, _} = a
      +e = (left(u, u0, side) * left(v, v0, side) : F32)
      Height.raised(F32.is_le(e, 0.0), a, e, u, v)

def is_endless(+a: Area) -> Bool:
  Area{_, _, _, _, _, _, e} = a
  e

# The lowest and the highest the ground can be. Around a Landscape with a border it goes to 0.
def low(+a: Area) -> F32:
  Area{_, _, _, +y, _, _, e} = a
  Height.pick(e, y, F32.min(y, 0.0))

def top(+a: Area) -> F32:
  Area{_, _, _, +y, +h, _, e} = a
  Height.pick(e, (y + h : F32), F32.max((y + h : F32), 0.0))

# Does the ground cover some of the square that starts at meter (u, v), `wide` meters on a side?
def touches(+a: Area, +u: U32, +v: U32, +wide: U32) -> Bool:
  Area{+u0, +v0, +side, _, _, _, e} = a
  (e || (U32.is_lt(u, (u0 + side : U32)) && U32.is_lt(v, (v0 + side : U32)) && U32.is_gt((u + wide : U32), u0) && U32.is_gt((v + wide : U32), v0)))

# The ground's height at meter (u, v).
def rise(+a: Area, +u: U32, +v: U32) -> F32:
  Height.rise_in(is_endless(a), a, u, v)

# ---------- The ground of the World ----------

type Ground is Data:
  Ground.Flat{}          # the plane y = 0 (Engine/Source/Runtime/Engine/Scene/world.bend)
  Ground.Hills{area: Area}

# On the triangle of a corner of height c, between its neighbors b (along X) and d (along Z), x and z
# of the way to them.
def Height.slanted(+c: F32, +b: F32, +d: F32, +x: F32, +z: F32) -> F32:
  (c + (b - c) * x + (d - c) * z : F32)

# Inside a square of one meter: the triangle of its first corner, or of its last.
def Height.triangle(first: Bool, +a: Area, +u: U32, +v: U32, +x: F32, +z: F32) -> F32:
  match first:
    case True{}:
      Height.slanted(rise(a, u, v), rise(a, (u + 1 : U32), v), rise(a, u, (v + 1 : U32)), x, z)
    case False{}:
      Height.slanted(rise(a, (u + 1 : U32), (v + 1 : U32)), rise(a, u, (v + 1 : U32)), rise(a, (u + 1 : U32), v), (1.0 - x : F32), (1.0 - z : F32))

def Height.on(+a: Area, +p: Pl.Place) -> F32:
  +m = Pl.local(p)
  +x = (V.x(m) - F32.floor(V.x(m)) : F32)
  +z = (V.z(m) - F32.floor(V.z(m)) : F32)
  Height.triangle(F32.is_le((x + z : F32), 1.0), a, meter(Pl.cell_x(p), V.x(m)), meter(Pl.cell_z(p), V.z(m)), x, z)

# The ground's height at a place, whatever the place's own height is.
def at(+g: Ground, +p: Pl.Place) -> F32:
  match g:
    case Ground.Flat{}:
      0.0
    case Ground.Hills{a}:
      Height.on(a, Pl.settle(p))

# The ground measured from a Place, in meters along X and Z. Heights stay the World's.
type Under is Data:
  Under{ground: Ground, origin: Pl.Place}

def flat() -> Under:
  Under{Ground.Flat{}, Pl.origin()}

def Height.is_plane(g: Ground) -> Bool:
  match g:
    case Ground.Flat{}:
      True{}
    case Ground.Hills{_}:
      False{}

def is_flat(+u: Under) -> Bool:
  Under{g, _} = u
  Height.is_plane(g)

def under(+u: Under, +x: F32, +z: F32) -> F32:
  Under{g, o} = u
  at(g, Pl.move(o, V.Vector{x, 0.0, z}))

# How much the triangle under a point rises in a meter, along X and along Z.
type Climb is Data:
  Climb{x: F32, z: F32}

def Height.climb_in(first: Bool, +a: Area, +u: U32, +v: U32) -> Climb:
  match first:
    case True{}:
      +c = rise(a, u, v)
      Climb{(rise(a, (u + 1 : U32), v) - c : F32), (rise(a, u, (v + 1 : U32)) - c : F32)}
    case False{}:
      +c = rise(a, (u + 1 : U32), (v + 1 : U32))
      Climb{(c - rise(a, u, (v + 1 : U32)) : F32), (c - rise(a, (u + 1 : U32), v) : F32)}

def Height.climb_at(+a: Area, +p: Pl.Place) -> Climb:
  +m = Pl.local(p)
  Height.climb_in(F32.is_le((V.x(m) - F32.floor(V.x(m)) + V.z(m) - F32.floor(V.z(m)) : F32), 1.0), a, meter(Pl.cell_x(p), V.x(m)), meter(Pl.cell_z(p), V.z(m)))

def climb(+u: Under, +x: F32, +z: F32) -> Climb:
  Under{g, o} = u
  match g:
    case Ground.Flat{}:
      Climb{0.0, 0.0}
    case Ground.Hills{a}:
      Height.climb_at(a, Pl.settle(Pl.move(o, V.Vector{x, 0.0, z})))
