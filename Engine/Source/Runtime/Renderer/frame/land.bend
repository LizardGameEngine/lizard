# The ground of a Landscape on the GPU: which squares of it are there, and their numbers in the frame
# block.
#
# The GPU has one flat mesh, and a texture for each place of each level (Engine/Source/Runtime/Landscape/lod.bend),
# with the shape of the hills of one square of the World (Engine/Source/Runtime/Landscape/patch.bend). A frame works
# out at most one square, so no frame waits for the whole ground. The square's numbers are written in
# one place of the frame block, and the one texture the number at `fresh_at` names takes them
# (gpu/gpu.bend's Single).
#
# Of the squares that are missing the first is the one that is nearest for its size, so a square
# always comes after the one it is a quarter of. Until it is there that one is drawn in its place:
# there is a coarse ground everywhere first, and it gets finer from the camera out.
#
# A square is known by its place in the World and its hills' width. So a Landscape whose height, side or
# place changes asks for no square it has, and one whose hills change of width shows the old ones
# until the new are worked out.
#
#   made()                        the commands that make the mesh and the textures, once
#   always()                      the program and what is bound to it
#   draws(vis)                    the draws, each made while its `vis` cell is 1
#   turned(l, area, from)         the squares after a frame seen from there
#   numbers(l, area, from, sides, at, acc)  the frame's numbers
#
# A square is one draw, or up to four when finer squares stand on some of its quarters. Squares that
# are not in the picture are left out.
#
# Limits now:
# - The textures are made for the largest ground, 8 MB, also for a Landscape with a small side.
# - Moving faster than the squares are worked out (one each frame) shows the coarser ones.

import Base
import ../gpu/gpu.bend as G
import ./block.bend as B
import ../mesh.bend as M
import ../assets.bend as As
import ../shader/glsl.bend as Glsl
import ../shader/builtin.bend as Builtin
import ../../Core/vector.bend as V
import ../../Engine/Scene/camera.bend as Cam
import ../../Engine/Scene/world.bend as W
import ../../Landscape/height.bend as Hi
import ../../Landscape/patch.bend as Pa
import ../../Landscape/lod.bend as Lod

# Every place of every level. A level's places follow one another, the finest level first.
def slots() -> U32: (Lod.levels() * Lod.places() : U32)

def slot(+k: U32, +n: U32) -> U32:
  (k * Lod.places() + n : U32)

# The draws of a slot: the whole square, and each quarter.
def each() -> U32: 5

def cells() -> U32: (slots() * each() : U32)

# Ids: above every other (frame/sync.bend's), so a Reset can keep them.
def ids() -> U32: 2147483648
def mesh_id() -> U32: (ids() + 1 : U32)
def pipeline_id() -> U32: (ids() + 2 : U32)

def texture_id(+s: U32) -> U32:
  (ids() + 1024 + s : U32)

def bind_id(+s: U32) -> U32:
  (ids() + 2048 + s : U32)

# The numbers, from the first place of the frame block that is free in every scene, so nothing
# bound to them changes when the scene does:
#   area 4, land 4, the two lenses 2 and 2, three for each level, four for each slot (builtin.bend's
#   u_area, u_land, u_lens, u_level, u_patch), `fresh` 1, and one square's points.
def start() -> U32: B.head()
def area_at() -> U32: start()
def land_at() -> U32: (start() + 4 : U32)
def lens_at() -> U32: (start() + 8 : U32)
def far_lens_at() -> U32: (start() + 10 : U32)

def level_at(+k: U32) -> U32:
  (start() + 12 + k * 3 : U32)

def slot_at(+s: U32) -> U32:
  (level_at(Lod.levels()) + s * 4 : U32)

# The texture that takes the points in this frame: its slot and one, or 0 for none.
def fresh_at() -> U32:
  slot_at(slots())

def points_at() -> U32:
  (fresh_at() + 1 : U32)

def floats() -> U32:
  (points_at() + Pa.count() - start() : U32)

