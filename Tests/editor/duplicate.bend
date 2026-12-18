# Regression checks for copying a Hierarchy branch and its components.
#
# Limits now:
# - Browser key handling and reloading the generated save are checked separately.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Editor/hierarchy/rename.bend as Rn
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Renderer/primitives.bend as Prim
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Projects/prefabs.bend as Pre

type Check is Data:
  Check{name: String, ok: Bool}

def id(+i: U32) -> Id.Id:
  Id.Id{i, 0}

def local() -> Tr.Transform:
  Tr.Transform{V.Vector{2.0, 3.0, 4.0}, Q.Quat{0.0, 0.0, 0.0, 1.0}, V.Vector{1.0, 2.0, 3.0}}

def under(+t: S.Actor, +parent: U32, +on: Bool) -> S.Actor:
  S.with_spatial(t, local(), S.Spatial{id(parent), S.root_position(t), on})

def base(+name: String) -> S.Scene:
  +root = S.actor(name, Tr.identity(), Pre.look(Pre.Prefab.Mesh{Prim.Primitive.Cube{}}))
  +sensor = under(S.actor("Sensor", Tr.identity(), S.Hidden{}), 1, False{})
  +fields : Val.Value = Val.Value.Rec{["child", "outside", "speed", "other"],
    [Val.Value.Ref{id(2)}, Val.Value.Ref{id(0)}, Val.Value.Num{3.5}, Val.Value.Ref{id(5)}]}
  +back : At.Attached = At.Attached{"Watcher", Val.Value.Rec{["child"], [Val.Value.Ref{id(2)}]}}
  S.with_order(S.scene([
    S.actor("Group", Tr.identity(), S.Hidden{}),
    S.with_scripts(under(root, 0, True{}), [At.Attached{"Watcher", fields}]),
    S.with_tags(sensor, ["Trigger"]),
    under(S.actor("Relay", Tr.identity(), S.Hidden{}), 1, True{}),
    under(S.actor("End", Tr.identity(), S.Hidden{}), 2, True{}),
    S.with_scripts(under(S.actor("After", Tr.identity(), S.Hidden{}), 0, True{}), [back])]),
    [id(0), id(1), id(5), id(3), id(2), id(4)])

def state_of(up: Web.Update<W.St, W.Ev>) -> W.St:
  match up:
    case Web.update{st, _}:
      st

def open_on(+s: S.Scene) -> W.St:
  state_of(Work.start_with_base(s, False{}, A.none(), [],
    [R.Rule{"Sensor", R.Trigger.Started{}, R.Response.Turn{1.0}}], False{}, "Test", "test", "Test", [], [], [], [], s))

def send(+st: W.St, +ev: W.Ev) -> W.St:
  state_of(Work.on_event(ev, st))

def at(+st: W.St, +i: U32) -> S.Actor:
  S.at(W.scene(st), i)

def shortcut(ev: Maybe<&2, W.Ev>, +st: W.St) -> W.St:
  match ev:
    case Some{e}:
      send(st, e)
    case None{}:
      st

def control_d(+st: W.St) -> W.St:
  shortcut(Work.hierarchy_shortcut(st, "d", True{}, False{}, False{}, False{}), st)

def order_is(ids: List<&2, Id.Id>, ns: List<&2, U32>) -> Bool:
  match ids ns:
    case Nil{} Nil{}:
      True{}
    case Con{h, t} Con{n, rest}:
      (Id.same(h, id(n)) && order_is(t, rest))
    case _ _:
      False{}

def has_rule(rs: List<&2, R.Rule>, +name: String) -> Bool:
  match rs:
    case Nil{}:
      False{}
    case Con{h, t}:
      (String.eq(R.actor(h), name) || has_rule(t, name))

def selects_pair(+st: W.St, +a: U32, +b: U32) -> Bool:
  +ids = W.selected_ids(st)
  (Nat.is_eq(List.length(&2, Id.Id, ids), 2n) && Id.contains(ids, id(a)) && Id.contains(ids, id(b)))

