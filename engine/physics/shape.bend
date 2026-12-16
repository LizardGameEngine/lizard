# The shapes a solid thing may have: what collision works with, in place of the mesh that is drawn.
#
#   Box{size}                 its sides, in meters, along the thing's own axes
#   Sphere{radius}
#   Capsule{radius, height}   standing on the thing's own Y; height is the whole of it, both round
#                             ends counted (Unity's CapsuleCollider)
#
# They are the first three every engine has (Unity's Box, Sphere and Capsule Collider; Jolt's
# BoxShape, SphereShape, CapsuleShape). A shape is in the thing's own meters: the thing's Transform
# places it, turns it and scales it, as it does its mesh.
#
# fit(kind, box) is the shape of a kind around a box: the numbers of a new collider come from what
# the thing looks like, as Unity fits a BoxCollider to the mesh beside it.
#
# Limits now:
# - No shape from a mesh's triangles and no hull: a hollow or bent thing needs several things, each
#   with its own shape.
# - A capsule stands along Y only.
# - Only a character walking meets shapes (engine/physics/walk.bend): things do not fall, roll or
#   push each other.

import Base
import ../core/vec.bend as V
import ../core/ray.bend as R

type Shape is Data:
  Shape.Box{size: V.V3}
  Shape.Sphere{radius: F32}
  Shape.Capsule{radius: F32, height: F32}

# The kinds by name, in the order a menu shows them; kind(s) is a shape's place among them.
def kinds() -> List<&2, String>:
  ["Box", "Sphere", "Capsule"]

def kind(s: Shape) -> U32:
  match s:
    case Shape.Box{_}:
      0
    case Shape.Sphere{_}:
      1
    case Shape.Capsule{_, _}:
      2

# ---------- Around a box ----------

# The sides of the box around something, and its middle. Nothing to be around (a thing that is not
# drawn) is the World's one meter, at the thing's own origin.
def Shape.sides_if(empty: Bool, +b: R.Box) -> V.V3:
  match empty:
    case True{}:
      V.V3{1.0, 1.0, 1.0}
    case False{}:
      R.Box{lo, hi} = b
      V.sub(hi, lo)

def sides(+b: R.Box) -> V.V3:
  Shape.sides_if(R.is_empty(b), b)

def Shape.middle_if(empty: Bool, +b: R.Box) -> V.V3:
  match empty:
    case True{}:
      V.V3{0.0, 0.0, 0.0}
    case False{}:
      R.Box{lo, hi} = b
      V.scale(V.add(lo, hi), 0.5)

def middle(+b: R.Box) -> V.V3:
  Shape.middle_if(R.is_empty(b), b)

def Shape.half(+x: F32) -> F32:
  (x / 2.0 : F32)

# A capsule is never shorter than its two round ends: it is a sphere then.
def capsule(+radius: F32, +height: F32) -> Shape:
  Shape.Capsule{radius, F32.max(height, (radius * 2.0 : F32))}

# The shape of kind k around a box with these sides.
def Shape.around(+k: U32, +v: V.V3) -> Shape:
  match k:
    case 0:
      Shape.Box{v}
    case 1:
      Shape.Sphere{Shape.half(F32.max(V.x(v), F32.max(V.y(v), V.z(v))))}
    case _:
      capsule(Shape.half(F32.max(V.x(v), V.z(v))), V.y(v))

def fit(+k: U32, +b: R.Box) -> Shape:
  Shape.around(k, sides(b))

# ---------- Its numbers ----------

# A shape's numbers by name, in order: what an editor shows and sets.
type Number is Data:
  Number{name: String, value: F32}

def numbers(s: Shape) -> List<&2, Number>:
  match s:
    case Shape.Box{+v}:
      [Number{"X", V.x(v)}, Number{"Y", V.y(v)}, Number{"Z", V.z(v)}]
    case Shape.Sphere{r}:
      [Number{"Radius", r}]
    case Shape.Capsule{r, h}:
      [Number{"Radius", r}, Number{"Height", h}]

def Shape.with_side(+v: V.V3, +n: U32, +x: F32) -> V.V3:
  V.V3{+a, +b, +c} = v
  match n:
    case 0:
      V.V3{x, b, c}
    case 1:
      V.V3{a, x, c}
    case 2:
      V.V3{a, b, x}
    case _:
      v

def Shape.with_capsule(+n: U32, +r: F32, +h: F32, +x: F32) -> Shape:
  match n:
    case 0:
      capsule(x, h)
    case 1:
      capsule(r, x)
    case _:
      Shape.Capsule{r, h}

def Shape.with_radius(+n: U32, +r: F32, +x: F32) -> Shape:
  match n:
    case 0:
      Shape.Sphere{x}
    case _:
      Shape.Sphere{r}

def Shape.set(+s: Shape, +n: U32, +x: F32) -> Shape:
  match s:
    case Shape.Box{v}:
      Shape.Box{Shape.with_side(v, n, x)}
    case Shape.Sphere{r}:
      Shape.with_radius(n, r, x)
    case Shape.Capsule{r, h}:
      Shape.with_capsule(n, r, h, x)

def Shape.set_if(fine: Bool, +s: Shape, +n: U32, +x: F32) -> Shape:
  match fine:
    case True{}:
      Shape.set(s, n, x)
    case False{}:
      s

# A box may be flat (a plane's is 0 tall); a round shape with no radius or height is no shape.
def Shape.fine(+s: Shape, +x: F32) -> Bool:
  match s:
    case Shape.Box{_}:
      F32.is_ge(x, 0.0)
    case _:
      F32.is_gt(x, 0.0)

# The shape with its number n set to x. A size a shape cannot have changes nothing.
def with_number(+s: Shape, +n: U32, +x: F32) -> Shape:
  Shape.set_if(Shape.fine(s, x), s, n, x)
