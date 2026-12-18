# Numerical tests of Engine/Source/Runtime/Play/follow.bend: the camera behind the standard character walking over
# steps, beside walls and over the hills of a Landscape, in Play, at 60 frames a second.
#
# Limits now:
# - Comfort is not tested here: it is tried by people. Checked: how far, how fast, how soon.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../Engine/Source/Runtime/Physics/solid.bend as So
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Source/Runtime/Play/follow.bend as Fo
import ../../Engine/Source/Runtime/Play/play.bend as Play
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Content/Mannequin/scene.bend as Mannequin
import ../../Engine/Source/Runtime/Engine/Components/collider.bend as Col

type Check is Data:
  Check{name: String, ok: Bool}

def near(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.005)

def neg(+x: F32) -> F32: (0.0 - x : F32)

def dt() -> F32: 0.016666668

def hero(+y: F32) -> S.Actor:
  S.actor("Hero", Tr.at(V.Vector{0.0, y, 0.0}), S.Rigged{Mannequin.figure()})

def box(+z: F32, +y: F32, +tall: F32, +deep: F32) -> S.Actor:
  S.with_components(S.actor("Box", Tr.at(V.Vector{0.0, y, z}), S.Hidden{}), [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Box{V.Vector{10.0, tall, deep}}}}])

# Straight behind the character, a little above, 3.4 m away.
def behind() -> Cam.Cam:
  Cam.Cam{V.Vector{0.0, 0.0, 0.0}, 3.1415927, 0.2, 3.4}

# The step 1.5 m ahead, and the wall whose face is 2 m behind the character.
def step_at(+tall: F32) -> S.Scene: S.scene([hero(0.0), box(3.5, (tall / 2.0 : F32), tall, 4.0)])
def wall() -> S.Scene: S.scene([hero(0.0), box(neg(2.5), 1.0, 2.0, 1.0)])

def playing(+s: S.Scene, +key: String) -> Play.Session:
  Play.key(Play.start(Play.edit(s)), key, True{})

def frame(+x: Play.Session, +reduce: Bool) -> Play.Session:
  Play.looked(Play.frame(x, dt(), reduce), behind(), dt(), reduce)

def go(n: Nat, +x: Play.Session, +reduce: Bool) -> Play.Session:
  match n:
    case 0n:
      x
    case 1n+k:
      go(k, frame(x, reduce), reduce)

def seen(+x: Play.Session) -> Cam.Cam: Play.camera(x, behind())

def feet(+x: Play.Session) -> V.Vector:
  Tr.position(S.place(S.at(Play.shown(x), 0)))

# How far above where the character started the camera looks from.
def rise(+x: Play.Session) -> F32: (V.y(Cam.target(seen(x))) - Cam.hips() : F32)

def dist(+x: Play.Session) -> F32: V.dist(Cam.eye(seen(x)), Cam.target(seen(x)))

