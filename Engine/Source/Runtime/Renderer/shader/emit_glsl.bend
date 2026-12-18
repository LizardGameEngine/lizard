# A program of the kernel IR (ir.bend) as GLSL ES 3.00 text, the shader
# language WebGL2 takes. Engine/Docs/render-plan.md, R1.
#
# Every binary operation is written in parentheses, so the text never
# depends on GLSL's precedence rules. Floats are written with a point
# (node.bend's number: GLSL reads 1 as an int).
#
# Limits now:
# - Everything is highp (float, int, sampler2D) in both stages: the same
#   precision on phones and desktops, at some cost on old phone GPUs.
# - Vertex inputs get explicit locations in the order they are listed.
# - The text is built as Bend strings: cheap on the JS target (native
#   strings), slow inside the law checker, so laws count structure and
#   never compare long texts.

import Base
import ./ir.bend as IR
import ./node.bend as N

def ty_name(t: IR.Ty) -> String:
  match t:
    case IR.F{}:
      "float"
    case IR.V2{}:
      "vec2"
    case IR.V3{}:
      "vec3"
    case IR.V4{}:
      "vec4"
    case IR.M3{}:
      "mat3"
    case IR.M4{}:
      "mat4"
    case IR.I{}:
      "int"
    case IR.U{}:
      "uint"
    case IR.IV2{}:
      "ivec2"
    case IR.UV4{}:
      "uvec4"
    case IR.B{}:
      "bool"
    case IR.Tex{}:
      "sampler2D"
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
      "inverse"
    case IR.Sample{}:
      "texture"
    case IR.Fetch{}:
      "texelFetch"
    case IR.ToInt{}:
      "int"
    case IR.ToFloat{}:
      "float"
    case IR.Mat3Of{}:
      "mat3"

# What a built-in adds after its arguments (texelFetch's mip level).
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

def expr(e: IR.Expr) -> String:
  match e:
    case IR.Lit{v}:
      N.number(v)
    case IR.LitI{v}:
      U32.show(v)
    case IR.Var{name, _}:
      name
    case IR.Front{}:
      "gl_FrontFacing"
    case IR.Neg{a}:
      String.concat(["(-", expr(a), ")"])
    case IR.Not{a}:
      String.concat(["(!", expr(a), ")"])
    case IR.Bin{op, a, b}:
      String.concat(["(", expr(a), op_text(op), expr(b), ")"])
    case IR.Call{+fn, args}:
      String.concat([fun_name(fn), "(", expr(args), fun_tail(fn), ")"])
    case IR.Make{t, args}:
      String.concat([ty_name(t), "(", expr(args), ")"])
    case IR.Pick{c, a, b}:
      String.concat(["(", expr(c), " ? ", expr(a), " : ", expr(b), ")"])
    case IR.Part{a, sel}:
      String.concat([expr(a), ".", sel])
    case IR.Arg{h, +t}:
      String.concat([expr(h), sep(is_end(t)), expr(t)])
    case IR.End{}:
      ""

def target(t: IR.Target) -> String:
  match t:
    case IR.Local{n}:
      n
    case IR.Out{n}:
      n
    case IR.Position{}:
      "gl_Position"

def body(b: IR.Body, +pad: String) -> List<&2, String>:
  match b:
    case IR.Let{name, t, e, rest}:
      String.concat([pad, ty_name(t), " ", name, " = ", expr(e), ";"]) <> body(rest, pad)
    case IR.Set{to, e, rest}:
      String.concat([pad, target(to), " = ", expr(e), ";"]) <> body(rest, pad)
    case IR.When{c, yes, rest}:
      List.concat(&2, String, [
        [String.concat([pad, "if (", expr(c), ") {"])],
        body(yes, String.append(pad, "  ")),
        [String.append(pad, "}")],
        body(rest, pad)])
    case IR.Kill{}:
      [String.append(pad, "discard;")]
    case IR.Stop{}:
      Nil{}

def decls(xs: List<&2, IR.Slot>, +word: String) -> List<&2, String>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      IR.Slot{name, ty} = h
      String.concat([word, " ", ty_name(ty), " ", name, ";"]) <> decls(t, word)

def located(xs: List<&2, IR.Slot>, +k: U32) -> List<&2, String>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      IR.Slot{name, ty} = h
      String.concat(["layout(location = ", U32.show(k), ") in ", ty_name(ty), " ", name, ";"])
        <> located(t, (k + 1 : U32))

def inputs(s: IR.Stage, xs: List<&2, IR.Slot>) -> List<&2, String>:
  match s:
    case IR.Vertex{}:
      located(xs, 0)
    case IR.Fragment{}:
      decls(xs, "in")

def head() -> List<&2, String>:
  ["#version 300 es",
   "precision highp float;",
   "precision highp int;",
   "precision highp sampler2D;"]

# The whole program as one text.
def text(p: IR.Program) -> String:
  IR.Program{s, us, ts, ins, outs, b} = p
  String.join(List.concat(&2, String, [
    head(),
    decls(us, "uniform"),
    decls(ts, "uniform"),
    inputs(s, ins),
    decls(outs, "out"),
    ["void main() {"],
    body(b, "  "),
    ["}"]]), "\n")
