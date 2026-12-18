# The kernel IR computed on the CPU (Engine/Source/Runtime/Renderer/shader/eval.bend): each
# built-in against a value worked out by hand, within 1e-5 (F32 rounding).

import Base
import ../../Engine/Source/Runtime/Renderer/shader/ir.bend as IR
import ../../Engine/Source/Runtime/Renderer/shader/eval.bend as E

type Check is Data:
  Check{name: String, ok: Bool}

def tol() -> F32:
  0.00001

def run(+e: IR.Expr) -> E.Val:
  E.eval(e, [E.Bind{"v", E.vec3(3.0, 0.0, 4.0)}, E.Bind{"t", E.Num{0.25}}])

def gives(+e: IR.Expr, +want: E.Val) -> Bool:
  E.near_val(run(e), want, tol())

def v() -> IR.Expr:
  IR.Var{"v", IR.V3{}}

def t() -> IR.Expr:
  IR.Var{"t", IR.F{}}

# line_frag's fade: 1 - smoothstep(near, far, distance(p, eye)), here with
# near 10, far 20 and a point 15 away: halfway, so smoothstep is 0.5.
def fade() -> IR.Expr:
  IR.sub(IR.Lit{1.0}, IR.call3(IR.Smoothstep{}, IR.Lit{10.0}, IR.Lit{20.0},
    IR.call2(IR.Distance{}, IR.vec3(IR.Lit{15.0}, IR.Lit{0.0}, IR.Lit{0.0}), IR.vec3(IR.Lit{0.0}, IR.Lit{0.0}, IR.Lit{0.0}))))

def checks() -> List<&2, Check>:
  [Check{"sin(0) is 0", gives(IR.call1(IR.Sin{}, IR.Lit{0.0}), E.Num{0.0})},
   Check{"length of (3, 0, 4) is 5", gives(IR.call1(IR.Length{}, v()), E.Num{5.0})},
   Check{"normalize((3, 0, 4)) is (0.6, 0, 0.8)", gives(IR.call1(IR.Normalize{}, v()), E.vec3(0.6, 0.0, 0.8))},
   Check{"dot((3, 0, 4), (3, 0, 4)) is 25", gives(IR.call2(IR.Dot{}, v(), v()), E.Num{25.0})},
   Check{"a vec3 times a float scales each component", gives(IR.mul(v(), IR.Lit{2.0}), E.vec3(6.0, 0.0, 8.0))},
   Check{"mix(0, 8, 0.25) is 2", gives(IR.call3(IR.Mix{}, IR.Lit{0.0}, IR.Lit{8.0}, t()), E.Num{2.0})},
   Check{"mix of vectors by a float mixes each component",
     gives(IR.call3(IR.Mix{}, v(), IR.vec3(IR.Lit{7.0}, IR.Lit{4.0}, IR.Lit{0.0}), t()), E.vec3(4.0, 1.0, 3.0))},
   Check{"smoothstep at the middle is 0.5", gives(IR.call3(IR.Smoothstep{}, IR.Lit{0.0}, IR.Lit{2.0}, IR.Lit{1.0}), E.Num{0.5})},
   Check{"smoothstep below its range is 0, above it is 1",
     (gives(IR.call3(IR.Smoothstep{}, IR.Lit{1.0}, IR.Lit{2.0}, IR.Lit{0.0}), E.Num{0.0}) &&
      gives(IR.call3(IR.Smoothstep{}, IR.Lit{1.0}, IR.Lit{2.0}, IR.Lit{3.0}), E.Num{1.0}))},
   Check{"pow(2, 10) is 1024", gives(IR.call2(IR.Pow{}, IR.Lit{2.0}, IR.Lit{10.0}), E.Num{1024.0})},
   Check{"max and clamp", (gives(IR.call2(IR.Max{}, IR.Neg{IR.Lit{1.0}}, IR.Lit{0.0}), E.Num{0.0}) &&
      gives(IR.call3(IR.Clamp{}, IR.Lit{5.0}, IR.Lit{0.0}, IR.Lit{1.0}), E.Num{1.0}))},
   Check{"a swizzle picks components: (3, 0, 4).zx is (4, 3)", gives(IR.Part{v(), "zx"}, E.vec2(4.0, 3.0))},
   Check{"vec4(vec3, 1) appends the one", gives(IR.vec4_of(v(), IR.Lit{1.0}), E.vec4(3.0, 0.0, 4.0, 1.0))},
   Check{"a condition picks a side", gives(IR.Pick{IR.Bin{IR.Lt{}, t(), IR.Lit{1.0}}, IR.Lit{7.0}, IR.Lit{9.0}}, E.Num{7.0})},
   Check{"the grid's fade is 0.5 halfway between near and far", gives(fade(), E.Num{0.5})},
   Check{"a name the environment lacks is Wrong, not a number",
     Bool.not(E.near_val(run(IR.Var{"nothing", IR.F{}}), E.Num{0.0}, tol()))}]
