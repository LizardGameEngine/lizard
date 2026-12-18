# Numerical tests of Engine/Source/Runtime/Physics/shape.bend: fitting a shape around a box and typing its
# numbers are float math, which the law checker does not compute.
#
# Limits now:
# - Only the data: nothing collides yet.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/ray.bend as R
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh

type Check is Data:
  Check{name: String, ok: Bool}

def Test.values(ms: List<&2, Sh.Number>) -> List<&2, F32>:
  match ms:
    case Nil{}:
      []
    case Con{Sh.Number{_, x}, t}:
      x <> Test.values(t)

def Test.same(xs: List<&2, F32>, ys: List<&2, F32>) -> Bool:
  match xs ys:
    case Nil{} Nil{}:
      True{}
    case Con{a, at} Con{b, bt}:
      (F32.is_lt(F32.abs((a - b : F32)), 0.0001) && Test.same(at, bt))
    case _ _:
      False{}

def Test.reads(+s: Sh.Shape, xs: List<&2, F32>) -> Bool:
  Test.same(Test.values(Sh.numbers(s)), xs)

def same3(+a: V.Vector, +x: F32, +y: F32, +z: F32) -> Bool:
  Test.same([V.x(a), V.y(a), V.z(a)], [x, y, z])

# Something 1 m wide, 2 m tall and 0.5 m deep, standing on the ground.
def tall() -> R.Box:
  R.Box{V.Vector{(0.0 - 0.5 : F32), 0.0, (0.0 - 0.25 : F32)}, V.Vector{0.5, 2.0, 0.25}}

def checks() -> List<&2, Check>:
  [Check{"a box around something has its sides", Test.reads(Sh.fit(0, tall()), [1.0, 2.0, 0.5])},
   Check{"a sphere around something reaches its longest side", Test.reads(Sh.fit(1, tall()), [1.0])},
   Check{"a capsule around something is as wide and as tall as it", Test.reads(Sh.fit(2, tall()), [0.5, 2.0])},
   Check{"the middle of something standing on the ground is above it", same3(Sh.middle(tall()), 0.0, 1.0, 0.0)},
   Check{"around nothing a shape is one meter, at the origin",
     (Test.reads(Sh.fit(0, R.nothing()), [1.0, 1.0, 1.0]) && same3(Sh.middle(R.nothing()), 0.0, 0.0, 0.0))},
   Check{"a number typed changes that number alone", Test.reads(Sh.with_number(Sh.Shape.Box{V.Vector{1.0, 2.0, 3.0}}, 1, 5.0), [1.0, 5.0, 3.0])},
   Check{"a capsule is never shorter than its two round ends",
     (Test.reads(Sh.with_number(Sh.Shape.Capsule{0.5, 2.0}, 1, 0.3), [0.5, 1.0]) && Test.reads(Sh.with_number(Sh.Shape.Capsule{0.5, 2.0}, 0, 1.5), [1.5, 3.0]))},
   Check{"a box may be flat, and no side is below 0",
     (Test.reads(Sh.with_number(Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}, 1, 0.0), [1.0, 0.0, 1.0]) && Test.reads(Sh.with_number(Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}, 1, (0.0 - 1.0 : F32)), [1.0, 1.0, 1.0]))},
   Check{"a round shape keeps its radius when 0 is typed", Test.reads(Sh.with_number(Sh.Shape.Sphere{0.5}, 0, 0.0), [0.5])}]
