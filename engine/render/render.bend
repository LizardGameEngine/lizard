# Render: what the graphics driver calls (docs/render-plan.md, R2 and 2.3).
#
# The driver (platform/web/gpu-driver.js) keeps a State between calls, runs the commands each
# call gives back (gpu/gpu.bend) and decides nothing, as Bend-UI's web-driver.js keeps a page's
# state and applies its patches.
#
#   start(assets, scene)        the state of a new renderer and the commands that put the scene on
#                               the GPU
#   rebuild(st, scene)          the same, when the scene's list of things changed
#   edited(st, scene, i)        thing i of the scene changed: no command when it is drawn with the
#                               same program, binds and pass (the frame's numbers say the rest)
#   ground(st, scene, cam)      before a frame: the ground's squares it will show and fill
#                               (frame/land.bend); loading(st) says whether some are missing
#   answer(st, a)               the driver's answer to a command (gpu.bend's Answer)
#   frame(st, scene, cam, w, h, block, vis)
#                               one picture's numbers, written into the driver's two arrays
#   problem(st, i)              what is wrong with thing i's shader ("" when nothing is)
#
# A shader that does not link, a shader file with a problem, and one whose uniforms do not match
# its parameters all end the same way: the thing is drawn with the missing material
# (engine/render/material.bend) and problem() says why. The editor reads it to refuse the change.
#
# Limits now:
# - frame() finds each drawn thing in the scene's list by its number, so its cost grows with the
#   square of the things drawn; with 300 of them that is still little (docs/references/characters.md).
# - Characters out of the picture are left out; other things are drawn wherever they are.
# - Every character is a draw for each part of its skin, and all its bones are sent in every frame.
# - edited() compares thing i's material and every character's "bones shown"; a character whose
#   skin name changes is seen at the next rebuild.
# - No capabilities and no settings: one backend (WebGL2) and one look (render-plan.md, R3).

import Base
import ./gpu/gpu.bend as G
import ./frame/block.bend as B
import ./frame/sync.bend as Sy
import ./frame/land.bend as Land
import ../terrain/height.bend as Hi
import ../terrain/ground.bend as Gr
import ../terrain/lod.bend as Lod
import ./assets.bend as As
import ./material.bend as Mat
import ./shader/glsl.bend as Glsl
import ./shader/compile.bend as Graph
import ./shader/asset.bend as A
import ../scene/scene.bend as S
import ../scene/world.bend as W
import ../scene/camera.bend as Cam
import ../scene/hierarchy.bend as H
import ../scene/place.bend as Pl
import ../anim/figure.bend as Fig
import ../anim/feet.bend as Feet
import ../core/vec.bend as V

# What arrived (a skin's file, a part's picture) and what did not, by id, and the ground's squares.
type State is Data:
  State{assets: As.Assets, plan: Sy.Plan, arrived: List<&2, U32>, absent: List<&2, U32>, land: Land.Loaded}

def assets(st: State) -> As.Assets:
  State{a, _, _, _, _} = st
  a

def plan(st: State) -> Sy.Plan:
  State{_, p, _, _, _} = st
  p

def arrived(st: State) -> List<&2, U32>:
  State{_, _, a, _, _} = st
  a

def absent(st: State) -> List<&2, U32>:
  State{_, _, _, a, _} = st
  a

def land(st: State) -> Land.Loaded:
  State{_, _, _, _, l} = st
  l

# The canvas is drawn with multisampling (the lines of the World are one pixel wide).
def antialias() -> Bool:
  True{}

# The sizes of the two arrays frame() writes into (powers of two, frame/block.bend).
def block_size(+st: State) -> U32:
  B.size(Sy.floats(plan(st)))

def vis_size(+st: State) -> U32:
  B.size(Sy.cells(plan(st)))

def start(+as: As.Assets, +scene: S.Scene) -> State & List<&2, G.Cmd>:
  +p = Sy.plan(scene, as)
  (State{as, p, Nil{}, Nil{}, Land.none()}, Sy.made(scene, as, p, False{}))

# The scene put on the GPU again: the ground's squares that are there stay.
def Render.again(had: Bool, +st: State, +scene: S.Scene) -> State & List<&2, G.Cmd>:
  match had:
    case True{}:
      +p = Sy.plan(scene, assets(st))
      (State{assets(st), p, Nil{}, Nil{}, land(st)}, Sy.made(scene, assets(st), p, True{}))
    case False{}:
      start(assets(st), scene)

