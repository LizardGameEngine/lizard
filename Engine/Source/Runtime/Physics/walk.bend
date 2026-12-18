# Walking against solids: where a character is after it tries to move.
#
# The character is an upright capsule, moved by rule and not by forces (Unity's
# CharacterController, Unreal's CharacterMovement, Jolt's CharacterVirtual): nothing pushes it,
# and the same step on the same solids always ends at the same place, which a server can run again.
# One tick, in order (walk):
#
#   1. It goes where it wants, along the ground.
#   2. Every solid it is now inside pushes it out the shortest way along the ground. What is left of
#      the move is the slide. Solids it can step on do not push.
#   3. It finds its floor: the highest place its feet can rest on, up to a step above them. With no
#      headroom there, it stays where it was.
#   4. Its feet go to that floor, no faster than it walks, so a step is climbed and not jumped, and
#      the camera, which follows the feet, climbs with it and never jolts. With no floor within
#      reach it falls.
#
# The ground (Engine/Source/Runtime/Landscape/height.bend: the World's plane y = 0, or the hills of a Landscape) holds
# everything up. It has no steps, so feet on it are always at its height, going up and going down.
# Where it is steeper than a solid that can be stood on (solid.bend's steepest, 45 degrees) it is not
# climbed: the part of the move that goes up is taken away and the rest goes along the slope, as
# Jolt's CancelVelocityTowardsSteepSlopes does. Going down is free.
#
# The numbers are the ones other engines ship with (Engine/Docs/references/collision.md).
#
# Limits now:
# - Uphill and downhill the speed along the plane is the same.
# - Nobody slides down: on ground too steep to climb a character stands still if it is asked nothing.
# - A character faster than its own radius in one tick could pass a thin wall: at the walk's
#   1.3 m/s a tick is 2 cm. Riding and running need the way tested, not only its end.
# - Solids do not move the character: one that moves under its feet leaves it behind.
# - The character pushes nothing.

import Base
import ../Core/vector.bend as V
import ../Landscape/height.bend as Hi
import ./solid.bend as So

def step() -> F32: 0.4        # m, the highest step climbed (Jolt's mWalkStairsStepUp, Unity's 0.1 to 0.4)
def stick() -> F32: 0.5       # m, how far down feet on the floor look for it (Jolt's mStickToFloorStepDown)
def rounds() -> Nat: 5n       # times the solids push in one tick (Jolt's mMaxCollisionIterations)
def gravity() -> F32: 9.81    # m/s²

# How a character stands: its capsule, and how fast it is falling, in m/s (0 on a floor).
type Stand is Data:
  Stand{capsule: So.Capsule, fall: F32}

def capsule(+m: Stand) -> So.Capsule:
  Stand{c, _} = m
  c

def fall(+m: Stand) -> F32:
  Stand{_, f} = m
  f

