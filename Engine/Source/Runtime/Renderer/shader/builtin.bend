# The engine's own shader programs, in the kernel IR (ir.bend). glsl.bend
# turns them into GLSL for today's WebGL2 renderer; emit_wgsl.bend turns
# the same programs into WGSL. Engine/Docs/render-plan.md, R1.
#
# Each program does what the hand-written GLSL in glsl.bend did before R1
# (same names, same math), so the pictures stay the same
# (Engine/Source/Programs/shot.ts).
#
# Limits now:
# - The line, mesh and skinned programs each declare their own uniforms;
#   one uniform block shared by a pipeline comes with the frame block
#   (Engine/Docs/render-plan.md, R2).
# - mesh_vert still inverts a 4x4 matrix per vertex to find the eye in the
#   mesh's own space (for imported shaders that read v_local_view); R4
#   removes it.
# - skinned_frag's light is the half-Lambert look (stylized, soft); the
#   standard surface comes in R4.

import Base
import ../../Core/vector.bend as V
import ./ir.bend as IR
import ./node.bend as N
import ./compile.bend as G

def slot(+name: String, +ty: IR.Ty) -> IR.Slot:
  IR.Slot{name, ty}

def var(+name: String, +ty: IR.Ty) -> IR.Expr:
  IR.Var{name, ty}

# The lines of the World
# ======================

# Each vertex is a position and a color, placed on the screen by the
# camera's view-projection matrix (u_vp).
def line_vert() -> IR.Program:
  IR.Program{IR.Vertex{},
    [slot("u_vp", IR.M4{})],
    Nil{},
    [slot("a_pos", IR.V3{}), slot("a_col", IR.V3{})],
    [slot("v_pos", IR.V3{}), slot("v_col", IR.V3{})],
    IR.Set{IR.Out{"v_pos"}, var("a_pos", IR.V3{}),
    IR.Set{IR.Out{"v_col"}, var("a_col", IR.V3{}),
    IR.Set{IR.Position{}, IR.mul(var("u_vp", IR.M4{}), IR.vec4_of(var("a_pos", IR.V3{}), IR.Lit{1.0})),
    IR.Stop{}}}}}

# Each pixel of a line keeps its color and fades with its distance from the
# eye, between u_fade.x and u_fade.y meters (world.bend decides them).
def line_frag() -> IR.Program:
  +fade = var("u_fade", IR.V2{})
  IR.Program{IR.Fragment{},
    [slot("u_eye", IR.V3{}), slot("u_fade", IR.V2{})],
    Nil{},
    [slot("v_pos", IR.V3{}), slot("v_col", IR.V3{})],
    [slot("color", IR.V4{})],
    IR.Let{"a", IR.F{},
      IR.sub(IR.Lit{1.0}, IR.call3(IR.Smoothstep{}, IR.Part{fade, "x"}, IR.Part{fade, "y"},
        IR.call2(IR.Distance{}, var("v_pos", IR.V3{}), var("u_eye", IR.V3{})))),
    IR.Set{IR.Out{"color"}, IR.vec4_of(var("v_col", IR.V3{}), var("a", IR.F{})),
    IR.Stop{}}}}

# Meshes
# ======

# Each vertex is only a position, built around the mesh's own origin
# (Engine/Source/Runtime/Renderer/mesh.bend). The model matrix (u_model) puts it in the World;
# the camera's view-projection (u_vp) puts it on the screen. In perspective
# the eye maps to clip x = y = w = 0, so inverse(local_to_clip) of
# (0, 0, 1, 0) is the eye in the mesh's own space.
def mesh_vert() -> IR.Program:
  +ltc = var("local_to_clip", IR.M4{})
  +eye = var("eye", IR.V4{})
  +pos = var("a_pos", IR.V3{})
  IR.Program{IR.Vertex{},
    [slot("u_vp", IR.M4{}), slot("u_model", IR.M4{})],
    Nil{},
    [slot("a_pos", IR.V3{})],
    [slot("v_local_position", IR.V3{}), slot("v_local_view", IR.V3{})],
    IR.Let{"local_to_clip", IR.M4{}, IR.mul(var("u_vp", IR.M4{}), var("u_model", IR.M4{})),
    IR.Let{"eye", IR.V4{}, IR.mul(IR.call1(IR.Inverse{}, ltc), IR.vec4(IR.Lit{0.0}, IR.Lit{0.0}, IR.Lit{1.0}, IR.Lit{0.0})),
    IR.Set{IR.Out{"v_local_position"}, pos,
    IR.Set{IR.Out{"v_local_view"}, IR.sub(IR.div(IR.Part{eye, "xyz"}, IR.Part{eye, "w"}), pos),
    IR.Set{IR.Position{}, IR.mul(ltc, IR.vec4_of(pos, IR.Lit{1.0})),
    IR.Stop{}}}}}}}

