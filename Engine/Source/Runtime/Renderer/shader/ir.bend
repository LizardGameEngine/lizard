# The kernel IR: one shading source, written once in Bend, that becomes
# GLSL ES 3.00 (emit_glsl.bend), WGSL (emit_wgsl.bend), or a value computed
# on the CPU (eval.bend). Engine/Docs/render-plan.md, R1, decision A2.
#
# three.js's TSL and Babylon's node materials do the same: one graph,
# two shader languages (three.js src/nodes/core/NodeBuilder.js and the
# WGSL/GLSL node builders). Here the graph is Bend data, so it can also be
# evaluated by Bend and put under laws.
#
# Bend lets no two functions call each other, so each tree here is one type
# that a single function walks:
# - An Expr's arguments (a call's, a constructor's) are a chain of Arg
#   cells ending in End, inside Expr itself.
# - A Body is a chain of statements: each statement holds the rest.
# A helper function of a shader is a Bend def that builds an Expr: Bend is
# the macro language, so the IR needs no functions of its own.
#
# Limits now:
# - No user functions, no loops, no arrays, no structs: the engine's
#   shaders need none yet. A helper is inlined by the Bend def that writes it.
# - Types are checked by ty() and laws, not by Bend's type checker.
# - Names (locals, uniforms, inputs, outputs) are free text; nothing checks
#   that a Var names something declared, except the GPU compiler and the
#   laws written for each built-in program.
# - One texture kind: a 2D float texture, sampled (Sample) or read by texel
#   (Fetch).

import Base

# Types
# =====

type Ty is Data:
  F{}       # float / f32
  V2{}      # vec2 / vec2f
  V3{}      # vec3 / vec3f
  V4{}      # vec4 / vec4f
  M3{}      # mat3 / mat3x3f
  M4{}      # mat4 / mat4x4f
  I{}       # int / i32
  U{}       # uint / u32
  IV2{}     # ivec2 / vec2i
  UV4{}     # uvec4 / vec4u
  B{}       # bool
  Tex{}     # a 2D float texture (GLSL sampler2D; WGSL texture_2d<f32> + a sampler)
  Tup{h: Ty, t: Ty}   # the types of an argument chain (ty() of Arg)
  NoTy{}              # the type of End
  Bad{}

# Built-in functions (the same name in both languages unless the emitter
# says otherwise).
type Fun is Data:
  Sin{}
  Cos{}
  Mix{}
  Normalize{}
  Dot{}
  Pow{}
  Max{}
  Min{}
  Clamp{}
  Smoothstep{}
  Distance{}
  Length{}
  Abs{}
  Fract{}        # what is past the whole number below
  Fwidth{}       # how much it changes from a pixel to the next (fragment programs only)
  Sqrt{}
  Inverse{}      # mat4 inverse (WGSL has none: emit_wgsl writes a helper)
  Sample{}       # texture(t, uv) / textureSample(t, t_s, uv)
  Fetch{}        # texelFetch(t, ivec2, 0) / textureLoad(t, vec2i, 0)
  ToInt{}        # int(x) / i32(x)
  ToFloat{}      # float(x) / f32(x)
  Mat3Of{}       # mat3(m4): the upper-left 3x3 of a mat4

type Op is Data:
  Add{}
  Sub{}
  Mul{}
  Div{}
  Lt{}
  Gt{}
  And{}
  Or{}

type Expr is Data:
  Lit{v: F32}                     # a float constant
  LitI{v: U32}                    # an int constant (non-negative)
  Var{name: String, ty: Ty}       # a local, a uniform, an input or an output
  Front{}                         # is this fragment on a front face (bool)
  Neg{a: Expr}
  Not{a: Expr}
  Bin{op: Op, a: Expr, b: Expr}
  Call{f: Fun, args: Expr}        # args: an Arg chain
  Make{ty: Ty, args: Expr}        # a vector or matrix from parts (an Arg chain)
  Pick{c: Expr, a: Expr, b: Expr} # c ? a : b
  Part{a: Expr, sel: String}      # a swizzle: .x .xyz …
  Arg{h: Expr, t: Expr}
  End{}