def rebuild(+st: State, +scene: S.Scene) -> State & List<&2, G.Cmd>:
  Render.again(Sy.land(plan(st)), st, scene)

# Thing i's shader problem ("" when it has none, or is not drawn with a material).
def Render.problem_in(xs: List<&2, Sy.Item>, +i: U32) -> String:
  match xs:
    case Nil{}:
      ""
    case +h <> t:
      A.pick_string(U32.is_eq(Sy.item_thing(h), i), Sy.item_problem(h), Render.problem_in(t, i))

def problem(+st: State, +i: U32) -> String:
  Render.problem_in(Sy.items(plan(st)), i)

# Edits
# =====

# A Terrain where there was none: its mesh and its textures are made.
def Render.replanned(new: Bool, +st: State, +p: Sy.Plan) -> State & List<&2, G.Cmd>:
  match new:
    case True{}:
      (State{assets(st), p, arrived(st), absent(st), Land.none()}, Sy.landed(p))
    case False{}:
      (State{assets(st), p, arrived(st), absent(st), land(st)}, Sy.remade(p))

def Render.remade(same: Bool, +st: State, +scene: S.Scene) -> State & List<&2, G.Cmd>:
  match same:
    case True{}:
      (st, Nil{})
    case False{}:
      +p = Sy.plan(scene, assets(st))
      Render.replanned((Sy.land(p) && Bool.not(Sy.land(plan(st)))), st, p)

def edited(+st: State, +scene: S.Scene, +i: U32) -> State & List<&2, G.Cmd>:
  Render.remade(Sy.unchanged(plan(st), scene, i, assets(st)), st, scene)

# Answers
# =======

def Render.has(xs: List<&2, U32>, +id: U32) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (U32.is_eq(h, id) || Render.has(t, id))

# A uniform of a graph material's program takes a value of the material when it is a float worth
# one number or a vec3 worth three (engine/render/shader/compile.bend writes no other, and names
# the uniform of each value: its uniform()).
def Render.takes(us: List<&2, G.Uniform>, +name: String, +count: U32) -> Bool:
  match us:
    case Nil{}:
      False{}
    case h <> t:
      G.Uniform{n, +ty, _} = h
      ((String.eq(n, name) && ((String.eq(ty, "float") && U32.is_eq(count, 1)) || (String.eq(ty, "vec3") && U32.is_eq(count, 3)))) || Render.takes(t, name, count))

def Render.entry_if(c: Bool, +name: String, +at: U32, +count: U32) -> List<&2, G.Entry>:
  match c:
    case True{}:
      [G.Floats{name, at, count}]
    case False{}:
      Nil{}

def Render.graph_entries(hs: List<&2, Sy.Hold>, +at: U32, +us: List<&2, G.Uniform>) -> List<&2, G.Entry>:
  match hs:
    case Nil{}:
      Nil{}
    case h <> t:
      Sy.Hold{+n, +c} = h
      +u = Graph.uniform(n)
      List.append(&2, G.Entry, Render.entry_if(Render.takes(us, u, c), u, at, c), Render.graph_entries(t, (at + c : U32), us))

# The last text of a list (`or` for an empty one).
def Render.last(xs: List<&2, String>, +or: String) -> String:
  match xs:
    case Nil{}:
      or
    case +h <> t:
      Render.last(t, h)

# The parameter a shader file's uniform stands for: its name, and for HLSL the last part of it
# (SPIRV-Cross writes the members of a constant buffer as the fields of a struct: "Block.tint").
def Render.param_name(hlsl: Bool, +uniform: String) -> String:
  match hlsl:
    case True{}:
      Render.last(String.split(uniform, '.'), uniform)
    case False{}:
      uniform

def Render.is_engine(+name: String) -> Bool:
  (String.eq(name, "u_vp") || String.eq(name, "u_model"))

# How many of a program's uniforms stand for this parameter.
def Render.named(us: List<&2, G.Uniform>, +hlsl: Bool, +want: String) -> U32:
  match us:
    case Nil{}:
      0
    case h <> t:
      (Sy.one_if(String.eq(Render.param_name(hlsl, G.uniform_name(h)), want)) + Render.named(t, hlsl, want) : U32)

def Render.word(c: A.Control) -> String:
  match c:
    case A.AsNumber{}:
      "number"
    case A.AsColor{}:
      "color"
    case A.AsToggle{}:
      "toggle"
    case A.AsSlider{_, _, _}:
      "slider"
    case A.AsDropdown{_}:
      "dropdown"

