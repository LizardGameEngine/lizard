# Sync: a scene as the GPU's actors (Engine/Docs/render-plan.md, A3: the work done when the scene
# changes, not every frame).
#
# From a scene and the page's assets it makes a Plan and the commands that put it on the GPU:
#
#   Plan      what is drawn and where each actor's numbers are in the frame block: an Item for
#             every actor with a mesh and a material, a Rig for every character
#   made      the commands of a new scene: every mesh, picture, pipeline and bind, and the pass
#   remade    the same without the meshes and the pictures (a material changed, bones were shown
#             or hidden)
#
# A pass draws in this order, as Engine/Source/Runtime/Platform/Web/draw.js did before it: the characters' skins, then
# the actors with a material, pushed back a little (Engine/Source/Runtime/Renderer/mesh.bend's depth_offset), both
# with the depth test; then the lines of the World, tested against them but writing no depth; then
# the characters' bones, with no depth test, so they show through a skin.
#
# An actor's uniforms are bound once it is known which ones its program kept: the bind of an Item
# is made by Engine/Source/Runtime/Renderer/render.bend when the driver answers that the pipeline linked.
#
# Numbers an actor is given (its id on the GPU): 1 to 6 are the World's lines and the three
# programs every scene has; 64 + k is skin k's mesh and 1024 + 64 k + p its part p's picture;
# 65536 + 64 i + n belongs to actor i of the scene (n: 0 its mesh, 1 its pipeline, 2 its bind,
# 3 its bone matrices, 4 its bone lines, 8 + p the bind of its skin's part p).
#
# The ground of a Landscape (Engine/Source/Runtime/Landscape/) is drawn with the actors that have a material, when the
# scene has one: frame/land.bend. Its numbers come first in the frame block, and its ids above 2^31
# are kept when a scene is made again, so its squares are worked out once.
#
# Limits now:
# - A scene is put on the GPU whole again when its list of actors changes: nothing is compared
#   with what was there (the driver keeps files, pictures and linked programs, so nothing is
#   fetched or compiled twice). render-plan.md's gpu/patch.bend is for when that costs.
# - At most 960 skins, 64 parts in a skin, and 56 parts drawn per character.
# - A character whose skin has no file is drawn as bones only.

import Base
import ../gpu/gpu.bend as G
import ./block.bend as B
import ./land.bend as Land
import ../../Landscape/ground.bend as Gr
import ../assets.bend as As
import ../mesh.bend as M
import ../material.bend as Mat
import ../shader/glsl.bend as Glsl
import ../shader/asset.bend as A
import ../shader/builtin.bend as Builtin
import ../../Engine/Scene/scene.bend as S
import ../../Engine/Scene/world.bend as W
import ../../Engine/Scene/hierarchy.bend as H
import ../../Engine/Scene/spatial.bend as Sp
import ../../Core/place.bend as Pl
import ../../Animation/figure.bend as Fig

# Ids
# ===

def grid_mesh() -> U32: 1
def grid_pipeline() -> U32: 2
def bone_pipeline() -> U32: 3
def skin_pipeline() -> U32: 4
def grid_bind() -> U32: 5
def bone_bind() -> U32: 6

def skin_mesh(+k: U32) -> U32:
  (64 + k : U32)

def skin_texture(+k: U32, +p: U32) -> U32:
  (1024 + k * 64 + p : U32)

def of_actor(+i: U32, +n: U32) -> U32:
  (65536 + i * 64 + n : U32)

def its_mesh() -> U32: 0
def its_pipeline() -> U32: 1
def its_bind() -> U32: 2
def its_bones() -> U32: 3
def its_lines() -> U32: 4
def its_part() -> U32: 8

# The `vis` cell that is always 1, the one that says actor i is drawn (it is enabled, and so is
# everything above it), and the one that says its skin is drawn too (its files have arrived).
def vis_always() -> U32: 0

def vis_drawn(+i: U32) -> U32:
  (1 + i * 2 : U32)

def vis_skin(+i: U32) -> U32:
  (2 + i * 2 : U32)

