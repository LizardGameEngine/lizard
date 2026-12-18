# Solids: a collider where it stands, and the questions collision asks of it.
#
# Every shape (Engine/Source/Runtime/Physics/shape.bend) is one kind of solid: a box turned any way, thickened by a
# round edge. A box has no round edge; a sphere is a box of no size and all round; a capsule is a
# line, round. So there is one distance rule, not one for each pair of shapes: the nearest point of
# the box, then the round edge taken off.
#
# What walks is an upright capsule (a character: Engine/Source/Runtime/Physics/walk.bend). Two questions:
#
#   push(s, c)             how far, on the ground, capsule c must move to leave the solid, or how far
#                          up when it is deep inside and up is the shortest way out
#   land(s, c, up, down)   where c's feet rest on the solid: its round foot let down from `up` above
#                          the feet to `down` below them, as Jolt's StickToFloor and WalkStairs do
#
# A surface can be walked on up to 45° (Godot's default, floor_max_angle); steeper is a wall.
# References: Engine/Docs/references/collision.md.
#
# Limits now:
# - The nearest point between a capsule and a turned box is found in a few rounds, from three starts:
#   exact for upright boxes, spheres and capsules; within about a millimeter for turned ones.
# - A shape that its parents skew (a turn inside an uneven scale) is taken without the skew.
# - A push is only along the ground: a low ceiling that slopes down to the head stops as a wall does.

import Base
import ../Core/vector.bend as V

type Solid is Data:
  Solid{center: V.Vector, x: V.Vector, y: V.Vector, z: V.Vector, half: V.Vector, round: F32}

# An upright capsule, by its lowest point.
type Capsule is Data:
  Capsule{foot: V.Vector, radius: F32, height: F32}

def foot(+c: Capsule) -> V.Vector:
  Capsule{p, _, _} = c
  p

def radius(+c: Capsule) -> F32:
  Capsule{_, r, _} = c
  r

def height(+c: Capsule) -> F32:
  Capsule{_, _, h} = c
  h

def with_foot(+c: Capsule, +p: V.Vector) -> Capsule:
  Capsule{_, r, h} = c
  Capsule{p, r, h}

def moved(+c: Capsule, +by: V.Vector) -> Capsule:
  with_foot(c, V.add(foot(c), by))

def at_height(+c: Capsule, +y: F32) -> Capsule:
  +p = foot(c)
  with_foot(c, V.Vector{V.x(p), y, V.z(p)})

# cos 45°: how upright a surface's normal is when it can still be walked on (Godot's default; Jolt's is 50°).
def steepest() -> F32: 0.70710677

# Closer than this is touching, not inside: what F32 meters leave after a push.
def touch() -> F32: 0.001

