# Regression checks for hierarchy changes and large-world Transform access.
#
# Limits now:
# - Numeric checks use the tolerance already used by the core Transform tests.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Engine/Scene/spatial.bend as Sp
import ../../Engine/Source/Runtime/Engine/Scene/hierarchy.bend as H
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../Engine/Source/Runtime/Scripting/world.bend as W
import ../../Engine/Source/Runtime/Scripting/transform.bend as transform
import ../../Engine/Source/Runtime/Scripting/transform_command.bend as Cmd
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend as Sched
import ../../Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend as Life

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: V.Vector, +b: V.Vector) -> Bool:
  F32.is_le(V.dist(a, b), 0.0001)

def base() -> S.Scene:
  S.scene([S.actor("Parent", Tr.with_scale(Tr.identity(), V.Vector{100.0, 100.0, 100.0}), S.Hidden{}),
           S.actor("Child", Tr.at(V.Vector{10.0, 0.0, 0.0}), S.Hidden{})])

def bound(+s: S.Scene) -> S.Scene:
  H.reparent(s, S.id(S.at(s, 1)), S.id(S.at(s, 0)))

def at(+s: S.Scene, +i: U32) -> Sp.Pose:
  H.world(s, S.at(s, i))

def meters(+s: S.Scene, +i: U32) -> V.Vector:
  Pl.delta(Pl.origin(), Sp.position(at(s, i)))

def large() -> Pl.Place:
  Pl.Place{(Pl.center() + 100000 : U32), Pl.center(), V.Vector{1023.75, 2.0, 4.0}}

def moved(+s: S.Scene) -> S.Scene:
  Cmd.apply(s, Cmd.Command{S.id(S.at(s, 0)), Cmd.Write.Position{Pl.move(large(), V.Vector{0.5, 0.0, 0.0})}})

def uneven() -> S.Scene:
  +parent = S.actor("Parent", Tr.with_scale(Tr.identity(), V.Vector{2.0, 1.0, 1.0}), S.Hidden{})
  +child = S.actor("Child", Tr.with_rotation(Tr.identity(), Q.from_degrees(V.Vector{0.0, 45.0, 0.0})), S.Hidden{})
  bound(S.scene([parent, child]))

def Test.is_start(c: Life.Call) -> Bool:
  match c:
    case Life.Start{}:
      True{}
    case _:
      False{}

# The Writer, in its start: it reads where the target is, and writes it somewhere else.
def Test.wrote(start: Bool, +game_object: GameObject.GameObject, +script: Script.Script, +state: Val.Value) -> GameObject.GameObject & Script.Script & Val.Value:
  match start:
    case True{}:
      +target : Id.Id = Id.Id{0, 0}
      +seen = W.position_of(GameObject.world(game_object), target, V.Vector{0.0, 0.0, 0.0})
      (transform.setPositionOf(game_object, target, Pl.at(V.Vector{2.0, 0.0, 0.0})), script, Val.Value.Num{V.x(seen)})
    case False{}:
      (game_object, script, state)

# What stands for a project's registry: the one script, and it declares no tick function.
def writer(+n: String, +c: Life.Call, +game_object: GameObject.GameObject, +script: Script.Script, +state: Val.Value) -> GameObject.GameObject & Script.Script & Val.Value:
  Test.wrote(Test.is_start(c), game_object, script, state)

def declared(+n: String) -> Life.Declared:
  Life.Declared{[], False{}}

def Test.ended(r: S.Scene & Sched.Frame) -> S.Scene:
  (+s, f) = r
  Sched.closed(~writer, ~declared, s, [], f)

# One frame of the scheduler: the Writer wakes and starts.
def writes() -> S.Scene:
  +s = base()
  +client = S.with_scripts(S.at(s, 1), [At.of("Writer", Val.Value.Num{0.0})])
  Test.ended(Sched.opened(~writer, ~declared, S.put(s, 1, client), [], 0.0, 1, Sched.none()))

