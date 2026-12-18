# The scene's colliders as solids, and a character held by them.
#
#   bodies(s)                          every Collider of the scene, where it stands now
#   of_thing(s, t)                     one thing's, or none
#   scenery(s)                         the same without the characters' own: what stops the camera
#   around(bs, s, me, ...)             those near a point, without the ones `me` is or carries
#   crowd(s)                           every Collider again, in a grid (grid.bend) for many to ask
#   among(g, s, me, ...)               those that touch a box, asked of the grid
#   held(s, bs, g, before, after, ...) the thing `after` its move, where the solids and the ground leave it
#
# Every thing with a Collider (engine/scene/part.bend) is solid, characters too. A character walks as
# an upright capsule: its own Collider's, or, when it has none, the one a new Collider would give it
# (the room its skeleton takes standing: engine/anim/figure.bend's room), as Unreal's Character
# always has its capsule. It never meets its own Collider, nor those of the things it carries.
#
# Places are in cells (engine/scene/place.bend); solids are in meters around the character, so far
# from the World's origin nothing is coarser. Solids out of its reach this tick are left out first.
#
# Limits now:
# - The grid is made again on every tick, also for what never moves.
# - A collider that is a box or a sphere on a character walks as the capsule that holds its width
#   and its height.
# - A child character walks on the World's ground, whatever its parent is.

import Base
import ../core/vec.bend as V
import ../core/transform.bend as Tr
import ../scene/scene.bend as S
import ../scene/id.bend as Id
import ../scene/place.bend as Pl
import ../scene/spatial.bend as Sp
import ../scene/hierarchy.bend as H
import ../scene/pick.bend as Pick
import ../scene/part.bend as Part
import ../terrain/height.bend as Hi
import ./shape.bend as Sh
import ./solid.bend as So
import ./walk.bend as W
import ./grid.bend as G

# A solid measured from a Place: its thing's own. `free`: its thing hangs from no other, so nobody
# carries it.
type Body is Data:
  Body{id: Id.Id, free: Bool, at: Pl.Place, solid: So.Solid}

def Body.length(+v: V.V3) -> F32:
  F32.sqrt(V.dot(v, v))

# The shape with its thing's turn and scale. A round edge has one size in every direction, so it
# takes the largest scale, as Unity's sphere collider does; a capsule's takes the larger of X and Z.
def Body.shaped(sh: Sh.Shape, +c: V.V3, +x: V.V3, +y: V.V3, +z: V.V3, +sx: F32, +sy: F32, +sz: F32) -> So.Solid:
  match sh:
    case Sh.Shape.Box{+v}:
      So.Solid{c, x, y, z, V.V3{(V.x(v) * sx / 2.0 : F32), (V.y(v) * sy / 2.0 : F32), (V.z(v) * sz / 2.0 : F32)}, 0.0}
    case Sh.Shape.Sphere{r}:
      So.Solid{c, x, y, z, V.V3{0.0, 0.0, 0.0}, (r * F32.max(sx, F32.max(sy, sz)) : F32)}
    case Sh.Shape.Capsule{r, h}:
      +round = (r * F32.max(sx, sz) : F32)
      So.Solid{c, x, y, z, V.V3{0.0, F32.max((h * sy / 2.0 - round : F32), 0.0), 0.0}, round}

def Body.axes(+b: V.M4, +center: V.V3, +sh: Sh.Shape) -> So.Solid:
  +x = Sp.vector(b, V.V3{1.0, 0.0, 0.0})
  +y = Sp.vector(b, V.V3{0.0, 1.0, 0.0})
  +z = Sp.vector(b, V.V3{0.0, 0.0, 1.0})
  Body.shaped(sh, Sp.vector(b, center), V.norm(x), V.norm(y), V.norm(z), Body.length(x), Body.length(y), Body.length(z))

def Body.posed(+t: S.Thing, +p: Sp.Pose, +center: V.V3, +sh: Sh.Shape) -> Body:
  Body{S.id(t), Id.is_none(S.parent(t)), Sp.position(p), Body.axes(Sp.basis(p), center, sh)}