# Every pixel of a mesh gets the color a graph gives (node.bend), one Let
# per node (compile.bend), with a uniform for each parameter. `base` must
# be a vec3 (a law checks the water's). u_time is declared for graphs that
# use Time; the driver drops it when nothing reads it.
def mesh_frag(+base: N.Node) -> IR.Program:
  +g = G.graph(base)
  IR.Program{IR.Fragment{},
    slot("u_time", IR.F{}) <> G.slots(g),
    Nil{},
    Nil{},
    [slot("color", IR.V4{})],
    G.lets(g, IR.Set{IR.Out{"color"}, IR.vec4_of(G.result(g), IR.Lit{1.0}), IR.Stop{}})}

# Skinned meshes
# ==============
#
# A character's skin (Engine/Source/Runtime/Animation/skin.bend). Each vertex carries 4 bone
# indices and 4 weights (16-bit, read as 0..1). The skinning matrices sit
# in a float texture, one bone per row of 4 texels (one matrix column
# each), because WebGL2 only promises 256 uniform vectors in a vertex
# shader: about 60 bones as uniforms, and the reference rig has 171.
#
# The texture has two poses, one after the other, and u_pose says where each
# begins and how far from the older to the newer the skin is (Engine/Source/Runtime/Renderer/frame/
# crowd.bend). At 1 only the newer is read. u_place is where the character stands.

# Bone i's matrix: the four texels of row i of u_bones, of the pose that begins at row `first`.
def bone(i: IR.Expr, first: IR.Expr) -> IR.Expr:
  +row = IR.add(IR.call1(IR.ToInt{}, i), IR.call1(IR.ToInt{}, first))
  +tex = var("u_bones", IR.Tex{})
  IR.Make{IR.M4{}, IR.args4(
    IR.call2(IR.Fetch{}, tex, IR.Make{IR.IV2{}, IR.args2(IR.LitI{0}, row)}),
    IR.call2(IR.Fetch{}, tex, IR.Make{IR.IV2{}, IR.args2(IR.LitI{1}, row)}),
    IR.call2(IR.Fetch{}, tex, IR.Make{IR.IV2{}, IR.args2(IR.LitI{2}, row)}),
    IR.call2(IR.Fetch{}, tex, IR.Make{IR.IV2{}, IR.args2(IR.LitI{3}, row)}))}

# A vertex's four bones in a pose, by their weights.
def bones(+first: IR.Expr) -> IR.Expr:
  +w = var("a_weights", IR.V4{})
  +j = var("a_joints", IR.UV4{})
  IR.add(IR.add(IR.add(
    IR.mul(IR.Part{w, "x"}, bone(IR.Part{j, "x"}, first)),
    IR.mul(IR.Part{w, "y"}, bone(IR.Part{j, "y"}, first))),
    IR.mul(IR.Part{w, "z"}, bone(IR.Part{j, "z"}, first))),
    IR.mul(IR.Part{w, "w"}, bone(IR.Part{j, "w"}, first)))

def skinned_vert() -> IR.Program:
  +m = var("m", IR.M4{})
  +pose = var("u_pose", IR.V3{})
  +place = var("u_place", IR.M4{})
  +mix : IR.Expr = IR.Part{pose, "z"}
  IR.Program{IR.Vertex{},
    [slot("u_vp", IR.M4{}), slot("u_place", IR.M4{}), slot("u_pose", IR.V3{})],
    [slot("u_bones", IR.Tex{})],
    [slot("a_pos", IR.V3{}), slot("a_normal", IR.V3{}), slot("a_uv", IR.V2{}),
     slot("a_joints", IR.UV4{}), slot("a_weights", IR.V4{})],
    [slot("v_normal", IR.V3{}), slot("v_uv", IR.V2{}), slot("v_world", IR.V3{})],
    IR.Let{"m", IR.M4{}, bones(IR.Part{pose, "x"}),
    IR.When{IR.Bin{IR.Lt{}, mix, IR.Lit{1.0}},
      IR.Set{IR.Local{"m"}, IR.add(IR.mul(mix, m), IR.mul(IR.sub(IR.Lit{1.0}, mix), bones(IR.Part{pose, "y"}))), IR.Stop{}},
    IR.Set{IR.Out{"v_normal"}, IR.mul(IR.call1(IR.Mat3Of{}, place), IR.mul(IR.call1(IR.Mat3Of{}, m), var("a_normal", IR.V3{}))),
    IR.Set{IR.Out{"v_uv"}, var("a_uv", IR.V2{}),
    IR.Let{"world", IR.V4{}, IR.mul(place, IR.mul(m, IR.vec4_of(var("a_pos", IR.V3{}), IR.Lit{1.0}))),
    IR.Set{IR.Out{"v_world"}, IR.Part{var("world", IR.V4{}), "xyz"},
    IR.Set{IR.Position{}, IR.mul(var("u_vp", IR.M4{}), var("world", IR.V4{})),
    IR.Stop{}}}}}}}}}