# Where a statement writes.
type Target is Data:
  Local{name: String}    # a local declared by an earlier Let
  Out{name: String}      # one of the program's outputs
  Position{}             # the vertex's clip position (gl_Position / @builtin(position))

type Body is Data:
  Let{name: String, ty: Ty, e: Expr, rest: Body}
  Set{to: Target, e: Expr, rest: Body}
  When{c: Expr, yes: Body, rest: Body}   # if (c) { yes } then rest
  Kill{}                                 # discard the fragment
  Stop{}

type Stage is Data:
  Vertex{}
  Fragment{}

type Slot is Data:
  Slot{name: String, ty: Ty}

# A program: its stage, its uniforms, its textures, its inputs (vertex
# attributes for a vertex program, the vertex program's outputs for a
# fragment program), its outputs, and its body. A fragment program's one
# output is its color (location 0).
type Program is Data:
  Program{stage: Stage, uniforms: List<&2, Slot>, textures: List<&2, Slot>,
          ins: List<&2, Slot>, outs: List<&2, Slot>, body: Body}

# Building
# ========

def args1(a: Expr) -> Expr:
  Arg{a, End{}}

def args2(a: Expr, b: Expr) -> Expr:
  Arg{a, Arg{b, End{}}}

def args3(a: Expr, b: Expr, c: Expr) -> Expr:
  Arg{a, Arg{b, Arg{c, End{}}}}

def args4(a: Expr, b: Expr, c: Expr, d: Expr) -> Expr:
  Arg{a, Arg{b, Arg{c, Arg{d, End{}}}}}

def call1(f: Fun, a: Expr) -> Expr:
  Call{f, args1(a)}

def call2(f: Fun, a: Expr, b: Expr) -> Expr:
  Call{f, args2(a, b)}

def call3(f: Fun, a: Expr, b: Expr, c: Expr) -> Expr:
  Call{f, args3(a, b, c)}

def add(a: Expr, b: Expr) -> Expr:
  Bin{Add{}, a, b}

def sub(a: Expr, b: Expr) -> Expr:
  Bin{Sub{}, a, b}

def mul(a: Expr, b: Expr) -> Expr:
  Bin{Mul{}, a, b}

def div(a: Expr, b: Expr) -> Expr:
  Bin{Div{}, a, b}

def f(+name: String) -> Expr:
  Var{name, F{}}

def v3(+name: String) -> Expr:
  Var{name, V3{}}

def vec3(a: Expr, b: Expr, c: Expr) -> Expr:
  Make{V3{}, args3(a, b, c)}

def vec4(a: Expr, b: Expr, c: Expr, d: Expr) -> Expr:
  Make{V4{}, args4(a, b, c, d)}

def vec4_of(xyz: Expr, w: Expr) -> Expr:
  Make{V4{}, args2(xyz, w)}

# Types of expressions
# ====================

def ty_eq(a: Ty, b: Ty) -> Bool:
  match a b:
    case F{} F{}:
      True{}
    case V2{} V2{}:
      True{}
    case V3{} V3{}:
      True{}
    case V4{} V4{}:
      True{}
    case M3{} M3{}:
      True{}
    case M4{} M4{}:
      True{}
    case I{} I{}:
      True{}
    case U{} U{}:
      True{}
    case IV2{} IV2{}:
      True{}
    case UV4{} UV4{}:
      True{}
    case B{} B{}:
      True{}
    case Tex{} Tex{}:
      True{}
    case _ _:
      False{}

# A floating vector (or float) type: what arithmetic and most built-ins take.
def is_floaty(t: Ty) -> Bool:
  match t:
    case F{}:
      True{}
    case V2{}:
      True{}
    case V3{}:
      True{}
    case V4{}:
      True{}
    case _:
      False{}

def is_matrix(t: Ty) -> Bool:
  match t:
    case M3{}:
      True{}
    case M4{}:
      True{}
    case _:
      False{}

def pick_ty(c: Bool, a: Ty, b: Ty) -> Ty:
  match c:
    case True{}:
      a
    case False{}:
      b

# The vector a matrix multiplies (mat3 * vec3, mat4 * vec4).
def column(m: Ty) -> Ty:
  match m:
    case M3{}:
      V3{}
    case M4{}:
      V4{}
    case _:
      Bad{}