def Body.of_parts(ps: List<&2, Part.Part>, +s: S.Scene, +t: S.Thing) -> Maybe<&2, Body>:
  match ps:
    case Nil{}:
      None{}
    case Con{Part.Part.Collider{c, sh}, _}:
      Some{Body.posed(t, H.world(s, t), c, sh)}
    case Con{_, rest}:
      Body.of_parts(rest, s, t)

def of_thing(+s: S.Scene, +t: S.Thing) -> Maybe<&2, Body>:
  Body.of_parts(S.parts(t), s, t)

def Body.keep(b: Maybe<&2, Body>, rest: List<&2, Body>) -> List<&2, Body>:
  match b:
    case Some{x}:
      x <> rest
    case None{}:
      rest

# A disabled thing, or one under a disabled thing, is not there.
def Body.if_enabled(b: Maybe<&2, Body>, +s: S.Scene, +t: S.Thing) -> Maybe<&2, Body>:
  match b:
    case None{}:
      None{}
    case Some{x}:
      Bool.pick(Maybe<&2, Body>, H.enabled(s, t), Some{x}, None{})

def Body.all(xs: List<&2, S.Thing>, +s: S.Scene) -> List<&2, Body>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Body.keep(Body.if_enabled(of_thing(s, h), s, h), Body.all(t, s))

def bodies(+s: S.Scene) -> List<&2, Body>:
  Body.all(S.things(s), s)

def Body.unless(c: Bool, +h: S.Thing, rest: List<&2, S.Thing>) -> List<&2, S.Thing>:
  match c:
    case True{}:
      rest
    case False{}:
      h <> rest

def Body.no_characters(xs: List<&2, S.Thing>) -> List<&2, S.Thing>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Body.unless(S.is_rigged(h), h, Body.no_characters(t))

def scenery(+s: S.Scene) -> List<&2, Body>:
  Body.all(Body.no_characters(S.things(s)), s)

# ---------- Around a character ----------

def Body.solid_if(other: Bool, +b: So.Solid, rest: List<&2, So.Solid>) -> List<&2, So.Solid>:
  match other:
    case True{}:
      b <> rest
    case False{}:
      rest

# Is the body `me` or something it carries? That costs a look through the scene, so it is asked only
# of what hangs from something, and only when it is near.
def Body.mine(free: Bool, +s: S.Scene, +me: Id.Id, +i: Id.Id) -> Bool:
  match free:
    case True{}:
      Id.same(me, i)
    case False{}:
      S.includes_ancestor(s, me, i)

def Body.near_if(near: Bool, +s: S.Scene, +me: Id.Id, +i: Id.Id, +free: Bool, +b: So.Solid, +by: V.V3, rest: List<&2, So.Solid>) -> List<&2, So.Solid>:
  match near:
    case True{}:
      Body.solid_if(Bool.not(Body.mine(free, s, me, i)), So.carried(b, by), rest)
    case False{}:
      rest

# Could the solid, carried `by`, touch something within `far` of `middle`?
def Body.close(+b: So.Solid, +by: V.V3, +middle: V.V3, +far: F32) -> Bool:
  F32.is_le(V.dist(V.add(So.center(b), by), middle), (So.reach(b) + far : F32))

def Body.near(bs: List<&2, Body>, +s: S.Scene, +me: Id.Id, +origin: Pl.Place, +middle: V.V3, +far: F32) -> List<&2, So.Solid>:
  match bs:
    case Nil{}:
      []
    case Con{Body{+i, +free, +at, +b}, t}:
      +by = Pl.delta(origin, at)
      Body.near_if(Body.close(b, by, middle, far), s, me, i, free, b, by, Body.near(t, s, me, origin, middle, far))

# The solids measured from `origin` that could touch something within `far` of `middle`, of a list
# asked once in a frame (the camera's).
def around(+bs: List<&2, Body>, +s: S.Scene, +me: Id.Id, +origin: Pl.Place, +middle: V.V3, +far: F32) -> List<&2, So.Solid>:
  Body.near(bs, s, me, origin, middle, far)

# ---------- Among many ----------