def batch_checks(+start: W.St, +source: S.Scene) -> List<&2, Check>:
  +set = send(send(send(start, W.an_actor{5}), W.h_select{1, True{}, False{}}), W.h_select{2, True{}, False{}})
  +folded = send(set, W.h_fold{id(1)})
  +batch = control_d(folded)
  +menu = send(folded, W.h_menu{0.0, 0.0, 0.0, id(1)})
  +via_menu = send(menu, W.h_duplicate{id(1)})
  +outside = send(set, W.h_duplicate{id(3)})
  +again = control_d(batch)
  +forward = At.fields(At.nth(S.scripts(at(batch, 6)), 0))
  +back = At.fields(At.nth(S.scripts(at(batch, 10)), 0))
  +saved = Work.save_text(batch, source, W.scene(batch))
  [Check{"The shortcut duplicates disjoint branches and each folded or explicitly selected descendant once",
     (Nat.is_eq(S.count(W.scene(batch)), 11n) && Id.same(S.parent(at(batch, 8)), id(6)) &&
      Id.same(S.parent(at(batch, 9)), id(8)) && order_is(S.order(W.scene(batch)), [0, 1, 6, 5, 10, 3, 2, 4, 7, 8, 9]))},
   Check{"The copy of the active branch root is active and the other copied roots are selected",
     (selects_pair(batch, 6, 10) && U32.is_eq(W.selected(batch), 6) && selects_pair(again, 11, 15) &&
      Nat.is_eq(S.count(W.scene(again)), 16n) && U32.is_eq(W.built(W.cut(batch)), (W.built(W.cut(set)) + 1 : U32)))},
   Check{"References in both directions between copied branches follow the copies and save by their new names",
     (Id.same(Val.ref(Val.at(forward, "other")), id(10)) && Id.same(Val.ref(Val.at(back, "child")), id(8)) &&
      Id.same(Val.ref(Val.at(forward, "outside")), id(0)) && String.contains(saved, "Val.Value.Named{\"After (1)\"}") &&
      String.contains(saved, "Val.Value.Named{\"Sensor (1)\"}"))},
   Check{"The menu duplicates all selected branches from a selected row and only the clicked branch outside the selection",
     (selects_pair(via_menu, 6, 10) && Nat.is_eq(S.count(W.scene(via_menu)), 11n) &&
      Nat.is_eq(S.count(W.scene(outside)), 7n) && String.eq(S.name(at(outside, 6)), "Relay (1)") &&
      Id.same(S.parent(at(outside, 6)), id(1)))}]

def checks() -> List<&2, Check>:
  +source = base("Door")
  +start = open_on(source)
  +folded = send(start, W.h_fold{id(1)})
  +copied = send(folded, W.h_duplicate{id(1)})
  +second = control_d(copied)
  +copy = at(copied, 6)
  +sensor = at(copied, 8)
  +fields = At.fields(At.nth(S.scripts(copy), 0))
  +draft = send(copied, W.h_rename{id(6)})
  +playing = send(copied, W.p_play{})
  +removed = send(send(copied, W.an_actor{1}), W.h_delete{})
  +c = W.cut(removed)
  +restored = Pre.add(Save.without(source, W.removed(c)), source, W.made(c))
  +long_copy = send(open_on(base(String.repeat("😀", 511n) ++ "x")), W.h_duplicate{id(1)})
  +prefab = send(start, W.h_make{0})
  +prefab_copy = control_d(prefab)
  +saved = Work.save_text(removed, source, W.scene(removed))
  +single : List<&2, Check> = [Check{"Duplicate targets the requested object and selects its copy in the same parent",
     (Nat.is_eq(S.count(W.scene(copied)), 10n) && U32.is_eq(W.selected(copied), 6) &&
      Id.same(S.id(copy), id(6)) && Id.same(S.parent(copy), id(0)) && S.is_shown(copy) &&
      String.eq(S.name(copy), "Door (1)") && W.dirty(copied))},
   Check{"A folded branch includes its descendants, in sibling order, after the original",
     (order_is(S.order(W.scene(copied)), [0, 1, 6, 5, 3, 2, 4, 7, 8, 9]) &&
      Id.same(S.parent(at(copied, 7)), id(6)) && Id.same(S.parent(sensor), id(6)) &&
      Id.same(S.parent(at(copied, 9)), id(8)))},
   Check{"Copied components preserve transforms, enabled state, tags, rules and field values",
     (Save.same_place(S.place(sensor), local()) && Bool.not(S.enabled(sensor)) &&
      S.has_tag(sensor, "Trigger") && has_rule(W.rules(copied), "Sensor (1)") &&
      F32.is_eq(Val.num(Val.at(fields, "speed")), 3.5))},
   Check{"References to descendants follow the new ids and references outside keep their targets",
     (Id.same(Val.ref(Val.at(fields, "child")), id(8)) && Id.same(Val.ref(Val.at(fields, "outside")), id(0)))},
   Check{"Ctrl+D duplicates the selection and continues the numbering",
     (String.eq(S.name(at(second, 10)), "Door (2)") && U32.is_eq(W.selected(second), 10))},
   Check{"Duplication is disabled during inline rename and Play",
     (Nat.is_eq(S.count(W.scene(control_d(draft))), 10n) &&
      Nat.is_eq(S.count(W.scene(send(playing, W.h_duplicate{id(6)}))), 10n))},
   Check{"Authored copies use the base look after the original is deleted and save the new references",
     (S.is_shown(S.at(restored, 2)) && String.contains(saved, "Pre.Copied{\"Door (1)\", 1, \"Door\"") &&
      String.contains(saved, "Val.Value.Named{\"Sensor (1)\"}"))},
   Check{"Editor-created copies use the original prefab recipe",
     String.contains(Work.save_text(prefab_copy, source, W.scene(prefab_copy)), "Pre.Made{\"Empty (1)\", Pre.Prefab.Empty{}")},
   Check{"The suffix fits the hierarchy's UTF-16 name limit without splitting characters",
     String.is_empty(Rn.problem(S.name(at(long_copy, 6)), False{}))}]
  List.append(&2, Check, single, batch_checks(start, source))