# a op b for arithmetic: the same type; a vector and a float (either side);
# a float and a matrix (either side); a matrix and its vector; two equal
# matrices.
def arith(+a: Ty, +b: Ty) -> Ty:
  pick_ty(ty_eq(a, b) && (is_floaty(a) || is_matrix(a) || ty_eq(a, I{}) || ty_eq(a, U{})), a,
  pick_ty(is_floaty(a) && ty_eq(b, F{}), a,
  pick_ty(ty_eq(a, F{}) && is_floaty(b), b,
  pick_ty(ty_eq(a, F{}) && is_matrix(b), b,
  pick_ty(is_matrix(a) && ty_eq(b, F{}), a,
  pick_ty(is_matrix(a) && ty_eq(column(a), b), b, Bad{}))))))

def compare(+a: Ty, +b: Ty) -> Ty:
  pick_ty(ty_eq(a, b) && (ty_eq(a, F{}) || ty_eq(a, I{}) || ty_eq(a, U{})), B{}, Bad{})

def logic(+a: Ty, +b: Ty) -> Ty:
  pick_ty(ty_eq(a, B{}) && ty_eq(b, B{}), B{}, Bad{})

def binary(op: Op, +a: Ty, +b: Ty) -> Ty:
  match op:
    case Lt{}:
      compare(a, b)
    case Gt{}:
      compare(a, b)
    case And{}:
      logic(a, b)
    case Or{}:
      logic(a, b)
    case _:
      arith(a, b)

def floaty_or_bad(+t: Ty) -> Ty:
  pick_ty(is_floaty(t), t, Bad{})

# The type a built-in gives for its argument types.
def call_ty(fn: Fun, args: Ty) -> Ty:
  match fn args:
    case Sin{} Tup{+a, NoTy{}}:
      floaty_or_bad(a)
    case Cos{} Tup{+a, NoTy{}}:
      floaty_or_bad(a)
    case Abs{} Tup{+a, NoTy{}}:
      floaty_or_bad(a)
    case Fract{} Tup{+a, NoTy{}}:
      floaty_or_bad(a)
    case Fwidth{} Tup{+a, NoTy{}}:
      floaty_or_bad(a)
    case Sqrt{} Tup{+a, NoTy{}}:
      floaty_or_bad(a)
    case Normalize{} Tup{+a, NoTy{}}:
      pick_ty(is_floaty(a) && Bool.not(ty_eq(a, F{})), a, Bad{})
    case Length{} Tup{+a, NoTy{}}:
      pick_ty(is_floaty(a), F{}, Bad{})
    case Dot{} Tup{+a, Tup{+b, NoTy{}}}:
      pick_ty(is_floaty(a) && ty_eq(a, b), F{}, Bad{})
    case Distance{} Tup{+a, Tup{+b, NoTy{}}}:
      pick_ty(is_floaty(a) && ty_eq(a, b), F{}, Bad{})
    case Pow{} Tup{+a, Tup{+b, NoTy{}}}:
      pick_ty(is_floaty(a) && ty_eq(a, b), a, Bad{})
    case Max{} Tup{+a, Tup{+b, NoTy{}}}:
      pick_ty(is_floaty(a) && ty_eq(a, b), a, Bad{})
    case Min{} Tup{+a, Tup{+b, NoTy{}}}:
      pick_ty(is_floaty(a) && ty_eq(a, b), a, Bad{})
    case Mix{} Tup{+a, Tup{+b, Tup{+t, NoTy{}}}}:
      pick_ty(is_floaty(a) && ty_eq(a, b) && (ty_eq(t, F{}) || ty_eq(t, a)), a, Bad{})
    case Clamp{} Tup{+a, Tup{+lo, Tup{+hi, NoTy{}}}}:
      pick_ty(is_floaty(a) && ty_eq(lo, hi) && (ty_eq(lo, a) || ty_eq(lo, F{})), a, Bad{})
    case Smoothstep{} Tup{+lo, Tup{+hi, Tup{+x, NoTy{}}}}:
      pick_ty(is_floaty(x) && ty_eq(lo, hi) && (ty_eq(lo, x) || ty_eq(lo, F{})), x, Bad{})
    case Inverse{} Tup{+m, NoTy{}}:
      pick_ty(ty_eq(m, M4{}), M4{}, Bad{})
    case Sample{} Tup{+t, Tup{+uv, NoTy{}}}:
      pick_ty(ty_eq(t, Tex{}) && ty_eq(uv, V2{}), V4{}, Bad{})
    case Fetch{} Tup{+t, Tup{+at, NoTy{}}}:
      pick_ty(ty_eq(t, Tex{}) && ty_eq(at, IV2{}), V4{}, Bad{})
    case ToInt{} Tup{+a, NoTy{}}:
      pick_ty(ty_eq(a, F{}) || ty_eq(a, U{}) || ty_eq(a, I{}), I{}, Bad{})
    case ToFloat{} Tup{+a, NoTy{}}:
      pick_ty(ty_eq(a, F{}) || ty_eq(a, U{}) || ty_eq(a, I{}), F{}, Bad{})
    case Mat3Of{} Tup{+m, NoTy{}}:
      pick_ty(ty_eq(m, M4{}), M3{}, Bad{})
    case _ _:
      Bad{}

