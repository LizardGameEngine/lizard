# The kernel IR (ir.bend) computed on the CPU, in Bend: the third executor
# beside the GLSL and WGSL emitters. Engine/Docs/render-plan.md, R1.
#
# It lets `bun run check` test the mathematics of a shader without a GPU
# (Tests/render/eval.bend), and each GPU backend can be compared with it
# pixel by pixel (R4).
#
# A value is a float, a vector of 2 to 4 floats, a bool, or an argument
# chain (Arg/End evaluate to Cell/Empty, so one function walks every
# expression). Anything this evaluator cannot compute is Wrong: matrices,
# textures and ints for now.
#
# Limits now:
# - No matrices, no textures, no ints (LitI evaluates to its float), no
#   bodies: only expressions, with the free names given in an Env.
# - F32 arithmetic is the CPU's (IEEE single precision, round to nearest);
#   GPUs may differ in the last bits and in sin/pow/sqrt precision, so
#   comparisons with a GPU use a tolerance.

import Base
import ./ir.bend as IR

type Val is Data:
  Num{x: F32}
  Vec{x: F32, y: F32, z: F32, w: F32, n: U32}   # n components (2 to 4); the rest are 0
  Truth{b: Bool}
  Cell{h: Val, t: Val}
  Empty{}
  Wrong{}

type Bind is Data:
  Bind{name: String, value: Val}

def pick(c: Bool, a: Val, b: Val) -> Val:
  match c:
    case True{}:
      a
    case False{}:
      b

