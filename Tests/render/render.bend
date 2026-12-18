# Numerical tests of the renderer (Engine/Source/Runtime/Renderer/render.bend, frame/sync.bend, frame/block.bend):
# what a scene becomes on the GPU, what the driver's answers do, and what a frame writes.
#
# Limits now:
# - The pictures themselves are compared by Engine/Source/Programs/shot.ts (Tests/render/shot.bend), not here.
# - A shader file's HLSL names ("Block.tint") are tried on a made-up list of uniforms: this
#   machine has no HLSL compiler to give a real one.

import Base
import ../../PROJECT.bend as P
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Runtime/Renderer/render.bend as R
import ../../Engine/Source/Runtime/Renderer/assets.bend as As
import ../../Engine/Source/Runtime/Renderer/gpu/gpu.bend as G
import ../../Engine/Source/Runtime/Renderer/frame/sync.bend as Sy
import ../../Engine/Source/Runtime/Renderer/frame/block.bend as B
import ../../Engine/Source/Runtime/Renderer/material.bend as Mat
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Renderer/shader/ir.bend as IR
import ../../Engine/Source/Runtime/Renderer/shader/builtin.bend as Builtin
import ../../Engine/Content/Mannequin/scene.bend as Man

type Check is Data:
  Check{name: String, ok: Bool}

def water() -> S.Scene:
  P.opened(P.preview("water"), P.scene_named(P.preview("water"), ""))

def mannequin() -> S.Scene:
  P.opened(P.preview("mannequin"), P.scene_named(P.preview("mannequin"), ""))

# The mannequin's skin as Engine/Source/Programs/gltf.ts describes it: two parts, the first with a picture.
def skin() -> As.Skin:
  As.skin(Man.skin(), "skin.bin", 171, 48, 0, 12, 24, 32, 40, 195552, 15924,
    [As.part(0, 11724, "body.png"), As.part(11724, 4200, "")])

def ripples() -> As.Shader:
  As.shader("ripples.frag.glsl", "Ripples", "glsl",
    [As.param("tint", "Tint", "color", 0.0, 0.0, 0.0, Nil{}, [0.08, 0.67, 0.76]),
     As.param("density", "Density", "slider", 0.5, 8.0, 0.1, Nil{}, [2.4])],
    "void main() {}")

def assets() -> As.Assets:
  As.assets([skin()], [ripples()], [As.problem("bands.frag.hlsl", "It did not compile.")])

def state_of(r: R.State & List<&2, G.Cmd>) -> R.State:
  (st, _) = r
  st

def cmds_of(r: R.State & List<&2, G.Cmd>) -> List<&2, G.Cmd>:
  (_, cs) = r
  cs

def state(+s: S.Scene) -> R.State:
  state_of(R.start(assets(), s))

def cmds(+s: S.Scene) -> List<&2, G.Cmd>:
  cmds_of(R.start(assets(), s))

def with_shader(+id: String) -> S.Scene:
  S.with_material(water(), 0, Mat.imported(id))

# Counting
# ========

def draws_of(cs: List<&2, G.Cmd>) -> List<&2, G.Draw>:
  match cs:
    case Nil{}:
      Nil{}
    case h <> t:
      match h:
        case G.Pass{_, _, _, ds}:
          ds
        case _:
          draws_of(t)

def is_mesh(c: G.Cmd, +id: U32) -> Bool:
  match c:
    case G.Mesh{i, _, _}:
      U32.is_eq(i, id)
    case _:
      False{}

def makes_mesh(cs: List<&2, G.Cmd>, +id: U32) -> Bool:
  match cs:
    case Nil{}:
      False{}
    case h <> t:
      (is_mesh(h, id) || makes_mesh(t, id))

def all_meshes_made(ds: List<&2, G.Draw>, +cs: List<&2, G.Cmd>) -> Bool:
  match ds:
    case Nil{}:
      True{}
    case h <> t:
      G.Draw{m, _, _, _, _, _} = h
      (makes_mesh(cs, m) && all_meshes_made(t, cs))

