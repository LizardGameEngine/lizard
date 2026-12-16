# Locomotion: the character walks through the World.
#
# Input moves the character's place (its thing's Transform), and the figure's speed follows, so
# the animator blends idle and walk by itself. Clips stay in place (they do not move the
# character); code moves it, as a pure step(state, input, dt) a server can run again to check a
# player (the study's decision: in-place clips, movement by code).
#
# The character reads two actions (engine/input/actions.bend), never keys: Walk, from -1 (back)
# to 1 (ahead), and Turn, from -1 (right) to 1 (left). While Walk is held the character speeds
# up to the walk's speed, turns at a steady rate, and slows down when let go. context() is the
# keys a character walks with unless a game says otherwise: W and S walk, A and D turn, as two
# axes (Unreal's Axis1D with Negate). The character faces its own +Z; turning left turns it
# toward its +X.
#
# It runs only in Play (engine/play/), one fixed tick at a time: pressing Play is motion asked
# for, as pressing Play on a clip is (engine/anim/figure.bend), so it runs with reduce motion on
# too. What reduce motion changes in Play is the camera's (engine/scene/camera.bend's follow).
#
# What is solid stops it (engine/physics/walk.bend): it slides along walls, climbs low steps, and
# falls where there is no floor. The figure's speed is how fast it really went, reached no faster
# than it speeds up, so a character against a wall comes to stand and does not walk in place.
#
# Limits now:
# - The ground is flat (y = 0); what rises from it is the scene's colliders.
# - There is no falling clip: it falls in the pose it has.
# - A character a script lifts falls back on the next tick: there is no way to turn falling off.
# - Turning turns the whole body at once (no turn-in-place clip).
# - Every character in the scene reads the same actions: there is no "the player's character".

import Base
import ../core/vec.bend as V
import ../core/quat.bend as Q
import ../core/transform.bend as Tr
import ./figure.bend as Fig
import ./clip.bend as C
import ../scene/scene.bend as S
import ../scene/part.bend as Part
import ../physics/bodies.bend as B
import ../input/keys.bend as Keys
import ../input/keyboard.bend as Kb
import ../input/actions.bend as Act

type Input is Data:
  Input{walk: F32, turn: F32}

def still() -> Input:
  Input{0.0, 0.0}

# The keys a character walks with unless a game says otherwise.
def context() -> Act.Context:
  Act.Context{"walk", [Act.Bind.Axis{"Walk", Keys.w(), Keys.s()}, Act.Bind.Axis{"Turn", Keys.a(), Keys.d()}]}

# What the actions say this tick.
def read(+b: Kb.Keyboard, +cs: List<&2, Act.Context>) -> Input:
  Input{Act.value(b, cs, "Walk"), Act.value(b, cs, "Turn")}

def accel() -> F32: 3.0             # m/s², speeding up and slowing down
def turn_rate() -> F32: 2.0         # rad/s while Turn is held

# The heading (radians around Y) of a place's rotation, and back.
def y_part(q: Q.Q) -> F32:
  Q.Q{_, y, _, _} = q
  y

def heading(+p: Tr.Transform) -> F32:
  +q = Tr.rotation(p)
  (2.0 * Q.atan2(y_part(q), Q.w_part(q)) : F32)

def facing(+h: F32) -> Q.Q:
  Q.axis_angle(V.V3{0.0, 1.0, 0.0}, h)

def ahead(+h: F32) -> V.V3:
  V.V3{F32.sin(h), 0.0, F32.cos(h)}

def toward(+v: F32, +target: F32, +by: F32) -> F32:
  F32.clamp(target, (v - by : F32), (v + by : F32))

# How the character was moving: the part Play keeps on it.
def Loco.pace(ps: List<&2, Part.Part>) -> F32:
  match ps:
    case Nil{}:
      0.0
    case Con{Part.Part.Motion{v, _}, _}:
      v
    case Con{_, rest}:
      Loco.pace(rest)

def Loco.fall(ps: List<&2, Part.Part>) -> F32:
  match ps:
    case Nil{}:
      0.0
    case Con{Part.Part.Motion{_, f}, _}:
      f
    case Con{_, rest}:
      Loco.fall(rest)

def Loco.top(+t: S.Thing) -> F32:
  C.speed(Fig.walk(S.figure(S.look(t))))

def Loco.moving(+t: S.Thing, +pace: F32, +fall: F32) -> S.Thing:
  S.with_parts(t, Part.put(S.parts(t), Part.Part.Motion{pace, fall}))

# One tick of the actions, with nothing in the way.
def run(+t: S.Thing, i: Input, +dt: F32) -> S.Thing:
  Input{+w, +tn} = i
  +p = S.place(t)
  +v = toward(Loco.pace(S.parts(t)), (w * Loco.top(t) : F32), (accel() * dt : F32))
  +h = (heading(p) + tn * turn_rate() * dt : F32)
  +pos = V.add(Tr.position(p), V.scale(ahead(h), (v * dt : F32)))
  Loco.moving(S.with_place(t, Tr.with_rotation(Tr.with_position(p, pos), facing(h))), v, Loco.fall(S.parts(t)))

def Loco.when_rigged(rigged: Bool, +t: S.Thing, +i: Input, +dt: F32) -> S.Thing:
  match rigged:
    case True{}:
      run(t, i, dt)
    case False{}:
      t

# One thing, driven: a character walks, anything else stays as it is.
def drive_thing(+t: S.Thing, +i: Input, +dt: F32) -> S.Thing:
  Loco.when_rigged(S.is_rigged(t), t, i, dt)

# The figure walks as fast as the character went, changing no faster than it can speed up.
def Loco.shown(+t: S.Thing, +speed: F32, +dt: F32) -> S.Thing:
  +fig = S.figure(S.look(t))
  S.with_look(t, S.Rigged{Fig.set_param(fig, "speed", toward(Fig.param(fig, "speed"), speed, (accel() * dt : F32)))})

# Never faster than it was asked to: being pushed is not walking.
def Loco.ended(h: B.Held, +dt: F32) -> S.Thing:
  B.Held{+t, speed, fall} = h
  +v = Loco.pace(S.parts(t))
  Loco.shown(Loco.moving(t, v, fall), F32.min(speed, F32.abs(v)), dt)

# The character after its move, where the scene's solids leave it.
def Loco.held(rigged: Bool, +s: S.Scene, +bs: List<&2, B.Body>, +before: S.Thing, +after: S.Thing, +dt: F32) -> S.Thing:
  match rigged:
    case True{}:
      Loco.ended(B.held(s, bs, before, after, Loco.fall(S.parts(before)), Loco.top(before), dt), dt)
    case False{}:
      after

def drive_go(xs: List<&2, S.Thing>, +s: S.Scene, +bs: List<&2, B.Body>, +i: Input, +dt: F32) -> List<&2, S.Thing>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      Loco.held(S.is_rigged(h), s, bs, h, drive_thing(h, i, dt), dt) <> drive_go(t, s, bs, i, dt)

# Every character in the scene, driven by the same input, among the solids where the tick began.
def drive(+s: S.Scene, +i: Input, +dt: F32) -> S.Scene:
  S.with_things(s, drive_go(S.things(s), s, B.bodies(s), i, dt))
