# Regression checks for Hierarchy selection gestures and batch deletion.
#
# Limits now:
# - Browser focus, row highlighting and the Save request are checked separately.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../node_modules/bend-ui/SPEC.bend as Spec
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Projects/prefabs.bend as Pre

type Check is Data:
  Check{name: String, ok: Bool}

def id(+i: U32) -> Id.Id:
  Id.Id{i, 0}

def node(+name: String, +parent: Id.Id) -> S.Actor:
  +t = S.actor(name, Tr.identity(), S.Hidden{})
  S.with_spatial(t, S.place(t), S.Spatial{parent, S.root_position(t), True{}})

def base() -> S.Scene:
  S.with_order(S.scene([
    node("Root", Id.none()), node("Leaf", id(0)), node("Keep", Id.none()),
    node("Branch", Id.none()), node("Folded Child", id(0)), node("Second Leaf", id(3))]),
    [id(0), id(3), id(2), id(4), id(1), id(5)])

def state_of(up: Web.Update<W.St, W.Ev>) -> W.St:
  match up:
    case Web.update{st, _}:
      st

def start() -> W.St:
  +s = base()
  state_of(Work.start_with_base(s, False{}, A.none(), [],
    [R.Rule{"Leaf", R.Trigger.Started{}, R.Response.Turn{1.0}},
     R.Rule{"Keep", R.Trigger.Started{}, R.Response.Turn{2.0}}],
    False{}, "Test", "test", "Test", [], [], [], [], s))

def send(+st: W.St, +ev: W.Ev) -> W.St:
  state_of(Work.on_event(ev, st))

def toggle(+st: W.St, +i: U32) -> W.St:
  send(st, W.h_select{i, True{}, False{}})

def range(+st: W.St, +i: U32) -> W.St:
  send(st, W.h_select{i, False{}, True{}})

def includes_all(ns: List<&2, U32>, +ids: List<&2, Id.Id>) -> Bool:
  match ns:
    case Nil{}:
      True{}
    case Con{n, t}:
      (Id.contains(ids, id(n)) && includes_all(t, ids))

def selected(+st: W.St, +ns: List<&2, U32>) -> Bool:
  +ids = W.selected_ids(st)
  (Nat.is_eq(List.length(&2, Id.Id, ids), List.length(&2, U32, ns)) && includes_all(ns, ids))

def only_keep_rules(rs: List<&2, R.Rule>) -> Bool:
  match rs:
    case Con{h, Nil{}}:
      String.eq(R.actor(h), "Keep")
    case _:
      False{}

def checks() -> List<&2, Check>:
  +initial = start()
  +two = toggle(send(initial, W.an_actor{1}), 3)
  +one = toggle(two, 3)
  +none = toggle(one, 1)
  +span = range(send(initial, W.an_actor{4}), 3)
  +shrunk = send(span, Work.on_input(W.h_key{""}, Web.key{"arrowup", Spec.shift(), 0}))
  +backward = range(send(initial, W.an_actor{3}), 4)
  +folded = range(send(initial, W.h_fold{id(0)}), 3)
  +hidden = send(toggle(send(initial, W.an_actor{3}), 1), W.h_fold{id(0)})
  +made = send(initial, W.h_make{0})
  +batch = toggle(toggle(toggle(send(made, W.an_actor{0}), 1), 3), 6)
  +folded_batch = send(send(batch, W.h_fold{id(0)}), W.h_fold{id(3)})
  +deleted = send(folded_batch, W.h_key{"delete"})
  +typed = send(two, W.h_rename{id(3)})
  +removed = W.removed(W.cut(deleted))
  +restored = Save.without(base(), removed)
  +reused = send(deleted, W.h_make{0})
  +context = send(two, W.h_delete_at{id(2)})
  [Check{"Ctrl-click toggles objects and the last removal clears the active item",
     (selected(two, [1, 3]) && U32.is_eq(W.selected(two), 3) && selected(one, [1]) && selected(none, []))},
   Check{"Shift-click uses visible order in either direction and Shift+Up keeps the anchor",
     (selected(span, [4, 1, 3]) && selected(backward, [4, 1, 3]) && selected(shrunk, [4, 1]))},
   Check{"Folded rows are excluded from a new range and collapsing preserves an established selection",
     (selected(folded, [0, 3]) && selected(hidden, [1, 3]))},
   Check{"Delete removes every selected branch, including folded descendants, in one scene rebuild",
     (Nat.is_eq(S.count(W.scene(deleted)), 1n) && String.eq(S.name(S.at(W.scene(deleted), 0)), "Keep") &&
       U32.is_eq(W.built(W.cut(deleted)), (W.built(W.cut(batch)) + 1 : U32)) && W.dirty(deleted))},
   Check{"The save forgets deleted prefabs and rules and restores the surviving authored object",
     (List.is_empty(&2, Pre.Made, W.made(W.cut(deleted))) && only_keep_rules(W.rules(deleted)) &&
      Nat.is_eq(List.length(&2, String, removed), 5n) && Nat.is_eq(S.count(restored), 1n) &&
      String.eq(S.name(S.at(restored, 0)), "Keep"))},
   Check{"A second Delete leaves the unselected survivor and a recycled index gets a new id",
     (selected(deleted, []) && Nat.is_eq(S.count(W.scene(send(deleted, W.h_key{"delete"}))), 1n) &&
       Id.same(S.id(S.at(W.scene(reused), 1)), Id.Id{0, 1}))},
   Check{"The menu deletes the selection on a selected row and only the clicked row outside it",
     (Nat.is_eq(S.count(W.scene(send(batch, W.h_delete_at{id(1)}))), 1n) &&
       Nat.is_eq(S.count(W.scene(context)), 5n) &&
       Bool.not(Id.alive(S.ids(W.scene(context)), id(2))))},
   Check{"Delete leaves the scene alone when a name is being edited or Play is running",
     (Nat.is_eq(S.count(W.scene(send(typed, W.h_key{"delete"}))), 6n) &&
       Nat.is_eq(S.count(W.scene(send(send(two, W.p_play{}), W.h_key{"delete"}))), 6n))}]
