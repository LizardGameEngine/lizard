# Numerical tests of Engine/Source/Runtime/Play/authority.bend: a machine that keeps up walks everyone in every tick
# as before; one that falls behind walks the far ones less often, and draws them between two walks.
#
# Limits now:
# - Everyone walks along +Z with the same keys; nobody turns, and nobody stops but against a wall.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Source/Runtime/Animation/locomotion.bend as Loco
import ../../Engine/Source/Runtime/Play/authority.bend as Auth
import ../../Engine/Source/Runtime/Play/tick.bend as Tick
import ../../Engine/Source/Runtime/Play/play.bend as Play
import ../../Engine/Content/Mannequin/scene.bend as Mannequin
import ../../Engine/Source/Runtime/Engine/Components/collider.bend as Col

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32, +by: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), by)

def same3(+a: V.Vector, +b: V.Vector) -> Bool:
  (F32.is_eq(V.x(a), V.x(b)) && F32.is_eq(V.y(a), V.y(b)) && F32.is_eq(V.z(a), V.z(b)))

def person(+name: String, +x: F32) -> S.Actor:
  S.actor(name, Tr.at(V.Vector{x, 0.0, 0.0}), S.Rigged{Mannequin.figure()})

# A box 4 m wide whose near side is 1.5 m ahead of x.
def crate(+x: F32) -> S.Actor:
  S.with_components(S.actor("Crate", Tr.at(V.Vector{x, 0.5, 2.0}), S.Hidden{}), [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Box{V.Vector{4.0, 1.0, 1.0}}}}])

# Mine, one 3 m to its side (near) and one 30 m to its side (far).
def three() -> S.Scene:
  S.scene([person("Mine", 0.0), person("Near", 3.0), person("Far", 30.0)])

def walled() -> S.Scene:
  S.scene([person("Mine", 0.0), person("Far", 30.0), crate(30.0)])

def forward() -> Loco.Input:
  Loco.Input{0.0, 1.0}

def at(+s: S.Scene, +i: U32) -> V.Vector:
  Tr.position(S.place(S.at(s, i)))

# n ticks as before: everyone walks in every tick.
def every(n: Nat, +s: S.Scene) -> S.Scene:
  match n:
    case 0n:
      s
    case 1n+k:
      every(k, Loco.drive(s, forward(), Tick.step()))

# A scene in Play, and its server.
type Played is Data:
  Played{scene: S.Scene, server: Auth.Server}

def played(n: Nat, +p: Played) -> Played:
  match n:
    case 0n:
      p
    case 1n+k:
      Played{+s, +v} = p
      played(k, Played{Auth.drive(s, forward(), v), Auth.ticked(v, s)})

# Frames late by a tick each: the machine falls behind.
def behind(n: Nat, +v: Auth.Server) -> Auth.Server:
  match n:
    case 0n:
      v
    case 1n+k:
      behind(k, Auth.took(v, 0.05, Tick.step()))

# n frames that kept up, of one tick each.
def keeping(n: Nat, +v: Auth.Server) -> Auth.Server:
  match n:
    case 0n:
      v
    case 1n+k:
      keeping(k, Auth.took(v, 0.002, Tick.step()))

def kept_up(n: Nat, +s: S.Scene) -> Played:
  played(n, Played{s, Auth.none()})

def fallen(n: Nat, +s: S.Scene) -> Played:
  played(n, Played{s, behind(2n, Auth.none())})

def scene_of(+p: Played) -> S.Scene:
  Played{s, _} = p
  s

def drawn(+p: Played) -> S.Scene:
  Played{s, v} = p
  Auth.shown(s, v)

# The most actor i is drawn moving from one tick to the next, in n ticks; `was` is where it was drawn.
def most_step(n: Nat, +p: Played, +was: V.Vector, +i: U32, +most: F32) -> F32:
  match n:
    case 0n:
      most
    case 1n+k:
      +now = at(drawn(p), i)
      most_step(k, played(1n, p), now, i, F32.max(most, V.dist(now, was)))

def most_from(n: Nat, +p: Played, +i: U32) -> F32:
  most_step(n, played(1n, p), at(drawn(p), i), i, 0.0)

def speed_of(+s: S.Scene, +i: U32) -> F32:
  Fig.param(S.figure(S.look(S.at(s, i))), "speed")

# All three where every tick would have them.
def all_as_before(+a: S.Scene, +b: S.Scene) -> Bool:
  (same3(at(a, 0), at(b, 0)) && same3(at(a, 1), at(b, 1)) && same3(at(a, 2), at(b, 2)))

# Play, fallen behind, walking: then a change by hand.
def Test.frames(n: Nat, +x: Play.Session) -> Play.Session:
  match n:
    case 0n:
      x
    case 1n+k:
      Test.frames(k, Play.took(Play.frame(x, Tick.step(), False{}), 0.05, Tick.step()))

def in_play() -> Play.Session:
  Test.frames(4n, Play.key(Play.start(Play.edit(three())), "KeyW", True{}))