# Light: one sun and the sky. Wrapped diffuse ("half Lambert": the shadow
# side never goes black) keeps a stylized, soft look; a faint rim from the
# sky lifts the outline. Base color from the texture, or u_tint (glsl.bend's
# tint()) without one. The rim looks from the eye (u_eye, the camera's
# position) to each fragment, so it is right wherever the character stands.
def skinned_frag() -> IR.Program:
  +n = var("n", IR.V3{})
  +tex = var("tex", IR.V4{})
  +textured = var("u_textured", IR.F{})
  +wrap = var("wrap", IR.F{})
  IR.Program{IR.Fragment{},
    [slot("u_textured", IR.F{}), slot("u_tint", IR.V3{}), slot("u_sun", IR.V3{}), slot("u_eye", IR.V3{})],
    [slot("u_tex", IR.Tex{})],
    [slot("v_normal", IR.V3{}), slot("v_uv", IR.V2{}), slot("v_world", IR.V3{})],
    [slot("color", IR.V4{})],
    IR.Let{"n", IR.V3{}, IR.call1(IR.Normalize{}, var("v_normal", IR.V3{})),
    IR.When{IR.Not{IR.Front{}}, IR.Set{IR.Local{"n"}, IR.Neg{n}, IR.Stop{}},
    IR.Let{"tex", IR.V4{}, IR.call2(IR.Sample{}, var("u_tex", IR.Tex{}), var("v_uv", IR.V2{})),
    IR.When{IR.Bin{IR.And{}, IR.Bin{IR.Gt{}, textured, IR.Lit{0.5}}, IR.Bin{IR.Lt{}, IR.Part{tex, "a"}, IR.Lit{0.5}}},
      IR.Kill{},
    IR.Let{"base", IR.V3{}, IR.call3(IR.Mix{}, var("u_tint", IR.V3{}), IR.Part{tex, "rgb"}, textured),
    IR.Let{"wrap", IR.F{},
      IR.add(IR.mul(IR.call2(IR.Dot{}, n, IR.call1(IR.Normalize{}, var("u_sun", IR.V3{}))), IR.Lit{0.5}), IR.Lit{0.5}),
    IR.Let{"light", IR.F{}, IR.add(IR.Lit{0.35}, IR.mul(IR.mul(IR.Lit{0.75}, wrap), wrap)),
    IR.Let{"rim", IR.F{},
      IR.mul(IR.call2(IR.Pow{},
        IR.sub(IR.Lit{1.0}, IR.call2(IR.Max{},
          IR.call2(IR.Dot{}, n, IR.call1(IR.Normalize{}, IR.sub(var("u_eye", IR.V3{}), var("v_world", IR.V3{})))),
          IR.Lit{0.0})),
        IR.Lit{3.0}), IR.Lit{0.15}),
    IR.Set{IR.Out{"color"},
      IR.vec4_of(IR.add(IR.mul(var("base", IR.V3{}), var("light", IR.F{})), var("rim", IR.F{})), IR.Lit{1.0}),
    IR.Stop{}}}}}}}}}}}

# The ground of a Landscape
# =======================
#
# Every square of ground (Engine/Source/Runtime/Landscape/patch.bend) is the same flat mesh of 65 x 65 corners
# (mesh.bend's plane). u_noise has the shape of its hills, from 0 to 1, and the vertex program
# lifts each corner by the rule of Engine/Source/Runtime/Landscape/height.bend's rise: the two are compared in
# Tests/render/land.bend.
#
#   u_patch   the square's first corner from the render origin on X and Z, and its meters in the
#             World past a strong line of the grid, on X and Z
#   u_level   its level (Engine/Source/Runtime/Landscape/lod.bend): the meters between two of its points, and how far
#             from the eye they begin and end to slide
#   u_lens    the depths of its level (Engine/Source/Runtime/Engine/Scene/camera.bend)
#   u_area    the Landscape's borders from the render origin: first X and Z, last X and Z
#   u_land    how high its actor stands, how high its hills are, how wide its border is, and how far
#             above or below all of them the eye is

