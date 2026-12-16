# The ground of a Terrain on the GPU: which squares of it are there, and their numbers in the frame
# block.
#
# The GPU has one flat mesh, and `slots()` textures, each with the shape of the hills of one square
# of the World (engine/terrain/patch.bend). A frame works out at most one square, the nearest to
# what the camera looks at that is missing, so no frame waits for the whole ground. The square's
# numbers are written in one place of the frame block, and the one texture whose `fresh` number is
# not 0 takes them (gpu/gpu.bend's Single).
#
# A square is known by its place in the World and its hills' width. So a Terrain that is moved only
# asks for the squares it did not show yet, one whose height, side or place changes asks for none
# it has, and one whose hills change of width shows the old ones until the new are worked out.
#
#   made()                        the commands that make the mesh and the textures, once
#   always()                      the program and what is bound to it
#   draws(vis)                    the squares, each drawn while its `vis` cell is 1
#   turned(l, area, u, v)         the squares after a frame that looks at meter (u, v)
#   numbers(l, area, o, at, acc)  the frame's numbers, from Place o
#
# Limits now:
# - Every square a Terrain covers is drawn, seen or not, with all its points: at most `slots()` of
#   them, 8,192 triangles each. Squares behind the camera and far ones with fewer points come when
#   the ground is larger than land.bend's size_max.

import Base
import ../gpu/gpu.bend as G
import ./block.bend as B
import ../mesh.bend as M
import ../assets.bend as As
import ../shader/glsl.bend as Glsl
import ../shader/builtin.bend as Builtin
import ../../scene/place.bend as Pl
import ../../scene/world.bend as W
import ../../terrain/height.bend as Hi
import ../../terrain/patch.bend as Pa

# The squares the largest Terrain touches: 8 on a side, and one more when it starts inside one.
def slots() -> U32: 81

# Ids: above every other (frame/sync.bend's), so a Reset can keep them.
def ids() -> U32: 2147483648
def mesh_id() -> U32: (ids() + 1 : U32)
def pipeline_id() -> U32: (ids() + 2 : U32)

def texture_id(+k: U32) -> U32:
  (ids() + 1024 + k : U32)

def bind_id(+k: U32) -> U32:
  (ids() + 2048 + k : U32)

# The numbers, from the first place of the frame block that is free in every scene, so nothing
# bound to them changes when the scene does:
#   area 4, land 3, four for each slot (builtin.bend's u_area, u_land, u_patch), `fresh` one for
#   each slot, and one square's points.
def start() -> U32: B.head()
def area_at() -> U32: start()
def land_at() -> U32: (start() + 4 : U32)

def slot_at(+k: U32) -> U32:
  (start() + 7 + k * 4 : U32)

def fresh_at(+k: U32) -> U32:
  (start() + 7 + slots() * 4 + k : U32)

def points_at() -> U32:
  fresh_at(slots())

def floats() -> U32:
  (points_at() + Pa.count() - start() : U32)

# ---------- The commands ----------

def Land.layout() -> G.Layout:
  G.Layout{12, [G.Attr{As.location(Builtin.land_vert(), "a_pos"), 3, G.AsFloat{}, 0}]}

def Land.textures(n: Nat, +k: U32) -> List<&2, G.Cmd>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      G.Texture{texture_id(k), G.Single{Pa.points(), Pa.points(), points_at(), fresh_at(k)}} <> Land.textures(m, (k + 1 : U32))

def Land.mesh(+m: M.Mesh) -> G.Cmd:
  G.Mesh{mesh_id(), Land.layout(), G.Numbers{M.vertices(m), M.indices(m)}}

def made() -> List<&2, G.Cmd>:
  Land.mesh(M.plane(U32.to_f32(Pa.side()), Pa.side())) <> Land.textures(U32.to_nat(slots()), 0)