def readback(+s: S.Scene) -> F32:
  Val.num(At.fields(At.nth(S.scripts(S.at(s, 1)), 0)))

def first_id(xs: List<&2, Id.Id>) -> Id.Id:
  match xs:
    case Nil{}:
      Id.none()
    case Con{h, _}:
      h

def checks() -> List<&2, Check>:
  +orig = base()
  +s = bound(orig)
  +child = S.at(s, 1)
  +parent = S.at(s, 0)
  +detached = H.reparent(s, S.id(child), Id.none())
  +transformed = Cmd.apply(s, Cmd.Command{S.id(parent), Cmd.Write.Rotation{Q.from_degrees(V.Vector{0.0, 90.0, 0.0})}})
  +distant = moved(orig)
  +context = GameObject.of(S.at(distant, 0), W.of(distant), False{})
  +hidden = S.put(s, 0, S.with_enabled(parent, False{}))
  +written = writes()
  +saved = Save.restore_spatial([Save.SpatialRow{1, "Child", 0, "Parent", S.root_position(child), False{}}], S.put(orig, 1, S.with_place(S.at(orig, 1), S.place(child))))
  +reordered = Save.restore_spatial(
    [Save.SpatialRow{1, "Child", 0, "Parent", S.root_position(child), True{}},
     Save.SpatialRow{0, "Parent", Id.index(Id.none()), "", S.root_position(parent), True{}}], orig)
  [Check{"parenting leaves the world pose and converts local scale", (Id.same(S.parent(child), S.id(parent)) && close(Tr.scale(S.place(child)), V.Vector{0.01, 0.01, 0.01}) && close(meters(s, 1), meters(orig, 1)))},
   Check{"detaching recovers world position and scale", (close(meters(detached, 1), meters(orig, 1)) && close(Tr.scale(S.place(S.at(detached, 1))), V.Vector{1.0, 1.0, 1.0}))},
   Check{"rotating the parent moves the child in world space", close(meters(transformed, 1), V.Vector{0.0, 0.0, (0.0 - 10.0 : F32)})},
   Check{"parenting through a descendant would make a cycle", Id.is_none(S.parent(S.at(H.reparent(s, S.id(parent), S.id(child)), 0)))},
   Check{"delete cascades through the hierarchy", Nat.is_eq(S.count(S.remove(s, S.id(parent))), 0n)},
   Check{"a hidden parent's child is inactive", Bool.not(H.enabled(hidden, S.at(hidden, 1)))},
   Check{"an unrepresentable relative pose falls back to the root", Id.is_none(S.parent(S.at(uneven(), 1)))},
   Check{"save restores parent, local values and visibility", (Id.same(S.parent(S.at(saved, 1)), S.id(S.at(saved, 0))) && close(meters(saved, 1), meters(s, 1)) && Bool.not(S.enabled(S.at(saved, 1))))},
   Check{"spatial rows restore display order without changing storage indices",
     (Id.same(first_id(S.order(reordered)), S.id(S.at(reordered, 1))) && String.eq(S.name(S.at(reordered, 0)), "Parent") &&
       Id.same(S.parent(S.at(reordered, 1)), S.id(S.at(reordered, 0))))},
   Check{"spatial rows are written in display order with their original indices",
     String.contains(Save.spatial_text(reordered), "[Save.SpatialRow{1, \"Child\"")},
   Check{"the writer reads the pass's snapshot and moves a scriptless target after the pass", (F32.is_eq(readback(written), 0.0) && close(meters(written, 0), V.Vector{2.0, 0.0, 0.0}))},
   Check{"world coordinates retain sub-meter precision across distant cells", close(Pl.delta(large(), transform.position(context)), V.Vector{0.5, 0.0, 0.0})},
   Check{"forward stays a unit vector under scale", close(transform.forward(context), V.Vector{0.0, 0.0, 1.0})}]
