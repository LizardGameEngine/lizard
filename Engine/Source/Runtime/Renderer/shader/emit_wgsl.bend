# A program of the kernel IR (ir.bend) as WGSL text, the shader language
# WebGPU takes. Engine/Docs/render-plan.md, R1. The same programs become GLSL
# through emit_glsl.bend.
#
# How the IR's pieces map to WGSL:
# - Uniforms: one struct at @group(0) @binding(0), read as `u.<name>`.
# - Textures: texture k at binding 1 + 2k, its sampler `<name>_s` at
#   binding 2 + 2k.
# - Inputs: a struct `vin` (vertex attributes at @location in list order;
#   for a fragment program, the vertex program's outputs in the same order,
#   plus `front`, the front-facing flag).
# - Outputs: a struct `vout` returned at the end (a vertex program's clip
#   position is `vout.position`; a fragment program's color is location 0).
# - Locals are `var`, so a later Set may change them.
# - WGSL has no inverse() and no mat3(mat4): two helpers, written once below,
#   stand in for them.
#
# Limits now:
# - Each program declares its own uniform struct. A pipeline whose two
#   stages both have uniforms needs one shared block (Engine/Docs/render-plan.md,
#   R2, the frame block) before it can draw on WebGPU.
# - Every texture gets a sampler, used or not. textureSample names it
#   after the texture (`<name>_s`), so a sampled texture must be a Var.
# - Checked only by the browser's WGSL compiler (Engine/Source/Programs/wgsl.ts); nothing
#   draws with WGSL yet (R3).

import Base
import ./ir.bend as IR
import ./node.bend as N

def ty_name(t: IR.Ty) -> String:
  match t:
    case IR.F{}:
      "f32"
    case IR.V2{}:
      "vec2f"
    case IR.V3{}:
      "vec3f"
    case IR.V4{}:
      "vec4f"
    case IR.M3{}:
      "mat3x3f"
    case IR.M4{}:
      "mat4x4f"
    case IR.I{}:
      "i32"
    case IR.U{}:
      "u32"
    case IR.IV2{}:
      "vec2i"
    case IR.UV4{}:
      "vec4u"
    case IR.B{}:
      "bool"
    case IR.Tex{}:
      "texture_2d<f32>"
    case _:
      "bad"

def fun_name(f: IR.Fun) -> String:
  match f:
    case IR.Sin{}:
      "sin"
    case IR.Cos{}:
      "cos"
    case IR.Mix{}:
      "mix"
    case IR.Normalize{}:
      "normalize"
    case IR.Dot{}:
      "dot"
    case IR.Pow{}:
      "pow"
    case IR.Max{}:
      "max"
    case IR.Min{}:
      "min"
    case IR.Clamp{}:
      "clamp"
    case IR.Smoothstep{}:
      "smoothstep"
    case IR.Distance{}:
      "distance"
    case IR.Length{}:
      "length"
    case IR.Abs{}:
      "abs"
    case IR.Fract{}:
      "fract"
    case IR.Fwidth{}:
      "fwidth"
    case IR.Sqrt{}:
      "sqrt"
    case IR.Inverse{}:
      "inverse4"
    case IR.Sample{}:
      "textureSample"
    case IR.Fetch{}:
      "textureLoad"
    case IR.ToInt{}:
      "i32"
    case IR.ToFloat{}:
      "f32"
    case IR.Mat3Of{}:
      "mat3_of"

def fun_tail(f: IR.Fun) -> String:
  match f:
    case IR.Fetch{}:
      ", 0"
    case _:
      ""

def op_text(op: IR.Op) -> String:
  match op:
    case IR.Add{}:
      " + "
    case IR.Sub{}:
      " - "
    case IR.Mul{}:
      " * "
    case IR.Div{}:
      " / "
    case IR.Lt{}:
      " < "
    case IR.Gt{}:
      " > "
    case IR.And{}:
      " && "
    case IR.Or{}:
      " || "

def is_end(e: IR.Expr) -> Bool:
  match e:
    case IR.End{}:
      True{}
    case _:
      False{}

def sep(c: Bool) -> String:
  match c:
    case True{}:
      ""
    case False{}:
      ", "

def pick_s(c: Bool, +a: String, +b: String) -> String:
  match c:
    case True{}:
      a
    case False{}:
      b

