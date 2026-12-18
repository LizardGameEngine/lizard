# The ground that is drawn against the ground that is walked on: the vertex program's rule
# (Engine/Source/Runtime/Renderer/shader/builtin.bend's land_rise), computed on the CPU, gives the height of
# Engine/Source/Runtime/Landscape/height.bend's rise.
#
# Limits now:
# - The GPU's own arithmetic is not tested here: it may differ in the last bits.

import Base
import ../../Engine/Source/Runtime/Renderer/shader/ir.bend as IR
import ../../Engine/Source/Runtime/Renderer/shader/eval.bend as E
import ../../Engine/Source/Runtime/Renderer/shader/builtin.bend as B
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Source/Runtime/Landscape/lod.bend as Lod

type Check is Data:
  Check{name: String, ok: Bool}

# Meters from meter `from` to meter `to`, as frame/land.bend gives them.
def meters(+from: U32, +to: U32) -> F32:
  E.pickf(U32.is_ge(to, from), U32.to_f32((to - from : U32)), (0.0 - U32.to_f32((from - to : U32)) : F32))

# The program's height at meter (u, v), seen from meter (o, o).
def drawn(+a: Hi.Area, +o: U32, +u: U32, +v: U32) -> E.Val:
  Hi.Area{+u0, +v0, +side, +y, +h, +hill, _} = a
  E.eval(B.land_rise(IR.Var{"x", IR.F{}}, IR.Var{"z", IR.F{}}, IR.Var{"shape", IR.F{}}),
    [E.Bind{"x", E.Num{meters(o, u)}}, E.Bind{"z", E.Num{meters(o, v)}}, E.Bind{"shape", E.Num{Hi.noise(hill, u, v)}},
     E.Bind{"u_area", E.vec4(meters(o, u0), meters(o, v0), meters(o, (u0 + side : U32)), meters(o, (v0 + side : U32)))},
     E.Bind{"u_land", E.vec4(y, h, Hi.border(side), 0.0)}])

# Do both agree within a millimeter on n points, 7 m apart on X and 5 m on Z?
def agree(n: Nat, +a: Hi.Area, +o: U32, +u: U32, +v: U32) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+m:
      (E.near_val(drawn(a, o, u, v), E.Num{Hi.rise(a, u, v)}, 0.001) && agree(m, a, o, (u + 7 : U32), (v + 5 : U32)))

def area(+y: F32, +l: Ls.Landscape) -> Hi.Area:
  Hi.area(Pl.at(V.Vector{12.0, y, (0.0 - 9.0 : F32)}), l)

def odd(+c: F32) -> E.Val:
  E.eval(B.land_odd(IR.Var{"c", IR.F{}}), [E.Bind{"c", E.Num{c}}])

# How much the corners of level 0 that are `far` from the eye have slid.
def slide(+far: F32) -> E.Val:
  E.eval(B.land_slide(IR.Var{"far", IR.F{}}), [E.Bind{"far", E.Num{far}}, E.Bind{"u_level", E.vec3(1.0, Lod.slides_from(0), Lod.slides_to(0))}])

def checks() -> List<&2, Check>:
  +from = (Hi.zero() - 116 : U32)
  [Check{"every second corner goes back to the one before it, and the others stay",
     (E.near_val(odd(0.0), E.Num{0.0}, 0.0) && E.near_val(odd(7.0), E.Num{1.0}, 0.0) && E.near_val(odd(64.0), E.Num{0.0}, 0.0))},
   Check{"corners slide in the last fifth of their level, all of the way at its end and after",
     (E.near_val(slide(128.0), E.Num{0.0}, 0.0001) && E.near_val(slide(144.0), E.Num{0.5}, 0.0001) && E.near_val(slide(160.0), E.Num{1.0}, 0.0001) && E.near_val(slide(250.0), E.Num{1.0}, 0.0))},
   Check{"the drawn ground is the one that is walked on, from a border to the other", agree(37n, area(0.0, Ls.Landscape{256.0, 12.0, 128.0, False{}}), Hi.zero(), from, (Hi.zero() - 137 : U32))},
   Check{"the same for a Landscape that is raised, and seen from another cell", agree(37n, area(2.5, Ls.Landscape{300.0, 40.0, 64.0, False{}}), (Hi.zero() - 1024 : U32), from, (Hi.zero() - 100 : U32))},
   Check{"the drawn border is at the World's ground", E.near_val(drawn(area(2.5, Ls.Landscape{256.0, 12.0, 128.0, False{}}), Hi.zero(), from, Hi.zero()), E.Num{0.0}, 0.0)}]