# How many `vis` cells a scene of n actors needs.
def vis_cells(+n: U32) -> U32:
  (1 + n * 2 : U32)

# The plan
# ========

# A value a material holds: the name it has there, and how many numbers it is.
type Hold is Data:
  Hold{name: String, count: U32}

# An actor with a mesh and a material: its place in the scene's list, the shader file it uses (""
# for a graph), its fragment program, the values it holds, how many indices its mesh has, where
# its numbers begin in the frame block (its matrix, then each value), and what is wrong with its
# shader ("" when nothing is: then the program is the missing material's).
type Item is Data:
  Item{actor: U32, shader: String, frag: String, holds: List<&2, Hold>, indices: U32, at: U32, problem: String}

# A character: its place in the scene's list, its skin (no name: none) and the skin's place in
# the assets, how many numbers its bone lines are, whether they are shown, and where its bone
# matrices (two poses of them, frame/crowd.bend), its parts' "has a picture" numbers and its bone
# lines begin in the frame block.
type Rig is Data:
  Rig{actor: U32, skin: As.Skin, index: U32, lines: U32, shown: Bool, palette: U32, flags: U32, lines_at: U32}

type Plan is Data:
  Plan{items: List<&2, Item>, rigs: List<&2, Rig>, floats: U32, actors: U32, land: Bool}

def none() -> Plan:
  Plan{Nil{}, Nil{}, B.head(), 0, False{}}

def items(p: Plan) -> List<&2, Item>:
  Plan{i, _, _, _, _} = p
  i

def rigs(p: Plan) -> List<&2, Rig>:
  Plan{_, r, _, _, _} = p
  r

def floats(p: Plan) -> U32:
  Plan{_, _, f, _, _} = p
  f

def actors(p: Plan) -> U32:
  Plan{_, _, _, n, _} = p
  n

# Does the scene have a Landscape?
def land(p: Plan) -> Bool:
  Plan{_, _, _, _, l} = p
  l

# The `vis` cells of the ground's squares: after the actors'.
def vis_land(+p: Plan) -> U32:
  vis_cells(actors(p))

# How many `vis` cells a plan needs.
def cells(+p: Plan) -> U32:
  (vis_land(p) + Bool.pick(U32, land(p), Land.cells(), 0) : U32)

def item_actor(it: Item) -> U32:
  Item{i, _, _, _, _, _, _} = it
  i

def item_shader(it: Item) -> String:
  Item{_, s, _, _, _, _, _} = it
  s

def item_frag(it: Item) -> String:
  Item{_, _, f, _, _, _, _} = it
  f

def item_holds(it: Item) -> List<&2, Hold>:
  Item{_, _, _, h, _, _, _} = it
  h

def item_at(it: Item) -> U32:
  Item{_, _, _, _, _, a, _} = it
  a

def item_problem(it: Item) -> String:
  Item{_, _, _, _, _, _, p} = it
  p

def hold_name(h: Hold) -> String:
  Hold{n, _} = h
  n

def hold_count(h: Hold) -> U32:
  Hold{_, c} = h
  c

def Sync.count(xs: List<&2, F32>) -> U32:
  B.count(xs, 0)

def Sync.holds(vs: List<&2, Mat.Value>) -> List<&2, Hold>:
  match vs:
    case Nil{}:
      Nil{}
    case h <> t:
      Mat.Value{n, xs} = h
      Hold{n, Sync.count(xs)} <> Sync.holds(t)

def Sync.param_holds(ps: List<&2, A.Param>) -> List<&2, Hold>:
  match ps:
    case Nil{}:
      Nil{}
    case +h <> t:
      Hold{A.param_name(h), Sync.count(A.default(h))} <> Sync.param_holds(t)

# How many numbers a list of values is.
def width(hs: List<&2, Hold>) -> U32:
  match hs:
    case Nil{}:
      0
    case h <> t:
      (hold_count(h) + width(t) : U32)

def Sync.pick_item(c: Bool, a: Item, b: Item) -> Item:
  match c:
    case True{}:
      a
    case False{}:
      b

