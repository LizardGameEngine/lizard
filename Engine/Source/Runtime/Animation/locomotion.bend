# Locomotion: the character walks through the World.
#
# Input moves the character's place (its actor's Transform), and the figure's speed follows, so
# the animator blends idle and walk by itself. Clips stay in place (they do not move the
# character); code moves it, as a pure step(state, input, dt) a server can run again to check a
# player (the study's decision: in-place clips, movement by code).
#
# The character reads two actions (Engine/Source/Runtime/Input/actions.bend), never keys: Walk, from -1 (toward
# the person) to 1 (away from them), and Side, from -1 (left) to 1 (right), as the person sees the
# World: read() turns them into a direction on the ground from where the camera looks. context() is
# the keys a character walks with unless a game says otherwise: W and S, A and D, as two axes
# (Unreal's Axis1D with Negate).
#
# The character turns to where it is asked to go and walks where it faces, so it always walks
# forward: there is one walking clip, and walking another way with it would slide its feet. While
# it still faces away it does not speed up, so it turns first and then goes. This is what Unreal's
# third person template (Orient Rotation to Movement), Unity's starter controller and Godot's
# platformer demo do. The character faces its own +Z. References: Engine/Docs/references/movement.md.
#
# It runs only in Play (Engine/Source/Runtime/Play/), one fixed tick at a time: pressing Play is motion asked
# for, as pressing Play on a clip is (Engine/Source/Runtime/Animation/figure.bend), so it runs with reduce motion on
# too. What reduce motion changes in Play is the camera's (Engine/Source/Runtime/Play/follow.bend).
#
# What is solid stops it (Engine/Source/Runtime/Physics/walk.bend): it slides along walls, climbs low steps, and
# falls where there is no floor. The figure's speed is how fast it really went, reached no faster
# than it speeds up, so a character against a wall comes to stand and does not walk in place.
#
# Limits now:
# - Uphill and downhill it walks at the same speed and with the same steps as on flat ground. Its feet
#   follow the slope (Engine/Source/Runtime/Animation/feet.bend) and its trunk leans with it (Engine/Source/Runtime/Animation/lean.bend).
# - There is no falling clip: it falls in the pose it has.
# - A character a script lifts falls back on the next tick: there is no way to turn falling off.
# - Turning turns the whole body at once (no turn-in-place clip), and it cannot step back or
#   sideways while facing ahead (no clips for it).
# - A child character takes the direction as its parent's, not the World's.
# - Every character in the scene reads the same actions. In Play the first one is the player's; when
#   the machine falls behind, far ones walk less often (Engine/Source/Runtime/Play/authority.bend).

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ./figure.bend as Fig
import ./clip.bend as C
import ../Engine/Scene/scene.bend as S
import ../Engine/Components/component.bend as Comp
import ../Core/place.bend as Pl
import ../Engine/Scene/spatial.bend as Sp
import ../Engine/Scene/hierarchy.bend as H
import ../Physics/bodies.bend as B
import ../Physics/grid.bend as Grid
import ../Landscape/height.bend as Hi
import ../Landscape/ground.bend as Gr
import ../Input/keys.bend as Keys
import ../Input/keyboard.bend as Kb
import ../Input/actions.bend as Act
import ../Engine/Components/character_movement.bend as Mov

# Where the character is asked to go, on the World's ground: a direction, as long as how much of the
# walk's speed is asked for (at most 1).
type Input is Data:
  Input{x: F32, z: F32}

def still() -> Input:
  Input{0.0, 0.0}

# The keys a character walks with unless a game says otherwise.
def context() -> Act.Context:
  Act.Context{"walk", [Act.Bind.Axis{"Walk", Keys.w(), Keys.s()}, Act.Bind.Axis{"Side", Keys.d(), Keys.a()}]}

# Two keys at once ask for a direction between them, not for more speed.
def Loco.asked(+x: F32, +z: F32) -> Input:
  +k = F32.max(F32.sqrt((x * x + z * z : F32)), 1.0)
  Input{(x / k : F32), (z / k : F32)}