# Half of the upright box around a solid, along the World's X, Y and Z.
def Body.box(+so: So.Solid) -> V.V3:
  So.Solid{_, +x, +y, +z, +h, +r} = so
  V.V3{
    (F32.abs(V.x(x)) * V.x(h) + F32.abs(V.x(y)) * V.y(h) + F32.abs(V.x(z)) * V.z(h) + r : F32),
    (F32.abs(V.y(x)) * V.x(h) + F32.abs(V.y(y)) * V.y(h) + F32.abs(V.y(z)) * V.z(h) + r : F32),
    (F32.abs(V.z(x)) * V.x(h) + F32.abs(V.z(y)) * V.y(h) + F32.abs(V.z(z)) * V.z(h) + r : F32)}

def Body.item(+b: Body, +n: U32) -> G.Item<Body>:
  Body{_, _, at, +so} = b
  +box = Body.box(so)
  G.Item{n, Pl.move(at, So.center(so)), F32.max(V.x(box), V.z(box)), b}

# Does a solid, carried `by`, touch the box around `middle` that goes `half` to each side of it?
def Body.touches(+so: So.Solid, +by: V.V3, +middle: V.V3, +half: V.V3) -> Bool:
  +d = V.sub(V.add(So.center(so), by), middle)
  +box = Body.box(so)
  (F32.is_le(F32.abs(V.x(d)), (V.x(box) + V.x(half) : F32)) && F32.is_le(F32.abs(V.z(d)), (V.z(box) + V.z(half) : F32)) && F32.is_le(F32.abs(V.y(d)), (V.y(box) + V.y(half) : F32)))

def Body.items(bs: List<&2, Body>, +n: U32) -> List<&2, G.Item<Body>>:
  match bs:
    case Nil{}:
      []
    case h <> t:
      Body.item(h, n) <> Body.items(t, (n + 1 : U32))

# Every Collider of the scene, for everyone who walks in it this tick.
def crowd(+s: S.Scene) -> G.Grid<Body>:
  G.of(Body, Body.items(bodies(s), 0))

# A solid that is near, and its number in the scene.
type Met is Data:
  Met{n: U32, solid: So.Solid}

def Body.earlier(a: Met, b: Met) -> Bool:
  Met{m, _} = a
  Met{n, _} = b
  U32.is_le(m, n)

def Body.solids(ms: List<&2, Met>) -> List<&2, So.Solid>:
  match ms:
    case Nil{}:
      []
    case Con{Met{_, b}, t}:
      b <> Body.solids(t)

def Body.met_if(other: Bool, +n: U32, +b: So.Solid, rest: List<&2, Met>) -> List<&2, Met>:
  match other:
    case True{}:
      Met{n, b} <> rest
    case False{}:
      rest

def Body.met(near: Bool, +s: S.Scene, +me: Id.Id, +i: Id.Id, +free: Bool, +n: U32, +b: So.Solid, +by: V.V3, rest: List<&2, Met>) -> List<&2, Met>:
  match near:
    case True{}:
      Body.met_if(Bool.not(Body.mine(free, s, me, i)), n, So.carried(b, by), rest)
    case False{}:
      rest

def Body.meet(xs: List<&2, G.Item<Body>>, +s: S.Scene, +me: Id.Id, +origin: Pl.Place, +middle: V.V3, +half: V.V3) -> List<&2, Met>:
  match xs:
    case Nil{}:
      []
    case Con{G.Item{+n, _, _, Body{+i, +free, +at, +b}}, t}:
      +by = Pl.delta(origin, at)
      Body.met(Body.touches(b, by, middle, half), s, me, i, free, n, b, by, Body.meet(t, s, me, origin, middle, half))

# The solids measured from `origin` that touch the box around `middle` that goes `half` to each side,
# without `me` and what it carries. They push one after the other, so they keep the scene's order
# and a move ends where it would with the whole list.
def among(+g: G.Grid<Body>, +s: S.Scene, +me: Id.Id, +origin: Pl.Place, +middle: V.V3, +half: V.V3) -> List<&2, So.Solid>:
  Body.solids(List.sort(~Met, ~Body.earlier, Body.meet(G.near(Body, g, Pl.move(origin, middle), F32.max(V.x(half), V.z(half))), s, me, origin, middle, half)))

# ---------- The capsule a character walks as ----------