# The missing material in an actor's place, with what was wrong.
def fallen(+i: U32, +indices: U32, +at: U32, +problem: String) -> Item:
  Item{i, "", Mat.frag(Mat.missing()), Nil{}, indices, at, problem}

def missing_shader() -> String:
  "The shader is missing from this project's catalog."

# An actor's material as an Item (not placed yet). A shader file with a problem, or one the
# project does not have, gives the missing material and says why.
def Sync.imported(+i: U32, +n: U32, +id: String, +as: As.Assets) -> Item:
  +bad = A.problem_of(As.problems(as), id)
  +sh = As.shader_of(As.shaders(as), id)
  +has = Bool.not(String.is_empty(A.id(As.shader_asset(sh))))
  Sync.pick_item(Bool.not(String.is_empty(bad)), fallen(i, n, 0, bad),
  Sync.pick_item(has, Item{i, id, As.shader_source(sh), Sync.param_holds(A.params(As.shader_asset(sh))), n, 0, ""},
    fallen(i, n, 0, missing_shader())))

def Sync.item(graph: Bool, +i: U32, +n: U32, +m: Mat.Material, +as: As.Assets) -> Item:
  match graph:
    case True{}:
      Item{i, "", Mat.frag(m), Sync.holds(Mat.values(m)), n, 0, ""}
    case False{}:
      Sync.imported(i, n, Mat.shader_id(m), as)

def Sync.item_if(shown: Bool, +i: U32, +l: S.Look, +as: As.Assets) -> List<&2, Item>:
  match shown:
    case True{}:
      +m = S.material(l)
      [Sync.item(String.is_empty(Mat.shader_id(m)), i, B.count_u32(M.indices(S.shape(l)), 0), m, as)]
    case False{}:
      Nil{}

def Sync.items(xs: List<&2, S.Actor>, +i: U32, +as: As.Assets) -> List<&2, Item>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      List.append(&2, Item, Sync.item_if(S.is_shown(h), i, S.look(h), as), Sync.items(t, (i + 1 : U32), as))

def Sync.placed(xs: List<&2, Item>, +at: U32) -> List<&2, Item>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Item{i, s, f, +hs, n, _, p} = h
      Item{i, s, f, hs, n, at, p} <> Sync.placed(t, (at + 16 + width(hs) : U32))

def Sync.items_end(xs: List<&2, Item>, +at: U32) -> U32:
  match xs:
    case Nil{}:
      at
    case h <> t:
      Sync.items_end(t, (at + 16 + width(item_holds(h)) : U32))

def Sync.parts(s: As.Skin) -> U32:
  U32.from_nat(List.length(&2, As.Part, As.skin_parts(s)))

def Sync.rig_if(rigged: Bool, +i: U32, +s: S.Scene, +t: S.Actor, +as: As.Assets) -> List<&2, Rig>:
  match rigged:
    case True{}:
      +f = S.figure(S.look(t))
      +name = Fig.skin(f)
      [Rig{i, As.skin_named(As.skins(as), name), As.skin_index(As.skins(as), name, 0),
           Sync.count(Fig.lines_matrix(f, Sp.matrix(H.world(s, t), Pl.origin()))), Fig.shows_bones(f), 0, 0, 0}]
    case False{}:
      Nil{}

def Sync.rigs(xs: List<&2, S.Actor>, +i: U32, +s: S.Scene, +as: As.Assets) -> List<&2, Rig>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      List.append(&2, Rig, Sync.rig_if(S.is_rigged(h), i, s, h, as), Sync.rigs(t, (i + 1 : U32), s, as))

# What a rig takes of the frame block for its skin, besides its parts' numbers: two poses of 16 numbers
# a bone, and then its own: the matrix of its place (16); the first row of the pose drawn, the first
# row of the one before, and how far from that one to it (3); the first of the rows that are new in this
# frame, and how many (2).
def own() -> U32: 21
def pose_at() -> U32: 16
def rows_at() -> U32: 19

def Sync.poses(+sk: As.Skin) -> U32:
  (As.skin_bones(sk) * 32 : U32)