# Where a name lives: a uniform (u.), an input (vin.), an output (vout.),
# or a local / a texture (as written).
type Scope is Data:
  Scope{uniforms: List<&2, IR.Slot>, ins: List<&2, IR.Slot>, outs: List<&2, IR.Slot>}

def name_of(+sc: Scope, +n: String) -> String:
  Scope{+us, +ins, +outs} = sc
  pick_s(IR.has_slot(us, n), String.append("u.", n),
  pick_s(IR.has_slot(ins, n), String.append("vin.", n),
  pick_s(IR.has_slot(outs, n), String.append("vout.", n), n)))

def expr(e: IR.Expr, +sc: Scope) -> String:
  match e:
    case IR.Lit{v}:
      N.number(v)
    case IR.LitI{v}:
      U32.show(v)
    case IR.Var{name, _}:
      name_of(sc, name)
    case IR.Front{}:
      "vin.front"
    case IR.Neg{a}:
      String.concat(["(-", expr(a, sc), ")"])
    case IR.Not{a}:
      String.concat(["(!", expr(a, sc), ")"])
    case IR.Bin{op, a, b}:
      String.concat(["(", expr(a, sc), op_text(op), expr(b, sc), ")"])
    case IR.Call{IR.Sample{}, IR.Arg{IR.Var{+tn, _}, r}}:
      String.concat(["textureSample(", tn, ", ", tn, "_s, ", expr(r, sc), ")"])
    case IR.Call{+fn, +args}:
      String.concat([fun_name(fn), "(", expr(args, sc), fun_tail(fn), ")"])
    case IR.Make{t, args}:
      String.concat([ty_name(t), "(", expr(args, sc), ")"])
    case IR.Pick{c, a, b}:
      String.concat(["select(", expr(b, sc), ", ", expr(a, sc), ", ", expr(c, sc), ")"])
    case IR.Part{a, sel}:
      String.concat([expr(a, sc), ".", sel])
    case IR.Arg{h, +t}:
      String.concat([expr(h, sc), sep(is_end(t)), expr(t, sc)])
    case IR.End{}:
      ""

def target(t: IR.Target) -> String:
  match t:
    case IR.Local{n}:
      n
    case IR.Out{n}:
      String.append("vout.", n)
    case IR.Position{}:
      "vout.position"

def body(b: IR.Body, +pad: String, +sc: Scope) -> List<&2, String>:
  match b:
    case IR.Let{name, t, e, rest}:
      String.concat([pad, "var ", name, ": ", ty_name(t), " = ", expr(e, sc), ";"]) <> body(rest, pad, sc)
    case IR.Set{to, e, rest}:
      String.concat([pad, target(to), " = ", expr(e, sc), ";"]) <> body(rest, pad, sc)
    case IR.When{c, yes, rest}:
      List.concat(&2, String, [
        [String.concat([pad, "if (", expr(c, sc), ") {"])],
        body(yes, String.append(pad, "  "), sc),
        [String.append(pad, "}")],
        body(rest, pad, sc)])
    case IR.Kill{}:
      [String.append(pad, "discard;")]
    case IR.Stop{}:
      Nil{}

def fields(xs: List<&2, IR.Slot>) -> List<&2, String>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      IR.Slot{name, ty} = h
      String.concat(["  ", name, ": ", ty_name(ty), ","]) <> fields(t)

def located(xs: List<&2, IR.Slot>, +k: U32) -> List<&2, String>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      IR.Slot{name, ty} = h
      String.concat(["  @location(", U32.show(k), ") ", name, ": ", ty_name(ty), ","])
        <> located(t, (k + 1 : U32))

def uniform_block(us: List<&2, IR.Slot>) -> List<&2, String>:
  match us:
    case Nil{}:
      Nil{}
    case _:
      List.concat(&2, String, [
        ["struct Uniforms {"], fields(us), ["};"],
        ["@group(0) @binding(0) var<uniform> u: Uniforms;"]])

def texture_bindings(ts: List<&2, IR.Slot>, +k: U32) -> List<&2, String>:
  match ts:
    case Nil{}:
      Nil{}
    case h <> t:
      IR.Slot{+name, _} = h
      +b = (1 + (2 * k) : U32)
      List.append(&2, String, [
        String.concat(["@group(0) @binding(", U32.show(b), ") var ", name, ": texture_2d<f32>;"]),
        String.concat(["@group(0) @binding(", U32.show((b + 1 : U32)), ") var ", name, "_s: sampler;"])],
        texture_bindings(t, (k + 1 : U32)))