def pickf(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

def picku(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def lookup(env: List<&2, Bind>, +name: String) -> Val:
  match env:
    case Nil{}:
      Wrong{}
    case h <> t:
      Bind{+n, v} = h
      pick(String.eq(n, name), v, lookup(t, name))

def vec2(+x: F32, +y: F32) -> Val:
  Vec{x, y, 0.0, 0.0, 2}

def vec3(+x: F32, +y: F32, +z: F32) -> Val:
  Vec{x, y, z, 0.0, 3}

def vec4(+x: F32, +y: F32, +z: F32, +w: F32) -> Val:
  Vec{x, y, z, w, 4}

# Component k (0..3) of a value; a float is its own every component.
def at(+v: Val, +k: U32) -> F32:
  match v:
    case Num{+x}:
      x
    case Vec{+x, +y, +z, +w, _}:
      pickf(U32.is_eq(k, 0), x, pickf(U32.is_eq(k, 1), y, pickf(U32.is_eq(k, 2), z, w)))
    case _:
      0.0

# Arithmetic, one component at a time
# ===================================

def scalar_op(op: IR.Op, +a: F32, +b: F32) -> F32:
  match op:
    case IR.Add{}:
      (a + b : F32)
    case IR.Sub{}:
      (a - b : F32)
    case IR.Mul{}:
      (a * b : F32)
    case IR.Div{}:
      (a / b : F32)
    case _:
      0.0

def width(+v: Val) -> U32:
  match v:
    case Num{_}:
      1
    case Vec{_, _, _, _, +n}:
      n
    case _:
      0

def same_shape(+a: Val, +b: Val) -> Bool:
  (U32.is_eq(width(a), width(b)) || U32.is_eq(width(a), 1) || U32.is_eq(width(b), 1))

def made(+n: U32, +x: F32, +y: F32, +z: F32, +w: F32) -> Val:
  pick(U32.is_eq(n, 1), Num{x}, Vec{x, y, z, w, n})

def arith(+op: IR.Op, +a: Val, +b: Val) -> Val:
  +n = U32.max(width(a), width(b))
  pick(same_shape(a, b) && U32.is_lt(0, width(a)) && U32.is_lt(0, width(b)),
    made(n, scalar_op(op, at(a, 0), at(b, 0)), scalar_op(op, at(a, 1), at(b, 1)),
            scalar_op(op, at(a, 2), at(b, 2)), scalar_op(op, at(a, 3), at(b, 3))),
    Wrong{})

def truth(+v: Val) -> Bool:
  match v:
    case Truth{+b}:
      b
    case _:
      False{}

def is_truth(+v: Val) -> Bool:
  match v:
    case Truth{_}:
      True{}
    case _:
      False{}

def binary(op: IR.Op, +a: Val, +b: Val) -> Val:
  match op:
    case IR.Lt{}:
      Truth{F32.is_lt(at(a, 0), at(b, 0))}
    case IR.Gt{}:
      Truth{F32.is_gt(at(a, 0), at(b, 0))}
    case IR.And{}:
      pick(is_truth(a) && is_truth(b), Truth{(truth(a) && truth(b))}, Wrong{})
    case IR.Or{}:
      pick(is_truth(a) && is_truth(b), Truth{(truth(a) || truth(b))}, Wrong{})
    case other:
      arith(other, a, b)

# Built-in functions
# ==================

type Map1 is Data:
  MSin{}
  MCos{}
  MAbs{}
  MFract{}
  MSqrt{}
  MNeg{}

def scalar1(f: Map1, +x: F32) -> F32:
  match f:
    case MSin{}:
      F32.sin(x)
    case MCos{}:
      F32.cos(x)
    case MAbs{}:
      F32.abs(x)
    case MFract{}:
      (x - F32.floor(x) : F32)
    case MSqrt{}:
      F32.sqrt(x)
    case MNeg{}:
      (0.0 - x : F32)

def map1(+f: Map1, +v: Val) -> Val:
  pick(U32.is_lt(0, width(v)),
    made(width(v), scalar1(f, at(v, 0)), scalar1(f, at(v, 1)), scalar1(f, at(v, 2)), scalar1(f, at(v, 3))),
    Wrong{})

def dot(+a: Val, +b: Val) -> F32:
  ((((at(a, 0) * at(b, 0) : F32) + (at(a, 1) * at(b, 1) : F32) : F32)
    + (at(a, 2) * at(b, 2) : F32) : F32) + (at(a, 3) * at(b, 3) : F32) : F32)

def length(+a: Val) -> F32:
  F32.sqrt(dot(a, a))

def pow1(+x: F32, +y: F32) -> F32:
  F32.pow(x, y)

def max1(+x: F32, +y: F32) -> F32:
  F32.max(x, y)

def min1(+x: F32, +y: F32) -> F32:
  F32.min(x, y)

type Map2 is Data:
  MPow{}
  MMax{}
  MMin{}

def scalar2(f: Map2, +x: F32, +y: F32) -> F32:
  match f:
    case MPow{}:
      F32.pow(x, y)
    case MMax{}:
      F32.max(x, y)
    case MMin{}:
      F32.min(x, y)

def map2(+f: Map2, +a: Val, +b: Val) -> Val:
  +n = U32.max(width(a), width(b))
  pick(same_shape(a, b) && U32.is_lt(0, n),
    made(n, scalar2(f, at(a, 0), at(b, 0)), scalar2(f, at(a, 1), at(b, 1)),
            scalar2(f, at(a, 2), at(b, 2)), scalar2(f, at(a, 3), at(b, 3))),
    Wrong{})

def mix1(+a: F32, +b: F32, +t: F32) -> F32:
  (a + (t * (b - a : F32) : F32) : F32)

def clamp1(+x: F32, +lo: F32, +hi: F32) -> F32:
  F32.min(F32.max(x, lo), hi)

# smoothstep(lo, hi, x) = t * t * (3 - 2 t), t = clamp((x - lo) / (hi - lo), 0, 1)
# (GLSL ES 3.00 spec, 8.3; WGSL spec, smoothstep).
def smooth1(+lo: F32, +hi: F32, +x: F32) -> F32:
  +t = clamp1(((x - lo : F32) / (hi - lo : F32) : F32), 0.0, 1.0)
  ((t * t : F32) * (3.0 - (2.0 * t : F32) : F32) : F32)

type Map3 is Data:
  MMix{}
  MClamp{}
  MSmooth{}

def scalar3(f: Map3, +a: F32, +b: F32, +c: F32) -> F32:
  match f:
    case MMix{}:
      mix1(a, b, c)
    case MClamp{}:
      clamp1(a, b, c)
    case MSmooth{}:
      smooth1(a, b, c)

def map3(+f: Map3, +a: Val, +b: Val, +c: Val) -> Val:
  +n = U32.max(U32.max(width(a), width(b)), width(c))
  pick(U32.is_lt(0, n),
    made(n, scalar3(f, at(a, 0), at(b, 0), at(c, 0)), scalar3(f, at(a, 1), at(b, 1), at(c, 1)),
            scalar3(f, at(a, 2), at(b, 2), at(c, 2)), scalar3(f, at(a, 3), at(b, 3), at(c, 3))),
    Wrong{})

def scaled(+v: Val, +k: F32) -> Val:
  arith(IR.Mul{}, v, Num{k})

def apply(fn: IR.Fun, args: Val) -> Val:
  match fn args:
    case IR.Sin{} Cell{+a, Empty{}}:
      map1(MSin{}, a)
    case IR.Cos{} Cell{+a, Empty{}}:
      map1(MCos{}, a)
    case IR.Abs{} Cell{+a, Empty{}}:
      map1(MAbs{}, a)
    case IR.Fract{} Cell{+a, Empty{}}:
      map1(MFract{}, a)
    case IR.Sqrt{} Cell{+a, Empty{}}:
      map1(MSqrt{}, a)
    case IR.Dot{} Cell{+a, Cell{+b, Empty{}}}:
      Num{dot(a, b)}
    case IR.Length{} Cell{+a, Empty{}}:
      Num{length(a)}
    case IR.Distance{} Cell{+a, Cell{+b, Empty{}}}:
      Num{length(arith(IR.Sub{}, a, b))}
    case IR.Normalize{} Cell{+a, Empty{}}:
      scaled(a, (1.0 / length(a) : F32))
    case IR.Pow{} Cell{+a, Cell{+b, Empty{}}}:
      map2(MPow{}, a, b)
    case IR.Max{} Cell{+a, Cell{+b, Empty{}}}:
      map2(MMax{}, a, b)
    case IR.Min{} Cell{+a, Cell{+b, Empty{}}}:
      map2(MMin{}, a, b)
    case IR.Mix{} Cell{+a, Cell{+b, Cell{+t, Empty{}}}}:
      map3(MMix{}, a, b, t)
    case IR.Clamp{} Cell{+a, Cell{+lo, Cell{+hi, Empty{}}}}:
      map3(MClamp{}, a, lo, hi)
    case IR.Smoothstep{} Cell{+lo, Cell{+hi, Cell{+x, Empty{}}}}:
      map3(MSmooth{}, lo, hi, x)
    case IR.ToFloat{} Cell{+a, Empty{}}:
      a
    case _ _:
      Wrong{}

# Constructors and swizzles
# =========================

def comps(+v: Val) -> List<&2, F32>:
  match v:
    case Num{+x}:
      [x]
    case Vec{+x, +y, +z, +w, +n}:
      List.take(&2, F32, [x, y, z, w], U32.to_nat(n))
    case _:
      Nil{}

# The floats of an argument chain, flattened (vec4(v3, 1.0) gives 4).
def floats(v: Val) -> List<&2, F32>:
  match v:
    case Cell{+h, t}:
      List.append(&2, F32, comps(h), floats(t))
    case _:
      Nil{}

def nth(xs: List<&2, F32>, +k: Nat) -> F32:
  match xs:
    case Nil{}:
      0.0
    case h <> t:
      match k:
        case 0n:
          h
        case 1n+p:
          nth(t, p)

def from_list(+xs: List<&2, F32>) -> Val:
  +n = U32.from_nat(List.length(&2, F32, xs))
  pick(U32.is_lt(1, n) && U32.is_lt(n, 5),
    Vec{nth(xs, 0n), nth(xs, 1n), nth(xs, 2n), nth(xs, 3n), n},
    pick(U32.is_eq(n, 1), Num{nth(xs, 0n)}, Wrong{}))

def make(+t: IR.Ty, +args: Val) -> Val:
  +xs = floats(args)
  +n = U32.from_nat(List.length(&2, F32, xs))
  pick(U32.is_eq(n, IR.width(t)) && IR.is_floaty(t), from_list(xs), Wrong{})

# The component a swizzle letter names (x y z w, or r g b a).
def letter(+c: U32) -> U32:
  picku(U32.is_eq(c, 120) || U32.is_eq(c, 114), 0,
  picku(U32.is_eq(c, 121) || U32.is_eq(c, 103), 1,
  picku(U32.is_eq(c, 122) || U32.is_eq(c, 98), 2, 3)))

def picked(cs: List<&2, Char>, +v: Val) -> List<&2, F32>:
  match cs:
    case Nil{}:
      Nil{}
    case h <> t:
      at(v, letter(Char.to_u32(h))) <> picked(t, v)

def swizzle(+v: Val, +sel: String) -> Val:
  from_list(picked(String.to_list(sel), v))

def choose(+c: Val, +a: Val, +b: Val) -> Val:
  pick(is_truth(c), pick(truth(c), a, b), Wrong{})

def neg(+v: Val) -> Val:
  map1(MNeg{}, v)

def not(+v: Val) -> Val:
  pick(is_truth(v), Truth{Bool.not(truth(v))}, Wrong{})

# Evaluating
# ==========

def eval(e: IR.Expr, +env: List<&2, Bind>) -> Val:
  match e:
    case IR.Lit{v}:
      Num{v}
    case IR.LitI{v}:
      Num{U32.to_f32(v)}
    case IR.Var{name, _}:
      lookup(env, name)
    case IR.Front{}:
      Truth{True{}}
    case IR.Neg{a}:
      neg(eval(a, env))
    case IR.Not{a}:
      not(eval(a, env))
    case IR.Bin{op, a, b}:
      binary(op, eval(a, env), eval(b, env))
    case IR.Call{fn, args}:
      apply(fn, eval(args, env))
    case IR.Make{t, args}:
      make(t, eval(args, env))
    case IR.Pick{c, a, b}:
      choose(eval(c, env), eval(a, env), eval(b, env))
    case IR.Part{a, sel}:
      swizzle(eval(a, env), sel)
    case IR.Arg{h, t}:
      Cell{eval(h, env), eval(t, env)}
    case IR.End{}:
      Empty{}

# A float result, or `otherwise` when the value is not a float.
def number(+v: Val, +otherwise: F32) -> F32:
  match v:
    case Num{+x}:
      x
    case _:
      otherwise

# Whether a value is within `tol` of a float (each component of a vector
# within `tol` of the same component of `want`).
def near(+a: F32, +b: F32, +tol: F32) -> Bool:
  F32.is_le(F32.abs((a - b : F32)), tol)

def near_val(+v: Val, +want: Val, +tol: F32) -> Bool:
  (U32.is_eq(width(v), width(want)) && U32.is_lt(0, width(v)) &&
   near(at(v, 0), at(want, 0), tol) && near(at(v, 1), at(want, 1), tol) &&
   near(at(v, 2), at(want, 2), tol) && near(at(v, 3), at(want, 3), tol))
