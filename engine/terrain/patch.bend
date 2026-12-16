# Patch: the ground is worked out and drawn in squares of 64 m, 16 on a side of a World's cell
# (engine/scene/place.bend). Unreal builds its landscapes of sections of 63 x 63 squares, and
# Terrain3D of the same grid for all.
#
# A patch is numbered by its place in the World, so the same square is worked out once wherever the
# Terrain that shows it goes. What is kept of it is the shape of its hills alone, from 0 to 1
# (height.bend's noise): the Terrain's height, side and place are put in while drawing, so changing
# them works nothing out again.
#
#   fill(hill, px, pz, at, buf)   the numbers of patch (px, pz), row by row along X, from `at` on
#
# One row of points is added all around, so the slope on a patch's border is the same in both
# patches that share it.
#
# Limits now:
# - Every patch has a point every meter, near or far.

import Base
import ./height.bend as Hi

# Meters on a side, and squares of one meter.
def side() -> U32: 64

# The numbers on a side: 65 corners and one more at each end.
def points() -> U32: 67

def count() -> U32: (points() * points() : U32)

# The patch a meter is in.
def of_meter(+u: U32) -> U32:
  (u / side() : U32)

# A patch's first meter.
def first(+p: U32) -> U32:
  (p * side() : U32)

def Patch.go(n: Nat, +k: U32, +hill: U32, +u: U32, +v: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  match n:
    case 0n:
      buf
    case 1n+m:
      Patch.go(m, (k + 1 : U32), hill, u, v, at,
        Array.set(F32, buf, (at + k : U32), Hi.noise(hill, (u + k % points() : U32), (v + k / points() : U32))))

def fill(+hill: U32, +px: U32, +pz: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  Patch.go(U32.to_nat(count()), 0, hill, (first(px) - 1 : U32), (first(pz) - 1 : U32), at, buf)
