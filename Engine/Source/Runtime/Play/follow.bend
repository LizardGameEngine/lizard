# The camera in Play: it follows the character as someone walking beside them would, not as if it
# were nailed to them.
#
#   along the ground  it goes exactly where the character goes. A camera that comes after the person's
#                     own command is one of the known causes of motion sickness.
#   in height         it does not answer to what is smaller than slack(); past that it goes up and
#                     down smoothly and never past where it is going (no bounce).
#   its distance      a sphere goes from the character back to where the person put the camera. What
#                     it meets brings the camera in front of it at once, so the character is never
#                     hidden. After wait() with nothing in the way it goes back, slowly.
#   close to it       a camera brought closer than where the whole body fits looks higher, up to over
#                     the head: what it sees is the World ahead and not the inside of a hip.
#   its angle         only the person's: it never turns, sways or shakes by itself.
#
# This is Unreal's spring arm (a probe, and a lag) with Cinemachine's one value for each axis. With
# reduce motion on it moves less: the slack is a whole step, so steps alone never move it, and it
# goes back in one cut, as the editor's camera does (Engine/Source/Editor/defaults/ACCESSIBILITY.bend).
#
#   looked(v, s, t, cam, running, dt, reduce)   the sight after a frame of dt seconds: t is the
#                                               character, cam the camera as the person left it
#   camera(v, feet, cam)                        what is drawn
#   ahead(v)                                    where the person looks, which is where W walks
#
# References: Engine/Docs/references/camera.md.
#
# Limits now:
# - Over hills, the way back is looked at every meter (more apart when the camera is farther than
#   64 m): a top narrower than that can be missed. The World's points are a meter apart.
# - Something thin that passes between the two brings the camera in as a wall does.
# - What has no Collider does not stop the camera. Other characters never do, so that one walking by
#   does not move it; what they carry does.
# - Under a ceiling as low as its head, with its back to a wall, the camera can still end inside the
#   character: nothing is drawn faded yet.
# - A solid that already touches the point the camera looks at does not stop it.
# - slack(), wait() and back() are comfort values, chosen here and not read anywhere: they are to be
#   tried by people.
# - The colliders are gathered again for the camera in every frame (bodies.bend says what it costs).

import Base
import ../Core/vector.bend as V
import ../Core/transform.bend as Tr
import ../Engine/Scene/scene.bend as S
import ../Core/place.bend as Pl
import ../Engine/Scene/camera.bend as Cam
import ../Landscape/height.bend as Hi
import ../Landscape/ground.bend as Gr
import ../Physics/solid.bend as So
import ../Physics/walk.bend as W
import ../Physics/bodies.bend as B

# Seconds the height takes to arrive (99% of the way): Cinemachine's default for its vertical axis.
def settle() -> F32: 0.5

# Seconds the distance takes to go back (99% of the way), four times the height's: it is the longest
# way the camera goes by itself.
def back() -> F32: 2.0

# Seconds with nothing in the way before it goes back, so a row of posts does not move it in and out.
def wait() -> F32: 0.5

# How far the feet go up or down before the camera's height answers, in meters. With reduce motion,
# the highest step a character climbs (Engine/Source/Runtime/Physics/walk.bend).
def slack(reduce: Bool) -> F32:
  match reduce:
    case True{}:
      W.step()
    case False{}:
      0.05

# The sphere that goes back from the character: twice the near plane's distance, so no corner of
# what the camera sees is inside a wall (on a 21:9 screen a corner is 1.8 times that far).
def probe() -> F32: (Cam.near() * 2.0 : F32)

# The camera is never farther than this in height from where it would be without smoothing: it looks
# at least a probe above the feet, in a fall too.
def most() -> F32: (Cam.hips() - probe() : F32)

# ---------- Arriving smoothly ----------

type Eased is Data:
  Eased{at: F32, speed: F32}

def at(+e: Eased) -> F32:
  Eased{x, _} = e
  x

def speed(+e: Eased) -> F32:
  Eased{_, v} = e
  v

