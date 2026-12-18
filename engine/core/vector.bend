# Vectors and 4x4 matrices: the math every other part of the engine stands on.
#
# The names are Unreal's (FVector, FVector4, FMatrix in Runtime/Core/Public/Math/) without the F:
# Unreal's letters say which C++ base a type has (F a plain struct, U an object, A an actor), and a
# Bend type has no base. Vector is three numbers, a point or a direction in meters; Vector4 four.
# Matrices are column-major (like WebGL): Matrix{c0, c1, c2, c3} holds four columns.

import Base

type Vector is Data:
  Vector{x: F32, y: F32, z: F32}

type Vector4 is Data:
  Vector4{x: F32, y: F32, z: F32, w: F32}

type Matrix is Data:
  Matrix{c0: Vector4, c1: Vector4, c2: Vector4, c3: Vector4}

def add(a: Vector, b: Vector) -> Vector:
  Vector{ax, ay, az} = a
  Vector{bx, by, bz} = b
  Vector{(ax + bx : F32), (ay + by : F32), (az + bz : F32)}

def sub(a: Vector, b: Vector) -> Vector:
  Vector{ax, ay, az} = a
  Vector{bx, by, bz} = b
  Vector{(ax - bx : F32), (ay - by : F32), (az - bz : F32)}

def scale(a: Vector, +k: F32) -> Vector:
  Vector{x, y, z} = a
  Vector{(x * k : F32), (y * k : F32), (z * k : F32)}

def dot(a: Vector, b: Vector) -> F32:
  Vector{ax, ay, az} = a
  Vector{bx, by, bz} = b
  (ax * bx + ay * by + az * bz : F32)

def cross(a: Vector, b: Vector) -> Vector:
  Vector{+ax, +ay, +az} = a
  Vector{+bx, +by, +bz} = b
  Vector{(ay * bz - az * by : F32), (az * bx - ax * bz : F32), (ax * by - ay * bx : F32)}

def norm(+a: Vector) -> Vector:
  scale(a, (1.0 / F32.max(F32.sqrt(dot(a, a)), 0.000001) : F32))

# A 4-vector scaled, and two added: the pieces of a matrix product.
def scale4(a: Vector4, +k: F32) -> Vector4:
  Vector4{x, y, z, w} = a
  Vector4{(x * k : F32), (y * k : F32), (z * k : F32), (w * k : F32)}

def add4(a: Vector4, b: Vector4) -> Vector4:
  Vector4{ax, ay, az, aw} = a
  Vector4{bx, by, bz, bw} = b
  Vector4{(ax + bx : F32), (ay + by : F32), (az + bz : F32), (aw + bw : F32)}

# M * v: each column weighted by one component of v.
def apply(m: Matrix, v: Vector4) -> Vector4:
  Matrix{c0, c1, c2, c3} = m
  Vector4{x, y, z, w} = v
  add4(add4(scale4(c0, x), scale4(c1, y)), add4(scale4(c2, z), scale4(c3, w)))

# A * B: A applied to each column of B.
def mul(+a: Matrix, b: Matrix) -> Matrix:
  Matrix{c0, c1, c2, c3} = b
  Matrix{apply(a, c0), apply(a, c1), apply(a, c2), apply(a, c3)}

# The 16 numbers in column-major order, as WebGL reads them.
def flat(m: Matrix) -> List<F32>:
  Matrix{c0, c1, c2, c3} = m
  Vector4{ax, ay, az, aw} = c0
  Vector4{bx, by, bz, bw} = c1
  Vector4{cx, cy, cz, cw} = c2
  Vector4{dx, dy, dz, dw} = c3
  [ax, ay, az, aw, bx, by, bz, bw, cx, cy, cz, cw, dx, dy, dz, dw]

# One component of a vector.
def x(v: Vector) -> F32:
  Vector{a, _, _} = v
  a

def y(v: Vector) -> F32:
  Vector{_, b, _} = v
  b

def z(v: Vector) -> F32:
  Vector{_, _, c} = v
  c

# The x, y, z of a 4-vector (dropping w).
def xyz(v: Vector4) -> Vector:
  Vector4{a, b, c, _} = v
  Vector{a, b, c}

# The distance between two points.
def dist(+a: Vector, +b: Vector) -> F32:
  +d = sub(a, b)
  F32.sqrt(dot(d, d))
