# Numerical tests of Engine/Source/Runtime/Core/transform.bend (see Tests/core/quat.bend for why
# float math is tested here and not by laws).
#
# Limits now:
# - A test is checked at a few chosen values, not for every value as a law
#   is. It catches mistakes; it does not prove there are none.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Core/transform.bend as T

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.0001)

def close3(+a: V.Vector, +b: V.Vector) -> Bool:
  (close(V.x(a), V.x(b)) && close(V.y(a), V.y(b)) && close(V.z(a), V.z(b)))

def p() -> V.Vector: V.Vector{0.5, 2.0, (0.0 - 1.5 : F32)}

# Moved, turned a quarter around Y, and stretched.
def moved() -> T.Transform:
  T.Transform{V.Vector{3.0, 1.0, (0.0 - 2.0 : F32)}, Q.axis_angle(V.Vector{0.0, 1.0, 0.0}, 1.5707964), V.Vector{2.0, 1.0, 0.5}}

# A point through the matrix (w = 1, so the position counts).
def by_matrix(+t: T.Transform, +v: V.Vector) -> V.Vector:
  V.xyz(V.apply(T.to_m4(t), V.Vector4{V.x(v), V.y(v), V.z(v), 1.0}))

def checks() -> List<&2, Check>:
  [Check{"identity leaves a point where it is",
     close3(T.point(T.identity(), p()), p())},
   Check{"at(position) only moves",
     close3(T.point(T.at(V.Vector{1.0, 2.0, 3.0}), p()), V.Vector{1.5, 4.0, 1.5})},
   Check{"the matrix places a point as point() does",
     close3(by_matrix(moved(), p()), T.point(moved(), p()))},
   Check{"scale, then turn, then move: (1, 0, 0) goes to (3, 1, -4)",
     close3(T.point(moved(), V.Vector{1.0, 0.0, 0.0}), V.Vector{3.0, 1.0, (0.0 - 4.0 : F32)})},
   Check{"the origin of the actor lands on its position",
     close3(T.point(moved(), V.Vector{0.0, 0.0, 0.0}), V.Vector{3.0, 1.0, (0.0 - 2.0 : F32)})},
   Check{"the identity matrix places a point where it is",
     close3(by_matrix(T.identity(), p()), p())}]