def Land.edge(+c: IR.Expr, +lo: String, +hi: String) -> IR.Expr:
  +area = var("u_area", IR.V4{})
  IR.call3(IR.Smoothstep{}, IR.Lit{0.0}, IR.Part{var("u_land", IR.V4{}), "z"},
    IR.call2(IR.Min{}, IR.sub(c, IR.Part{area, lo}), IR.sub(IR.Part{area, hi}, c)))

# The shape of the hills at corner (i, j) of the square, from -2 to 66.
def Land.shape(+i: IR.Expr, +j: IR.Expr) -> IR.Expr:
  +mid : IR.Expr = IR.Lit{2.5}
  IR.Part{IR.call2(IR.Fetch{}, var("u_noise", IR.Tex{}), IR.Make{IR.IV2{}, IR.args2(IR.call1(IR.ToInt{}, IR.add(i, mid)), IR.call1(IR.ToInt{}, IR.add(j, mid)))}), "x"}

# The ground's height at (x, z) from the render origin, where the shape of the hills is `shape`.
def land_rise(+x: IR.Expr, +z: IR.Expr, +shape: IR.Expr) -> IR.Expr:
  +land = var("u_land", IR.V4{})
  IR.mul(IR.mul(Land.edge(x, "x", "z"), Land.edge(z, "y", "w")),
    IR.add(IR.Part{land, "x"}, IR.mul(IR.Part{land, "y"}, shape)))

# How far corner c has to go back to lie on one of the next level: 1 for every second one, or 0.
def land_odd(+c: IR.Expr) -> IR.Expr:
  IR.mul(IR.call1(IR.Fract{}, IR.mul(c, IR.Lit{0.5})), IR.Lit{2.0})

# How much of that way the corners are: 0 near the eye and 1 at the end of the level.
def land_slide(+far: IR.Expr) -> IR.Expr:
  +level = var("u_level", IR.V3{})
  IR.call3(IR.Clamp{}, IR.div(IR.sub(far, IR.Part{level, "y"}), IR.sub(IR.Part{level, "z"}, IR.Part{level, "y"})), IR.Lit{0.0}, IR.Lit{1.0})

# How much the ground falls in two meters along one axis: lo and hi are its heights `by` corners before
# and after.
def Land.fall(+lo: IR.Expr, +hi: IR.Expr, +by: F32) -> IR.Expr:
  IR.div(IR.sub(lo, hi), IR.mul(IR.Lit{by}, IR.Part{var("u_level", IR.V3{}), "x"}))

# The slope at corner (i, j) of the square, which is at (x, z), as the direction its ground faces:
# taken from the four corners `by` away.
def Land.faces(+i: IR.Expr, +j: IR.Expr, +x: IR.Expr, +z: IR.Expr, +by: F32) -> IR.Expr:
  +far : IR.Expr = IR.Lit{by}
  +away = IR.mul(far, IR.Part{var("u_level", IR.V3{}), "x"})
  IR.vec3(
    Land.fall(land_rise(IR.sub(x, away), z, Land.shape(IR.sub(i, far), j)), land_rise(IR.add(x, away), z, Land.shape(IR.add(i, far), j)), by),
    IR.Lit{2.0},
    Land.fall(land_rise(x, IR.sub(z, away), Land.shape(i, IR.sub(j, far))), land_rise(x, IR.add(z, away), Land.shape(i, IR.add(j, far))), by))