def mark(+s: U32) -> F32:
  U32.to_f32((s + 1 : U32))

# ---------- The commands ----------

def Land.layout() -> G.Layout:
  G.Layout{12, [G.Attr{As.location(Builtin.land_vert(), "a_pos"), 3, G.AsFloat{}, 0}]}

def Land.textures(n: Nat, +s: U32) -> List<&2, G.Cmd>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      G.Texture{texture_id(s), G.Single{Pa.points(), Pa.points(), points_at(), fresh_at(), mark(s)}} <> Land.textures(m, (s + 1 : U32))

# The quads of a quarter on a side, all its quads, and its indices.
def half() -> U32: (Pa.side() / 2 : U32)
def Land.quads() -> U32: (half() * half() : U32)
def quarter() -> U32: (Land.quads() * 6 : U32)

# Quad c of quarter q, among the 64 x 64 of the mesh.
def Land.quad(+q: U32, +c: U32) -> U32:
  (((q / 2) * half() + c / half()) * Pa.side() + (q % 2) * half() + c % half() : U32)

# The mesh's triangles, a quarter after the other: the last quad is laid down first.
def Land.indices(n: Nat, +c: U32, done: List<&2, U32>) -> List<&2, U32>:
  match n:
    case 0n:
      done
    case 1n+m:
      Land.indices(m, (c - 1 : U32), List.append(&2, U32, M.cell(Land.quad((c / Land.quads() : U32), (c % Land.quads() : U32)), Pa.side()), done))

def indices() -> List<&2, U32>:
  +all = (Land.quads() * 4 : U32)
  Land.indices(U32.to_nat(all), (all - 1 : U32), Nil{})

def made() -> List<&2, G.Cmd>:
  G.Mesh{mesh_id(), Land.layout(), G.Numbers{M.vertices(M.plane(U32.to_f32(Pa.side()), Pa.side())), indices()}} <> Land.textures(U32.to_nat(slots()), 0)

def Land.binds(n: Nat, +s: U32) -> List<&2, G.Cmd>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      +k = (s / Lod.places() : U32)
      G.Bind{bind_id(s), pipeline_id(),
        [G.Floats{"u_vp", B.vp(), 16}, G.Floats{"u_patch", slot_at(s), 4}, G.Floats{"u_level", level_at(k), 3},
         G.Floats{"u_lens", Bool.pick(U32, Lod.is_far(k), far_lens_at(), lens_at()), 2}, G.Floats{"u_area", area_at(), 4}, G.Floats{"u_land", land_at(), 4},
         G.Sampler{"u_noise", 0, texture_id(s)}, G.Floats{"u_sun", B.sun(), 3}, G.Floats{"u_eye", B.eye(), 3}]}
        <> Land.binds(m, (s + 1 : U32))

def always(+depth: G.Depth) -> List<&2, G.Cmd>:
  G.Pipeline{pipeline_id(), Glsl.land_vert(), Glsl.land_frag(), False{}, depth, False{}} <> Land.binds(U32.to_nat(slots()), 0)

def Land.quarters(n: Nat, +q: U32, +s: U32, +vis: U32) -> List<&2, G.Draw>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      G.Draw{mesh_id(), (q * quarter() : U32), quarter(), pipeline_id(), bind_id(s), (vis + 1 + q : U32)} <> Land.quarters(m, (q + 1 : U32), s, vis)

# The finest level first: what is near hides what is far before that is colored.
def Land.draws(n: Nat, +s: U32, +vis: U32) -> List<&2, G.Draw>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      +at = (vis + s * each() : U32)
      G.Draw{mesh_id(), 0, (quarter() * 4 : U32), pipeline_id(), bind_id(s), at} <> List.append(&2, G.Draw, Land.quarters(4n, 0, s, at), Land.draws(m, (s + 1 : U32), vis))

def draws(+vis: U32) -> List<&2, G.Draw>:
  Land.draws(U32.to_nat(slots()), 0, vis)