# What the actions say this tick, for a person who sees the World along `ahead` (on the ground, one
# meter long: Engine/Source/Runtime/Engine/Scene/camera.bend's ahead). Their right is at (-z, x).
def read(+b: Kb.Keyboard, +cs: List<&2, Act.Context>, +ahead: V.Vector) -> Input:
  +walk = Act.value(b, cs, "Walk")
  +side = Act.value(b, cs, "Side")
  Loco.asked((V.x(ahead) * walk - V.z(ahead) * side : F32), (V.z(ahead) * walk + V.x(ahead) * side : F32))

def accel() -> F32: 3.0             # m/s², speeding up and slowing down
def turn_rate() -> F32: 6.2831855   # rad/s toward where it goes: half a turn in half a second

# The heading (radians around Y) of a place's rotation, and back.
def y_part(q: Q.Quat) -> F32:
  Q.Quat{_, y, _, _} = q
  y

def heading(+p: Tr.Transform) -> F32:
  +q = Tr.rotation(p)
  (2.0 * Q.atan2(y_part(q), Q.w_part(q)) : F32)

def facing(+h: F32) -> Q.Quat:
  Q.axis_angle(V.Vector{0.0, 1.0, 0.0}, h)

def ahead(+h: F32) -> V.Vector:
  V.Vector{F32.sin(h), 0.0, F32.cos(h)}

def toward(+v: F32, +target: F32, +by: F32) -> F32:
  F32.clamp(target, (v - by : F32), (v + by : F32))

# How the character was moving: the component Play keeps on it.
def Loco.pace(ps: List<&2, Comp.Component>) -> F32:
  match ps:
    case Nil{}:
      0.0
    case Con{Comp.Component.CharacterMovement{Mov.CharacterMovement{v, _}}, _}:
      v
    case Con{_, rest}:
      Loco.pace(rest)

def Loco.fall(ps: List<&2, Comp.Component>) -> F32:
  match ps:
    case Nil{}:
      0.0
    case Con{Comp.Component.CharacterMovement{Mov.CharacterMovement{_, f}}, _}:
      f
    case Con{_, rest}:
      Loco.fall(rest)

def Loco.top(+t: S.Actor) -> F32:
  C.speed(Fig.walk(S.figure(S.look(t))))

def Loco.moving(+t: S.Actor, +pace: F32, +fall: F32) -> S.Actor:
  S.with_components(t, Comp.put(S.components(t), Comp.Component.CharacterMovement{Mov.CharacterMovement{pace, fall}}))

# What is left to turn from heading h to face (x, z), the short way around: from -pi to pi.
def Loco.turn_left(+h: F32, +x: F32, +z: F32) -> F32:
  +s = F32.sin(h)
  +c = F32.cos(h)
  Q.atan2((x * c - z * s : F32), (z * c + x * s : F32))

# Asked for nothing, it keeps facing where it does.
def Loco.to_turn(+asked: F32, +h: F32, +x: F32, +z: F32) -> F32:
  Fig.pick_f(F32.is_gt(asked, 0.0), Loco.turn_left(h, x, z), 0.0)

# One tick of the actions, with nothing in the way.
def run(+t: S.Actor, i: Input, +dt: F32) -> S.Actor:
  Input{+x, +z} = i
  +p = S.place(t)
  +asked = F32.sqrt((x * x + z * z : F32))
  +left = Loco.to_turn(asked, heading(p), x, z)
  +by = toward(0.0, left, (turn_rate() * dt : F32))
  +h = (heading(p) + by : F32)
  +v = toward(Loco.pace(S.components(t)), (asked * Loco.top(t) * F32.max(F32.cos((left - by : F32)), 0.0) : F32), (accel() * dt : F32))
  +pos = V.add(Tr.position(p), V.scale(ahead(h), (v * dt : F32)))
  Loco.moving(S.with_place(t, Tr.with_rotation(Tr.with_position(p, pos), facing(h))), v, Loco.fall(S.components(t)))

def Loco.when_rigged(rigged: Bool, +t: S.Actor, +i: Input, +dt: F32) -> S.Actor:
  match rigged:
    case True{}:
      run(t, i, dt)
    case False{}:
      t

# One actor, driven: a character walks, anything else stays as it is.
def drive_actor(+t: S.Actor, +i: Input, +dt: F32) -> S.Actor:
  Loco.when_rigged(S.is_rigged(t), t, i, dt)