def with_pipeline(ds: List<&2, G.Draw>, +want: U32) -> U32:
  match ds:
    case Nil{}:
      0
    case h <> t:
      G.Draw{_, _, _, p, _, _} = h
      (Sy.one_if(U32.is_eq(p, want)) + with_pipeline(t, want) : U32)

def count(cs: List<&2, G.Cmd>) -> U32:
  U32.from_nat(List.length(&2, G.Cmd, cs))

def is_bind(c: G.Cmd) -> Bool:
  match c:
    case G.Bind{_, _, _}:
      True{}
    case _:
      False{}

def first_is_bind(cs: List<&2, G.Cmd>) -> Bool:
  match cs:
    case Nil{}:
      False{}
    case h <> _:
      is_bind(h)

def entries_of(cs: List<&2, G.Cmd>) -> U32:
  match cs:
    case Nil{}:
      0
    case h <> _:
      match h:
        case G.Bind{_, _, es}:
          U32.from_nat(List.length(&2, G.Entry, es))
        case _:
          0

# Answers
# =======

def water_pipeline() -> U32:
  Sy.of_actor(0, Sy.its_pipeline())

def after(+s: S.Scene, a: G.Answer) -> List<&2, G.Cmd>:
  cmds_of(R.answer(state(s), a))

def problem_after(+s: S.Scene, a: G.Answer) -> String:
  R.problem(state_of(R.answer(state(s), a)), 0)

def good() -> List<&2, G.Uniform>:
  [G.uniform("u_vp", "mat4", 1), G.uniform("u_model", "mat4", 1), G.uniform("tint", "vec3", 1), G.uniform("density", "float", 1)]

def hlsl_shader() -> As.Assets:
  As.assets(Nil{}, [As.shader("bands.frag.hlsl", "Bands", "hlsl", [As.param("tint", "Tint", "color", 0.0, 0.0, 0.0, Nil{}, [1.0, 1.0, 1.0])], "void main() {}")], Nil{})

def hlsl_binds() -> List<&2, G.Cmd>:
  cmds_of(R.answer(state_of(R.start(hlsl_shader(), with_shader("bands.frag.hlsl"))),
    G.linked(water_pipeline(), [G.uniform("u_vp", "mat4", 1), G.uniform("Block.tint", "vec3", 1)])))

def edit_cmds(+from: S.Scene, +to: S.Scene) -> U32:
  count(cmds_of(R.edited(state(from), to, 0)))

# Programs and their names
# ========================

