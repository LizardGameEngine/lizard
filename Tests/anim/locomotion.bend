# Numerical tests of Engine/Source/Runtime/Animation/locomotion.bend on the Character project's arm, and on the
# standard character among colliders.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Source/Runtime/Animation/locomotion.bend as Loco
import ../../Projects/character/scenes/Character.bend as Ch
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Input/keyboard.bend as Kb
import ../../Engine/Content/Mannequin/scene.bend as Mannequin
import ../../Engine/Source/Runtime/Engine/Components/collider.bend as Col

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

def close3(+a: V.Vector, +b: V.Vector) -> Bool:
  (close(V.x(a), V.x(b)) && close(V.y(a), V.y(b)) && close(V.z(a), V.z(b)))

def place(+s: S.Scene) -> Tr.Transform:
  S.place(S.at(s, 0))

def speed(+s: S.Scene) -> F32:
  Fig.param(S.figure(S.look(S.at(s, 0))), "speed")

# n frames of 0.1 s each, asked to go toward (x, z).
def run(fuel: Nat, +s: S.Scene, +x: F32, +z: F32) -> S.Scene:
  match fuel:
    case 0n:
      s
    case 1n+k:
      run(k, Loco.drive(s, Loco.Input{x, z}, 0.1), x, z)

def start() -> S.Scene:
  Ch.start()

def neg(+x: F32) -> F32: (0.0 - x : F32)

# The standard character, and a box 4 m wide that starts 1.5 m ahead of it, `tall` meters tall.
def hero() -> S.Actor:
  S.actor("Hero", Tr.identity(), S.Rigged{Mannequin.figure()})

def crate(+tall: F32) -> S.Actor:
  S.with_components(S.actor("Crate", Tr.at(V.Vector{0.0, (tall / 2.0 : F32), 2.0}), S.Hidden{}), [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Box{V.Vector{4.0, tall, 1.0}}}}])

# n ticks asked to go along +Z.
def ahead(n: Nat, +s: S.Scene) -> S.Scene:
  match n:
    case 0n:
      s
    case 1n+k:
      ahead(k, Loco.drive(s, Loco.Input{0.0, 1.0}, 0.016666668))

def stood(+s: S.Scene) -> V.Vector:
  Tr.position(place(s))

# Both 50 km east of the World's origin.
def far(+t: S.Actor) -> S.Actor:
  S.with_root_position(t, Pl.move(Pl.at(Tr.position(S.place(t))), V.Vector{50000.0, 0.0, 0.0}))

def goes(+i: Loco.Input, +x: F32, +z: F32) -> Bool:
  Loco.Input{a, b} = i
  (close(a, x) && close(b, z))

def keys(+codes: List<&2, String>) -> Kb.Keyboard:
  match codes:
    case Nil{}:
      Kb.empty()
    case Con{c, t}:
      Kb.feed_web(keys(t), c, True{})

# What those keys ask for when the person looks along `ahead`.
def asked(+codes: List<&2, String>, +ahead: V.Vector) -> Loco.Input:
  Loco.read(keys(codes), [Loco.context()], ahead)

# The most a step of n ticks toward (x, z) goes anywhere but where the character faces.
def slide(n: Nat, +s: S.Scene, +x: F32, +z: F32, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +next = Loco.drive(s, Loco.Input{x, z}, 0.016666668)
      +by = V.sub(Tr.position(place(next)), Tr.position(place(s)))
      +h = Loco.heading(place(next))
      +off = F32.sqrt(V.dot(by, by))
      slide(k, next, x, z, F32.max(most, (off - V.dot(by, Loco.ahead(h)) : F32)))

def checks() -> List<&2, Check>:
  +stopped = ahead(180n, S.scene([hero(), crate(1.0)]))
  +child = S.with_spatial(crate(1.0), S.place(crate(1.0)), S.Spatial{Id.Id{0, 0}, Pl.origin(), True{}})
  [Check{"holding Walk for a second reaches the walk's speed, 1.3 m/s",
     close(speed(run(10n, start(), 0.0, 1.0)), 1.3)},
   Check{"letting go for a second slows the character to a stop",
     close(speed(run(10n, run(10n, start(), 0.0, 1.0), 0.0, 0.0)), 0.0)},
   Check{"asked to go where it faces, it goes there, never sideways",
     close(V.x(Tr.position(place(run(10n, start(), 0.0, 1.0)))), 0.0)},
   Check{"asked to go behind it, it turns around and goes, facing where it goes",
     (close(F32.cos(Loco.heading(place(run(20n, start(), 0.0, neg(1.0))))), neg(1.0)) && F32.is_lt(V.z(Tr.position(place(run(20n, start(), 0.0, neg(1.0))))), neg(1.0)))},
   Check{"turning around it never slides: it only goes where it faces",
     F32.is_lt(slide(60n, ahead(60n, S.scene([hero()])), 0.3, neg(0.9), 0.0), 0.0001)},
   Check{"half a turn takes half a second", close(F32.cos(Loco.heading(place(run(5n, start(), 0.0, neg(1.0))))), neg(1.0))},
   Check{"it turns the short way", F32.is_lt(Loco.heading(place(run(1n, start(), neg(1.0), 0.0))), 0.0)},
   Check{"seen from behind, W goes away, S comes, A goes left and D right",
     (goes(asked(["KeyW"], V.Vector{0.0, 0.0, 1.0}), 0.0, 1.0) && goes(asked(["KeyS"], V.Vector{0.0, 0.0, 1.0}), 0.0, neg(1.0))
       && goes(asked(["KeyA"], V.Vector{0.0, 0.0, 1.0}), 1.0, 0.0) && goes(asked(["KeyD"], V.Vector{0.0, 0.0, 1.0}), neg(1.0), 0.0))},
   Check{"seen from its front, they are the same for the person: the other way for it",
     (goes(asked(["KeyW"], V.Vector{0.0, 0.0, neg(1.0)}), 0.0, neg(1.0)) && goes(asked(["KeyD"], V.Vector{0.0, 0.0, neg(1.0)}), 1.0, 0.0))},
   Check{"two keys go between them, no faster",
     goes(asked(["KeyW", "KeyD"], V.Vector{0.0, 0.0, 1.0}), neg(0.70710677), 0.70710677)},
   Check{"an actor with a Collider stops the character at its radius, and it comes to stand",
     (close(V.z(stood(stopped)), (1.5 - 0.24461909 : F32)) && close(speed(stopped), 0.0))},
   Check{"the same actor without a Collider is walked through",
     F32.is_gt(V.z(stood(ahead(180n, S.scene([hero(), S.with_components(crate(1.0), [])])))), 3.0)},
   Check{"a disabled actor is walked through",
     F32.is_gt(V.z(stood(ahead(180n, S.scene([hero(), S.with_enabled(crate(1.0), False{})])))), 3.0)},
   Check{"a character never meets what it carries", F32.is_gt(V.z(stood(ahead(180n, S.scene([hero(), child])))), 3.0)},
   Check{"a low box is stepped on", close(V.y(stood(ahead(100n, S.scene([hero(), crate(0.3)])))), 0.3)},
   Check{"50 km from the origin the box stops it at the same place",
     close(V.z(Pl.local(S.root_position(S.at(ahead(180n, S.scene([far(hero()), far(crate(1.0))])), 0)))), (1.5 - 0.24461909 : F32))},
   Check{"with nothing held, nothing moves",
     close3(Tr.position(place(run(10n, start(), 0.0, 0.0))), V.Vector{0.0, 0.0, 0.0})}]