# ---------- Which squares ----------

# A texture: the square it has (none before the first), and the width of its hills.
type Slot is Data:
  Slot{full: Bool, px: U32, pz: U32, hill: U32}

# The slots of a level, by place.
type Level is Data:
  Level{k: U32, slots: List<&2, Slot>}

# A square to work out: its level, its place in it, where it is, and how far it is for its size.
type Found is Data:
  Found{k: U32, n: U32, px: U32, pz: U32, far: F32}

# The levels, the coarsest first, and the square this frame works out.
type Loaded is Data:
  Loaded{levels: List<&2, Level>, fresh: Maybe<&2, Found>}

def Land.empty(n: Nat) -> List<&2, Slot>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      Slot{False{}, 0, 0, 0} <> Land.empty(m)

def Land.no_levels(n: Nat, +k: U32) -> List<&2, Level>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      Level{k, Land.empty(U32.to_nat(Lod.places()))} <> Land.no_levels(m, (k - 1 : U32))

def none() -> Loaded:
  Loaded{Land.no_levels(U32.to_nat(Lod.levels()), Lod.top()), None{}}

def Land.is_some(f: Maybe<&2, Found>) -> Bool:
  match f:
    case Some{_}:
      True{}
    case None{}:
      False{}

# Was a square missing in this frame? Then another may be, and the picture must be drawn again.
def loading(+l: Loaded) -> Bool:
  Loaded{_, f} = l
  Land.is_some(f)

def Land.holds(+s: Slot, +px: U32, +pz: U32) -> Bool:
  Slot{f, x, z, _} = s
  (f && U32.is_eq(x, px) && U32.is_eq(z, pz))

def Land.hill_of(+s: Slot) -> U32:
  Slot{_, _, _, h} = s
  h

def Land.far_of(f: Found) -> F32:
  Found{_, _, _, _, d} = f
  d

def Land.nearer(+a: Found, b: Maybe<&2, Found>) -> Maybe<&2, Found>:
  match b:
    case None{}:
      Some{a}
    case Some{+x}:
      Some{Bool.pick(Found, F32.is_lt(Land.far_of(a), Land.far_of(x)), a, x)}

def Land.closer(missing: Bool, +f: Lod.From, +k: U32, +n: U32, +px: U32, +pz: U32, best: Maybe<&2, Found>) -> Maybe<&2, Found>:
  match missing:
    case False{}:
      best
    case True{}:
      Land.nearer(Found{k, n, px, pz, (Lod.far(f, k, px, pz) / U32.to_f32(Pa.wide(k)) : F32)}, best)

def Land.hill(+a: Hi.Area) -> U32:
  Hi.Area{_, _, _, _, _, h, _} = a
  h

# The missing square of a level that is nearest, or `best` when that is nearer for its size.
def Land.missing(ss: List<&2, Slot>, +n: U32, +k: U32, +w: Lod.Span, +f: Lod.From, +a: Hi.Area, best: Maybe<&2, Found>) -> Maybe<&2, Found>:
  match ss:
    case Nil{}:
      best
    case +h <> t:
      +px = Lod.want_x(w, n)
      +pz = Lod.want_z(w, n)
      Land.missing(t, (n + 1 : U32), k, w, f, a,
        Land.closer((Bool.not((Land.holds(h, px, pz) && U32.is_eq(Land.hill_of(h), Land.hill(a)))) && Lod.used(f, a, k, px, pz)), f, k, n, px, pz, best))

def Land.first(ls: List<&2, Level>, +f: Lod.From, +a: Hi.Area, best: Maybe<&2, Found>) -> Maybe<&2, Found>:
  match ls:
    case Nil{}:
      best
    case Con{Level{+k, ss}, t}:
      Land.first(t, f, a, Land.missing(ss, 0, k, Lod.span(f, k), f, a, best))