# The most the camera's vertical speed changes from a frame to the next, in m/s².
def jolt(n: Nat, +a: Play.Session, +b: Play.Session, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +c = frame(b, False{})
      jolt(k, b, c, F32.max(most, F32.abs(((rise(c) - 2.0 * rise(b) + rise(a)) * 3600.0 : F32))))

# The most the feet get out of what the camera looks at, in n frames.
def behind_by(n: Nat, +x: Play.Session, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +next = frame(x, False{})
      behind_by(k, next, F32.max(most, F32.abs((rise(next) - V.y(feet(next)) : F32))))

def eased(n: Nat, +e: Fo.Eased, +step: F32) -> F32:
  match n:
    case 0n:
      Fo.at(e)
    case 1n+k:
      eased(k, Fo.ease(e, 1.0, 0.5, step), step)

# The most n frames of a spring thrown at its goal get past it.
def past(n: Nat, +e: Fo.Eased, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +next = Fo.ease(e, 1.0, 0.5, dt())
      past(k, next, F32.max(most, Fo.at(next)))

def square(+x: F32, +z: F32) -> So.Solid:
  So.Solid{V.Vector{x, 1.0, z}, V.Vector{1.0, 0.0, 0.0}, V.Vector{0.0, 1.0, 0.0}, V.Vector{0.0, 0.0, 1.0}, V.Vector{0.5, 0.5, 0.5}, 0.0}

def ahead(+s: So.Solid) -> F32:
  Fo.clear([s], Hi.flat(), V.Vector{0.0, 1.0, 0.0}, V.Vector{0.0, 0.0, 1.0}, 5.0)

# The hero at meter (x, z) of a Landscape with hills 20 m high and 96 m wide.
def land() -> Ls.Landscape: Ls.Landscape{256.0, 20.0, 96.0, False{}}

def hilly(+x: F32, +z: F32) -> S.Scene:
  S.scene([S.actor("Hero", Tr.at(V.Vector{x, 0.0, z}), S.Rigged{Mannequin.figure()}),
    S.with_components(S.actor("Ground", Tr.identity(), S.Hidden{}), [Comp.Component.Landscape{land()}])])

def ground(+p: V.Vector) -> F32:
  Hi.at(Hi.Ground.Hills{Hi.area(Pl.origin(), land())}, Pl.at(p))

# The least the camera is above the ground, and the most the feet are away from it, in n frames.
def above(n: Nat, +x: Play.Session, +least: F32) -> F32:
  match n:
    case 0n:
      least
    case 1n+k:
      +next = frame(x, False{})
      +eye = Cam.eye(seen(next))
      above(k, next, F32.min(least, (V.y(eye) - ground(eye) : F32)))

def off_ground(n: Nat, +x: Play.Session, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +next = frame(x, False{})
      off_ground(k, next, F32.max(most, F32.abs((V.y(feet(next)) - ground(feet(next)) : F32))))

# The character with its back against the wall, the camera pressed between the two.
def cornered() -> Play.Session:
  go(60n, Play.start(Play.edit(S.scene([hero(0.0), box(neg(0.76), 1.0, 4.0, 1.0)]))), False{})

# From in front of the character, as Play opens on it.
def facing() -> Cam.Cam:
  Cam.Cam{V.Vector{0.0, 0.0, 0.0}, 0.0, 0.2, 3.4}

def facing_go(n: Nat, +x: Play.Session) -> Play.Session:
  match n:
    case 0n:
      x
    case 1n+k:
      facing_go(k, Play.looked(Play.frame(x, dt(), False{}), facing(), dt(), False{}))

def checks() -> List<&2, Check>:
  +still : Fo.Eased = Fo.Eased{0.0, 0.0}
  +walls = go(1n, Play.start(Play.edit(wall())), False{})
  +paused = Play.pause(go(60n, playing(step_at(0.3), "KeyW"), False{}))
  [Check{"a spring is 99% there in its time", near(eased(30n, still, dt()), 0.99)},
   Check{"it is the same at 30 and at 120 frames a second", near(eased(6n, still, 0.033333335), eased(24n, still, 0.008333334))},
   Check{"thrown at its goal it does not go past it", F32.is_le(past(60n, Fo.Eased{0.0, 40.0}, 0.0), 1.0001)},
   Check{"along the ground the camera is where the character is", near(V.z(Cam.target(seen(go(60n, playing(wall(), "KeyW"), False{})))), V.z(feet(go(60n, playing(wall(), "KeyW"), False{}))))},
   Check{"a 4 cm bump does not move it", near(rise(go(120n, playing(step_at(0.04), "KeyW"), False{})), 0.0)},
   Check{"a 30 cm step does, up to the slack", near(rise(go(200n, playing(step_at(0.3), "KeyW"), False{})), 0.25)},
   Check{"with reduce motion it does not", near(rise(go(200n, playing(step_at(0.3), "KeyW"), True{})), 0.0)},
   Check{"on a step its speed never changes faster than 10 m/s² (the feet's does at 78)",
     F32.is_lt(jolt(180n, playing(step_at(0.3), "KeyW"), go(1n, playing(step_at(0.3), "KeyW"), False{}), 0.0), 10.0)},
   Check{"in a 4 m fall the character is never farther than the camera's most",
     F32.is_le(behind_by(120n, Play.start(Play.edit(S.scene([hero(4.0)]))), 0.0), (Fo.most() + 0.001 : F32))},
   Check{"nothing in the way: it is where the person put it", near(dist(go(60n, playing(step_at(0.3), "KeyW"), False{})), 3.4)},
   Check{"a wall behind brings it in front of the wall, in the first frame", near(V.z(Cam.eye(seen(walls))), neg((2.0 - Fo.probe() : F32)))},
   Check{"away from the wall it waits, then goes back all the way", (F32.is_lt(dist(go(25n, playing(wall(), "KeyW"), False{})), 2.0) && near(dist(go(360n, playing(wall(), "KeyW"), False{})), 3.4))},
   Check{"it never goes under the ground", F32.is_ge(V.y(Cam.eye(Play.camera(Play.looked(Play.start(Play.edit(step_at(0.3))), Cam.Cam{V.Vector{0.0, 0.0, 0.0}, 3.1415927, neg(0.6), 3.4}, dt(), False{}), Cam.Cam{V.Vector{0.0, 0.0, 0.0}, 3.1415927, neg(0.6), 3.4}))), (Fo.probe() - 0.001 : F32))},
   Check{"paused, its height stands still", near(rise(Play.looked(paused, behind(), 1.0, False{})), rise(paused))},
   Check{"a probe stops one radius from a box", near(ahead(square(0.0, 3.0)), (2.5 - Fo.probe() : F32))},
   Check{"it passes beside a box it does not touch", near(ahead(square(0.61, 3.0)), 5.0)},
   Check{"and not beside one it does", F32.is_lt(ahead(square(0.59, 3.0)), 2.6)},
   Check{"with its back to a wall the camera is over its head, not in its body", F32.is_gt(V.y(Cam.eye(seen(cornered()))), (Fo.head() + Fo.probe() : F32))},
   Check{"and still in front of the wall", F32.is_gt(V.z(Cam.eye(seen(cornered()))), neg(0.26))},
   Check{"under a low ceiling it looks no higher than the ceiling", F32.is_le(Fo.lift(0.2, 0.3), 0.3)},
   Check{"from far enough to see the whole body it looks at the hips", near(Fo.lift(Fo.whole(), 5.0), 0.0)},
   Check{"W walks away from the person, though they see the character's face", F32.is_lt(V.z(feet(facing_go(120n, playing(step_at(0.3), "KeyW")))), neg(1.0))},
   Check{"S walks toward them", F32.is_gt(V.z(feet(facing_go(60n, playing(step_at(0.3), "KeyS")))), 0.9)},
   Check{"over hills the camera is never in the ground", F32.is_gt(above(600n, playing(hilly(30.0, 30.0), "w"), 100.0), 0.05)},
   Check{"over hills the feet are on the ground in every frame, the first one too", F32.is_lt(off_ground(600n, playing(hilly(30.0, 30.0), "w"), 0.0), 0.005)},
   Check{"a hill behind the character brings the camera closer, and flat ground does not",
     (F32.is_lt(Fo.clear([], Hi.Under{Hi.Ground.Hills{Hi.area(Pl.origin(), land())}, Pl.origin()}, V.Vector{0.0, 1.0, 0.0}, V.Vector{0.70710677, 0.0, 0.70710677}, 100.0), 99.0)
       && near(Fo.clear([], Hi.flat(), V.Vector{0.0, 1.0, 0.0}, V.Vector{0.70710677, 0.0, 0.70710677}, 100.0), 100.0))}]