def moved_far(+s: S.Scene) -> S.Scene:
  S.put(s, 2, S.with_place(S.at(s, 2), Tr.at(V.Vector{30.0, 0.0, 9.0})))

# The machine catches up: two whole seconds that keep up, from every 3 ticks back to every tick.
def caught_up(+p: Played) -> Played:
  Played{s, v} = p
  Played{s, keeping(130n, v)}

# The most the far one is drawn moving in a tick, across the machine catching up after `n` ticks.
def most_across(n: Nat) -> F32:
  +p = fallen(n, three())
  most_step(60n, played(1n, caught_up(p)), at(drawn(p), 2), 2, 0.0)

def cleared_shows(+p: Played) -> Bool:
  Played{s, v} = p
  all_as_before(Auth.shown(s, Auth.cleared(v)), s)

def checks() -> List<&2, Check>:
  +before = every(60n, three())
  +one = fallen(1n, three())
  +two = fallen(2n, three())
  +second = fallen(60n, three())
  +stopped = scene_of(fallen(180n, walled()))
  +x = in_play()
  [Check{"a machine that keeps up walks everyone in every tick, exactly as before", all_as_before(scene_of(kept_up(60n, three())), before)},
   Check{"and draws them where they are", all_as_before(drawn(kept_up(60n, three())), before)},
   Check{"a frame longer than a tick asks for a walk every 2 ticks", U32.is_eq(Auth.want(behind(1n, Auth.none())), 2)},
   Check{"two ask for every 3", U32.is_eq(Auth.want(behind(2n, Auth.none())), 3)},
   Check{"and never more than 3, Quake III's 20 a second", U32.is_eq(Auth.want(behind(9n, Auth.none())), 3)},
   Check{"most of a second that keeps up changes nothing", U32.is_eq(Auth.want(keeping(50n, behind(2n, Auth.none()))), 3)},
   Check{"a whole second lowers it by one", U32.is_eq(Auth.want(keeping(61n, behind(2n, Auth.none()))), 2)},
   Check{"a late frame in between starts the second again", U32.is_eq(Auth.want(keeping(40n, behind(1n, keeping(40n, behind(2n, Auth.none()))))), 3)},
   Check{"fallen behind, mine still walks as before", same3(at(scene_of(second), 0), at(before, 0))},
   Check{"so does one within 10 m of it", same3(at(scene_of(second), 1), at(before, 1))},
   Check{"a far one walks in the first tick", F32.is_gt(V.z(at(scene_of(one), 2)), 0.0)},
   Check{"and not in the next", same3(at(scene_of(two), 2), at(scene_of(one), 2))},
   Check{"in a second it goes as far as in every tick, to 2.5 cm", close(V.z(at(scene_of(second), 2)), V.z(at(before, 2)), 0.025)},
   Check{"and walks as fast", close(speed_of(scene_of(second), 2), speed_of(before, 2), 0.01)},
   Check{"after its walk it is drawn a third of the way from where it was", close(V.z(at(drawn(one), 2)), (V.z(at(scene_of(one), 2)) / 3.0 : F32), 0.00001)},
   Check{"mine and the near one are drawn where they are", (same3(at(drawn(one), 0), at(scene_of(one), 0)) && same3(at(drawn(one), 1), at(scene_of(one), 1)))},
   Check{"just before its next walk it is drawn where it is", same3(at(drawn(fallen(3n, three())), 2), at(scene_of(fallen(3n, three())), 2))},
   Check{"it is never drawn moving more than a tick of the walk at once", F32.is_lt(most_from(120n, fallen(30n, three()), 2), (1.3 * Tick.step() * 1.05 : F32))},
   Check{"caught up, it walks in every tick again", U32.is_eq(Auth.want(keeping(130n, behind(2n, Auth.none()))), 1)},
   Check{"and is never drawn jumping when that changes, whenever in its walk", (F32.is_lt(most_across(30n), (1.3 * Tick.step() * 1.05 : F32)) && F32.is_lt(most_across(31n), (1.3 * Tick.step() * 1.05 : F32)) && F32.is_lt(most_across(32n), (1.3 * Tick.step() * 1.05 : F32)))},
   Check{"it stops at a wall where it would in every tick, to 1 cm", close(V.z(at(stopped, 1)), (1.5 - 0.24461909 : F32), 0.01)},
   Check{"and stands there", close(speed_of(stopped, 1), 0.0, 0.001)},
   Check{"fallen behind, a far one is drawn in the past", F32.is_lt(V.z(at(drawn(fallen(4n, three())), 2)), V.z(at(scene_of(fallen(4n, three())), 2)))},
   Check{"changed by hand, it is drawn where it is: it does not glide", cleared_shows(fallen(4n, three()))},
   Check{"in Play, moved by hand, it is drawn where it was put", same3(at(Play.shown(Play.with_scene(x, moved_far(Play.shown(x)))), 2), V.Vector{30.0, 0.0, 9.0})}]