# A square's corners slide, far from the eye, until the square has the shape of the next level's
# (Engine/Source/Runtime/Landscape/lod.bend): their place, their height and their slope go together, so the light does
# not jump either. The distance is measured before they slide, and from the height of the nearest
# hill there could be, so two squares that share a corner move it the same.
#
# The corners outside the Landscape are brought to its border, where the ground is at the World's, so
# its edge is exact whatever squares it crosses. An endless one has its borders where nothing is.
def land_vert() -> IR.Program:
  +patch = var("u_patch", IR.V4{})
  +area = var("u_area", IR.V4{})
  +eye = var("u_eye", IR.V3{})
  +step : IR.Expr = IR.Part{var("u_level", IR.V3{}), "x"}
  +lens = var("u_lens", IR.V2{})
  +clip = var("clip", IR.V4{})
  +cx = var("cx", IR.F{})
  +cz = var("cz", IR.F{})
  +tx = var("tx", IR.F{})
  +tz = var("tz", IR.F{})
  +x = var("x", IR.F{})
  +z = var("z", IR.F{})
  +slide = var("slide", IR.F{})
  IR.Program{IR.Vertex{},
    [slot("u_vp", IR.M4{}), slot("u_patch", IR.V4{}), slot("u_level", IR.V3{}), slot("u_lens", IR.V2{}), slot("u_area", IR.V4{}), slot("u_land", IR.V4{}), slot("u_eye", IR.V3{})],
    [slot("u_noise", IR.Tex{})],
    [slot("a_pos", IR.V3{})],
    [slot("v_normal", IR.V3{}), slot("v_world", IR.V3{}), slot("v_mark", IR.V2{})],
    IR.Let{"cx", IR.F{}, IR.add(IR.Part{var("a_pos", IR.V3{}), "x"}, IR.Lit{32.0}),
    IR.Let{"cz", IR.F{}, IR.add(IR.Part{var("a_pos", IR.V3{}), "z"}, IR.Lit{32.0}),
    IR.Let{"tx", IR.F{}, IR.sub(cx, land_odd(cx)),
    IR.Let{"tz", IR.F{}, IR.sub(cz, land_odd(cz)),
    IR.Let{"slide", IR.F{}, land_slide(IR.call1(IR.Length{}, IR.vec3(
      IR.sub(IR.add(IR.Part{patch, "x"}, IR.mul(cx, step)), IR.Part{eye, "x"}), IR.Part{var("u_land", IR.V4{}), "w"},
      IR.sub(IR.add(IR.Part{patch, "y"}, IR.mul(cz, step)), IR.Part{eye, "z"})))),
    IR.Let{"x", IR.F{}, IR.call3(IR.Clamp{}, IR.add(IR.Part{patch, "x"}, IR.mul(IR.call3(IR.Mix{}, cx, tx, slide), step)), IR.Part{area, "x"}, IR.Part{area, "z"}),
    IR.Let{"z", IR.F{}, IR.call3(IR.Clamp{}, IR.add(IR.Part{patch, "y"}, IR.mul(IR.call3(IR.Mix{}, cz, tz, slide), step)), IR.Part{area, "y"}, IR.Part{area, "w"}),
    IR.Let{"world", IR.V3{}, IR.vec3(x, land_rise(x, z, IR.call3(IR.Mix{}, Land.shape(cx, cz), Land.shape(tx, tz), slide)), z),
    IR.Set{IR.Out{"v_normal"}, IR.call3(IR.Mix{}, Land.faces(cx, cz, x, z, 1.0), Land.faces(tx, tz, x, z, 2.0), slide),
    IR.Set{IR.Out{"v_world"}, var("world", IR.V3{}),
    IR.Set{IR.Out{"v_mark"}, IR.Make{IR.V2{}, IR.args2(
      IR.add(IR.Part{patch, "z"}, IR.sub(x, IR.Part{patch, "x"})), IR.add(IR.Part{patch, "w"}, IR.sub(z, IR.Part{patch, "y"})))},
    IR.Let{"clip", IR.V4{}, IR.mul(var("u_vp", IR.M4{}), IR.vec4_of(var("world", IR.V3{}), IR.Lit{1.0})),
    IR.Set{IR.Position{}, IR.vec4(IR.Part{clip, "x"}, IR.Part{clip, "y"},
      IR.add(IR.mul(IR.Part{clip, "w"}, IR.Part{lens, "x"}), IR.Part{lens, "y"}), IR.Part{clip, "w"}),
    IR.Stop{}}}}}}}}}}}}}}}