# What it takes of it all: that, one number a part, and its bone lines.
def Sync.rig_width(+sk: As.Skin, +lines: U32) -> U32:
  (Sync.poses(sk) + own() + Sync.parts(sk) + lines : U32)

def Sync.rigs_placed(xs: List<&2, Rig>, +at: U32) -> List<&2, Rig>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Rig{i, +sk, k, +n, shown, _, _, _} = h
      +flags = (at + Sync.poses(sk) + own() : U32)
      Rig{i, sk, k, n, shown, at, flags, (flags + Sync.parts(sk) : U32)} <> Sync.rigs_placed(t, (at + Sync.rig_width(sk, n) : U32))

def Sync.rigs_end(xs: List<&2, Rig>, +at: U32) -> U32:
  match xs:
    case Nil{}:
      at
    case h <> t:
      Rig{_, +sk, _, +n, _, _, _, _} = h
      Sync.rigs_end(t, (at + Sync.rig_width(sk, n) : U32))

def plan(+s: S.Scene, +as: As.Assets) -> Plan:
  +its = Sync.items(S.actors(s), 0, as)
  +rgs = Sync.rigs(S.actors(s), 0, s, as)
  +has = Gr.has(s)
  +from = (B.head() + Bool.pick(U32, has, Land.floats(), 0) : U32)
  +mid = Sync.items_end(its, from)
  Plan{Sync.placed(its, from), Sync.rigs_placed(rgs, mid), Sync.rigs_end(rgs, mid), U32.from_nat(S.count(s)), has}

# Are two plans drawn with the same programs, binds and pass? (Then a change of the scene needs
# no command: the frame's numbers say the rest.)
def Sync.same_hold(+a: Hold, +b: Hold) -> Bool:
  (String.eq(hold_name(a), hold_name(b)) && U32.is_eq(hold_count(a), hold_count(b)))

def Sync.same_holds(a: List<&2, Hold>, b: List<&2, Hold>) -> Bool:
  match a:
    case Nil{}:
      List.is_empty(&2, Hold, b)
    case +h <> t:
      match b:
        case Nil{}:
          False{}
        case +g <> u:
          (Sync.same_hold(h, g) && Sync.same_holds(t, u))

def item_indices(it: Item) -> U32:
  Item{_, _, _, _, n, _, _} = it
  n

def Sync.same_item(+a: Item, +b: Item) -> Bool:
  (U32.is_eq(item_actor(a), item_actor(b)) && String.eq(item_shader(a), item_shader(b)) && String.eq(item_frag(a), item_frag(b))
    && Sync.same_holds(item_holds(a), item_holds(b)) && U32.is_eq(item_indices(a), item_indices(b)) && U32.is_eq(item_at(a), item_at(b)))

def Sync.same_items(a: List<&2, Item>, b: List<&2, Item>) -> Bool:
  match a:
    case Nil{}:
      List.is_empty(&2, Item, b)
    case +h <> t:
      match b:
        case Nil{}:
          False{}
        case +g <> u:
          (Sync.same_item(h, g) && Sync.same_items(t, u))

def Sync.same_bool(a: Bool, b: Bool) -> Bool:
  match a:
    case True{}:
      b
    case False{}:
      Bool.not(b)

def Sync.same_rig(a: Rig, b: Rig) -> Bool:
  Rig{i, sk, _, n, sh, at, _, _} = a
  Rig{j, sl, _, m, si, bt, _, _} = b
  (U32.is_eq(i, j) && String.eq(As.skin_name(sk), As.skin_name(sl)) && U32.is_eq(n, m) && Sync.same_bool(sh, si) && U32.is_eq(at, bt))

def Sync.same_rigs(a: List<&2, Rig>, b: List<&2, Rig>) -> Bool:
  match a:
    case Nil{}:
      List.is_empty(&2, Rig, b)
    case h <> t:
      match b:
        case Nil{}:
          False{}
        case g <> u:
          (Sync.same_rig(h, g) && Sync.same_rigs(t, u))

