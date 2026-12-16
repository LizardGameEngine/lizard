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
#   its angle         only the person's: it never turns, sways or shakes by itself.
#
# This is Unreal's spring arm (a probe, and a lag) with Cinemachine's one value for each axis. With
# reduce motion on it moves less: the slack is a whole step, so steps alone never move it, and it
# goes back in one cut, as the editor's camera does (editor/defaults/ACCESSIBILITY.bend).
#
#   looked(f, s, t, cam, running, dt, reduce)   the follow after a frame of dt seconds: t is the
#                                               character, cam the camera as the person left it
#   camera(f, feet, cam)                        what is drawn
#
# References: docs/references/camera.md.
#
# Limits now:
# - Something thin that passes between the two brings the camera in as a wall does.
# - What has no Collider does not stop the camera. Other characters never do, so that one walking by
#   does not move it; what they carry does.
# - With its back to a wall the camera can end inside the character: nothing is drawn faded yet.
# - A solid that already touches the point the camera looks at does not stop it.
# - slack(), wait() and back() are comfort values, chosen here and not read anywhere: they are to be
#   tried by people.
# - The colliders are gathered again for the camera in every frame (bodies.bend says what it costs).

import Base
import ../core/vec.bend as V
import ../core/transform.bend as Tr
import ../scene/scene.bend as S
import ../scene/place.bend as Pl
import ../scene/camera.bend as Cam
import ../physics/solid.bend as So
import ../physics/walk.bend as W
import ../physics/bodies.bend as B

# Seconds the height takes to arrive (99% of the way): Cinemachine's default for its vertical axis.
def settle() -> F32: 0.5

# Seconds the distance takes to go back (99% of the way), four times the height's: it is the longest
# way the camera goes by itself.
def back() -> F32: 2.0

# Seconds with nothing in the way before it goes back, so a row of posts does not move it in and out.
def wait() -> F32: 0.5

# How far the feet go up or down before the camera's height answers, in meters. With reduce motion,
# the highest step a character climbs (engine/physics/walk.bend).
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

# Is the camera on its way back? While paused the picture is drawn again only then.
def moving(+f: Follow) -> Bool:
  match f:
    case Follow.Fresh{}:
      False{}
    case Follow.On{_, _, _, _, m}:
      m

def camera(+f: Follow, +feet: V.V3, +cam: Cam.Cam) -> Cam.Cam:
  Cam.follow(cam, V.V3{V.x(feet), Follow.height(f, V.y(feet)), V.z(feet)}, Follow.arm(f))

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
def Follow.closer(+s: So.Solid, +from: V.V3, +dir: V.V3, +far: F32, +t: F32) -> Way:
  +p = V.add(from, V.scale(dir, t))
  +v = V.sub(p, So.nearest(s, p))
  +d = F32.sqrt(V.dot(v, v))
  +gap = (d - So.round(s) - probe() : F32)
  +toward = (0.0 - V.dot(v, dir) : F32)
  Follow.way(F32.is_le(gap, So.touch()), F32.is_le(toward, 0.0), t, (t + gap * d / F32.max(toward, 0.000001) : F32), far)

def Follow.cast(n: Nat, +s: So.Solid, +from: V.V3, +dir: V.V3, +far: F32, at: Way) -> F32:
  match n at:
    case _ Way.End{t}:
      t
    case 0n Way.On{t}:
      t
    case 1n+k Way.On{+t}:
      Follow.cast(k, s, from, dir, far, Follow.closer(s, from, dir, far, t))

def Follow.first(ss: List<&2, So.Solid>, +from: V.V3, +dir: V.V3, +far: F32) -> F32:
  match ss:
    case Nil{}:
      far
    case Con{s, t}:
      F32.min(Follow.cast(24n, s, from, dir, far, Way.On{0.0}), Follow.first(t, from, dir, far))

# The World's ground, as characters stand on it (engine/physics/walk.bend): y = 0.
def Follow.ground(+from: V.V3, +dir: V.V3, +far: F32) -> F32:
  +down = (0.0 - V.y(dir) : F32)
  Follow.pick(F32.is_gt(down, 0.0), F32.clamp(((V.y(from) - probe()) / F32.max(down, 0.000001) : F32), 0.0, far), far)

# How far back from `from`, in meters and at most `far`, the sphere goes before it meets something.
def clear(+ss: List<&2, So.Solid>, +from: V.V3, +dir: V.V3, +far: F32) -> F32:
  F32.min(Follow.ground(from, dir, far), Follow.first(ss, from, dir, far))

# The same for the camera `cam` (with its whole arm) and the scene around it, as a part of the arm.
def Follow.clear_in(+s: S.Scene, +t: S.Thing, +cam: Cam.Cam) -> F32:
  +origin = Cam.render_origin(cam)
  +c = Cam.relative(cam, origin)
  +from = Cam.target(c)
  +back = V.sub(Cam.eye(c), from)
  +far = F32.max(F32.sqrt(V.dot(back, back)), 0.001)
  +dir = V.scale(back, (1.0 / far : F32))
  (clear(B.around(B.scenery(s), s, S.id(t), origin, V.add(from, V.scale(back, 0.5)), (far / 2.0 + probe() : F32)), from, dir, far) / far : F32)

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

def Follow.looked(+f: Follow, +s: S.Scene, +t: S.Thing, +feet: V.V3, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Follow:
  Follow.reached(f, Follow.clear_in(s, t, Cam.follow(cam, V.V3{V.x(feet), Follow.height(f, V.y(feet)), V.z(feet)}, 1.0)), dt, reduce)

# While paused the height stands still with the scene; the distance still answers to the person's drag.
def looked(+f: Follow, +s: S.Scene, +t: S.Thing, +cam: Cam.Cam, +running: Bool, +dt: F32, +reduce: Bool) -> Follow:
  +feet = Tr.position(S.place(t))
  Follow.looked(Follow.raised(f, V.y(feet), Follow.pick(running, dt, 0.0), reduce), s, t, feet, cam, dt, reduce)