# May a parameter with this control fill a uniform of this type?
def Render.suits(c: A.Control, +ty: String) -> Bool:
  match c:
    case A.AsNumber{}:
      String.eq(ty, "float")
    case A.AsSlider{_, _, _}:
      String.eq(ty, "float")
    case A.AsColor{}:
      String.eq(ty, "vec3")
    case A.AsToggle{}:
      (String.eq(ty, "bool") || String.eq(ty, "int") || String.eq(ty, "uint"))
    case A.AsDropdown{_}:
      String.eq(ty, "int")

def Render.has_param(ps: List<&2, A.Param>, +want: String) -> Bool:
  match ps:
    case Nil{}:
      False{}
    case +h <> t:
      (String.eq(A.param_name(h), want) || Render.has_param(t, want))

def Render.pick_control(c: Bool, a: A.Control, b: A.Control) -> A.Control:
  match c:
    case True{}:
      a
    case False{}:
      b

def Render.control_of(ps: List<&2, A.Param>, +want: String) -> A.Control:
  match ps:
    case Nil{}:
      A.AsNumber{}
    case +h <> t:
      Render.pick_control(String.eq(A.param_name(h), want), A.control(h), Render.control_of(t, want))

# What is wrong with one uniform of a shader file's program ("" when nothing is): it must stand
# for exactly one parameter, hold one value, and be of a type the parameter's control fills.
def Render.wrong_one(+u: G.Uniform, +all: List<&2, G.Uniform>, +ps: List<&2, A.Param>, +hlsl: Bool) -> String:
  +name = G.uniform_name(u)
  +p = Render.param_name(hlsl, name)
  +found = (Render.has_param(ps, p) && U32.is_eq(Render.named(all, hlsl, p), 1) && U32.is_eq(G.uniform_size(u), 1))
  +c = Render.control_of(ps, p)
  A.pick_string(Render.is_engine(name), "",
  A.pick_string(Bool.not(found), String.concat(["Uniform \"", name, "\" needs a unique scalar or RGB parameter in the descriptor."]),
  A.pick_string(Bool.not(Render.suits(c, G.uniform_ty(u))), String.concat(["Uniform \"", name, "\" has the wrong type for the ", Render.word(c), " control."]), "")))

def Render.wrong(us: List<&2, G.Uniform>, +all: List<&2, G.Uniform>, +ps: List<&2, A.Param>, +hlsl: Bool) -> String:
  match us:
    case Nil{}:
      ""
    case +h <> t:
      +w = Render.wrong_one(h, all, ps, hlsl)
      A.pick_string(String.is_empty(w), Render.wrong(t, all, ps, hlsl), w)

# Where a value begins among a thing's numbers, and how many numbers it is.
def Render.hold_at(hs: List<&2, Sy.Hold>, +want: String, +at: U32) -> U32:
  match hs:
    case Nil{}:
      at
    case h <> t:
      Sy.Hold{n, +c} = h
      Sy.pick_u32(String.eq(n, want), at, Render.hold_at(t, want, (at + c : U32)))

def Render.hold_count(hs: List<&2, Sy.Hold>, +want: String) -> U32:
  match hs:
    case Nil{}:
      0
    case h <> t:
      Sy.Hold{n, +c} = h
      Sy.pick_u32(String.eq(n, want), c, Render.hold_count(t, want))

def Render.file_entries(us: List<&2, G.Uniform>, +hs: List<&2, Sy.Hold>, +at: U32, +hlsl: Bool) -> List<&2, G.Entry>:
  match us:
    case Nil{}:
      Nil{}
    case h <> t:
      +name = G.uniform_name(h)
      +p = Render.param_name(hlsl, name)
      List.append(&2, G.Entry, Render.entry_if(Bool.not(Render.is_engine(name)), name, Render.hold_at(hs, p, at), Render.hold_count(hs, p)), Render.file_entries(t, hs, at, hlsl))

def Render.bind(+it: Sy.Item, +entries: List<&2, G.Entry>) -> G.Cmd:
  +i = Sy.item_thing(it)
  G.Bind{Sy.of_thing(i, Sy.its_bind()), Sy.of_thing(i, Sy.its_pipeline()),
    G.Floats{"u_vp", B.vp(), 16} <> G.Floats{"u_model", Sy.item_at(it), 16} <> entries}

