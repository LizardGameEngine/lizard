# Numerical tests of engine/anim/locomotion.bend on the Character project's arm, and on the
# standard character among colliders.

import Base
import ../../engine/core/vec.bend as V
import ../../engine/core/transform.bend as Tr
import ../../engine/scene/scene.bend as S
import ../../engine/anim/figure.bend as Fig
import ../../engine/anim/locomotion.bend as Loco
import ../../projects/character/scenes/Character.bend as Ch
import ../../engine/physics/shape.bend as Sh
import ../../engine/scene/id.bend as Id
import ../../engine/scene/part.bend as Part
import ../../engine/scene/place.bend as Pl
import ../../mannequin/scene.bend as Mannequin

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

def close3(+a: V.V3, +b: V.V3) -> Bool:
  (close(V.x(a), V.x(b)) && close(V.y(a), V.y(b)) && close(V.z(a), V.z(b)))

def place(+s: S.Scene) -> Tr.Transform:
  S.place(S.at(s, 0))

def speed(+s: S.Scene) -> F32:
  Fig.param(S.figure(S.look(S.at(s, 0))), "speed")

# n frames of 0.1 s each, with the same walk and turn held (-1 to 1).
def run(fuel: Nat, +s: S.Scene, +w: F32, +t: F32) -> S.Scene:
  match fuel:
    case 0n:
      s
    case 1n+k:
      run(k, Loco.drive(s, Loco.Input{w, t}, 0.1), w, t)

def start() -> S.Scene:
  Ch.start()

def neg(+x: F32) -> F32: (0.0 - x : F32)

# The standard character, and a box 4 m wide that starts 1.5 m ahead of it, `tall` meters tall.
def hero() -> S.Thing:
  S.thing("Hero", Tr.identity(), S.Rigged{Mannequin.figure()})

def crate(+tall: F32) -> S.Thing:
  S.with_parts(S.thing("Crate", Tr.at(V.V3{0.0, (tall / 2.0 : F32), 2.0}), S.Hidden{}), [Part.Part.Collider{V.V3{0.0, 0.0, 0.0}, Sh.Shape.Box{V.V3{4.0, tall, 1.0}}}])

# n ticks with W held.
def ahead(n: Nat, +s: S.Scene) -> S.Scene:
  match n:
    case 0n:
      s
    case 1n+k:
      ahead(k, Loco.drive(s, Loco.Input{1.0, 0.0}, 0.016666668))

def stood(+s: S.Scene) -> V.V3:
  Tr.position(place(s))

# Both 50 km east of the World's origin.
def far(+t: S.Thing) -> S.Thing:
  S.with_root_position(t, Pl.move(Pl.at(Tr.position(S.place(t))), V.V3{50000.0, 0.0, 0.0}))

def checks() -> List<&2, Check>:
  +stopped = ahead(180n, S.scene([hero(), crate(1.0)]))
  +child = S.with_spatial(crate(1.0), S.place(crate(1.0)), S.Spatial{Id.Id{0, 0}, Pl.origin(), True{}})
  [Check{"holding Walk for a second reaches the walk's speed, 1.3 m/s",
     close(speed(run(10n, start(), 1.0, 0.0)), 1.3)},
   Check{"letting go for a second slows the character to a stop",
     close(speed(run(10n, run(10n, start(), 1.0, 0.0), 0.0, 0.0)), 0.0)},
   Check{"holding Walk moves the character forward, never sideways",
     close(V.x(Tr.position(place(run(10n, start(), 1.0, 0.0)))), 0.0)},
   Check{"holding Walk back moves it along its -Z",
     F32.is_lt(V.z(Tr.position(place(run(10n, start(), neg(1.0), 0.0)))), 0.0)},
   Check{"it walks back as fast as ahead",
     close(V.z(Tr.position(place(run(20n, start(), neg(1.0), 0.0)))), neg(V.z(Tr.position(place(run(20n, start(), 1.0, 0.0))))))},
   Check{"a thing with a Collider stops the character at its radius, and it comes to stand",
     (close(V.z(stood(stopped)), (1.5 - 0.24461909 : F32)) && close(speed(stopped), 0.0))},
   Check{"the same thing without a Collider is walked through",
     F32.is_gt(V.z(stood(ahead(180n, S.scene([hero(), S.with_parts(crate(1.0), [])])))), 3.0)},
   Check{"a disabled thing is walked through",
     F32.is_gt(V.z(stood(ahead(180n, S.scene([hero(), S.with_enabled(crate(1.0), False{})])))), 3.0)},
   Check{"a character never meets what it carries", F32.is_gt(V.z(stood(ahead(180n, S.scene([hero(), child])))), 3.0)},
   Check{"a low box is stepped on", close(V.y(stood(ahead(100n, S.scene([hero(), crate(0.3)])))), 0.3)},
   Check{"50 km from the origin the box stops it at the same place",
     close(V.z(Pl.local(S.root_position(S.at(ahead(180n, S.scene([far(hero()), far(crate(1.0))])), 0)))), (1.5 - 0.24461909 : F32))},
   Check{"holding Turn left for 0.8 s turns the character 1.6 rad toward +X",
     close(Loco.heading(place(run(8n, start(), 0.0, 1.0))), 1.6)},
   Check{"with nothing held, nothing moves",
     close3(Tr.position(place(run(10n, start(), 0.0, 0.0))), V.V3{0.0, 0.0, 0.0})}]