def Follow.pick(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

# The speed toward the goal a spring with no bounce can still stop from: k times what is left.
def Follow.held(+v: F32, +x: F32, +k: F32) -> F32:
  +limit = (0.0 - k * x : F32)
  Follow.pick(F32.is_gt(x, 0.0), F32.max(v, limit), Follow.pick(F32.is_lt(x, 0.0), F32.min(v, limit), 0.0))

# A critically damped spring after dt seconds, solved and not stepped, so it is the same at any frame
# rate. (1 + 6.64) e^-6.64 is 0.01: after `time` seconds 1% is left.
def ease(+e: Eased, +goal: F32, +time: F32, +dt: F32) -> Eased:
  Eased{+from, +speed} = e
  +k = (6.64 / time : F32)
  +x = (from - goal : F32)
  +v = Follow.held(speed, x, k)
  +a = (v + k * x : F32)
  +left = F32.exp((0.0 - k * dt : F32))
  Eased{(goal + (x + a * dt) * left : F32), ((v - k * a * dt) * left : F32)}

# ---------- The follow ----------

type Follow is Data:
  Follow.Fresh{}                                                                      # no frame seen yet
  Follow.On{goal: F32, height: Eased, arm: Eased, clear_for: F32, moving: Bool}   # arm: 1 is as far as the person put it

# The height the camera takes as the feet's.
def Follow.height(+f: Follow, +feet: F32) -> F32:
  match f:
    case Follow.Fresh{}:
      feet
    case Follow.On{_, h, _, _, _}:
      at(h)

def Follow.arm(+f: Follow) -> F32:
  match f:
    case Follow.Fresh{}:
      1.0
    case Follow.On{_, _, a, _, _}:
      at(a)

def Follow.moving(+f: Follow) -> Bool:
  match f:
    case Follow.Fresh{}:
      False{}
    case Follow.On{_, _, _, _, m}:
      m


# ---------- Its height ----------

# Kept within most() of the feet: what a fall carries along goes at the feet's speed.
def Follow.near_feet(+before: F32, +e: Eased, +feet: F32, +dt: F32) -> Eased:
  +y = F32.clamp(at(e), (feet - most() : F32), (feet + most() : F32))
  Eased{y, Follow.pick(F32.is_eq(y, at(e)), speed(e), ((y - before) / F32.max(dt, 0.001) : F32))}

def Follow.raised_to(+goal: F32, +h: Eased, +feet: F32, +dt: F32, +a: Eased, +c: F32, +m: Bool) -> Follow:
  Follow.On{goal, Follow.near_feet(at(h), ease(h, goal, settle(), dt), feet, dt), a, c, m}

# The goal goes with the feet only when they leave the slack around it.
def Follow.raised(+f: Follow, +feet: F32, +dt: F32, +reduce: Bool) -> Follow:
  match f:
    case Follow.Fresh{}:
      Follow.On{feet, Eased{feet, 0.0}, Eased{1.0, 0.0}, 0.0, False{}}
    case Follow.On{g, +h, +a, +c, +m}:
      +slack = slack(reduce)
      Follow.raised_to(F32.clamp(g, (feet - slack : F32), (feet + slack : F32)), h, feet, dt, a, c, m)

# ---------- What is in the way ----------

type Way is Data:
  Way.On{t: F32}        # not there yet
  Way.End{t: F32}       # the sphere stops here

def Follow.pick_way(there: Bool, +far: F32, +next: F32) -> Way:
  match there:
    case True{}:
      Way.End{far}
    case False{}:
      Way.On{next}

def Follow.way(touching: Bool, away: Bool, +t: F32, +next: F32, +far: F32) -> Way:
  match touching away:
    case True{} _:
      Way.End{Follow.pick(F32.is_gt(t, 0.0), t, far)}
    case False{} True{}:
      Way.End{far}
    case False{} False{}:
      Follow.pick_way(F32.is_ge(next, far), far, next)

# The gap to a convex solid, along a line, is a convex curve: its tangent never passes the first
# touch, so each round (Newton's) comes closer and none goes through. When the line is already going
# away from the solid, it misses it.
def Follow.closer(+s: So.Solid, +from: V.Vector, +dir: V.Vector, +far: F32, +t: F32) -> Way:
  +p = V.add(from, V.scale(dir, t))
  +v = V.sub(p, So.nearest(s, p))
  +d = F32.sqrt(V.dot(v, v))
  +gap = (d - So.round(s) - probe() : F32)
  +toward = (0.0 - V.dot(v, dir) : F32)
  Follow.way(F32.is_le(gap, So.touch()), F32.is_le(toward, 0.0), t, (t + gap * d / F32.max(toward, 0.000001) : F32), far)

def Follow.cast(n: Nat, +s: So.Solid, +from: V.Vector, +dir: V.Vector, +far: F32, at: Way) -> F32:
  match n at:
    case _ Way.End{t}:
      t
    case 0n Way.On{t}:
      t
    case 1n+k Way.On{+t}:
      Follow.cast(k, s, from, dir, far, Follow.closer(s, from, dir, far, t))

def Follow.first(ss: List<&2, So.Solid>, +from: V.Vector, +dir: V.Vector, +far: F32) -> F32:
  match ss:
    case Nil{}:
      far
    case Con{s, t}:
      F32.min(Follow.cast(24n, s, from, dir, far, Way.On{0.0}), Follow.first(t, from, dir, far))

# The ground, as characters stand on it (Engine/Source/Runtime/Physics/walk.bend). Where it is the World's plane.
def Follow.plane(+from: V.Vector, +dir: V.Vector, +far: F32) -> F32:
  +down = (0.0 - V.y(dir) : F32)
  Follow.pick(F32.is_gt(down, 0.0), F32.clamp(((V.y(from) - probe()) / F32.max(down, 0.000001) : F32), 0.0, far), far)

# How high the sphere is over the hills, t meters along the line.
def Follow.over_hills(+g: Hi.Under, +from: V.Vector, +dir: V.Vector, +t: F32) -> F32:
  (V.y(from) + V.y(dir) * t - probe() - Hi.under(g, (V.x(from) + V.x(dir) * t : F32), (V.z(from) + V.z(dir) * t : F32)) : F32)

# It is over them at t0 (by a) and under them at t1 (by b): half the way is tried, again and again,
# and what is left is taken as straight, which the ground is between its points.
def Follow.between(n: Nat, +g: Hi.Under, +from: V.Vector, +dir: V.Vector, +t0: F32, +a: F32, +t1: F32, +b: F32) -> F32:
  match n:
    case 0n:
      (t0 + (t1 - t0) * a / F32.max((a - b : F32), 0.000001) : F32)
    case 1n+k:
      +t = ((t0 + t1) / 2.0 : F32)
      +m = Follow.over_hills(g, from, dir, t)
      +above = F32.is_gt(m, 0.0)
      Follow.between(k, g, from, dir, Follow.pick(above, t, t0), Follow.pick(above, m, a), Follow.pick(above, t1, t), Follow.pick(above, b, m))

type Pace is Data:
  Pace.Over{}      # still over the ground
  Pace.Met{}       # past the first place it meets it

def Follow.pace(+h: F32) -> Pace:
  Bool.pick(Pace, F32.is_gt(h, 0.0), Pace.Over{}, Pace.Met{})

# Step by step from t, where the sphere is over the ground by a.
def Follow.march(n: Nat, p: Pace, +g: Hi.Under, +from: V.Vector, +dir: V.Vector, +t: F32, +a: F32, +step: F32, +b: F32) -> F32:
  match n p:
    case _ Pace.Met{}:
      Follow.between(4n, g, from, dir, t, a, (t + step : F32), b)
    case 0n Pace.Over{}:
      (t + step : F32)
    case 1n+k Pace.Over{}:
      +next = Follow.over_hills(g, from, dir, (t + step + step : F32))
      Follow.march(k, Follow.pace(next), g, from, dir, (t + step : F32), b, step, next)

def Follow.hills(+g: Hi.Under, +from: V.Vector, +dir: V.Vector, +far: F32) -> F32:
  +steps = F32.clamp(F32.ceil(far), 1.0, 64.0)
  +step = (far / steps : F32)
  +h = Follow.over_hills(g, from, dir, step)
  Follow.march(U32.to_nat((F32.to_u32(steps) - 1 : U32)), Follow.pace(h), g, from, dir, 0.0, F32.max(Follow.over_hills(g, from, dir, 0.0), 0.0), step, h)

def Follow.ground(flat: Bool, +g: Hi.Under, +from: V.Vector, +dir: V.Vector, +far: F32) -> F32:
  match flat:
    case True{}:
      Follow.plane(from, dir, far)
    case False{}:
      Follow.hills(g, from, dir, far)

# How far back from `from`, in meters and at most `far`, the sphere goes before it meets something.
def clear(+ss: List<&2, So.Solid>, +g: Hi.Under, +from: V.Vector, +dir: V.Vector, +far: F32) -> F32:
  F32.min(Follow.ground(Hi.is_flat(g), g, from, dir, far), Follow.first(ss, from, dir, far))

# ---------- Close to the character ----------

# A person's head is as far above their hips as their feet are below.
def head() -> F32: (Cam.hips() * 2.0 : F32)

# Nearer than this, a person's whole height does not fit the picture any more.
def whole() -> F32: (Cam.hips() / F32.tan((Cam.fov() / 2.0 : F32)) : F32)

# Nearer than this the camera is in the body: the mannequin's radius (0.245 m) and the probe.
def body() -> F32: 0.345

# The most it looks above the hips: over the head by the probe, and as much again for the hair.
def Follow.over() -> F32: (head() + 2.0 * probe() - Cam.hips() : F32)

# From 0 to 1 starting and ending with no speed.
def Follow.gently(+t: F32) -> F32: (t * t * (3.0 - 2.0 * t) : F32)

# How far above the hips the camera looks from `dist` meters away, with `up` meters free above them.
def lift(+dist: F32, +up: F32) -> F32:
  F32.min(up, (Follow.over() * Follow.gently(F32.clamp(((whole() - dist) / (whole() - body()) : F32), 0.0, 1.0)) : F32))

# What is free around the character: above its hips in meters, and back to the camera as a part of
# the whole arm.
type Free is Data:
  Free{up: F32, arm: F32}

def Follow.free_back(+ss: List<&2, So.Solid>, +g: Hi.Under, +from: V.Vector, +dir: V.Vector, +far: F32, +arm: F32, +up: F32) -> Free:
  +level = clear(ss, g, from, dir, far)
  +over = lift(F32.min(level, (arm * far : F32)), up)
  Free{up, (F32.min(level, clear(ss, g, V.add(from, V.Vector{0.0, over, 0.0}), dir, far)) / far : F32)}

def Follow.free(+ss: List<&2, So.Solid>, +g: Hi.Under, +from: V.Vector, +dir: V.Vector, +far: F32, +arm: F32) -> Free:
  Follow.free_back(ss, g, from, dir, far, arm, clear(ss, g, from, V.Vector{0.0, 1.0, 0.0}, Follow.over()))

# For the camera `cam` (with its whole arm) among the solids of the scene.
def Follow.free_in(+s: S.Scene, +t: S.Actor, +cam: Cam.Cam, +arm: F32) -> Free:
  +origin = Cam.render_origin(cam)
  +c = Cam.relative(cam, origin)
  +from = Cam.target(c)
  +back = V.sub(Cam.eye(c), from)
  +far = F32.max(F32.sqrt(V.dot(back, back)), 0.001)
  +dir = V.scale(back, (1.0 / far : F32))
  Follow.free(B.around(B.scenery(s), s, S.id(t), origin, V.add(from, V.scale(back, 0.5)), (far / 2.0 + Follow.over() + probe() : F32)), Gr.under(s, origin), from, dir, far, arm)

# ---------- Its distance ----------

# Back where the person put it: an arm this close to its end is there.
def Follow.arrived(+a: Eased, +free: F32) -> Bool:
  F32.is_ge(at(a), (free - 0.001 : F32))

def Follow.went_back(+a: Eased, +free: F32, +goal: F32, +h: Eased, +c: F32) -> Follow:
  Bool.pick(Follow, Follow.arrived(a, free), Follow.On{goal, h, Eased{free, 0.0}, c, False{}}, Follow.On{goal, h, a, c, True{}})

def Follow.freed(waited: Bool, reduce: Bool, +a: Eased, +free: F32, +goal: F32, +h: Eased, +c: F32, +dt: F32) -> Follow:
  match waited reduce:
    case False{} _:
      Follow.On{goal, h, Eased{at(a), 0.0}, c, True{}}
    case True{} True{}:
      Follow.On{goal, h, Eased{free, 0.0}, c, False{}}
    case True{} False{}:
      Follow.went_back(ease(a, free, back(), dt), free, goal, h, c)

def Follow.arm_to(held: Bool, +reduce: Bool, +a: Eased, +free: F32, +goal: F32, +h: Eased, +c: F32, +dt: F32) -> Follow:
  match held:
    case True{}:
      Follow.On{goal, h, Eased{free, 0.0}, 0.0, False{}}
    case False{}:
      Follow.freed(F32.is_ge(c, wait()), reduce, a, free, goal, h, (c + dt : F32), dt)

def Follow.reached(+f: Follow, +free: F32, +dt: F32, +reduce: Bool) -> Follow:
  match f:
    case Follow.Fresh{}:
      Follow.Fresh{}
    case Follow.On{+g, +h, +a, +c, _}:
      Follow.arm_to(F32.is_le(free, at(a)), reduce, a, free, g, h, c, dt)

# ---------- A frame ----------

# What Play keeps of the camera from a frame to the next: where the person looks, what is free above
# the character's hips, and the follow.
type Sight is Data:
  Sight{ahead: V.Vector, up: F32, follow: Follow}

# Before the first frame, ahead is where a character faces as it is built.
def start() -> Sight:
  Sight{V.Vector{0.0, 0.0, 1.0}, 0.0, Follow.Fresh{}}

def ahead(+v: Sight) -> V.Vector:
  Sight{a, _, _} = v
  a

# Is the camera on its way back? While paused the picture is drawn again only then.
def moving(+v: Sight) -> Bool:
  Sight{_, _, f} = v
  Follow.moving(f)

# The follow's camera, before it looks higher for being close.
def Follow.level(+f: Follow, +feet: V.Vector, +cam: Cam.Cam, +arm: F32) -> Cam.Cam:
  Cam.follow(cam, V.Vector{V.x(feet), Follow.height(f, V.y(feet)), V.z(feet)}, arm)

def camera(+v: Sight, +feet: V.Vector, +cam: Cam.Cam) -> Cam.Cam:
  Sight{_, +up, +f} = v
  +c = Follow.level(f, feet, cam, Follow.arm(f))
  Cam.raised(c, lift(Cam.distance(c), up))

def Follow.sight(+f: Follow, +free: Free, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Sight:
  Free{up, arm} = free
  Sight{Cam.ahead(cam), up, Follow.reached(f, arm, dt, reduce)}

def Follow.looked(+f: Follow, +s: S.Scene, +t: S.Actor, +feet: V.Vector, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Sight:
  Follow.sight(f, Follow.free_in(s, t, Follow.level(f, feet, cam, 1.0), Follow.arm(f)), cam, dt, reduce)

# While paused the height stands still with the scene; the distance still answers to the person's drag.
def looked(+v: Sight, +s: S.Scene, +t: S.Actor, +cam: Cam.Cam, +running: Bool, +dt: F32, +reduce: Bool) -> Sight:
  Sight{_, _, +f} = v
  +feet = Tr.position(S.place(t))
  Follow.looked(Follow.raised(f, V.y(feet), Follow.pick(running, dt, 0.0), reduce), s, t, feet, cam, dt, reduce)
