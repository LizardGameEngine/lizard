# A scene pose keeps large-world translation apart from its linear matrix.
# The linear matrix preserves shear from composing rotated, non-uniform scales.
# The quaternion preserves the orientation used by scripts, independently of scale.
#
# Limits now:
# - A local Transform stores position, rotation and scale. It cannot store shear.
# - World scale reports the lengths of the three transformed basis vectors.

import Base
import ../core/vec.bend as V
import ../core/quat.bend as Q
import ../core/transform.bend as Tr
import ./place.bend as Pl

type Pose is Data:
  Pose{position: Pl.Place, rotation: Q.Q, basis: V.M4}

def position(+p: Pose) -> Pl.Place:
  Pose{x, _, _} = p
  x

def rotation(+p: Pose) -> Q.Q:
  Pose{_, r, _} = p
  r

def basis(+p: Pose) -> V.M4:
  Pose{_, _, b} = p
  b

def components(+a: V.V3, +b: V.V3, +c: V.V3) -> V.M4:
  V.M4{V.V4{V.x(a), V.y(a), V.z(a), 0.0}, V.V4{V.x(b), V.y(b), V.z(b), 0.0}, V.V4{V.x(c), V.y(c), V.z(c), 0.0}, V.V4{0.0, 0.0, 0.0, 1.0}}

def linear(+t: Tr.Transform) -> V.M4:
  Tr.place(Q.to_m4(Tr.rotation(t)), V.V3{0.0, 0.0, 0.0}, Tr.scale(t))

def root(+p: Pl.Place, +t: Tr.Transform) -> Pose:
  Pose{p, Tr.rotation(t), linear(t)}

def vector(m: V.M4, +v: V.V3) -> V.V3:
  V.xyz(V.apply(m, V.V4{V.x(v), V.y(v), V.z(v), 0.0}))

def child(+p: Pose, +local: Tr.Transform) -> Pose:
  Pose{Pl.move(position(p), vector(basis(p), Tr.position(local))), Q.normalize(Q.mul(rotation(p), Tr.rotation(local))), V.mul(basis(p), linear(local))}

def Spatial.translated(b: V.M4, +v: V.V3) -> V.M4:
  V.M4{a, b, c, _} = b
  V.M4{a, b, c, V.V4{V.x(v), V.y(v), V.z(v), 1.0}}

def matrix(+p: Pose, +origin: Pl.Place) -> V.M4:
  Spatial.translated(basis(p), Pl.delta(origin, position(p)))

def Spatial.length(+v: V.V3) -> F32:
  F32.sqrt(V.dot(v, v))

def Spatial.scale(m: V.M4) -> V.V3:
  V.M4{a, b, c, _} = m
  V.V3{Spatial.length(V.xyz(a)), Spatial.length(V.xyz(b)), Spatial.length(V.xyz(c))}

def scale(+p: Pose) -> V.V3:
  Spatial.scale(basis(p))

def approximate(+p: Pose) -> Tr.Transform:
  Tr.Transform{Pl.delta(Pl.origin(), position(p)), rotation(p), scale(p)}

def positive_scale(+s: V.V3) -> Bool:
  (F32.is_gt(V.x(s), 0.0) && F32.is_gt(V.y(s), 0.0) && F32.is_gt(V.z(s), 0.0))

# The rows of the inverse, before dividing by the determinant.
type Inverse is Data:
  Inverse{x: V.V3, y: V.V3, z: V.V3, determinant: F32}

def inverse(m: V.M4) -> Inverse:
  V.M4{+a, +b, +c, _} = m
  +x = V.cross(V.xyz(b), V.xyz(c))
  Inverse{x, V.cross(V.xyz(c), V.xyz(a)), V.cross(V.xyz(a), V.xyz(b)), V.dot(V.xyz(a), x)}

def invertible(+i: Inverse) -> Bool:
  Inverse{_, _, _, d} = i
  (F32.is_lt(d, 0.0) || F32.is_gt(d, 0.0))

def unvector(i: Inverse, +v: V.V3) -> V.V3:
  Inverse{x, y, z, +d} = i
  V.V3{(V.dot(x, v) / d : F32), (V.dot(y, v) / d : F32), (V.dot(z, v) / d : F32)}

def Spatial.unbasis(+i: Inverse, b: V.M4) -> V.M4:
  V.M4{x, y, z, _} = b
  components(unvector(i, V.xyz(x)), unvector(i, V.xyz(y)), unvector(i, V.xyz(z)))

# Compare each column independently. The tolerance is the core transform tests' F32 tolerance.
def Spatial.same_column(+a: V.V4, +b: V.V4) -> Bool:
  +x = V.xyz(a)
  +y = V.xyz(b)
  F32.is_le(V.dist(x, y), (0.0001 * F32.max(Spatial.length(x), Spatial.length(y)) : F32))

def Spatial.same_basis(a: V.M4, b: V.M4) -> Bool:
  V.M4{x, y, z, _} = a
  V.M4{u, v, w, _} = b
  (Spatial.same_column(x, u) && Spatial.same_column(y, v) && Spatial.same_column(z, w))

def Spatial.fit(ok: Bool, t: Tr.Transform) -> Maybe<&2, Tr.Transform>:
  match ok:
    case True{}:
      Some{t}
    case False{}:
      None{}

def Spatial.relative_in(ok: Bool, +world: Pose, +parent: Pose, +i: Inverse) -> Maybe<&2, Tr.Transform>:
  match ok:
    case False{}:
      None{}
    case True{}:
      +b = Spatial.unbasis(i, basis(world))
      +r = Q.normalize(Q.mul(Q.conj(rotation(parent)), rotation(world)))
      +s = Spatial.scale(b)
      +t : Tr.Transform = Tr.Transform{unvector(i, Pl.delta(position(parent), position(world))), r, s}
      Spatial.fit((positive_scale(s) && Spatial.same_basis(b, linear(t))), t)

# A local TRS that recomposes to world relative to parent, if representable.
def relative(+world: Pose, +parent: Pose) -> Maybe<&2, Tr.Transform>:
  +i = inverse(basis(parent))
  Spatial.relative_in(invertible(i), world, parent, i)