# The missing material in a thing's place: the plan with the item fallen, and its pipeline again.
def Render.fall(+st: State, +it: Sy.Item, +message: String) -> State & List<&2, G.Cmd>:
  +i = Sy.item_thing(it)
  +down = Sy.fallen(i, Sy.item_indices(it), Sy.item_at(it), message)
  (State{assets(st), Sy.with_item(plan(st), down), arrived(st), absent(st), land(st)},
   [G.Pipeline{Sy.of_thing(i, Sy.its_pipeline()), Glsl.mesh_vert(), Sy.item_frag(down), False{}, Sy.mesh_depth(), True{}}])

def Render.bound(ok: Bool, +st: State, +it: Sy.Item, +entries: List<&2, G.Entry>, +message: String) -> State & List<&2, G.Cmd>:
  match ok:
    case True{}:
      (st, [Render.bind(it, entries)])
    case False{}:
      Render.fall(st, it, message)

# A shader file's program linked: its uniforms are checked against the file's parameters.
def Render.file_linked(+st: State, +it: Sy.Item, +us: List<&2, G.Uniform>) -> State & List<&2, G.Cmd>:
  +a = As.shader_asset(As.shader_of(As.shaders(assets(st)), Sy.item_shader(it)))
  +hlsl = String.eq(A.language(a), "hlsl")
  +w = Render.wrong(us, us, A.params(a), hlsl)
  Render.bound(String.is_empty(w), st, it, Render.file_entries(us, Sy.item_holds(it), (Sy.item_at(it) + 16 : U32), hlsl), w)

def Render.item_linked(file: Bool, +st: State, +it: Sy.Item, +us: List<&2, G.Uniform>) -> State & List<&2, G.Cmd>:
  match file:
    case True{}:
      Render.file_linked(st, it, us)
    case False{}:
      (st, [Render.bind(it, Render.graph_entries(Sy.item_holds(it), (Sy.item_at(it) + 16 : U32), us))])

def Render.linked(found: List<&2, Sy.Item>, +st: State, +us: List<&2, G.Uniform>) -> State & List<&2, G.Cmd>:
  match found:
    case Nil{}:
      (st, Nil{})
    case +it <> _:
      Render.item_linked(Bool.not(String.is_empty(Sy.item_shader(it))), st, it, us)

def Render.fell(again: Bool, +st: State, +it: Sy.Item, +message: String) -> State & List<&2, G.Cmd>:
  match again:
    case True{}:
      (st, Nil{})
    case False{}:
      Render.fall(st, it, message)

# A program that did not link: the thing falls to the missing material (once: the missing
# material's own program is the engine's, and is not replaced again).
def Render.failed(found: List<&2, Sy.Item>, +st: State, +message: String) -> State & List<&2, G.Cmd>:
  match found:
    case Nil{}:
      (st, Nil{})
    case +it <> _:
      Render.fell(Bool.not(String.is_empty(Sy.item_problem(it))), st, it, message)

def answer(+st: State, a: G.Answer) -> State & List<&2, G.Cmd>:
  match a:
    case G.Linked{id, us}:
      Render.linked(Sy.item_of_pipeline(Sy.items(plan(st)), id), st, us)
    case G.Failed{id, message}:
      Render.failed(Sy.item_of_pipeline(Sy.items(plan(st)), id), st, message)
    case G.Arrived{id}:
      (State{assets(st), plan(st), id <> arrived(st), absent(st), land(st)}, Nil{})
    case G.Absent{id}:
      (State{assets(st), plan(st), arrived(st), id <> absent(st), land(st)}, Nil{})

# The frame
# =========

# Each value of a thing's material, written after its matrix: a shader file's parameter is worth
# what shader/asset.bend says (the held numbers when they are valid, its default otherwise); a
# graph's value is the numbers the material holds.
def Render.values(hs: List<&2, Sy.Hold>, +at: U32, +held: List<&2, Mat.Value>, +ps: List<&2, A.Param>, +file: Bool, buf: Array<F32>) -> Array<F32>:
  match hs:
    case Nil{}:
      buf
    case h <> t:
      Sy.Hold{+n, +c} = h
      Render.values(t, (at + c : U32), held, ps, file,
        B.put_some(U32.to_nat(c), A.pick_nums(file, A.value_named(ps, held, n), A.held(held, n)), at, buf))

