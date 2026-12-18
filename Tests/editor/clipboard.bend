# Regression checks for copying and pasting Hierarchy branches.
#
# Limits now:
# - Browser focus, context menus and the Save request are verified separately.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/hierarchy.bend as H
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Engine/Scene/spatial.bend as Sp
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Projects/prefabs.bend as Pre

type Check is Data:
  Check{name: String, ok: Bool}

def id(+i: U32) -> Id.Id:
  Id.Id{i, 0}

def node(+name: String, +x: F32, +parent: Id.Id, +enabled: Bool) -> S.Actor:
  +tr = Tr.at(V.Vector{x, 0.0, 0.0})
  +t = S.actor(name, tr, S.Hidden{})
  S.with_spatial(t, tr, S.Spatial{parent, S.root_position(t), enabled})

def base() -> S.Scene:
  +sensor = S.with_tags(node("Sensor", 3.0, id(1), False{}), ["trigger"])
  +follow : At.Attached = At.Attached{"Follow", Val.Value.Rec{["target", "outside", "power"],
    [Val.Value.Ref{id(2)}, Val.Value.Ref{id(5)}, Val.Value.Num{4.0}]}}
  S.scene([node("Group", 10.0, Id.none(), True{}),
    node("Door", 2.0, id(0), True{}), sensor,
    S.with_scripts(node("Light", 7.0, Id.none(), True{}), [follow]),
    node("Anchor", 5.0, id(0), True{}), node("Outside", 20.0, Id.none(), True{})])

def state_of(up: Web.Update<W.St, W.Ev>) -> W.St:
  match up:
    case Web.update{st, _}:
      st

def opened(+s: S.Scene) -> W.St:
  state_of(Work.start_with_base(s, False{}, A.none(), [],
    [R.Rule{"Light", R.Trigger.Started{}, R.Response.Turn{1.0}}], False{},
    "Test", "test", "Test", [], [], [], [], s))

def send(+st: W.St, +event: W.Ev) -> W.St:
  state_of(Work.on_event(event, st))

def apply_shortcut(event: Maybe<&2, W.Ev>, +st: W.St) -> W.St:
  match event:
    case Some{ev}:
      send(st, ev)
    case None{}:
      st

def key(+st: W.St, +name: String) -> W.St:
  apply_shortcut(Work.hierarchy_shortcut(st, name, True{}, False{}, False{}, False{}), st)

def actor(+st: W.St, +i: U32) -> S.Actor:
  S.at(W.scene(st), i)

def world_x(+st: W.St, +i: U32) -> F32:
  V.x(Pl.delta(Pl.origin(), Sp.position(H.world(W.scene(st), actor(st, i)))))

def ref_field(+t: S.Actor, +name: String) -> Id.Id:
  Val.ref(Val.at(At.fields(At.nth(S.scripts(t), 0)), name))

def checks() -> List<&2, Check>:
  +scene = base()
  +start = opened(scene)
  +set = send(send(send(start, W.an_actor{1}), W.h_select{2, True{}, False{}}), W.h_select{3, True{}, False{}})
  +copied = key(set, "c")
  +by_key = key(send(copied, W.an_actor{4}), "v")
  +by_menu = send(send(copied, W.h_menu{0.0, 0.0, 0.0, id(4)}), W.h_paste{id(4)})
  +again = key(by_key, "v")
  +clipped_door = actor(by_key, 6)
  +clipped_sensor = actor(by_key, 7)
  +clipped_light = actor(by_key, 8)
  +changed = send(send(copied, W.an_actor{2}), W.d_tag{id(2), "player"})
  +from_snapshot = send(changed, W.h_paste{Id.none()})
  +after_delete = send(send(send(copied, W.an_actor{1}), W.h_select{3, True{}, False{}}), W.h_delete{})
  +restored = key(after_delete, "v")
  +restored_door = actor(restored, 3)
  +restored_sensor = actor(restored, 4)
  +restored_light = actor(restored, 5)
  +outside = send(send(set, W.h_copy{id(4)}), W.h_paste{Id.none()})
  +empty = send(start, W.h_paste{Id.none()})
  +made = send(start, W.h_make{0})
  +made_pasted = key(send(key(made, "c"), W.h_delete{}), "v")
  +draft = send(copied, W.h_rename{id(3)})
  [Check{"Copy snapshots the selection without changing or marking the scene dirty",
     (W.has_clipboard(W.clipboard(W.cut(copied))) && Nat.is_eq(S.count(W.scene(copied)), 6n) &&
      Bool.not(W.dirty(copied)) && U32.is_eq(W.built(W.cut(copied)), W.built(W.cut(set))))},
   Check{"Both Paste commands insert the selected branches alongside the destination, with a single copy of a selected child",
     (Nat.is_eq(S.count(W.scene(by_key)), 9n) && Nat.is_eq(S.count(W.scene(by_menu)), 9n) &&
      Id.same(S.parent(clipped_door), id(0)) && Id.same(S.parent(clipped_light), id(0)) &&
      Id.same(S.parent(clipped_sensor), S.id(clipped_door)) && Id.same(S.parent(actor(by_menu, 8)), id(0)))},
   Check{"Pasting under a different parent preserves a copied root's world position and gives every copy a unique name",
     (F32.is_eq(world_x(by_key, 8), 7.0) && F32.is_eq(world_x(by_key, 7), 15.0) &&
      String.eq(S.name(clipped_door), "Door (1)") && String.eq(S.name(actor(again, 9)), "Door (2)") &&
      Nat.is_eq(S.count(W.scene(again)), 12n))},
   Check{"Cross-branch links follow each paste and external links retain their identity",
     (Id.same(ref_field(clipped_light, "target"), S.id(clipped_sensor)) &&
      Id.same(ref_field(clipped_light, "outside"), id(5)) &&
      Id.same(ref_field(actor(again, 11), "target"), S.id(actor(again, 10))))},
   Check{"Pasted rule components target the new object and are included in the scene save",
     String.contains(Work.save_text(by_key, scene, W.scene(by_key)), "R.Rule{\"Light (1)\", R.Trigger.Started{}, R.Response.Turn{1.0}}")},
   Check{"Later edits and deletion cannot change a snapshot, and restored names and generation-bearing links are saved",
     (S.has_tag(actor(from_snapshot, 7), "trigger") && Bool.not(S.enabled(restored_sensor)) &&
      String.eq(S.name(restored_door), "Door") && F32.is_eq(world_x(restored, 4), 15.0) &&
      Id.same(ref_field(restored_light, "target"), S.id(restored_sensor)) &&
      String.contains(Work.save_text(restored, scene, W.scene(restored)), "Pre.Copied{\"Door\", 1, \"Door\""))},
   Check{"Copy on an unselected row uses that row, and the clipboard keeps a deleted prefab's recipe",
     (Nat.is_eq(S.count(W.scene(outside)), 7n) && String.eq(S.name(actor(outside, 6)), "Anchor (1)") &&
      String.contains(Work.save_text(made_pasted, scene, W.scene(made_pasted)), "Pre.Made{\"Empty\", Pre.Prefab.Empty{}"))},
   Check{"An empty clipboard, a rename input and Play guard against unwanted scene changes",
     (Bool.not(W.dirty(empty)) && Nat.is_eq(S.count(W.scene(key(draft, "v"))), 6n) &&
      Nat.is_eq(S.count(W.scene(key(send(copied, W.p_play{}), "v"))), 6n))}]