def has_slot(xs: List<&2, IR.Slot>, +want: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      IR.Slot{n, _} = h
      (String.eq(n, want) || has_slot(t, want))

def declares(p: IR.Program, +want: String) -> Bool:
  IR.Program{_, us, ts, _, _, _} = p
  (has_slot(us, want) || has_slot(ts, want))

def line_names_declared() -> Bool:
  (declares(Builtin.line_vert(), "u_vp") && declares(Builtin.line_frag(), "u_eye") && declares(Builtin.line_frag(), "u_fade"))

def skin_names_declared() -> Bool:
  (declares(Builtin.skinned_vert(), "u_vp") && declares(Builtin.skinned_vert(), "u_bones") && declares(Builtin.skinned_frag(), "u_tex")
    && declares(Builtin.skinned_frag(), "u_textured") && declares(Builtin.skinned_frag(), "u_tint") && declares(Builtin.skinned_frag(), "u_sun")
    && declares(Builtin.skinned_frag(), "u_eye") && declares(Builtin.skinned_vert(), "u_place") && declares(Builtin.skinned_vert(), "u_pose"))

def mesh_names_declared() -> Bool:
  (declares(Builtin.mesh_vert(), "u_vp") && declares(Builtin.mesh_vert(), "u_model"))

# The frame
# =========

def vis_of(r: Array<F32> & Array<U32>) -> Array<U32>:
  (_, vis) = r
  vis

def read(r: Array<U32> & U32) -> U32:
  (_, x) = r
  x

def cell(+s: S.Scene, +i: U32) -> U32:
  read(Array.get(U32, vis_of(R.frame(state(s), s, Cam.start(), 800.0, 600.0, Array.new(F32, 12n, 0.0), Array.new(U32, 12n, 7))), i))

def disabled() -> S.Scene:
  S.put(water(), 0, S.with_enabled(S.at(water(), 0), False{}))

def checks() -> List<&2, Check>:
  [Check{"the water scene is one material draw, and the World's lines",
     (U32.is_eq(U32.from_nat(List.length(&2, G.Draw, draws_of(cmds(water())))), 2) && U32.is_eq(with_pipeline(draws_of(cmds(water())), water_pipeline()), 1))},
   Check{"the mannequin is one skinned draw for each part of its skin",
     U32.is_eq(with_pipeline(draws_of(cmds(mannequin())), Sy.skin_pipeline()), 2)},
   Check{"every draw of the water scene names a mesh that was made",
     all_meshes_made(draws_of(cmds(water())), cmds(water()))},
   Check{"every draw of the mannequin names a mesh that was made",
     all_meshes_made(draws_of(cmds(mannequin())), cmds(mannequin()))},
   Check{"a shader file the project does not have: the actor says so",
     String.eq(R.problem(state(with_shader("nope.frag.glsl")), 0), Sy.missing_shader())},
   Check{"a shader file with a problem: the actor says what the file's problem is",
     String.eq(R.problem(state(with_shader("bands.frag.hlsl")), 0), "It did not compile.")},
   Check{"a shader file the project has: nothing is wrong",
     String.is_empty(R.problem(state(with_shader("ripples.frag.glsl")), 0))},
   Check{"its program linked with a uniform for each parameter: a bind of the camera, the matrix and both",
     (first_is_bind(after(with_shader("ripples.frag.glsl"), G.linked(water_pipeline(), good())))
       && U32.is_eq(entries_of(after(with_shader("ripples.frag.glsl"), G.linked(water_pipeline(), good()))), 4))},
   Check{"a uniform no parameter stands for: the actor falls to the missing material and says which",
     String.eq(problem_after(with_shader("ripples.frag.glsl"), G.linked(water_pipeline(), G.uniform("speed", "float", 1) <> good())),
       "Uniform \"speed\" needs a unique scalar or RGB parameter in the descriptor.")},
   Check{"a color's uniform that is a float: the thing says the type is wrong for the control",
     String.eq(problem_after(with_shader("ripples.frag.glsl"), G.linked(water_pipeline(), [G.uniform("tint", "float", 1)])),
       "Uniform \"tint\" has the wrong type for the color control.")},
   Check{"a program that did not link: the actor says what the GPU said, and its pipeline is made again",
     (String.eq(problem_after(with_shader("ripples.frag.glsl"), G.failed(water_pipeline(), "syntax error")), "syntax error")
       && U32.is_eq(count(after(with_shader("ripples.frag.glsl"), G.failed(water_pipeline(), "syntax error"))), 1))},
   Check{"the engine's own programs linking changes nothing",
     U32.is_eq(count(after(water(), G.linked(Sy.grid_pipeline(), [G.uniform("u_vp", "mat4", 1)]))), 0)},
   Check{"an HLSL uniform is bound by the last part of its name",
     U32.is_eq(entries_of(hlsl_binds()), 3)},
   Check{"an edit that changes no program sends no command",
     U32.is_eq(edit_cmds(water(), water()), 0)},
   Check{"another shader on an actor sends commands",
     U32.is_gt(edit_cmds(water(), with_shader("ripples.frag.glsl")), 0)},
   Check{"every uniform the renderer binds for lines is one of the line program's", line_names_declared()},
   Check{"every uniform the renderer binds for a skin is one of the skinned program's", skin_names_declared()},
   Check{"every uniform the renderer binds for a mesh is one of the mesh program's", mesh_names_declared()},
   Check{"a block holds what it is asked to: 5000 numbers fit in 8192", U32.is_eq(B.size(5000), 8192)},
   Check{"a small scene gets the least block", U32.is_eq(B.size(100), B.least())},
   Check{"a frame says the World's lines are drawn", U32.is_eq(cell(water(), Sy.vis_always()), 1)},
   Check{"a frame says an actor that is enabled is drawn", U32.is_eq(cell(water(), Sy.vis_drawn(0)), 1)},
   Check{"a frame says a disabled actor is not drawn", U32.is_eq(cell(disabled(), Sy.vis_drawn(0)), 0)}]