def Land.binds(n: Nat, +k: U32) -> List<&2, G.Cmd>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      G.Bind{bind_id(k), pipeline_id(),
        [G.Floats{"u_vp", B.vp(), 16}, G.Floats{"u_patch", slot_at(k), 4}, G.Floats{"u_area", area_at(), 4}, G.Floats{"u_land", land_at(), 3},
         G.Sampler{"u_noise", 0, texture_id(k)}, G.Floats{"u_sun", B.sun(), 3}, G.Floats{"u_eye", B.eye(), 3}]}
        <> Land.binds(m, (k + 1 : U32))

def always(+depth: G.Depth) -> List<&2, G.Cmd>:
  G.Pipeline{pipeline_id(), Glsl.land_vert(), Glsl.land_frag(), False{}, depth, False{}} <> Land.binds(U32.to_nat(slots()), 0)

def Land.draws(n: Nat, +k: U32, +vis: U32) -> List<&2, G.Draw>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      G.Draw{mesh_id(), 0, (Pa.side() * Pa.side() * 6 : U32), pipeline_id(), bind_id(k), (vis + k : U32)} <> Land.draws(m, (k + 1 : U32), vis)

def draws(+vis: U32) -> List<&2, G.Draw>:
  Land.draws(U32.to_nat(slots()), 0, vis)

# ---------- Which squares ----------

# A texture: the square it has (none before the first), the width of its hills, and whether it is
# filled in this frame.
type Slot is Data:
  Slot{full: Bool, px: U32, pz: U32, hill: U32, fresh: Bool}

# The squares a Terrain touches: the first on X and on Z, how many, and the width of its hills.
type Want is Data:
  Want{px: U32, pz: U32, nx: U32, nz: U32, hill: U32}

type Loaded is Data:
  Loaded{slots: List<&2, Slot>, want: Want, settled: Bool}

def Land.empty(n: Nat) -> List<&2, Slot>:
  match n:
    case 0n:
      Nil{}
    case 1n+m:
      Slot{False{}, 0, 0, 0, False{}} <> Land.empty(m)

def Land.nothing() -> Want:
  Want{0, 0, 0, 0, 0}

def none() -> Loaded:
  Loaded{Land.empty(U32.to_nat(slots())), Land.nothing(), True{}}

# Is some square still missing? Then the picture must be drawn again.
def loading(+l: Loaded) -> Bool:
  Loaded{_, _, s} = l
  Bool.not(s)

def want(+a: Hi.Area) -> Want:
  Hi.Area{+u, +v, +side, _, _, hill} = a
  +px = Pa.of_meter(u)
  +pz = Pa.of_meter(v)
  Want{px, pz, (Pa.of_meter((u + side - 1 : U32)) - px + 1 : U32), (Pa.of_meter((v + side - 1 : U32)) - pz + 1 : U32), hill}

def Land.same(a: Want, b: Want) -> Bool:
  Want{ax, az, an, am, ah} = a
  Want{bx, bz, bn, bm, bh} = b
  (U32.is_eq(ax, bx) && U32.is_eq(az, bz) && U32.is_eq(an, bn) && U32.is_eq(am, bm) && U32.is_eq(ah, bh))

def Land.within(+w: Want, +px: U32, +pz: U32) -> Bool:
  Want{x, z, n, m, _} = w
  (U32.is_lt((px - x : U32), n) && U32.is_lt((pz - z : U32), m))

def Land.in_slot(+s: Slot, +px: U32, +pz: U32) -> Bool:
  Slot{f, x, z, _, _} = s
  (f && U32.is_eq(x, px) && U32.is_eq(z, pz))

def Land.hill_of(+s: Slot) -> U32:
  Slot{_, _, _, h, _} = s
  h

def Land.has(xs: List<&2, Slot>, +px: U32, +pz: U32, +hill: U32) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case +h <> t:
      ((Land.in_slot(h, px, pz) && U32.is_eq(Land.hill_of(h), hill)) || Land.has(t, px, pz, hill))

# A square, and how far its middle is from where the camera looks (squared, in meters).
type Found is Data:
  Found{px: U32, pz: U32, far: F32}