def Body.capsule(sh: Sh.Shape) -> Sh.Shape:
  match sh:
    case Sh.Shape.Box{+v}:
      Sh.capsule((F32.max(V.x(v), V.z(v)) / 2.0 : F32), V.y(v))
    case Sh.Shape.Sphere{+r}:
      Sh.capsule(r, (r * 2.0 : F32))
    case other:
      other

def Body.walker_parts(ps: List<&2, Part.Part>, +t: S.Thing, +p: Sp.Pose) -> Body:
  match ps:
    case Nil{}:
      +room = Pick.room(t)
      Body.posed(t, p, Sh.middle(room), Sh.fit(2, room))
    case Con{Part.Part.Collider{c, sh}, _}:
      Body.posed(t, p, c, Body.capsule(sh))
    case Con{_, rest}:
      Body.walker_parts(rest, t, p)

# Its solid as an upright capsule whose thing stands at `feet`.
def Body.upright(so: So.Solid, +feet: V.V3) -> So.Capsule:
  So.Solid{c, _, _, _, +h, +r} = so
  +half = (V.y(h) + r : F32)
  So.Capsule{V.add(feet, V.sub(c, V.V3{0.0, half, 0.0})), r, (half * 2.0 : F32)}

def Body.walker(b: Body, +feet: V.V3) -> So.Capsule:
  Body{_, _, _, so} = b
  Body.upright(so, feet)

# ---------- Held ----------

# Where a move ended: the thing, how fast it went along the ground, and how fast it falls.
type Held is Data:
  Held{thing: S.Thing, speed: F32, fall: F32}

def Body.placed(same: Bool, +s: S.Scene, +after: S.Thing, +p: Pl.Place) -> S.Thing:
  match same:
    case True{}:
      after
    case False{}:
      H.with_position(s, after, p)

def Body.ended(+s: S.Scene, +after: S.Thing, +from: Pl.Place, +by: V.V3, +went: V.V3, +m: W.Stand, +dt: F32) -> Held:
  Held{Body.placed(F32.is_le(V.dist(by, went), 0.00001), s, after, Pl.move(from, went)),
    (F32.sqrt((V.x(went) * V.x(went) + V.z(went) * V.z(went) : F32)) / dt : F32), W.fall(m)}

def Body.walked(+s: S.Scene, +bs: G.Grid<Body>, +g: Hi.Ground, +after: S.Thing, +from: Pl.Place, +origin: Pl.Place, +by: V.V3, +c: So.Capsule, +fall: F32, +rate: F32, +dt: F32) -> Held:
  +middle = V.add(So.foot(c), V.V3{0.0, (So.height(c) / 2.0 : F32), 0.0})
  +spare = (W.step() + W.stick() + V.dist(by, V.V3{0.0, 0.0, 0.0}) : F32)
  +aside = (So.radius(c) + spare : F32)
  +m = W.walk(among(bs, s, S.id(after), origin, middle, V.V3{aside, (So.height(c) / 2.0 + spare + fall * dt : F32), aside}), Hi.Under{g, origin}, W.Stand{c, fall}, by, rate, dt)
  Body.ended(s, after, from, by, V.sub(So.foot(W.capsule(m)), So.foot(c)), m, dt)

# The point of the ground under a place: the solids are measured from it, so y is the height.
def Body.under(+p: Pl.Place) -> Pl.Place:
  +l = Pl.local(p)
  Pl.Place{Pl.cell_x(p), Pl.cell_z(p), V.V3{V.x(l), 0.0, V.z(l)}}

# The character that stood as `before` and moved to `after` along the ground in `dt` seconds, where
# the solids and the ground leave it. `fall` is how fast it was falling and `rate` how fast it
# walks, both in m/s.
def held(+s: S.Scene, +bs: G.Grid<Body>, +g: Hi.Ground, +before: S.Thing, +after: S.Thing, +fall: F32, +rate: F32, +dt: F32) -> Held:
  +here = H.world(s, before)
  +there = H.world(s, after)
  +from = Sp.position(here)
  +d = Pl.delta(from, Sp.position(there))
  Body.walked(s, bs, g, after, from, Body.under(from), V.V3{V.x(d), 0.0, V.z(d)},
    Body.walker(Body.walker_parts(S.parts(after), after, there), V.V3{0.0, V.y(Pl.local(from)), 0.0}), fall, rate, dt)