def Land.put(ss: List<&2, Slot>, +n: U32, +s: Slot) -> List<&2, Slot>:
  match ss:
    case Nil{}:
      Nil{}
    case +h <> t:
      Bool.pick(Slot, U32.is_eq(n, 0), s, h) <> Land.put(t, (n - 1 : U32), s)

def Land.put_if(here: Bool, +k: U32, ss: List<&2, Slot>, +n: U32, +s: Slot) -> Level:
  match here:
    case True{}:
      Level{k, Land.put(ss, n, s)}
    case False{}:
      Level{k, ss}

def Land.put_level(ls: List<&2, Level>, +at: U32, +n: U32, +s: Slot) -> List<&2, Level>:
  match ls:
    case Nil{}:
      Nil{}
    case Con{Level{+k, ss}, t}:
      Land.put_if(U32.is_eq(k, at), k, ss, n, s) <> Land.put_level(t, at, n, s)

def Land.filled(best: Maybe<&2, Found>, +ls: List<&2, Level>, +hill: U32) -> Loaded:
  match best:
    case None{}:
      Loaded{ls, None{}}
    case Some{Found{+k, +n, +px, +pz, +far}}:
      Loaded{Land.put_level(ls, k, n, Slot{True{}, px, pz, hill}), Some{Found{k, n, px, pz, far}}}

# The next frame's squares, with no ground to show or with this one's.
def turned(+l: Loaded, a: Maybe<&2, Hi.Area>, +f: Lod.From) -> Loaded:
  Loaded{+ls, _} = l
  match a:
    case None{}:
      Loaded{ls, None{}}
    case Some{+x}:
      Land.filled(Land.first(ls, f, x, None{}), ls, Land.hill(x))

# The places of a level whose square is worked out, used, and on one that is ready too.
def Land.ready(ss: List<&2, Slot>, +n: U32, +k: U32, +w: Lod.Span, +f: Lod.From, +a: Hi.Area, +up: Lod.Mask, m: Lod.Mask) -> Lod.Mask:
  match ss:
    case Nil{}:
      m
    case +h <> t:
      +px = Lod.want_x(w, n)
      +pz = Lod.want_z(w, n)
      Land.ready(t, (n + 1 : U32), k, w, f, a, up, Lod.with_bit_if((Land.holds(h, px, pz) && Lod.parent_ready(up, k, px, pz) && Lod.used(f, a, k, px, pz)), m, n))

# The same for every level, the coarsest first.
def ready(ls: List<&2, Level>, +f: Lod.From, +a: Hi.Area, +up: Lod.Mask) -> List<&2, Lod.Mask>:
  match ls:
    case Nil{}:
      Nil{}
    case Con{Level{+k, ss}, t}:
      +m = Land.ready(ss, 0, k, Lod.span(f, k), f, a, up, Lod.nothing())
      m <> ready(t, f, a, m)

# ---------- What is in the picture ----------

# Is some of the box around c, from -e to e of it, on the inner side of every side of the picture
# (Engine/Source/Runtime/Engine/Scene/camera.bend's sides)? c is from the eye.
def Land.seen(sides: List<&2, V.Vector>, +c: V.Vector, +e: V.Vector) -> Bool:
  match sides:
    case Nil{}:
      True{}
    case +n <> t:
      +reach = (F32.abs(V.x(n)) * V.x(e) + F32.abs(V.y(n)) * V.y(e) + F32.abs(V.z(n)) * V.z(e) : F32)
      (F32.is_ge((V.dot(n, c) + reach : F32), 0.0) && Land.seen(t, c, e))

# The heights of a ground's hills: the middle from the eye, and half of them.
type Tall is Data:
  Tall{mid: F32, half: F32}

def Land.tall(+f: Lod.From, +a: Hi.Area) -> Tall:
  Lod.From{_, _, e, _} = f
  Tall{((Hi.low(a) + Hi.top(a)) / 2.0 - V.y(e) : F32), ((Hi.top(a) - Hi.low(a)) / 2.0 : F32)}

