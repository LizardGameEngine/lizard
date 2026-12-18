# Standard indexed meshes in the World's coordinate system (Engine/Docs/world.txt).
# Each pivot is centered. Y is up, and the plane lies on XZ. A scene instance
# supplies its own Transform and material.
#
# Limits now:
# - One size and tessellation per kind. Resize an instance with Transform.
# - Meshes carry positions and triangle indices. They have no UVs, normals,
#   or collision data.

import Base
import ./mesh.bend as M

type Primitive is Data:
  Primitive.Cube{}
  Primitive.Sphere{}
  Primitive.Capsule{}
  Primitive.Cylinder{}
  Primitive.Plane{}
  Primitive.Cone{}

def kinds() -> List<&2, Primitive>:
  [Primitive.Cube{}, Primitive.Sphere{}, Primitive.Capsule{}, Primitive.Cylinder{}, Primitive.Plane{}, Primitive.Cone{}]

# The constructor names are also the prefab save keys.
def name(kind: Primitive) -> String:
  match kind:
    case Primitive.Cube{}:
      "Cube"
    case Primitive.Sphere{}:
      "Sphere"
    case Primitive.Capsule{}:
      "Capsule"
    case Primitive.Cylinder{}:
      "Cylinder"
    case Primitive.Plane{}:
      "Plane"
    case Primitive.Cone{}:
      "Cone"

def unit() -> F32: 1.0     # the World's one-meter grid step
def radius() -> F32: (unit() / 2.0 : F32)

# Six outward faces, each made of two triangles sharing the eight corners.
def cube() -> M.Mesh:
  +h = radius()
  +lo = (0.0 - h : F32)
  M.Mesh{
    [lo, lo, lo, h, lo, lo, h, h, lo, lo, h, lo,
     lo, lo, h, h, lo, h, h, h, h, lo, h, h],
    [0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7,
     0, 4, 7, 0, 7, 3, 1, 2, 6, 1, 6, 5,
     0, 1, 5, 0, 5, 4, 3, 7, 6, 3, 6, 2]}

# Sixteen segments give four per quadrant. At the standard half-meter
# radius the chord falls less than one centimeter inside the circle.
# Use the same angular step along a spherical profile.
def segments() -> U32: 16
def quarter_steps() -> U32: (segments() / 4 : U32)

type Ring is Data:
  Ring{y: F32, radius: F32}

type Direction is Data:
  Direction{x: F32, z: F32}

def directions(fuel: Nat, +i: U32, +step: F32) -> List<&2, Direction>:
  match fuel:
    case 0n:
      Nil{}
    case 1n+p:
      +a = (step * U32.to_f32(i) : F32)
      Direction{F32.cos(a), F32.sin(a)} <> directions(p, (i + 1 : U32), step)

# The profile lists positive-radius rings from bottom to top. The first and
# last vertices sit on the axis, closing the mesh with two triangle fans.
def ring_vertices(ds: List<&2, Direction>, +y: F32, +r: F32, rest: List<&2, F32>) -> List<&2, F32>:
  match ds:
    case Nil{}:
      rest
    case Con{Direction{x, z}, t}:
      (r * x : F32) <> y <> (r * z : F32) <> ring_vertices(t, y, r, rest)

def profile_vertices(rs: List<&2, Ring>, +ds: List<&2, Direction>, +top: F32) -> List<&2, F32>:
  match rs:
    case Nil{}:
      [0.0, top, 0.0]
    case Con{Ring{y, r}, t}:
      ring_vertices(ds, y, r, profile_vertices(t, ds, top))

def fan_face(up: Bool, center: U32, a: U32, b: U32, rest: List<&2, U32>) -> List<&2, U32>:
  match up:
    case True{}:
      center <> b <> a <> rest
    case False{}:
      center <> a <> b <> rest

def fan(fuel: Nat, +i: U32, +n: U32, +base: U32, +center: U32, +up: Bool, rest: List<&2, U32>) -> List<&2, U32>:
  match fuel:
    case 0n:
      rest
    case 1n+p:
      +a = (base + i : U32)
      +b = (base + ((i + 1 : U32) % n : U32) : U32)
      fan_face(up, center, a, b, fan(p, (i + 1 : U32), n, base, center, up, rest))