def helpers() -> List<&2, String>:
  ["fn mat3_of(m: mat4x4f) -> mat3x3f { return mat3x3f(m[0].xyz, m[1].xyz, m[2].xyz); }",
   "// A 4x4 inverse by cofactors (the method of gl-matrix's mat4.invert, MIT).",
   "fn inverse4(m: mat4x4f) -> mat4x4f {",
   "  let a00 = m[0][0]; let a01 = m[0][1]; let a02 = m[0][2]; let a03 = m[0][3];",
   "  let a10 = m[1][0]; let a11 = m[1][1]; let a12 = m[1][2]; let a13 = m[1][3];",
   "  let a20 = m[2][0]; let a21 = m[2][1]; let a22 = m[2][2]; let a23 = m[2][3];",
   "  let a30 = m[3][0]; let a31 = m[3][1]; let a32 = m[3][2]; let a33 = m[3][3];",
   "  let b00 = a00 * a11 - a01 * a10; let b01 = a00 * a12 - a02 * a10;",
   "  let b02 = a00 * a13 - a03 * a10; let b03 = a01 * a12 - a02 * a11;",
   "  let b04 = a01 * a13 - a03 * a11; let b05 = a02 * a13 - a03 * a12;",
   "  let b06 = a20 * a31 - a21 * a30; let b07 = a20 * a32 - a22 * a30;",
   "  let b08 = a20 * a33 - a23 * a30; let b09 = a21 * a32 - a22 * a31;",
   "  let b10 = a21 * a33 - a23 * a31; let b11 = a22 * a33 - a23 * a32;",
   "  let det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;",
   "  return mat4x4f(",
   "    a11 * b11 - a12 * b10 + a13 * b09, a02 * b10 - a01 * b11 - a03 * b09,",
   "    a31 * b05 - a32 * b04 + a33 * b03, a22 * b04 - a21 * b05 - a23 * b03,",
   "    a12 * b08 - a10 * b11 - a13 * b07, a00 * b11 - a02 * b08 + a03 * b07,",
   "    a32 * b02 - a30 * b05 - a33 * b01, a20 * b05 - a22 * b02 + a23 * b01,",
   "    a10 * b10 - a11 * b08 + a13 * b06, a01 * b08 - a00 * b10 - a03 * b06,",
   "    a30 * b04 - a31 * b02 + a33 * b00, a21 * b02 - a20 * b04 - a23 * b00,",
   "    a11 * b07 - a10 * b09 - a12 * b06, a00 * b09 - a01 * b07 + a02 * b06,",
   "    a31 * b01 - a30 * b03 - a32 * b00, a20 * b03 - a21 * b01 + a22 * b00) * (1.0 / det);",
   "}"]

def stage_text(s: IR.Stage, ins: List<&2, IR.Slot>, outs: List<&2, IR.Slot>, b: List<&2, String>) -> List<&2, String>:
  match s:
    case IR.Vertex{}:
      List.concat(&2, String, [
        ["struct VIn {"], located(ins, 0), ["};"],
        ["struct VOut {", "  @builtin(position) position: vec4f,"], located(outs, 0), ["};"],
        ["@vertex", "fn main(vin: VIn) -> VOut {", "  var vout: VOut;"],
        b,
        ["  return vout;", "}"]])
    case IR.Fragment{}:
      List.concat(&2, String, [
        ["struct FIn {", "  @builtin(front_facing) front: bool,"], located(ins, 0), ["};"],
        ["struct FOut {"], located(outs, 0), ["};"],
        ["@fragment", "fn main(vin: FIn) -> FOut {", "  var vout: FOut;"],
        b,
        ["  return vout;", "}"]])

# The whole program as one text.
def text(p: IR.Program) -> String:
  IR.Program{s, +us, ts, +ins, +outs, b} = p
  String.join(List.concat(&2, String, [
    helpers(),
    uniform_block(us),
    texture_bindings(ts, 0),
    stage_text(s, ins, outs, body(b, "  ", Scope{us, ins, outs}))]), "\n")