# How many components a type has (a matrix counts its columns).
def width(t: Ty) -> U32:
  match t:
    case F{}:
      1
    case I{}:
      1
    case U{}:
      1
    case B{}:
      1
    case V2{}:
      2
    case IV2{}:
      2
    case V3{}:
      3
    case V4{}:
      4
    case UV4{}:
      4
    case _:
      0

# How many float components an argument chain holds (for a vector made of
# parts: vec4(v3, 1.0) holds 4).
def parts_width(t: Ty) -> U32:
  match t:
    case Tup{h, rest}:
      (width(h) + parts_width(rest) : U32)
    case _:
      0

def all_floaty(t: Ty) -> Bool:
  match t:
    case Tup{h, rest}:
      (is_floaty(h) && all_floaty(rest))
    case NoTy{}:
      True{}
    case _:
      False{}

def all_ty(t: Ty, +want: Ty) -> Bool:
  match t:
    case Tup{h, rest}:
      (ty_eq(h, want) && all_ty(rest, want))
    case NoTy{}:
      True{}
    case _:
      False{}

def count(t: Ty) -> U32:
  match t:
    case Tup{_, rest}:
      (1 + count(rest) : U32)
    case _:
      0

# A constructor: a float vector from float parts that fill it; an int
# vector from ints; a matrix from its columns.
def make_ty(+want: Ty, +parts: Ty) -> Ty:
  match want:
    case V2{}:
      pick_ty(all_floaty(parts) && U32.is_eq(parts_width(parts), 2), V2{}, Bad{})
    case V3{}:
      pick_ty(all_floaty(parts) && U32.is_eq(parts_width(parts), 3), V3{}, Bad{})
    case V4{}:
      pick_ty(all_floaty(parts) && U32.is_eq(parts_width(parts), 4), V4{}, Bad{})
    case IV2{}:
      pick_ty(all_ty(parts, I{}) && U32.is_eq(count(parts), 2), IV2{}, Bad{})
    case M4{}:
      pick_ty(all_ty(parts, V4{}) && U32.is_eq(count(parts), 4), M4{}, Bad{})
    case M3{}:
      pick_ty(all_ty(parts, V3{}) && U32.is_eq(count(parts), 3), M3{}, Bad{})
    case _:
      Bad{}

# The scalar of a vector type (what one of its components is).
def scalar(t: Ty) -> Ty:
  match t:
    case IV2{}:
      I{}
    case UV4{}:
      U{}
    case _:
      F{}

# A vector of n components of a scalar.
def vector(+s: Ty, +n: U32) -> Ty:
  pick_ty(U32.is_eq(n, 1), s,
  pick_ty(U32.is_eq(n, 2) && ty_eq(s, F{}), V2{},
  pick_ty(U32.is_eq(n, 3) && ty_eq(s, F{}), V3{},
  pick_ty(U32.is_eq(n, 4) && ty_eq(s, F{}), V4{},
  pick_ty(U32.is_eq(n, 2) && ty_eq(s, I{}), IV2{},
  pick_ty(U32.is_eq(n, 4) && ty_eq(s, U{}), UV4{}, Bad{}))))))