def Render.item(m: Maybe<&2, V.M4>, +it: Sy.Item, +mat: Mat.Material, +as: As.Assets, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match m:
    case Some{mx}:
      (buf, vis) = acc
      +file = Bool.not(String.is_empty(Sy.item_shader(it)))
      +ps = A.params(As.shader_asset(As.shader_of(As.shaders(as), Sy.item_shader(it))))
      (Render.values(Sy.item_holds(it), (Sy.item_at(it) + 16 : U32), Mat.values(mat), ps, file, B.put_once(V.flat(mx), Sy.item_at(it), buf)),
       Array.set(U32, vis, Sy.vis_drawn(Sy.item_thing(it)), 1))
    case None{}:
      (buf, vis) = acc
      (buf, Array.set(U32, vis, Sy.vis_drawn(Sy.item_thing(it)), 0))

def Render.items(xs: List<&2, Sy.Item>, +s: S.Scene, +origin: Pl.Place, +as: As.Assets, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match xs:
    case Nil{}:
      acc
    case +h <> t:
      +thing = S.at(s, Sy.item_thing(h))
      Render.items(t, s, origin, as, Render.item(H.drawn(s, thing, origin), h, S.material(S.look(thing)), as, acc))

def Render.palette_if(has: Bool, +f: Fig.Figure, +on: Feet.Floor, +m: V.M4, +bones: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  match has:
    case True{}:
      Fig.put_palette(f, on, m, bones, at, buf)
    case False{}:
      buf

def Render.lines_if(shown: Bool, +f: Fig.Figure, +on: Feet.Floor, +m: V.M4, +n: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  match shown:
    case True{}:
      B.put_some(U32.to_nat(n), Fig.lines_on(f, on, m), at, buf)
    case False{}:
      buf

def Render.flag(c: Bool) -> F32:
  match c:
    case True{}:
      1.0
    case False{}:
      0.0

def Render.bit(c: Bool) -> U32:
  match c:
    case True{}:
      1
    case False{}:
      0

# A part's "has a picture" number: 1 once its picture arrived.
def Render.flags(ps: List<&2, As.Part>, +k: U32, +p: U32, +at: U32, +got: List<&2, U32>, buf: Array<F32>) -> Array<F32>:
  match ps:
    case Nil{}:
      buf
    case h <> t:
      As.Part{_, _, url} = h
      Render.flags(t, k, (p + 1 : U32), at, got,
        B.one(Render.flag((Bool.not(String.is_empty(url)) && Render.has(got, Sy.skin_texture(k, p)))), (at + p : U32), buf))

# Has every picture of a skin arrived, or failed to?
def Render.pictures_settled(ps: List<&2, As.Part>, +k: U32, +p: U32, +got: List<&2, U32>, +lost: List<&2, U32>) -> Bool:
  match ps:
    case Nil{}:
      True{}
    case h <> t:
      As.Part{_, _, url} = h
      ((String.is_empty(url) || Render.has(got, Sy.skin_texture(k, p)) || Render.has(lost, Sy.skin_texture(k, p))) && Render.pictures_settled(t, k, (p + 1 : U32), got, lost))

def Render.rig(m: Maybe<&2, V.M4>, +r: Sy.Rig, +f: Fig.Figure, +on: Feet.Floor, +st: State, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match m:
    case Some{+mx}:
      (buf, vis) = acc
      +i = Sy.rig_thing(r)
      +sk = Sy.rig_skin(r)
      +k = Sy.rig_index(r)
      +n = Sy.rig_lines(r)
      +has = Bool.not(String.is_empty(As.skin_name(sk)))
      +settled = (has && Render.has(arrived(st), Sy.skin_mesh(k)) && Render.pictures_settled(As.skin_parts(sk), k, 0, arrived(st), absent(st)))
      (Render.flags(As.skin_parts(sk), k, 0, Sy.rig_flags(r), arrived(st),
         Render.lines_if((Sy.rig_shown(r) && U32.is_gt(n, 0)), f, on, mx, n, Sy.rig_lines_at(r),
         Render.palette_if(has, f, on, mx, As.skin_bones(sk), Sy.rig_palette(r), buf))),
       Array.set(U32, Array.set(U32, vis, Sy.vis_drawn(i), 1), Sy.vis_skin(i), Render.bit(settled)))
    case None{}:
      (buf, vis) = acc
      +i = Sy.rig_thing(r)
      (buf, Array.set(U32, Array.set(U32, vis, Sy.vis_drawn(i), 0), Sy.vis_skin(i), 0))

# A character's matrix, if the camera sees any of it: out of the picture it is not posed and not drawn.
def Render.seen_if(sees: Bool, +m: V.M4) -> Maybe<&2, V.M4>:
  match sees:
    case True{}:
      Some{m}
    case False{}:
      None{}

def Render.seen(m: Maybe<&2, V.M4>, +f: Fig.Figure, +eye: V.V3, +sides: List<&2, V.V3>) -> Maybe<&2, V.M4>:
  match m:
    case None{}:
      None{}
    case Some{+mx}:
      Render.seen_if(Cam.sees(sides, V.sub(Fig.middle(f, mx), eye), Fig.reach(f, mx)), mx)

def Render.rigs(xs: List<&2, Sy.Rig>, +s: S.Scene, +g: Hi.Ground, +origin: Pl.Place, +eye: V.V3, +sides: List<&2, V.V3>, +st: State, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match xs:
    case Nil{}:
      acc
    case +h <> t:
      +thing = S.at(s, Sy.rig_thing(h))
      +f = S.figure(S.look(thing))
      Render.rigs(t, s, g, origin, eye, sides, st, Render.rig(Render.seen(H.drawn(s, thing, origin), f, eye, sides), h, f, Feet.floor(g, H.world(s, thing)), st, acc))

# The area of the scene's Terrain, if it has one that is enabled.
def Render.hills(g: Hi.Ground) -> Maybe<&2, Hi.Area>:
  match g:
    case Hi.Ground.Flat{}:
      None{}
    case Hi.Ground.Hills{a}:
      Some{a}

# Where the ground is seen from: the eye, from the render origin. With no hills it is not used.
def Render.eye(a: Maybe<&2, Hi.Area>, +cam: Cam.Cam) -> Lod.From:
  match a:
    case Some{+x}:
      +o = Cam.render_origin(cam)
      Lod.from(o, Cam.eye(Cam.relative(cam, o)), x)
    case None{}:
      Lod.From{Hi.zero(), Hi.zero(), V.V3{0.0, 0.0, 0.0}, 0.0}

# Before a frame: which squares of the ground it shows, and the one it fills.
def ground(+st: State, +scene: S.Scene, +cam: Cam.Cam) -> State:
  State{as, p, got, lost, +l} = st
  +a = Render.hills(Gr.of(scene))
  State{as, p, got, lost, Land.turned(l, a, Render.eye(a, cam))}

# Some square of the ground is still to be filled: the picture must be drawn again.
def loading(+st: State) -> Bool:
  Land.loading(land(st))

def Render.land(has: Bool, +st: State, +scene: S.Scene, +cam: Cam.Cam, +aspect: F32, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match has:
    case True{}:
      +a = Render.hills(Gr.of(scene))
      Land.numbers(land(st), a, Render.eye(a, cam), Cam.sides(cam, aspect), Sy.vis_land(plan(st)), acc)
    case False{}:
      acc

# One picture of `scene` seen from `cam`, on a canvas of w by h pixels: the numbers of the frame
# block and which draws are skipped. The camera's two frames (engine/scene/camera.bend's frame
# gives the view-projection and then the eye): from the render origin for what stands in the
# World's cells, and in the World for its lines.
def frame(+st: State, +scene: S.Scene, +cam: Cam.Cam, +w: F32, +h: F32, block: Array<F32>, vis: Array<U32>) -> Array<F32> & Array<U32>:
  +origin = Cam.render_origin(cam)
  +aspect = (w / F32.max(h, 1.0) : F32)
  Render.rigs(Sy.rigs(plan(st)), scene, Gr.of(scene), origin, Cam.eye(Cam.relative(cam, origin)), Cam.sides(cam, aspect), st,
  Render.items(Sy.items(plan(st)), scene, origin, assets(st),
  Render.land(Sy.land(plan(st)), st, scene, cam, aspect,
    (B.put(Glsl.tint(), B.tint(),
     B.put(Glsl.sun(), B.sun(),
     B.put_once(W.fade(cam), B.fade(),
     B.put_once(Cam.frame(cam, aspect), B.grid_vp(),
     B.put_once(Cam.frame(Cam.relative(cam, origin), aspect), B.vp(), block))))),
     Array.set(U32, vis, Sy.vis_always(), 1)))))