def Land.gap(+a: U32, +b: U32) -> F32:
  U32.to_f32((U32.max(a, b) - U32.min(a, b) : U32))

def Land.found(+px: U32, +pz: U32, +u: U32, +v: U32) -> Found:
  +x = Land.gap((Pa.first(px) + Pa.side() / 2 : U32), u)
  +z = Land.gap((Pa.first(pz) + Pa.side() / 2 : U32), v)
  Found{px, pz, (x * x + z * z : F32)}

def Land.far(+f: Found) -> F32:
  Found{_, _, d} = f
  d

def Land.nearer(+a: Found, b: Maybe<&2, Found>) -> Maybe<&2, Found>:
  match b:
    case None{}:
      Some{a}
    case Some{+x}:
      Some{Bool.pick(Found, F32.is_lt(Land.far(a), Land.far(x)), a, x)}

def Land.closer(has: Bool, +f: Found, best: Maybe<&2, Found>) -> Maybe<&2, Found>:
  match has:
    case True{}:
      best
    case False{}:
      Land.nearer(f, best)

# The missing square nearest to meter (u, v): k counts down the ones it wants.
def Land.missing(n: Nat, +k: U32, +w: Want, +xs: List<&2, Slot>, +u: U32, +v: U32, best: Maybe<&2, Found>) -> Maybe<&2, Found>:
  match n:
    case 0n:
      best
    case 1n+m:
      Want{+x, +z, +nx, _, +hill} = w
      +px = (x + k % nx : U32)
      +pz = (z + k / nx : U32)
      Land.missing(m, (k + 1 : U32), w, xs, u, v, Land.closer(Land.has(xs, px, pz, hill), Land.found(px, pz, u, v), best))

def Land.calm(xs: List<&2, Slot>) -> List<&2, Slot>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      Slot{f, x, z, w, _} = h
      Slot{f, x, z, w, False{}} <> Land.calm(t)

# The place of the slot that has this square, whatever its hills; `or` without one.
def Land.old(xs: List<&2, Slot>, +k: U32, +px: U32, +pz: U32, +or: U32) -> U32:
  match xs:
    case Nil{}:
      or
    case +h <> t:
      Bool.pick(U32, Land.in_slot(h, px, pz), k, Land.old(t, (k + 1 : U32), px, pz, or))

def Land.idle(+s: Slot, +w: Want) -> Bool:
  Slot{f, x, z, _, _} = s
  Bool.not((f && Land.within(w, x, z)))

# The first slot with nothing that is wanted.
def Land.free(xs: List<&2, Slot>, +k: U32, +w: Want) -> U32:
  match xs:
    case Nil{}:
      0
    case +h <> t:
      Bool.pick(U32, Land.idle(h, w), k, Land.free(t, (k + 1 : U32), w))

def Land.put(xs: List<&2, Slot>, +k: U32, +s: Slot) -> List<&2, Slot>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      Bool.pick(Slot, U32.is_eq(k, 0), s, h) <> Land.put(t, (k - 1 : U32), s)

def Land.filled(f: Maybe<&2, Found>, +xs: List<&2, Slot>, +w: Want) -> Loaded:
  match f:
    case None{}:
      Loaded{xs, w, True{}}
    case Some{Found{+px, +pz, _}}:
      Want{_, _, _, _, hill} = w
      Loaded{Land.put(xs, Land.old(xs, 0, px, pz, Land.free(xs, 0, w)), Slot{True{}, px, pz, hill, True{}}), w, False{}}

def Land.count(+w: Want) -> U32:
  Want{_, _, n, m, _} = w
  (n * m : U32)

def Land.turn(+xs: List<&2, Slot>, +w: Want, +u: U32, +v: U32) -> Loaded:
  Land.filled(Land.missing(U32.to_nat(Land.count(w)), 0, w, xs, u, v, None{}), xs, w)

def Land.turned_if(same: Bool, +l: Loaded, +w: Want, +u: U32, +v: U32) -> Loaded:
  match same:
    case True{}:
      l
    case False{}:
      Loaded{xs, _, _} = l
      Land.turn(Land.calm(xs), w, u, v)