def seen(+sides: List<&2, V.Vector>, +f: Lod.From, +h: Tall, +k: U32, +px: U32, +pz: U32) -> Bool:
  Tall{y, e} = h
  +half = (U32.to_f32(Pa.wide(k)) / 2.0 : F32)
  Land.seen(sides, V.Vector{(Lod.west(f, k, px) + half : F32), y, (Lod.north(f, k, pz) + half : F32)}, V.Vector{half, e, half})

# ---------- A frame ----------

# How far a meter is past the last strong line of the World's grid, which goes through the origin.
def Land.past_line(+u: U32) -> F32:
  +n = W.major_every()
  U32.to_f32(Bool.pick(U32, U32.is_ge(u, Hi.zero()), ((u - Hi.zero()) % n : U32), ((n - (Hi.zero() - u) % n) % n : U32)))

def Land.bit(c: Bool) -> U32:
  Bool.pick(U32, c, 1, 0)

# What every quarter of the ground needs to be drawn.
type Scope is Data:
  Scope{from: Lod.From, sides: List<&2, V.Vector>, tall: Tall, vis: U32}

def Land.from_of(+c: Scope) -> Lod.From:
  Scope{f, _, _, _} = c
  f

def Land.vis_of(+c: Scope) -> U32:
  Scope{_, _, _, v} = c
  v

# The five `vis` cells of a slot: the whole square, or the quarters with nothing finer on them.
def Land.show(shown: Bool, +a: U32, +b: U32, +c: U32, +d: U32, +at: U32, vis: Array<U32>) -> Array<U32>:
  match shown:
    case False{}:
      Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, vis, at, 0), (at + 1 : U32), 0), (at + 2 : U32), 0), (at + 3 : U32), 0), (at + 4 : U32), 0)
    case True{}:
      +all = (a + b + c + d : U32)
      +cut = Land.bit(U32.is_lt(all, 4))
      Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, vis, at, (1 - cut : U32)), (at + 1 : U32), (a * cut : U32)), (at + 2 : U32), (b * cut : U32)), (at + 3 : U32), (c * cut : U32)), (at + 4 : U32), (d * cut : U32))

def Land.bare(+f: Lod.From, +down: Lod.Mask, +k: U32, +px: U32, +pz: U32, +q: U32) -> U32:
  Land.bit(Bool.not(Lod.finer(f, down, k, px, pz, q)))

def Land.patch(+f: Lod.From, +k: U32, +px: U32, +pz: U32, +s: U32, buf: Array<F32>) -> Array<F32>:
  Lod.From{ou, ov, _, _} = f
  +u = Pa.first(k, px)
  +v = Pa.first(k, pz)
  B.put([Lod.meters(ou, u), Lod.meters(ov, v), Land.past_line(u), Land.past_line(v)], slot_at(s), buf)