# How much of a pixel at meter `g`# How much of a pixel at meter `g` a line one pixel wide, every `every` meters, covers. Where the
# lines are closer than two pixels they are not drawn.
def Land.line(+g: IR.Expr, +every: F32) -> IR.Expr:
  +away = IR.mul(IR.call1(IR.Abs{}, IR.sub(IR.call1(IR.Fract{}, IR.add(IR.div(g, IR.Lit{every}), IR.Lit{0.5})), IR.Lit{0.5})), IR.Lit{every})
  +wide = IR.call1(IR.Fwidth{}, g)
  IR.mul(IR.call3(IR.Clamp{}, IR.sub(IR.Lit{1.0}, IR.div(away, IR.call2(IR.Max{}, wide, IR.Lit{0.00001}))), IR.Lit{0.0}, IR.Lit{1.0}),
    IR.call3(IR.Clamp{}, IR.sub(IR.Lit{1.0}, IR.div(IR.mul(IR.Lit{2.0}, wide), IR.Lit{every})), IR.Lit{0.0}, IR.Lit{1.0}))

def Land.tone(+c: V.Vector) -> IR.Expr:
  IR.vec3(IR.Lit{V.x(c)}, IR.Lit{V.y(c)}, IR.Lit{V.z(c)})

# One tone, the light of skinned_frag without its rim, darker the steeper the ground is, and the
# World's grid lying on it: a line every meter and a stronger one every `every` meters
# (Engine/Source/Runtime/Engine/Scene/world.bend), which fade from `near` to `far` meters. The grid says how the ground
# rises where one tone alone would not.
#
# From `fades` to `end` meters the ground becomes the sky's color: it has no edge where its last level
# ends.
def land_frag(+tone: V.Vector, +minor: V.Vector, +major: V.Vector, +sky: V.Vector, +every: F32, +near: F32, +far: F32, +fades: F32, +end: F32) -> IR.Program:
  +mark = var("v_mark", IR.V2{})
  +up = IR.call1(IR.Normalize{}, var("v_normal", IR.V3{}))
  +wrap = var("wrap", IR.F{})
  +seen = var("seen", IR.F{})
  +mx : IR.Expr = IR.Part{mark, "x"}
  +mz : IR.Expr = IR.Part{mark, "y"}
  +away = var("away", IR.F{})
  IR.Program{IR.Fragment{},
    [slot("u_sun", IR.V3{}), slot("u_eye", IR.V3{})],
    Nil{},
    [slot("v_normal", IR.V3{}), slot("v_world", IR.V3{}), slot("v_mark", IR.V2{})],
    [slot("color", IR.V4{})],
    IR.Let{"wrap", IR.F{},
      IR.add(IR.mul(IR.call2(IR.Dot{}, up, IR.call1(IR.Normalize{}, var("u_sun", IR.V3{}))), IR.Lit{0.5}), IR.Lit{0.5}),
    IR.Let{"away", IR.F{}, IR.call2(IR.Distance{}, var("v_world", IR.V3{}), var("u_eye", IR.V3{})),
    IR.Let{"seen", IR.F{}, IR.sub(IR.Lit{1.0}, IR.call3(IR.Smoothstep{}, IR.Lit{near}, IR.Lit{far}, away)),
    IR.Let{"lit", IR.V3{}, IR.mul(Land.tone(tone), IR.mul(IR.add(IR.Lit{0.35}, IR.mul(IR.mul(IR.Lit{0.75}, wrap), wrap)),
      IR.call2(IR.Pow{}, IR.Part{up, "y"}, IR.Lit{4.0}))),
    IR.Let{"lined", IR.V3{}, IR.call3(IR.Mix{}, var("lit", IR.V3{}), Land.tone(minor),
      IR.mul(seen, IR.call2(IR.Max{}, Land.line(mx, 1.0), Land.line(mz, 1.0)))),
    IR.Let{"ground", IR.V3{}, IR.call3(IR.Mix{}, var("lined", IR.V3{}), Land.tone(major),
      IR.mul(seen, IR.call2(IR.Max{}, Land.line(mx, every), Land.line(mz, every)))),
    IR.Set{IR.Out{"color"}, IR.vec4_of(IR.call3(IR.Mix{}, var("ground", IR.V3{}), Land.tone(sky),
      IR.call3(IR.Smoothstep{}, IR.Lit{fades}, IR.Lit{end}, away)), IR.Lit{1.0}),
    IR.Stop{}}}}}}}}}

# Every built-in program, for the laws (each is well typed).
def all() -> List<&2, IR.Program>:
  [line_vert(), line_frag(), mesh_vert(), skinned_vert(), skinned_frag(), land_vert(),
   land_frag(V.Vector{0.5, 0.5, 0.5}, V.Vector{0.2, 0.2, 0.2}, V.Vector{0.3, 0.3, 0.3}, V.Vector{0.1, 0.1, 0.1}, 10.0, 50.0, 100.0, 8000.0, 10000.0)]
