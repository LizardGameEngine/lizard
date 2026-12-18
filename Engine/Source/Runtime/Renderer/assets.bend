# Assets: what the page loaded for the renderer, as Bend values.
#
# Two kinds of file reach the renderer from outside Bend: a character's skin (the mesh
# Engine/Source/Programs/gltf.ts writes, skin.bin and skin.json, and one picture per part) and a project's shader
# files (Engine/Source/Programs/shaders/catalog.js: each one's text and its parameters, or what is wrong with it).
# The page reads them and hands their facts over through the defs below, so every rule about them
# is applied here: the layout of a skin's vertex is the skinned program's own inputs
# (shader/builtin.bend), and a shader's parameters are shader/asset.bend's.
#
# Limits now:
# - A skin's vertex holds what Engine/Source/Programs/gltf.ts writes and nothing else: position, normal, UV,
#   4 joints, 4 weights.
# - A part has at most one picture (its base color).

import Base
import ./gpu/gpu.bend as G
import ./shader/ir.bend as IR
import ./shader/builtin.bend as Builtin
import ./shader/asset.bend as A

# One part of a skin: its indices in the mesh, and its picture ("" when it has none).
type Part is Data:
  Part{first: U32, count: U32, texture: String}

type Skin is Data:
  Skin{name: String, url: String, bones: U32, layout: G.Layout, index_at: U32, indices: U32, parts: List<&2, Part>}

# A shader file that compiled: its parameters (shader/asset.bend) and its fragment program's text.
type Shader is Data:
  Shader{asset: A.Asset, source: String}

type Assets is Data:
  Assets{skins: List<&2, Skin>, shaders: List<&2, Shader>, problems: List<&2, A.Problem>}

def none() -> Assets:
  Assets{Nil{}, Nil{}, Nil{}}

def skins(a: Assets) -> List<&2, Skin>:
  Assets{s, _, _} = a
  s

def shaders(a: Assets) -> List<&2, Shader>:
  Assets{_, s, _} = a
  s

def problems(a: Assets) -> List<&2, A.Problem>:
  Assets{_, _, p} = a
  p

def Assets.pick(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

# Where a program's input is: its place in the program's list of inputs, which is the location
# shader/emit_glsl.bend writes for it. A name the program does not have gives the count of inputs.
def Assets.place(xs: List<&2, IR.Slot>, +want: String, +k: U32) -> U32:
  match xs:
    case Nil{}:
      k
    case h <> t:
      IR.Slot{n, _} = h
      Assets.pick(String.eq(n, want), k, Assets.place(t, want, (k + 1 : U32)))

def location(p: IR.Program, +name: String) -> U32:
  IR.Program{_, _, _, ins, _, _} = p
  Assets.place(ins, name, 0)

# A skin's vertex, from where Engine/Source/Programs/gltf.ts put each part of it (bytes from the vertex's start).
def skin_layout(+stride: U32, +position: U32, +normal: U32, +uv: U32, +joints: U32, +weights: U32) -> G.Layout:
  +p = Builtin.skinned_vert()
  G.Layout{stride,
    [G.Attr{location(p, "a_pos"), 3, G.AsFloat{}, position},
     G.Attr{location(p, "a_normal"), 3, G.AsFloat{}, normal},
     G.Attr{location(p, "a_uv"), 2, G.AsFloat{}, uv},
     G.Attr{location(p, "a_joints"), 4, G.AsShort{}, joints},
     G.Attr{location(p, "a_weights"), 4, G.AsUnit{}, weights}]}

def part(+first: U32, +count: U32, +texture: String) -> Part:
  Part{first, count, texture}

def skin(+name: String, +url: String, +bones: U32, +stride: U32, +position: U32, +normal: U32, +uv: U32, +joints: U32, +weights: U32, +index_at: U32, +indices: U32, +parts: List<&2, Part>) -> Skin:
  Skin{name, url, bones, skin_layout(stride, position, normal, uv, joints, weights), index_at, indices, parts}

def no_skin() -> Skin:
  Skin{"", "", 0, G.Layout{0, Nil{}}, 0, 0, Nil{}}

def skin_name(s: Skin) -> String:
  Skin{n, _, _, _, _, _, _} = s
  n

def skin_url(s: Skin) -> String:
  Skin{_, u, _, _, _, _, _} = s
  u

def skin_bones(s: Skin) -> U32:
  Skin{_, _, b, _, _, _, _} = s
  b

def skin_parts(s: Skin) -> List<&2, Part>:
  Skin{_, _, _, _, _, _, p} = s
  p

def Assets.pick_skin(c: Bool, a: Skin, b: Skin) -> Skin:
  match c:
    case True{}:
      a
    case False{}:
      b

# The skin with this name; an empty one (no name) when there is none.
def skin_named(xs: List<&2, Skin>, +want: String) -> Skin:
  match xs:
    case Nil{}:
      no_skin()
    case +h <> t:
      Assets.pick_skin(String.eq(skin_name(h), want), h, skin_named(t, want))

# Its place in the list (the count of skins when there is none).
def skin_index(xs: List<&2, Skin>, +want: String, +k: U32) -> U32:
  match xs:
    case Nil{}:
      k
    case +h <> t:
      Assets.pick(String.eq(skin_name(h), want), k, skin_index(t, want, (k + 1 : U32)))

# Shader files
# ============

def choice(+label: String, +value: F32) -> A.Choice:
  A.Choice{label, value}

def Assets.pick_control(c: Bool, a: A.Control, b: A.Control) -> A.Control:
  match c:
    case True{}:
      a
    case False{}:
      b

# A control by the word a shader's settings file uses for it (Engine/Source/Programs/shaders/catalog.js reads the
# same five words); any other word is a number.
def control(+word: String, +min: F32, +max: F32, +step: F32, +choices: List<&2, A.Choice>) -> A.Control:
  Assets.pick_control(String.eq(word, "slider"), A.AsSlider{min, max, step},
  Assets.pick_control(String.eq(word, "dropdown"), A.AsDropdown{choices},
  Assets.pick_control(String.eq(word, "toggle"), A.AsToggle{},
  Assets.pick_control(String.eq(word, "color"), A.AsColor{}, A.AsNumber{}))))

def param(+name: String, +label: String, +word: String, +min: F32, +max: F32, +step: F32, +choices: List<&2, A.Choice>, +default: List<&2, F32>) -> A.Param:
  A.Param{name, label, control(word, min, max, step, choices), default}

def shader(+id: String, +label: String, +language: String, +params: List<&2, A.Param>, +source: String) -> Shader:
  Shader{A.Asset{id, label, language, params}, source}

def problem(+path: String, +message: String) -> A.Problem:
  A.Problem{path, path, message}

def assets(+skins: List<&2, Skin>, +shaders: List<&2, Shader>, +problems: List<&2, A.Problem>) -> Assets:
  Assets{skins, shaders, problems}

def shader_asset(s: Shader) -> A.Asset:
  Shader{a, _} = s
  a

def shader_source(s: Shader) -> String:
  Shader{_, x} = s
  x

def no_shader() -> Shader:
  Shader{A.no_asset(), ""}

def Assets.pick_shader(c: Bool, a: Shader, b: Shader) -> Shader:
  match c:
    case True{}:
      a
    case False{}:
      b

# The shader file with this id; an empty one (no id) when there is none.
def shader_of(xs: List<&2, Shader>, +want: String) -> Shader:
  match xs:
    case Nil{}:
      no_shader()
    case +h <> t:
      Assets.pick_shader(String.eq(A.id(shader_asset(h)), want), h, shader_of(t, want))