def Land.slot(shown: Bool, +c: Scope, +k: U32, +px: U32, +pz: U32, +s: U32, +down: Lod.Mask, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match shown:
    case False{}:
      (buf, vis) = acc
      (buf, Land.show(False{}, 0, 0, 0, 0, (Land.vis_of(c) + s * each() : U32), vis))
    case True{}:
      (buf, vis) = acc
      +f = Land.from_of(c)
      +at = (Land.vis_of(c) + s * each() : U32)
      (Land.patch(f, k, px, pz, s, buf),
       Land.show(True{}, Land.bare(f, down, k, px, pz, 0), Land.bare(f, down, k, px, pz, 1), Land.bare(f, down, k, px, pz, 2), Land.bare(f, down, k, px, pz, 3), at, vis))

def Land.in_picture(+c: Scope, +k: U32, +px: U32, +pz: U32) -> Bool:
  Scope{f, sides, h, _} = c
  seen(sides, f, h, k, px, pz)

def Land.places(n: Nat, +i: U32, +k: U32, +w: Lod.Span, +c: Scope, +own: Lod.Mask, +down: Lod.Mask, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match n:
    case 0n:
      acc
    case 1n+m:
      +px = Lod.want_x(w, i)
      +pz = Lod.want_z(w, i)
      Land.places(m, (i + 1 : U32), k, w, c, own, down, Land.slot((Lod.has_bit(own, i) && Land.in_picture(c, k, px, pz)), c, k, px, pz, slot(k, i), down, acc))

def Land.head(ms: List<&2, Lod.Mask>) -> Lod.Mask:
  match ms:
    case Nil{}:
      Lod.nothing()
    case h <> _:
      h

# The levels from k down, with their masks.
def Land.levels(ms: List<&2, Lod.Mask>, +k: U32, +c: Scope, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match ms:
    case Nil{}:
      acc
    case Con{own, +t}:
      Land.levels(t, (k - 1 : U32), c, Land.places(U32.to_nat(Lod.places()), 0, k, Lod.span(Land.from_of(c), k), c, own, Land.head(t), acc))

def Land.hide(n: Nat, +at: U32, vis: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      vis
    case 1n+m:
      Land.hide(m, (at + 1 : U32), Array.set(U32, vis, at, 0))

# An endless ground has its borders farther than anything that is drawn, and one meter wide.
def Land.area(endless: Bool, +f: Lod.From, +a: Hi.Area, buf: Array<F32>) -> Array<F32>:
  match endless:
    case True{}:
      Hi.Area{_, _, _, y, height, _, _} = a
      +away = (Lod.end() * 4.0 : F32)
      B.put([(0.0 - away : F32), (0.0 - away : F32), away, away, y, height, 1.0, Lod.gap(f)], area_at(), buf)
    case False{}:
      Lod.From{+ou, +ov, _, gap} = f
      Hi.Area{+u, +v, +side, y, height, _, _} = a
      B.put([Lod.meters(ou, u), Lod.meters(ov, v), Lod.meters(ou, (u + side : U32)), Lod.meters(ov, (v + side : U32)), y, height, Hi.border(side), gap], area_at(), buf)

def Land.lens(+l: Cam.Lens, +at: U32, buf: Array<F32>) -> Array<F32>:
  B.put([Cam.lens_p(l), Cam.lens_q(l)], at, buf)

def Land.level_numbers(n: Nat, +k: U32, buf: Array<F32>) -> Array<F32>:
  match n:
    case 0n:
      buf
    case 1n+m:
      Land.level_numbers(m, (k + 1 : U32), B.put([U32.to_f32(Pa.spacing(k)), Lod.slides_from(k), Lod.slides_to(k)], level_at(k), buf))

def Land.fresh(f: Maybe<&2, Found>, +hill: U32, buf: Array<F32>) -> Array<F32>:
  match f:
    case None{}:
      B.one(0.0, fresh_at(), buf)
    case Some{Found{+k, +n, +px, +pz, _}}:
      Pa.fill(hill, k, px, pz, points_at(), B.one(mark(slot(k, n)), fresh_at(), buf))

# Everything a frame needs of the ground; its `vis` cells begin at `vis`.
def numbers(+l: Loaded, a: Maybe<&2, Hi.Area>, +f: Lod.From, +sides: List<&2, V.Vector>, +vis: U32, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  Loaded{+ls, fresh} = l
  match a:
    case None{}:
      (buf, show) = acc
      (B.one(0.0, fresh_at(), buf), Land.hide(U32.to_nat(cells()), vis, show))
    case Some{+x}:
      (buf, show) = acc
      Land.levels(ready(ls, f, x, Lod.nothing()), Lod.top(), Scope{f, sides, Land.tall(f, x), vis},
        (Land.fresh(fresh, Land.hill(x), Land.level_numbers(U32.to_nat(Lod.levels()), 0, Land.lens(Cam.lens(), lens_at(), Land.lens(Cam.ground_lens(), far_lens_at(), Land.area(Hi.is_endless(x), f, x, buf))))), show))
