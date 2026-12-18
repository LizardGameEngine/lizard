# Matrix3x4: where a bone or an actor is, as one flat value of 12 numbers.
#
# A 4x4 matrix that only turns, stretches and moves has a last row of 0 0 0 1. This leaves that row
# out and keeps the rest in one value, three axes and a position, where vector.bend's Matrix is a value with
# four more inside. A character is hundreds of these products in a frame, and the row and the values
# inside were most of their cost. The same as Unreal's FMatrix3x4 and ozz-animation's Float4x4 with
# its last row known.
#
# The sums are in the order vector.bend's mul does them, so the numbers are the same ones.
#
# Limits now:
# - It cannot hold a perspective (Cam.proj): that stays a Matrix.
# - inverse() is for a turn and a move: a matrix that stretches needs another.

import Base
import ./vector.bend as V
import ./quat.bend as Q
import ./transform.bend as Tr

# The axes X (a), Y (b) and Z (c), and the position (d).
type Matrix3x4 is Data:
  Matrix3x4{ax: F32, ay: F32, az: F32, bx: F32, by: F32, bz: F32, cx: F32, cy: F32, cz: F32, dx: F32, dy: F32, dz: F32}

def identity() -> Matrix3x4:
  Matrix3x4{1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0}

def of_m4(m: V.Matrix) -> Matrix3x4:
  V.Matrix{a, b, c, d} = m
  V.Vector4{ax, ay, az, _} = a
  V.Vector4{bx, by, bz, _} = b
  V.Vector4{cx, cy, cz, _} = c
  V.Vector4{dx, dy, dz, _} = d
  Matrix3x4{ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz}

# b first, then a.
def mul(a: Matrix3x4, b: Matrix3x4) -> Matrix3x4:
  Matrix3x4{+ax, +ay, +az, +bx, +by, +bz, +cx, +cy, +cz, +dx, +dy, +dz} = a
  Matrix3x4{+x0, +y0, +z0, +x1, +y1, +z1, +x2, +y2, +z2, +x3, +y3, +z3} = b
  Matrix3x4{
    (ax * x0 + bx * y0 + cx * z0 : F32), (ay * x0 + by * y0 + cy * z0 : F32), (az * x0 + bz * y0 + cz * z0 : F32),
    (ax * x1 + bx * y1 + cx * z1 : F32), (ay * x1 + by * y1 + cy * z1 : F32), (az * x1 + bz * y1 + cz * z1 : F32),
    (ax * x2 + bx * y2 + cx * z2 : F32), (ay * x2 + by * y2 + cy * z2 : F32), (az * x2 + bz * y2 + cz * z2 : F32),
    ((ax * x3 + bx * y3) + (cx * z3 + dx) : F32), ((ay * x3 + by * y3) + (cy * z3 + dy) : F32), ((az * x3 + bz * y3) + (cz * z3 + dz) : F32)}

# A Transform's matrix: stretched, turned, moved (Tr.to_m4).
def of(t: Tr.Transform) -> Matrix3x4:
  Tr.Transform{p, r, s} = t
  V.Vector{px, py, pz} = p
  Q.Quat{+x, +y, +z, +w} = r
  V.Vector{+sx, +sy, +sz} = s
  Matrix3x4{
    ((1.0 - 2.0 * (y * y + z * z)) * sx : F32), ((2.0 * (x * y + w * z)) * sx : F32), ((2.0 * (x * z - w * y)) * sx : F32),
    ((2.0 * (x * y - w * z)) * sy : F32), ((1.0 - 2.0 * (x * x + z * z)) * sy : F32), ((2.0 * (y * z + w * x)) * sy : F32),
    ((2.0 * (x * z + w * y)) * sz : F32), ((2.0 * (y * z - w * x)) * sz : F32), ((1.0 - 2.0 * (x * x + y * y)) * sz : F32),
    px, py, pz}

# What takes it back, for a matrix that turns and moves: its turn transposed.
def inverse(m: Matrix3x4) -> Matrix3x4:
  Matrix3x4{+a, +b, +c, +d, +e, +f, +g, +h, +i, +x, +y, +z} = m
  Matrix3x4{a, d, g, b, e, h, c, f, i,
    (0.0 - (a * x + b * y + c * z) : F32), (0.0 - (d * x + e * y + f * z) : F32), (0.0 - (g * x + h * y + i * z) : F32)}

# Its 16 numbers in an array from `at` on, column by column, as the GPU reads a matrix.
def put(m: Matrix3x4, +at: U32, buf: Array<F32>) -> Array<F32>:
  Matrix3x4{ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz} = m
  a0 = Array.set(F32, Array.set(F32, Array.set(F32, Array.set(F32, buf, at, ax), (at + 1 : U32), ay), (at + 2 : U32), az), (at + 3 : U32), 0.0)
  a1 = Array.set(F32, Array.set(F32, Array.set(F32, Array.set(F32, a0, (at + 4 : U32), bx), (at + 5 : U32), by), (at + 6 : U32), bz), (at + 7 : U32), 0.0)
  a2 = Array.set(F32, Array.set(F32, Array.set(F32, Array.set(F32, a1, (at + 8 : U32), cx), (at + 9 : U32), cy), (at + 10 : U32), cz), (at + 11 : U32), 0.0)
  Array.set(F32, Array.set(F32, Array.set(F32, Array.set(F32, a2, (at + 12 : U32), dx), (at + 13 : U32), dy), (at + 14 : U32), dz), (at + 15 : U32), 1.0)