# The figure walks as fast as the character went, changing no faster than it can speed up.
def Loco.shown(+t: S.Actor, +speed: F32, +dt: F32) -> S.Actor:
  +fig = S.figure(S.look(t))
  S.with_look(t, S.Rigged{Fig.set_param(fig, "speed", toward(Fig.param(fig, "speed"), speed, (accel() * dt : F32)))})

# Never faster than it was asked to: being pushed is not walking.
def Loco.ended(h: B.Held, +dt: F32) -> S.Actor:
  B.Held{+t, speed, fall} = h
  +v = Loco.pace(S.components(t))
  Loco.shown(Loco.moving(t, v, fall), F32.min(speed, F32.abs(v)), dt)

# The character after its move, where the scene's solids leave it.
def Loco.held(rigged: Bool, +s: S.Scene, +bs: Grid.Grid<B.Body>, +g: Hi.Ground, +before: S.Actor, +after: S.Actor, +dt: F32) -> S.Actor:
  match rigged:
    case True{}:
      Loco.ended(B.held(s, bs, g, before, after, Loco.fall(S.components(before)), Loco.top(before), dt), dt)
    case False{}:
      after

def drive_go(xs: List<&2, S.Actor>, +s: S.Scene, +bs: Grid.Grid<B.Body>, +g: Hi.Ground, +i: Input, +dt: F32) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      Loco.held(S.is_rigged(h), s, bs, g, h, drive_actor(h, i, dt), dt) <> drive_go(t, s, bs, g, i, dt)

# Every character in the scene, driven by the same input, among the solids where the tick began.
def drive(+s: S.Scene, +i: Input, +dt: F32) -> S.Scene:
  S.with_actors(s, drive_go(S.actors(s), s, B.crowd(s), Gr.of(s), i, dt))

# ---------- Some of them ----------

# drive, for the characters whose place in `walks` is True: the others stay as they are. An actor past
# the end of `walks` walks (Engine/Source/Runtime/Play/authority.bend).
def Loco.some_go(ws: List<&2, Bool>, xs: List<&2, S.Actor>, +s: S.Scene, +bs: Grid.Grid<B.Body>, +g: Hi.Ground, +i: Input, +dt: F32) -> List<&2, S.Actor>:
  match ws:
    case Nil{}:
      drive_go(xs, s, bs, g, i, dt)
    case Con{+w, wt}:
      match xs:
        case Nil{}:
          Nil{}
        case +h <> t:
          +go = (w && S.is_rigged(h))
          Loco.held(go, s, bs, g, h, Loco.when_rigged(go, h, i, dt), dt) <> Loco.some_go(wt, t, s, bs, g, i, dt)

def drive_some(+s: S.Scene, +i: Input, +dt: F32, ws: List<&2, Bool>) -> S.Scene:
  S.with_actors(s, Loco.some_go(ws, S.actors(s), s, B.crowd(s), Gr.of(s), i, dt))

# ---------- Before the first tick ----------

def Loco.lifted(under: Bool, +s: S.Scene, +t: S.Actor, +p: Pl.Place, +y: F32) -> S.Actor:
  match under:
    case True{}:
      +l = Pl.local(p)
      H.with_position(s, t, Pl.Place{Pl.cell_x(p), Pl.cell_z(p), V.Vector{V.x(l), y, V.z(l)}})
    case False{}:
      t

def Loco.landed_at(+s: S.Scene, +t: S.Actor, +p: Pl.Place, +y: F32) -> S.Actor:
  Loco.lifted(F32.is_lt(V.y(Pl.local(p)), y), s, t, p, y)

def Loco.landed_if(rigged: Bool, +s: S.Scene, +g: Hi.Ground, +t: S.Actor) -> S.Actor:
  match rigged:
    case True{}:
      +p = Sp.position(H.world(s, t))
      Loco.landed_at(s, t, p, Hi.at(g, p))
    case False{}:
      t

def Loco.landed_go(xs: List<&2, S.Actor>, +s: S.Scene, +g: Hi.Ground) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      Loco.landed_if(S.is_rigged(h), s, g, h) <> Loco.landed_go(t, s, g)

# The scene with no character under the ground: one left inside a hill stands on it from the first
# picture, so the camera starts there too.
def landed(+s: S.Scene) -> S.Scene:
  S.with_actors(s, Loco.landed_go(S.actors(s), s, Gr.of(s)))
