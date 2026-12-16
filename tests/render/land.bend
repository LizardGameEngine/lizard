# The ground that is drawn against the ground that is walked on: the vertex program's rule
# (engine/render/shader/builtin.bend's land_rise), computed on the CPU, gives the height of
# engine/terrain/height.bend's rise.
#
# Limits now:
# - The GPU's own arithmetic is not tested here: it may differ in the last bits.

import Base
import ../../engine/render/shader/ir.bend as IR
import ../../engine/render/shader/eval.bend as E
import ../../engine/render/shader/builtin.bend as B
import ../../engine/core/vec.bend as V
import ../../engine/scene/place.bend as Pl
import ../../engine/terrain/height.bend as Hi
import ../../engine/terrain/land.bend as Ld

type Check is Data:
  Check{name: String, ok: Bool}

# Meters from meter `from` to meter `to`, as frame/land.bend gives them.
def meters(+from: U32, +to: U32) -> F32:
  E.pickf(U32.is_ge(to, from), U32.to_f32((to - from : U32)), (0.0 - U32.to_f32((from - to : U32)) : F32))

# The program's height at meter (u, v), seen from meter (o, o).
def drawn(+a: Hi.Area, +o: U32, +u: U32, +v: U32) -> E.Val:
  Hi.Area{+u0, +v0, +side, +y, +h, +hill} = a
  E.eval(B.land_rise(IR.Var{"x", IR.F{}}, IR.Var{"z", IR.F{}}, IR.Var{"shape", IR.F{}}),
    [E.Bind{"x", E.Num{meters(o, u)}}, E.Bind{"z", E.Num{meters(o, v)}}, E.Bind{"shape", E.Num{Hi.noise(hill, u, v)}},
     E.Bind{"u_area", E.vec4(meters(o, u0), meters(o, v0), meters(o, (u0 + side : U32)), meters(o, (v0 + side : U32)))},
     E.Bind{"u_land", E.vec3(y, h, Hi.border(side))}])

# Do both agree within a millimeter on n points, 7 m apart on X and 5 m on Z?
def agree(n: Nat, +a: Hi.Area, +o: U32, +u: U32, +v: U32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      (E.near_val(drawn(a, o, u, v), E.Num{Hi.rise(a, u, v)}, 0.001) && agree(m, a, o, (u + 7 : U32), (v + 5 : U32)))

def area(+y: F32, +l: Ld.Land) -> Hi.Area:
  Hi.area(Pl.at(V.V3{12.0, y, (0.0 - 9.0 : F32)}), l)

def checks() -> List<&2, Check>:
  +from = (Hi.zero() - 116 : U32)
  [Check{"the drawn ground is the one that is walked on, from a border to the other", agree(37n, area(0.0, Ld.new()), Hi.zero(), from, (Hi.zero() - 137 : U32))},
   Check{"the same for a Terrain that is raised, and seen from another cell", agree(37n, area(2.5, Ld.Land{300.0, 40.0, 64.0}), (Hi.zero() - 1024 : U32), from, (Hi.zero() - 100 : U32))},
   Check{"the drawn border is at the World's ground", E.near_val(drawn(area(2.5, Ld.new()), Hi.zero(), from, Hi.zero()), E.Num{0.0}, 0.0)}]
