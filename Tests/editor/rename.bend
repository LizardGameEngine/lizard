# Regression checks for the Hierarchy's inline rename and persisted object identity.
#
# Limits now:
# - Browser focus and the save request are checked separately from these Bend tests.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Editor/hierarchy/rename.bend as Rn
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/hierarchy.bend as H
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Projects/prefabs.bend as Pre

type Check is Data:
  Check{name: String, ok: Bool}

def parent() -> Id.Id:
  Id.Id{0, 0}

def child() -> Id.Id:
  Id.Id{1, 0}

def base() -> S.Scene:
  +s = S.scene([S.actor("Door", Tr.identity(), S.Hidden{}), S.actor("Sensor", Tr.identity(), S.Hidden{})])
  +attached = S.with_scripts(S.at(s, 1), [At.Attached{"Watcher", Val.Value.Rec{["target"], [Val.Value.Ref{parent()}]}}])
  H.reparent(S.put(s, 1, attached), child(), parent())

def state_of(update: Web.Update<W.St, W.Ev>) -> W.St:
  match update:
    case Web.update{st, _}:
      st

def open_on(+s: S.Scene) -> W.St:
  state_of(Work.start_with_base(s, False{}, A.none(), [],
    [R.Rule{"Door", R.Trigger.Clicked{}, R.Response.Turn{1.0}}], False{}, "Test", "test", "Test", [], [], [], [], base()))

def send(+st: W.St, +event: W.Ev) -> W.St:
  state_of(Work.on_event(event, st))

def rename(+st: W.St, +id: Id.Id, +text: String) -> W.St:
  send(send(send(st, W.h_rename{id}), W.h_name{text}), W.h_rename_key{"enter"})

def named(+st: W.St, +i: U32, +name: String) -> Bool:
  String.eq(S.name(S.at(W.scene(st), i)), name)

def rule_target(rs: List<&2, R.Rule>) -> String:
  match rs:
    case Nil{}:
      ""
    case Con{r, _}:
      R.actor(r)

def made_name(xs: List<&2, Pre.Made>) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{m, _}:
      Pre.name_of(m)

def text(+st: W.St) -> String:
  Work.save_text(st, base(), W.scene(st))

def checks() -> List<&2, Check>:
  +start = open_on(base())
  +done = rename(start, parent(), "  Portão Norte  ")
  +dup = rename(start, parent(), "Sensor")
  +reopened = Save.renamed(Save.names_changed(base(), W.scene(done)), base())
  +deleted = send(open_on(reopened), W.h_delete{})
  +created = send(start, W.h_make{0})
  +made = rename(created, S.id(S.at(W.scene(created), 2)), "Camera Anchor")
  +draft = send(send(start, W.h_key{"f2"}), W.h_name{"Changed"})
  +limit = String.repeat("x", 1021n) ++ "😀"
  [Check{"F2 starts a draft and Delete in a draft does not delete an object",
     (W.renaming(W.rename(draft)) && Nat.is_eq(S.count(W.scene(send(draft, W.h_key{"delete"}))), 2n))},
   Check{"Escape cancels the draft without making the scene dirty",
     Bool.not(W.dirty(send(draft, W.h_rename_key{"escape"})))},
   Check{"confirming trims the Unicode name, keeps the id and leaves the child attached",
     (named(done, 0, "Portão Norte") && Id.same(S.id(S.at(W.scene(done), 0)), parent()) &&
       Id.same(S.parent(S.at(W.scene(done), 1)), parent()) && W.dirty(done))},
   Check{"renaming retargets the object's rule and preserves attached references",
     (String.eq(rule_target(W.rules(done)), "Portão Norte") && W.own_rules(done) &&
       String.contains(text(done), "Val.Value.Named{\"Portão Norte\"}"))},
   Check{"a duplicate name remains a draft and does not modify the scene",
     (W.renaming(W.rename(dup)) && named(dup, 0, "Door") && Bool.not(W.dirty(dup)))},
   Check{"an authored rename is saved and reapplied by original id and name",
     (String.eq(S.name(S.at(reopened, 0)), "Portão Norte") &&
       String.contains(text(done), "Save.Renamed{0, 0, \"Door\", \"Portão Norte\"}"))},
   Check{"deleting an authored object after reopening saves its original name",
     String.contains(text(deleted), "[\"Door\", \"Sensor\"]")},
   Check{"an editor-made object's rename is saved as its prefab instance name",
     (String.eq(made_name(W.made(W.cut(made))), "Camera Anchor") &&
       String.contains(text(made), "Pre.Made{\"Camera Anchor\"") &&
       Bool.not(String.contains(text(made), "def renamed()")))},
   Check{"the name limit counts supplementary-plane characters as two UTF-16 units",
     (String.is_empty(Rn.problem(limit, False{})) && Bool.not(String.is_empty(Rn.problem(limit ++ "x", False{}))))},
   Check{"empty names, None, path separators and control characters are rejected",
     (Bool.not(String.is_empty(Rn.problem("", False{}))) && Bool.not(String.is_empty(Rn.problem("nOnE", False{}))) &&
       Bool.not(String.is_empty(Rn.problem("Parent/Child", False{}))) && Bool.not(String.is_empty(Rn.problem("Door\tNorth", False{}))))},
   Check{"rename is unavailable in Play",
     Bool.not(W.renaming(W.rename(send(send(start, W.p_play{}), W.h_key{"f2"}))))}]