def Solid.pick(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

def center(+s: Solid) -> V.Vector:
  Solid{c, _, _, _, _, _} = s
  c

def round(+s: Solid) -> F32:
  Solid{_, _, _, _, _, r} = s
  r

# The solid seen from a point `by` before its own.
def carried(+s: Solid, +by: V.Vector) -> Solid:
  Solid{c, x, y, z, h, r} = s
  Solid{V.add(c, by), x, y, z, h, r}

# No point of the solid is farther than this from its center.
def reach(+s: Solid) -> F32:
  Solid{_, _, _, _, +h, r} = s
  (F32.sqrt(V.dot(h, h)) + r : F32)

# ---------- Distance ----------

def Solid.inside(+s: Solid, +p: V.Vector) -> V.Vector:
  Solid{c, x, y, z, _, _} = s
  +d = V.sub(p, c)
  V.Vector{V.dot(d, x), V.dot(d, y), V.dot(d, z)}

def outside(+s: Solid, +q: V.Vector) -> V.Vector:
  Solid{c, x, y, z, _, _} = s
  V.add(c, V.add(V.scale(x, V.x(q)), V.add(V.scale(y, V.y(q)), V.scale(z, V.z(q)))))

def Solid.clamp(+x: F32, +h: F32) -> F32:
  F32.clamp(x, (0.0 - h : F32), h)

# The point of the box (the round edge left out) nearest to p.
def nearest(+s: Solid, +p: V.Vector) -> V.Vector:
  Solid{_, _, _, _, +h, _} = s
  +q = Solid.inside(s, p)
  outside(s, V.Vector{Solid.clamp(V.x(q), V.x(h)), Solid.clamp(V.y(q), V.y(h)), Solid.clamp(V.z(q), V.z(h))})

# The point of the capsule's middle line nearest to height y.
def Solid.line(+c: Capsule, +y: F32) -> V.Vector:
  Capsule{+p, +r, +h} = c
  +lo = (V.y(p) + r : F32)
  V.Vector{V.x(p), F32.clamp(y, lo, F32.max(lo, (V.y(p) + h - r : F32))), V.z(p)}

# Two points as near as they get: one of the solid's box, one of the capsule's middle line.
type Near is Data:
  Near{solid: V.Vector, line: V.Vector, gap: F32}

def Solid.gap(+a: Near) -> F32:
  Near{_, _, g} = a
  g

# From a height of the line to the box, from there back to the line, and again: two convex shapes
# have their nearest points where this stops moving.
def Solid.pair_from(n: Nat, +s: Solid, +c: Capsule, +y: F32) -> Near:
  match n:
    case 0n:
      +p = Solid.line(c, y)
      +b = nearest(s, p)
      Near{b, p, V.dist(b, p)}
    case 1n+k:
      Solid.pair_from(k, s, c, V.y(nearest(s, Solid.line(c, y))))

def Solid.nearer(closer: Bool, +a: Near, +b: Near) -> Near:
  match closer:
    case True{}:
      a
    case False{}:
      b

def Solid.least(+a: Near, +b: Near) -> Near:
  Solid.nearer(F32.is_le(Solid.gap(a), Solid.gap(b)), a, b)

# Level with the solid first, which is already right for an upright one; then from each end of the
# line, where a leaning one is nearest.
def pair(+s: Solid, +c: Capsule) -> Near:
  +low = V.y(foot(c))
  Solid.least(Solid.pair_from(3n, s, c, V.y(center(s))),
    Solid.least(Solid.pair_from(3n, s, c, low), Solid.pair_from(3n, s, c, (low + height(c) : F32))))

# ---------- Out of reach ----------

# Is an upright line through (x, z), however long, more than `far` from the solid's box? It is measured
# on the ground, to the upright box around it, so it never says so of a solid that is nearer. Most of
# who is near in a crowd is out of reach, and this says it without looking for the nearest point.
def Solid.off(+s: Solid, +x: F32, +z: F32, +far: F32) -> Bool:
  Solid{+c, +a, +b, +d, +h, _} = s
  +i = F32.max((F32.abs((x - V.x(c) : F32)) - (F32.abs(V.x(a)) * V.x(h) + F32.abs(V.x(b)) * V.y(h) + F32.abs(V.x(d)) * V.z(h)) : F32), 0.0)
  +k = F32.max((F32.abs((z - V.z(c) : F32)) - (F32.abs(V.z(a)) * V.x(h) + F32.abs(V.z(b)) * V.y(h) + F32.abs(V.z(d)) * V.z(h)) : F32), 0.0)
  F32.is_gt((i * i + k * k : F32), (far * far : F32))

# ---------- Out of it ----------

type Push is Data:
  Push.None{}
  Push.Aside{by: V.Vector}     # along the ground
  Push.Up{by: F32}         # deep inside, and up is the shortest way
  Push.Head{}              # it is above the head: no way along the ground

# One way out of a box the capsule's line runs through: along one of its axes, on one side.
type Way is Data:
  Way{dir: V.Vector, far: F32}

def Solid.far(+w: Way) -> F32:
  Way{_, d} = w
  d

def Solid.way_if(closer: Bool, +a: Way, +b: Way) -> Way:
  match closer:
    case True{}:
      a
    case False{}:
      b

def Solid.shorter(+a: Way, +b: Way) -> Way:
  Solid.way_if(F32.is_le(Solid.far(a), Solid.far(b)), a, b)

# Down is no way out: what holds the character is below it.
def Solid.down_is_far(+w: Way) -> Way:
  Way{+d, +f} = w
  Way{d, Solid.pick(F32.is_lt(V.y(d), (0.0 - 0.1 : F32)), 1.0e20, f)}

# Both ways along one axis: the half of the box, of the capsule's line and its radius, less how far
# the line's middle already is along it.
def Solid.ways(+axis: V.Vector, +half: F32, +at: F32, +line: F32, +r: F32) -> Way:
  +room = (half + F32.abs(V.y(axis)) * line + r : F32)
  Solid.shorter(Solid.down_is_far(Way{axis, (room - at : F32)}), Solid.down_is_far(Way{V.scale(axis, (0.0 - 1.0 : F32)), (room + at : F32)}))

def Solid.flat(+d: V.Vector) -> F32:
  F32.sqrt((V.x(d) * V.x(d) + V.z(d) * V.z(d) : F32))

def Solid.way_out_up(up: Bool, +d: V.Vector, +far: F32) -> Push:
  match up:
    case True{}:
      Push.Up{(far / V.y(d) : F32)}
    case False{}:
      +k = (far / F32.max(V.dot(V.Vector{V.x(d), 0.0, V.z(d)}, d), 0.01) : F32)
      Push.Aside{V.Vector{(V.x(d) * k : F32), 0.0, (V.z(d) * k : F32)}}

def Solid.way_out(+w: Way) -> Push:
  Way{+d, +far} = w
  Solid.way_out_up(F32.is_ge(V.y(d), steepest()), d, far)

def Solid.deep(+s: Solid, +c: Capsule) -> Push:
  Solid{_, +x, +y, +z, +h, +e} = s
  +r = (radius(c) + e : F32)
  +line = F32.max((height(c) / 2.0 - radius(c) : F32), 0.0)
  +at = Solid.inside(s, V.add(foot(c), V.Vector{0.0, (height(c) / 2.0 : F32), 0.0}))
  Solid.way_out(Solid.shorter(Solid.ways(y, V.y(h), V.y(at), line, r),
    Solid.shorter(Solid.ways(x, V.x(h), V.x(at), line, r), Solid.ways(z, V.z(h), V.z(at), line, r))))

# Beside it: along the ground, as far as leaves the two exactly touching.
def Solid.beside(+n: V.Vector, +r: F32) -> Push:
  +h = Solid.flat(n)
  +k = ((F32.sqrt(F32.max((r * r - V.y(n) * V.y(n) : F32), 0.0)) - h) / h : F32)
  Push.Aside{V.Vector{(V.x(n) * k : F32), 0.0, (V.z(n) * k : F32)}}

# n goes from the solid to the capsule. What is under the feet is a floor, not a wall.
def Solid.by_side(under: Bool, over: Bool, +n: V.Vector, +gap: F32, +r: F32) -> Push:
  match under over:
    case True{} _:
      Push.None{}
    case False{} True{}:
      Push.Head{}
    case False{} False{}:
      Solid.beside(n, r)

def Solid.push_at(apart: Bool, through: Bool, +s: Solid, +c: Capsule, +n: V.Vector, +gap: F32, +r: F32) -> Push:
  match apart through:
    case True{} _:
      Push.None{}
    case False{} True{}:
      Solid.deep(s, c)
    case False{} False{}:
      Solid.by_side(F32.is_ge(V.y(n), (gap * steepest() : F32)), F32.is_le(V.y(n), (0.0 - gap * 0.99 : F32)), n, gap, r)

def Solid.push_near(+m: Near, +s: Solid, +c: Capsule) -> Push:
  Near{+b, +p, +gap} = m
  +r = (radius(c) + round(s) : F32)
  Solid.push_at(F32.is_gt(gap, (r - touch() : F32)), F32.is_lt(gap, touch()), s, c, V.sub(p, b), gap, r)

def Solid.push_if(off: Bool, +s: Solid, +c: Capsule) -> Push:
  match off:
    case True{}:
      Push.None{}
    case False{}:
      Solid.push_near(pair(s, c), s, c)

def push(+s: Solid, +c: Capsule) -> Push:
  +p = foot(c)
  Solid.push_if(Solid.off(s, V.x(p), V.z(p), (radius(c) + round(s) : F32)), s, c)

# ---------- Its floor ----------

# How upright a box's face is at a point of it: its axis, out of the box, when the point is on that
# face, and nothing when it is not.
def Solid.face_up(+axis: V.Vector, +q: F32, +h: F32) -> F32:
  Solid.pick(F32.is_ge(q, (h - touch() : F32)), V.y(axis),
    Solid.pick(F32.is_le(q, (touch() - h : F32)), (0.0 - V.y(axis) : F32), 0.0))

# The most level of the faces the point b of the box is on: two of them on an edge, three on a corner.
def Solid.level(+s: Solid, +b: V.Vector) -> F32:
  Solid{_, +x, +y, +z, +h, _} = s
  +q = Solid.inside(s, b)
  F32.max(Solid.face_up(x, V.x(q), V.x(h)), F32.max(Solid.face_up(y, V.y(q), V.y(h)), Solid.face_up(z, V.z(q), V.z(h))))

# The foot rests with its center at p, on the solid's point b. A round surface is as steep as it is
# there. A box is as steep as its face, and on an edge as its most level one: the edge of a stair is
# not a slope (Jolt looks past the edge for the same reason: mWalkStairsStepForwardTest).
def Solid.walkable(+s: Solid, +p: V.Vector, +b: V.Vector) -> Bool:
  +n = V.sub(p, b)
  Bool.pick(Bool, F32.is_gt(round(s), 0.0), F32.is_ge(V.y(n), (V.dist(p, b) * steepest() : F32)), F32.is_ge(Solid.level(s, b), steepest()))

type Fall is Data:
  Fall{solid: Solid, x: F32, z: F32, r: F32, highest: F32, lowest: F32}

# Where the foot is on its way down: its center's height, or where it ended.
type Drop is Data:
  Drop.At{y: F32}
  Drop.On{feet: F32}
  Drop.Missed{}

def Solid.drop_to(touches: Bool, rests: Bool, over: Bool, +y: F32, +next: F32, +r: F32) -> Drop:
  match touches rests over:
    case True{} True{} _:
      Drop.On{(y - r : F32)}
    case True{} False{} _:
      Drop.Missed{}
    case False{} _ True{}:
      Drop.Missed{}
    case False{} _ False{}:
      Drop.At{next}

# The round foot comes down by its gap each time, so it can never pass through the solid. A foot
# that starts inside is not over it: that is a wall.
def Solid.lower(+f: Fall, +y: F32) -> Drop:
  Fall{+s, +x, +z, +r, +highest, +lowest} = f
  +p = {V.Vector{x, y, z} : V.Vector}
  +b = nearest(s, p)
  +d = V.dist(p, b)
  +gap = (d - r - round(s) : F32)
  +level = (V.y(b) + (y - V.y(b)) * round(s) / F32.max(d, 0.000001) : F32)
  Solid.drop_to(F32.is_le(gap, (touch() / 2.0 : F32)),
    (F32.is_ge(gap, (0.0 - touch() : F32)) && Solid.walkable(s, p, b) && F32.is_le(level, (highest + touch() : F32))),
    F32.is_le(y, lowest), y, F32.max((y - gap : F32), lowest), r)

def Solid.falling(n: Nat, +f: Fall, at: Drop) -> Maybe<&2, F32>:
  match n at:
    case _ Drop.On{feet}:
      Some{feet}
    case _ Drop.Missed{}:
      None{}
    case 0n Drop.At{_}:
      None{}
    case 1n+k Drop.At{+y}:
      Solid.falling(k, f, Solid.lower(f, y))

def Solid.land_if(off: Bool, +s: Solid, +p: V.Vector, +r: F32, +up: F32, +down: F32) -> Maybe<&2, F32>:
  match off:
    case True{}:
      None{}
    case False{}:
      Solid.falling(32n, Fall{s, V.x(p), V.z(p), r, (V.y(p) + up : F32), (V.y(p) + r - down : F32)}, Drop.At{(V.y(p) + r + up : F32)})

# Where the capsule's feet rest on the solid, from `up` above them to `down` below; none when the
# solid is not under them there, is too steep, or is higher than `up`.
def land(+s: Solid, +c: Capsule, +up: F32, +down: F32) -> Maybe<&2, F32>:
  +p = foot(c)
  +r = radius(c)
  Solid.land_if(Solid.off(s, V.x(p), V.z(p), (r + round(s) + touch() : F32)), s, p, r, up, down)