def strip(fuel: Nat, +i: U32, +n: U32, +base: U32, rest: List<&2, U32>) -> List<&2, U32>:
  match fuel:
    case 0n:
      rest
    case 1n+p:
      +a = (base + i : U32)
      +b = (a + n : U32)
      +d = (base + ((i + 1 : U32) % n : U32) : U32)
      +c = (d + n : U32)
      a <> b <> c <> a <> c <> d <> strip(p, (i + 1 : U32), n, base, rest)

def profile_indices(fuel: Nat, +n: U32, +base: U32) -> List<&2, U32>:
  match fuel:
    case 0n:
      fan(U32.to_nat(n), 0, n, base, (base + n : U32), True{}, Nil{})
    case 1n+p:
      strip(U32.to_nat(n), 0, n, base, profile_indices(p, n, (base + n : U32)))

def round_mesh(+n: U32, +bottom: F32, first: Ring, +other: List<&2, Ring>, +top: F32) -> M.Mesh:
  +step = ((2.0 * F32.pi() : F32) / U32.to_f32(n) : F32)
  +ds = directions(U32.to_nat(n), 0, step)
  M.Mesh{
    0.0 <> bottom <> 0.0 <> profile_vertices(first <> other, ds, top),
    fan(U32.to_nat(n), 0, n, 1, 0, False{}, profile_indices(List.length(&2, Ring, other), n, 1))}

def arc_ring(+angle: F32, +y: F32, +r: F32) -> Ring:
  Ring{(y + (r * F32.sin(angle) : F32) : F32), (r * F32.cos(angle) : F32)}

def arc(fuel: Nat, +i: U32, +start: F32, +step: F32, +y: F32, +r: F32, rest: List<&2, Ring>) -> List<&2, Ring>:
  match fuel:
    case 0n:
      rest
    case 1n+p:
      +a = (start + (step * U32.to_f32(i) : F32) : F32)
      arc_ring(a, y, r) <> arc(p, (i + 1 : U32), start, step, y, r, rest)

def sphere() -> M.Mesh:
  +r = radius()
  +lo = (0.0 - r : F32)
  +q = quarter_steps()
  +step = (F32.pi() / U32.to_f32((2 * q : U32)) : F32)
  +south = (0.0 - (F32.pi() / 2.0 : F32) : F32)
  +first = arc_ring((south + step : F32), 0.0, r)
  +other = arc(U32.to_nat((2 * q - 2 : U32)), 2, south, step, 0.0, r, Nil{})
  round_mesh(segments(), lo, first, other, r)

def capsule() -> M.Mesh:
  +r = radius()
  +end = unit()
  +lo = (0.0 - end : F32)
  +seam = (0.0 - r : F32)
  +q = quarter_steps()
  +inside = U32.to_nat((q - 1 : U32))
  +south = (0.0 - (F32.pi() / 2.0 : F32) : F32)
  +step = (F32.pi() / U32.to_f32((2 * q : U32)) : F32)
  +upper = {Ring{r, r} <> arc(inside, 1, 0.0, step, r, r, Nil{}) : List<&2, Ring>}
  +first = arc_ring((south + step : F32), seam, r)
  +lower = arc(U32.to_nat((q - 2 : U32)), 2, south, step, seam, r, Ring{seam, r} <> upper)
  round_mesh(segments(), lo, first, lower, end)

def mesh(kind: Primitive) -> M.Mesh:
  match kind:
    case Primitive.Cube{}:
      cube()
    case Primitive.Sphere{}:
      sphere()
    case Primitive.Capsule{}:
      capsule()
    case Primitive.Cylinder{}:
      +h = unit()
      +lo = (0.0 - h : F32)
      round_mesh(segments(), lo, Ring{lo, radius()}, [Ring{h, radius()}], h)
    case Primitive.Plane{}:
      M.plane(unit(), 1)
    case Primitive.Cone{}:
      +h = unit()
      +lo = (0.0 - h : F32)
      round_mesh(segments(), lo, Ring{lo, radius()}, Nil{}, h)