# A swizzle of 1 to 4 letters of xyzw (or rgba), each inside the vector.
def letter_ok(+c: U32, +w: U32) -> Bool:
  (((U32.is_eq(c, 120) || U32.is_eq(c, 114)) && U32.is_lt(0, w)) ||    # x r
   ((U32.is_eq(c, 121) || U32.is_eq(c, 103)) && U32.is_lt(1, w)) ||    # y g
   ((U32.is_eq(c, 122) || U32.is_eq(c, 98)) && U32.is_lt(2, w)) ||     # z b
   ((U32.is_eq(c, 119) || U32.is_eq(c, 97)) && U32.is_lt(3, w)))       # w a

def letters_ok(cs: List<&2, Char>, +w: U32) -> Bool:
  match cs:
    case Nil{}:
      True{}
    case h <> t:
      (letter_ok(Char.to_u32(h), w) && letters_ok(t, w))

def swizzle_ty(+t: Ty, +sel: String) -> Ty:
  +cs = String.to_list(sel)
  +n = U32.from_nat(String.length(sel))
  pick_ty(U32.is_lt(0, n) && U32.is_lt(n, 5) && letters_ok(cs, width(t)) && Bool.not(is_matrix(t)),
          vector(scalar(t), n), Bad{})

def pick_or_bad(+c: Ty, +a: Ty, +b: Ty) -> Ty:
  pick_ty(ty_eq(c, B{}) && ty_eq(a, b), a, Bad{})

def ty(e: Expr) -> Ty:
  match e:
    case Lit{_}:
      F{}
    case LitI{_}:
      I{}
    case Var{_, t}:
      t
    case Front{}:
      B{}
    case Neg{a}:
      floaty_or_bad(ty(a))
    case Not{a}:
      pick_ty(ty_eq(ty(a), B{}), B{}, Bad{})
    case Bin{op, a, b}:
      binary(op, ty(a), ty(b))
    case Call{fn, args}:
      call_ty(fn, ty(args))
    case Make{want, args}:
      make_ty(want, ty(args))
    case Pick{c, a, b}:
      pick_or_bad(ty(c), ty(a), ty(b))
    case Part{a, sel}:
      swizzle_ty(ty(a), sel)
    case Arg{h, t}:
      Tup{ty(h), ty(t)}
    case End{}:
      NoTy{}

def is_bad(t: Ty) -> Bool:
  match t:
    case Bad{}:
      True{}
    case Tup{h, rest}:
      (is_bad(h) || is_bad(rest))
    case _:
      False{}

# Checking a program
# ==================

# Every expression of a body has a good type, every Let's expression has
# the Let's type. (Names are not checked; see Limits.)
def body_ok(b: Body) -> Bool:
  match b:
    case Let{_, +t, +e, rest}:
      (ty_eq(ty(e), t) && body_ok(rest))
    case Set{_, +e, rest}:
      (Bool.not(is_bad(ty(e))) && body_ok(rest))
    case When{+c, yes, rest}:
      (ty_eq(ty(c), B{}) && body_ok(yes) && body_ok(rest))
    case Kill{}:
      True{}
    case Stop{}:
      True{}

def body(p: Program) -> Body:
  Program{_, _, _, _, _, b} = p
  b

def ok(p: Program) -> Bool:
  body_ok(body(p))

def stage(p: Program) -> Stage:
  Program{s, _, _, _, _, _} = p
  s

def uniforms(p: Program) -> List<&2, Slot>:
  Program{_, us, _, _, _, _} = p
  us

def textures(p: Program) -> List<&2, Slot>:
  Program{_, _, ts, _, _, _} = p
  ts

def ins(p: Program) -> List<&2, Slot>:
  Program{_, _, _, xs, _, _} = p
  xs

def outs(p: Program) -> List<&2, Slot>:
  Program{_, _, _, _, xs, _} = p
  xs

def slot_name(s: Slot) -> String:
  Slot{n, _} = s
  n

def slot_ty(s: Slot) -> Ty:
  Slot{_, t} = s
  t

def has_slot(xs: List<&2, Slot>, +name: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (String.eq(slot_name(h), name) || has_slot(t, name))