def Land.kept(+l: Loaded, +w: Want) -> Bool:
  Loaded{_, old, settled} = l
  (settled && Land.same(old, w))

def Land.bare(+l: Loaded) -> Loaded:
  Loaded{xs, _, _} = l
  Loaded{Land.calm(xs), Land.nothing(), True{}}

# The next frame's squares, with no ground to show or with this one's.
def turned(+l: Loaded, a: Maybe<&2, Hi.Area>, +u: U32, +v: U32) -> Loaded:
  match a:
    case None{}:
      Land.bare(l)
    case Some{+x}:
      Land.turned_if(Land.kept(l, want(x)), l, want(x), u, v)

# ---------- A frame ----------

# Meters from meter `from` to meter `to`.
def Land.meters(+from: U32, +to: U32) -> F32:
  Bool.pick(F32, U32.is_ge(to, from), U32.to_f32((to - from : U32)), (0.0 - U32.to_f32((from - to : U32)) : F32))

# How far a meter is past the last strong line of the World's grid, which goes through the origin.
def Land.past_line(+u: U32) -> F32:
  +n = W.major_every()
  U32.to_f32(Bool.pick(U32, U32.is_ge(u, Hi.zero()), ((u - Hi.zero()) % n : U32), ((n - (Hi.zero() - u) % n) % n : U32)))

def Land.bit(c: Bool) -> U32:
  Bool.pick(U32, c, 1, 0)

def Land.part(c: Bool) -> F32:
  Bool.pick(F32, c, 1.0, 0.0)

def Land.points(fresh: Bool, +hill: U32, +px: U32, +pz: U32, buf: Array<F32>) -> Array<F32>:
  match fresh:
    case True{}:
      Pa.fill(hill, px, pz, points_at(), buf)
    case False{}:
      buf

def Land.slot(+s: Slot, +k: U32, +w: Want, +ou: U32, +ov: U32, +vis_at: U32, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  Slot{+f, +px, +pz, +hill, +fresh} = s
  (buf, vis) = acc
  +u = Pa.first(px)
  +v = Pa.first(pz)
  (Land.points(fresh, hill, px, pz, B.one(Land.part(fresh), fresh_at(k),
     B.put([Land.meters(ou, u), Land.meters(ov, v), Land.past_line(u), Land.past_line(v)], slot_at(k), buf))),
   Array.set(U32, vis, (vis_at + k : U32), Land.bit((f && Land.within(w, px, pz)))))

def Land.slots(xs: List<&2, Slot>, +k: U32, +w: Want, +ou: U32, +ov: U32, +vis: U32, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  match xs:
    case Nil{}:
      acc
    case +h <> t:
      Land.slots(t, (k + 1 : U32), w, ou, ov, vis, Land.slot(h, k, w, ou, ov, vis, acc))

def Land.area(a: Maybe<&2, Hi.Area>, +ou: U32, +ov: U32, buf: Array<F32>) -> Array<F32>:
  match a:
    case None{}:
      buf
    case Some{Hi.Area{+u, +v, +side, y, height, _}}:
      B.put([Land.meters(ou, u), Land.meters(ov, v), Land.meters(ou, (u + side : U32)), Land.meters(ov, (v + side : U32)), y, height, Hi.border(side)], area_at(), buf)

# Everything a frame needs of the ground, measured from the render origin o; its `vis` cells begin
# at `vis`.
def numbers(+l: Loaded, +a: Maybe<&2, Hi.Area>, +o: Pl.Place, +vis: U32, acc: Array<F32> & Array<U32>) -> Array<F32> & Array<U32>:
  Loaded{xs, w, _} = l
  (buf, seen) = acc
  +ou = Hi.meter(Pl.cell_x(o), 0.0)
  +ov = Hi.meter(Pl.cell_z(o), 0.0)
  Land.slots(xs, 0, w, ou, ov, vis, (Land.area(a, ou, ov, buf), seen))