def Walk.pick(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

def Walk.choose(c: Bool, +a: So.Capsule, +b: So.Capsule) -> So.Capsule:
  match c:
    case True{}:
      a
    case False{}:
      b

# ---------- Pushed out ----------

type Slid is Data:
  Slid{capsule: So.Capsule, pushed: Bool}

def Walk.slid(+x: Slid) -> So.Capsule:
  Slid{c, _} = x
  c

def Walk.out_of(p: So.Push, +x: Slid) -> Slid:
  match p:
    case So.Push.Aside{by}:
      Slid{So.moved(Walk.slid(x), by), True{}}
    case _:
      x

# Each solid pushes once, one after the other.
def Walk.round(ss: List<&2, So.Solid>, +x: Slid) -> Slid:
  match ss:
    case Nil{}:
      x
    case Con{+h, t}:
      Walk.round(t, Walk.out_of(So.push(h, Walk.slid(x)), x))

# Again while something pushed.
def Walk.slide(n: Nat, +ss: List<&2, So.Solid>, x: Slid) -> Slid:
  match n x:
    case 1n+k Slid{c, True{}}:
      Walk.slide(k, ss, Walk.round(ss, Slid{c, False{}}))
    case _ other:
      other

def Walk.pushes(p: So.Push) -> Bool:
  match p:
    case So.Push.Aside{_}:
      True{}
    case _:
      False{}

def Walk.free(ss: List<&2, So.Solid>, +c: So.Capsule) -> Bool:
  match ss:
    case Nil{}:
      True{}
    case Con{+h, t}:
      (Bool.not(Walk.pushes(So.push(h, c))) && Walk.free(t, c))

def Walk.calm(x: Slid, +from: So.Capsule, +far: F32) -> Bool:
  match x:
    case Slid{_, True{}}:
      False{}
    case Slid{+c, False{}}:
      F32.is_le(V.dist(So.foot(c), So.foot(from)), (far + So.touch() : F32))

# Still pushed after every round, or carried farther than the `far` it tried to go: it is wedged, or
# one solid pushed it through another. A slide is what is left of a move, never more than it. Then it
# stays where it was, unless it was inside a solid there already.
def Walk.settled(+x: Slid, +ss: List<&2, So.Solid>, +from: So.Capsule, +far: F32) -> So.Capsule:
  Walk.choose((Walk.calm(x, from, far) || Bool.not(Walk.free(ss, from))), Walk.slid(x), from)

# ---------- Its floor ----------

def Walk.higher(a: Maybe<&2, F32>, b: Maybe<&2, F32>) -> Maybe<&2, F32>:
  match a b:
    case Some{+x} Some{+y}:
      Some{F32.max(x, y)}
    case Some{x} None{}:
      Some{x}
    case None{} other:
      other

# How high the ground is under the feet.
def Walk.earth(+g: Hi.Under, +c: So.Capsule) -> F32:
  Hi.under(g, V.x(So.foot(c)), V.z(So.foot(c)))

def Walk.ground(near: Bool, +y: F32) -> Maybe<&2, F32>:
  match near:
    case True{}:
      Some{y}
    case False{}:
      None{}

def Walk.floor_go(ss: List<&2, So.Solid>, +c: So.Capsule, +up: F32, +down: F32, best: Maybe<&2, F32>) -> Maybe<&2, F32>:
  match ss:
    case Nil{}:
      best
    case Con{+h, t}:
      Walk.floor_go(t, c, up, down, Walk.higher(best, So.land(h, c, up, down)))

def floor(+ss: List<&2, So.Solid>, +g: Hi.Under, +c: So.Capsule, +up: F32, +down: F32) -> Maybe<&2, F32>:
  +y = Walk.earth(g, c)
  Walk.floor_go(ss, c, up, down, Walk.ground(F32.is_le((V.y(So.foot(c)) - down : F32), y), y))

def Walk.misses(m: Maybe<&2, F32>) -> Bool:
  match m:
    case Some{_}:
      False{}
    case None{}:
      True{}

def Walk.keep(c: Bool, +h: So.Solid, rest: List<&2, So.Solid>) -> List<&2, So.Solid>:
  match c:
    case True{}:
      h <> rest
    case False{}:
      rest

# The solids that are walls here: the ones the capsule cannot stand on from where it is.
def Walk.walls(ss: List<&2, So.Solid>, +c: So.Capsule, +up: F32, +down: F32) -> List<&2, So.Solid>:
  match ss:
    case Nil{}:
      []
    case Con{+h, t}:
      Walk.keep(Walk.misses(So.land(h, c, up, down)), h, Walk.walls(t, c, up, down))

# ---------- One try ----------

type Try is Data:
  Try{capsule: So.Capsule, floor: Maybe<&2, F32>}

# From `from` to `to`, climbing at most `up` and looking for the floor at most `down`.
def Walk.attempt(+ss: List<&2, So.Solid>, +g: Hi.Under, +from: So.Capsule, +to: So.Capsule, +up: F32, +down: F32) -> Try:
  +walls = Walk.walls(ss, to, up, down)
  +c = Walk.settled(Walk.slide(rounds(), walls, Walk.round(walls, Slid{to, False{}})), walls, from, V.dist(So.foot(from), So.foot(to)))
  Try{c, floor(ss, g, c, up, down)}

def Walk.over_head(p: So.Push) -> Bool:
  match p:
    case So.Push.Head{}:
      True{}
    case _:
      False{}

def Walk.head_free(ss: List<&2, So.Solid>, +c: So.Capsule) -> Bool:
  match ss:
    case Nil{}:
      True{}
    case Con{+h, t}:
      (Bool.not(Walk.over_head(So.push(h, c))) && Walk.head_free(t, c))

# Does it climb, and into something over its head?
def Walk.too_low(m: Maybe<&2, F32>, +ss: List<&2, So.Solid>, +c: So.Capsule) -> Bool:
  match m:
    case Some{+y}:
      (F32.is_gt(y, (V.y(So.foot(c)) + So.touch() : F32)) && Bool.not(Walk.head_free(ss, So.at_height(c, y))))
    case None{}:
      False{}

def Walk.unless(low: Bool, +t: Try, +stays: Try) -> Try:
  match low:
    case False{}:
      t
    case True{}:
      stays

# With no headroom for what it would climb, it stays where it is.
def Walk.tried(+t: Try, +ss: List<&2, So.Solid>, +from: So.Capsule) -> Try:
  Try{+c, +f} = t
  Walk.unless(Walk.too_low(f, ss, c), t, Try{from, Some{V.y(So.foot(from))}})

# ---------- Too steep ----------

# The move without what goes up the slope c.
def Walk.along(+by: V.Vector, +c: Hi.Climb) -> V.Vector:
  Hi.Climb{+x, +z} = c
  +k = ((V.x(by) * x + V.z(by) * z) / F32.max((x * x + z * z : F32), 0.000001) : F32)
  V.Vector{(V.x(by) - k * x : F32), 0.0, (V.z(by) - k * z : F32)}

# Does the move go up a slope past the steepest? A slope's normal is upright by 1 / sqrt(1 + rise²).
def Walk.steep(+by: V.Vector, +c: Hi.Climb) -> Bool:
  Hi.Climb{+x, +z} = c
  (F32.is_gt((V.x(by) * x + V.z(by) * z : F32), 0.0) && F32.is_gt((So.steepest() * So.steepest() * (1.0 + x * x + z * z) : F32), 1.0))

def Walk.turned_back(steep: Bool, +by: V.Vector, +c: Hi.Climb) -> V.Vector:
  match steep:
    case True{}:
      Walk.along(by, c)
    case False{}:
      by

def Walk.allowed_if(no: Bool, +next: V.Vector, +by: V.Vector) -> V.Vector:
  match no:
    case True{}:
      next
    case False{}:
      by

# The move that is left for feet at `at`, once no slope too steep is climbed. Along one slope it can
# meet another, so it is asked three times; a move that still climbs is not made. Feet higher than
# the ground ahead, on a box over it, climb nothing.
def Walk.allowed(n: Nat, +g: Hi.Under, +at: V.Vector, +by: V.Vector) -> V.Vector:
  match n:
    case 0n:
      V.Vector{0.0, 0.0, 0.0}
    case 1n+m:
      +x = (V.x(at) + V.x(by) : F32)
      +z = (V.z(at) + V.z(by) : F32)
      +c = Hi.climb(g, x, z)
      +no = (F32.is_gt(Hi.under(g, x, z), V.y(at)) && Walk.steep(by, c))
      Walk.allowed_if(no, Walk.allowed(m, g, at, Walk.turned_back(no, by, c)), by)

# ---------- One tick ----------

# Put inside a solid (by the person who made the scene), and up is the shortest way out: it stands
# on it.
def Walk.up_by(p: So.Push, +c: So.Capsule) -> So.Capsule:
  match p:
    case So.Push.Up{by}:
      So.moved(c, V.Vector{0.0, by, 0.0})
    case _:
      c

def Walk.lifted(ss: List<&2, So.Solid>, +c: So.Capsule) -> So.Capsule:
  match ss:
    case Nil{}:
      c
    case Con{+h, t}:
      Walk.lifted(t, Walk.up_by(So.push(h, c), c))

# Feet on a floor go to it at `rate`; falling feet stop at it. Feet that were on the ground go down
# with it, however steep it is: it has no step to soften.
def Walk.feet(on: Bool, floor: Maybe<&2, F32>, +c: So.Capsule, +earthly: Bool, +v: F32, +rate: F32, +dt: F32) -> Stand:
  match floor:
    case Some{+y}:
      +now = V.y(So.foot(c))
      +by = (rate * dt : F32)
      Stand{So.at_height(c, Walk.pick(on, F32.clamp(y, Walk.pick(earthly, F32.min(y, (now - by : F32)), (now - by : F32)), (now + by : F32)), y)), 0.0}
    case None{}:
      Stand{So.at_height(c, (V.y(So.foot(c)) - v * dt : F32)), v}

def Walk.stands(+t: Try, +on: Bool, +earthly: Bool, +v: F32, +rate: F32, +dt: F32) -> Stand:
  Try{c, f} = t
  Walk.feet(on, f, c, earthly, v, rate, dt)

# Never under the ground: what rises under the feet lifts them with it.
def Walk.on_earth(+m: Stand, +g: Hi.Under) -> Stand:
  Stand{+c, f} = m
  Stand{So.at_height(c, F32.max(V.y(So.foot(c)), Walk.earth(g, c))), f}

# One tick of `dt` seconds: the character tries to move `by` along the ground; `rate` is how fast
# it walks, in m/s.
def walk(+ss: List<&2, So.Solid>, +g: Hi.Under, +m: Stand, +by: V.Vector, +rate: F32, +dt: F32) -> Stand:
  +at = So.foot(capsule(m))
  +from = Walk.lifted(ss, So.at_height(capsule(m), F32.max(V.y(at), Hi.under(g, V.x(at), V.z(at)))))
  +to = So.moved(from, Walk.allowed(3n, g, So.foot(from), V.Vector{V.x(by), 0.0, V.z(by)}))
  +earthly = F32.is_le((V.y(So.foot(from)) - Walk.earth(g, from) : F32), So.touch())
  +on = F32.is_le(fall(m), 0.0)
  +v = (fall(m) + gravity() * dt : F32)
  +up = Walk.pick(on, step(), 0.0)
  +down = Walk.pick(on, stick(), (v * dt : F32))
  Walk.on_earth(Walk.stands(Walk.tried(Walk.attempt(ss, g, from, to, up, down), ss, from), on, earthly, v, rate, dt), g)