def same(+p: Plan, +q: Plan) -> Bool:
  (Sync.same_items(items(p), items(q)) && Sync.same_rigs(rigs(p), rigs(q)) && U32.is_eq(actors(p), actors(q)) && Sync.same_bool(land(p), land(q)))

def Sync.keep_if(c: Bool, +it: Item) -> List<&2, Item>:
  match c:
    case True{}:
      [it]
    case False{}:
      Nil{}

def Sync.pick_bool(c: Bool, a: Bool, b: Bool) -> Bool:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_u32(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def one_if(c: Bool) -> U32:
  pick_u32(c, 1, 0)

def rig_actor(r: Rig) -> U32:
  Rig{i, _, _, _, _, _, _, _} = r
  i

def rig_skin(r: Rig) -> As.Skin:
  Rig{_, s, _, _, _, _, _, _} = r
  s

def rig_index(r: Rig) -> U32:
  Rig{_, _, k, _, _, _, _, _} = r
  k

def rig_lines(r: Rig) -> U32:
  Rig{_, _, _, n, _, _, _, _} = r
  n

def rig_shown(r: Rig) -> Bool:
  Rig{_, _, _, _, s, _, _, _} = r
  s

def rig_palette(r: Rig) -> U32:
  Rig{_, _, _, _, _, p, _, _} = r
  p

# Where its own numbers begin: after its two poses, before its parts'.
def rig_own(r: Rig) -> U32:
  Rig{_, _, _, _, _, _, f, _} = r
  (f - own() : U32)

def rig_flags(r: Rig) -> U32:
  Rig{_, _, _, _, _, _, f, _} = r
  f

def rig_lines_at(r: Rig) -> U32:
  Rig{_, _, _, _, _, _, _, a} = r
  a

# The items of actor i (none or one), not placed: what Sync.item_if makes for an actor.
def Sync.unplaced(xs: List<&2, Item>, +i: U32) -> List<&2, Item>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Item{+j, s, f, hs, n, _, _} = h
      List.append(&2, Item, Sync.keep_if(U32.is_eq(j, i), Item{j, s, f, hs, n, 0, ""}), Sync.unplaced(t, i))

# Are the bones of every character shown as the plan says?
def Sync.bones_as_planned(rs: List<&2, Rig>, +s: S.Scene) -> Bool:
  match rs:
    case Nil{}:
      True{}
    case h <> t:
      Rig{i, _, _, _, shown, _, _, _} = h
      (Sync.same_bool(shown, Fig.shows_bones(S.figure(S.look(S.at(s, i))))) && Sync.bones_as_planned(t, s))

# Is the scene, after actor i changed, still drawn as the plan says? An actor whose shader fell to
# the missing material is never: its material is tried again.
def unchanged(+p: Plan, +s: S.Scene, +i: U32, +as: As.Assets) -> Bool:
  +t = S.at(s, i)
  (Sync.same_items(Sync.item_if(S.is_shown(t), i, S.look(t), as), Sync.unplaced(items(p), i))
    && Sync.bones_as_planned(rigs(p), s) && U32.is_eq(actors(p), U32.from_nat(S.count(s))) && Sync.same_bool(land(p), Gr.has(s)))

def Sync.with(xs: List<&2, Item>, +it: Item) -> List<&2, Item>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      Sync.pick_item(U32.is_eq(item_actor(h), item_actor(it)), it, h) <> Sync.with(t, it)

# The plan with the item of the same actor replaced.
def with_item(+p: Plan, +it: Item) -> Plan:
  Plan{Sync.with(items(p), it), rigs(p), floats(p), actors(p), land(p)}

# The item whose pipeline has this id (none or one).
def item_of_pipeline(xs: List<&2, Item>, +id: U32) -> List<&2, Item>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      List.append(&2, Item, Sync.keep_if(U32.is_eq(of_actor(item_actor(h), its_pipeline()), id), h), item_of_pipeline(t, id))

# The commands
# ============

def Sync.pick_f32(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

# Number k of a list (0 past its end).
def Sync.nth(xs: List<&2, F32>, +k: U32) -> F32:
  match xs:
    case Nil{}:
      0.0
    case h <> t:
      Sync.pick_f32(U32.is_eq(k, 0), h, Sync.nth(t, (k - 1 : U32)))

# A vertex of a line: a position and a color (Engine/Source/Runtime/Engine/Scene/world.bend's lines, anim/pose.bend's).
def line_layout() -> G.Layout:
  +p = Builtin.line_vert()
  G.Layout{24, [G.Attr{As.location(p, "a_pos"), 3, G.AsFloat{}, 0}, G.Attr{As.location(p, "a_col"), 3, G.AsFloat{}, 12}]}

# A vertex of a mesh: a position (Engine/Source/Runtime/Renderer/mesh.bend).
def mesh_layout() -> G.Layout:
  G.Layout{12, [G.Attr{As.location(Builtin.mesh_vert(), "a_pos"), 3, G.AsFloat{}, 0}]}

def line_entries() -> List<&2, G.Entry>:
  [G.Floats{"u_vp", B.grid_vp(), 16}, G.Floats{"u_eye", B.grid_eye(), 3}, G.Floats{"u_fade", B.fade(), 2}]

def mesh_depth() -> G.Depth:
  +o = B.kept(M.depth_offset())
  G.Depth{True{}, True{}, True{}, Sync.nth(o, 0), Sync.nth(o, 1)}

def Sync.programs() -> List<&2, G.Cmd>:
  [G.Pipeline{grid_pipeline(), Glsl.line_vert(), Glsl.line_frag(), True{}, G.Depth{True{}, False{}, False{}, 0.0, 0.0}, True{}},
   G.Pipeline{bone_pipeline(), Glsl.line_vert(), Glsl.line_frag(), True{}, G.Depth{False{}, False{}, False{}, 0.0, 0.0}, True{}},
   G.Pipeline{skin_pipeline(), Glsl.skinned_vert(), Glsl.skinned_frag(), False{}, G.Depth{True{}, True{}, False{}, 0.0, 0.0}, True{}},
   G.Bind{grid_bind(), grid_pipeline(), line_entries()},
   G.Bind{bone_bind(), bone_pipeline(), line_entries()}]

# How many vertices the World's lines are: 6 numbers each.
def grid_vertices() -> U32:
  (B.count_once(W.lines(), 0) / 6 : U32)

def Sync.grid() -> G.Cmd:
  G.Mesh{grid_mesh(), line_layout(), G.Numbers{B.kept(W.lines()), Nil{}}}

# Is skin k used by a character of the plan?
def Sync.uses(rs: List<&2, Rig>, +k: U32) -> Bool:
  match rs:
    case Nil{}:
      False{}
    case h <> t:
      Rig{_, sk, j, _, _, _, _, _} = h
      ((U32.is_eq(j, k) && Bool.not(String.is_empty(As.skin_name(sk)))) || Sync.uses(t, k))

def Sync.picture_if(has: Bool, +k: U32, +p: U32, +url: String) -> List<&2, G.Cmd>:
  match has:
    case True{}:
      [G.Texture{skin_texture(k, p), G.Picture{url}}]
    case False{}:
      Nil{}

def Sync.pictures(ps: List<&2, As.Part>, +k: U32, +p: U32) -> List<&2, G.Cmd>:
  match ps:
    case Nil{}:
      Nil{}
    case h <> t:
      As.Part{_, _, +url} = h
      List.append(&2, G.Cmd, Sync.picture_if(Bool.not(String.is_empty(url)), k, p, url), Sync.pictures(t, k, (p + 1 : U32)))

def Sync.skin_if(used: Bool, +sk: As.Skin, +k: U32) -> List<&2, G.Cmd>:
  match used:
    case True{}:
      As.Skin{_, url, _, layout, index_at, indices, parts} = sk
      G.Mesh{skin_mesh(k), layout, G.Bytes{url, index_at, indices}} <> Sync.pictures(parts, k, 0)
    case False{}:
      Nil{}

def Sync.skins(xs: List<&2, As.Skin>, +k: U32, +rs: List<&2, Rig>) -> List<&2, G.Cmd>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      List.append(&2, G.Cmd, Sync.skin_if(Sync.uses(rs, k), h, k), Sync.skins(t, (k + 1 : U32), rs))

def Sync.mesh_if(shown: Bool, +i: U32, +l: S.Look) -> List<&2, G.Cmd>:
  match shown:
    case True{}:
      +sh = S.shape(l)
      [G.Mesh{of_actor(i, its_mesh()), mesh_layout(), G.Numbers{M.vertices(sh), M.indices(sh)}}]
    case False{}:
      Nil{}

def Sync.meshes(xs: List<&2, S.Actor>, +i: U32) -> List<&2, G.Cmd>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      List.append(&2, G.Cmd, Sync.mesh_if(S.is_shown(h), i, S.look(h)), Sync.meshes(t, (i + 1 : U32)))

def Sync.pipelines(xs: List<&2, Item>) -> List<&2, G.Cmd>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Item{i, _, f, _, _, _, _} = h
      G.Pipeline{of_actor(i, its_pipeline()), Glsl.mesh_vert(), f, False{}, mesh_depth(), True{}} <> Sync.pipelines(t)

# The picture of a part's place in its skin; 0 (none) for a part without one.
def Sync.picture_id(has: Bool, +k: U32, +p: U32) -> U32:
  match has:
    case True{}:
      skin_texture(k, p)
    case False{}:
      0

def Sync.part_binds(ps: List<&2, As.Part>, +i: U32, +k: U32, +p: U32, +flags: U32) -> List<&2, G.Cmd>:
  match ps:
    case Nil{}:
      Nil{}
    case h <> t:
      As.Part{_, _, url} = h
      G.Bind{of_actor(i, (its_part() + p : U32)), skin_pipeline(),
        [G.Floats{"u_vp", B.vp(), 16},
         G.Floats{"u_place", (flags - own() : U32), 16},
         G.Floats{"u_pose", (flags - own() + pose_at() : U32), 3},
         G.Sampler{"u_bones", 1, of_actor(i, its_bones())},
         G.Sampler{"u_tex", 0, Sync.picture_id(Bool.not(String.is_empty(url)), k, p)},
         G.Floats{"u_textured", (flags + p : U32), 1},
         G.Floats{"u_tint", B.tint(), 3},
         G.Floats{"u_sun", B.sun(), 3},
         G.Floats{"u_eye", B.eye(), 3}]} <> Sync.part_binds(t, i, k, (p + 1 : U32), flags)

def Sync.skinned_if(has: Bool, +i: U32, +sk: As.Skin, +k: U32, +palette: U32, +flags: U32) -> List<&2, G.Cmd>:
  match has:
    case True{}:
      G.Texture{of_actor(i, its_bones()), G.Texels{4, (As.skin_bones(sk) * 2 : U32), palette, (flags - own() + rows_at() : U32)}} <> Sync.part_binds(As.skin_parts(sk), i, k, 0, flags)
    case False{}:
      Nil{}

def Sync.lines_if(has: Bool, +i: U32, +at: U32, +n: U32) -> List<&2, G.Cmd>:
  match has:
    case True{}:
      [G.Mesh{of_actor(i, its_lines()), line_layout(), G.Stream{at, n}}]
    case False{}:
      Nil{}

def Sync.rig_cmds(xs: List<&2, Rig>) -> List<&2, G.Cmd>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Rig{+i, +sk, k, +n, _, palette, flags, lines_at} = h
      List.append(&2, G.Cmd, Sync.skinned_if(Bool.not(String.is_empty(As.skin_name(sk))), i, sk, k, palette, flags),
      List.append(&2, G.Cmd, Sync.lines_if(U32.is_gt(n, 0), i, lines_at, n), Sync.rig_cmds(t)))

# The pass
# ========

def Sync.part_draws(ps: List<&2, As.Part>, +i: U32, +k: U32, +p: U32) -> List<&2, G.Draw>:
  match ps:
    case Nil{}:
      Nil{}
    case h <> t:
      As.Part{first, count, _} = h
      G.Draw{skin_mesh(k), first, count, skin_pipeline(), of_actor(i, (its_part() + p : U32)), vis_skin(i)} <> Sync.part_draws(t, i, k, (p + 1 : U32))

def Sync.skin_draws(xs: List<&2, Rig>) -> List<&2, G.Draw>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Rig{i, sk, k, _, _, _, _, _} = h
      List.append(&2, G.Draw, Sync.part_draws(As.skin_parts(sk), i, k, 0), Sync.skin_draws(t))

def Sync.item_draws(xs: List<&2, Item>) -> List<&2, G.Draw>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Item{+i, _, _, _, n, _, _} = h
      G.Draw{of_actor(i, its_mesh()), 0, n, of_actor(i, its_pipeline()), of_actor(i, its_bind()), vis_drawn(i)} <> Sync.item_draws(t)

def Sync.bone_draw_if(shown: Bool, +i: U32, +n: U32) -> List<&2, G.Draw>:
  match shown:
    case True{}:
      [G.Draw{of_actor(i, its_lines()), 0, (n / 6 : U32), bone_pipeline(), bone_bind(), vis_drawn(i)}]
    case False{}:
      Nil{}

def Sync.bone_draws(xs: List<&2, Rig>) -> List<&2, G.Draw>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Rig{+i, _, _, +n, shown, _, _, _} = h
      List.append(&2, G.Draw, Sync.bone_draw_if((shown && U32.is_gt(n, 0)), i, n), Sync.bone_draws(t))

def Sync.land_draws(has: Bool, +vis: U32) -> List<&2, G.Draw>:
  match has:
    case True{}:
      Land.draws(vis)
    case False{}:
      Nil{}

def Sync.land_cmds(has: Bool) -> List<&2, G.Cmd>:
  match has:
    case True{}:
      Land.always(mesh_depth())
    case False{}:
      Nil{}

def Sync.land_made(has: Bool) -> List<&2, G.Cmd>:
  match has:
    case True{}:
      Land.made()
    case False{}:
      Nil{}

def pass(+p: Plan) -> G.Cmd:
  +sky = B.kept(W.sky())
  G.Pass{Sync.nth(sky, 0), Sync.nth(sky, 1), Sync.nth(sky, 2),
    List.append(&2, G.Draw, Sync.skin_draws(rigs(p)),
    List.append(&2, G.Draw, Sync.item_draws(items(p)),
    List.append(&2, G.Draw, Sync.land_draws(land(p), vis_land(p)),
    G.Draw{grid_mesh(), 0, grid_vertices(), grid_pipeline(), grid_bind(), vis_always()} <> Sync.bone_draws(rigs(p)))))}

# The commands of a plan that keep every mesh and picture as it is.
def remade(+p: Plan) -> List<&2, G.Cmd>:
  List.append(&2, G.Cmd, Sync.programs(),
  List.append(&2, G.Cmd, Sync.pipelines(items(p)),
  List.append(&2, G.Cmd, Sync.rig_cmds(rigs(p)),
  List.append(&2, G.Cmd, Sync.land_cmds(land(p)), [pass(p)]))))

# The same for a plan whose scene has a Landscape and the one before did not.
def landed(+p: Plan) -> List<&2, G.Cmd>:
  List.append(&2, G.Cmd, Land.made(), remade(p))

# The commands of a new scene. `kept`: the ground's mesh and squares are on the GPU already.
def made(+s: S.Scene, +as: As.Assets, +p: Plan, +kept: Bool) -> List<&2, G.Cmd>:
  G.Reset{Bool.pick(U32, kept, Land.ids(), 4294967295)} <> Sync.grid() <>
  List.append(&2, G.Cmd, Sync.land_made((land(p) && Bool.not(kept))),
  List.append(&2, G.Cmd, Sync.skins(As.skins(as), 0, rigs(p)),
  List.append(&2, G.Cmd, Sync.meshes(S.actors(s), 0), remade(p))))
