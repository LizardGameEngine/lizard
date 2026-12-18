# Regression checks for the Inspector's scene tag catalog and saved assignments.
#
# Limits now:
# - Menu layout and loading the generated save file are checked separately.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S

type Check is Data:
  Check{name: String, ok: Bool}

def id(+i: U32) -> Id.Id:
  Id.Id{i, 0}

def object(+name: String, +tags: List<&2, String>) -> S.Actor:
  S.with_tags(S.actor(name, Tr.identity(), S.Hidden{}), tags)

def state_of(up: Web.Update<W.St, W.Ev>) -> W.St:
  Web.update{st, _} = up
  st

def opened(+scene: S.Scene) -> W.St:
  state_of(Work.start_with_tags(scene, False{}, A.none(), [], [], False{},
    "Test", "test", "Test", [], [], [], [], scene, ["Unused"]))

def send(+st: W.St, +event: W.Ev) -> W.St:
  state_of(Work.on_event(event, st))

def tags(+st: W.St, +i: U32) -> List<&2, String>:
  S.tags(S.at(W.scene(st), i))

def assigned_only(+st: W.St, +i: U32, +name: String) -> Bool:
  (Nat.is_eq(List.length(&2, String, tags(st, i)), 1n) && S.has_tag(S.at(W.scene(st), i), name))

def delete(+st: W.St, +name: String) -> W.St:
  send(send(send(st, W.d_tag_open{True{}}), W.d_tag_delete_pick{name}), W.d_tag_delete{})

def checks() -> List<&2, Check>:
  +source = S.scene([object("First", ["crowd", "legacy"]), object("Second", ["crowd"]), object("Third", ["player"])])
  +start = opened(source)
  +selected = send(start, W.d_tag{id(0), "legacy"})
  +cleared = send(selected, W.d_tag{id(0), ""})
  +created = send(send(send(selected, W.d_tag_open{False{}}), W.d_tag_text{" New tag "}), W.d_tag_add{})
  +protected = delete(send(start, W.an_actor{2}), "player")
  +copied = send(send(start, W.an_actor{1}), W.h_copy{id(1)})
  +deleted = delete(copied, "crowd")
  +pasted = send(deleted, W.h_paste{Id.none()})
  +unused = delete(deleted, "Unused")
  +saved = Work.save_text(unused, source, W.scene(unused))
  [Check{"An old multi-tag object keeps its first tag and offers the other names as scene choices",
     (assigned_only(start, 0, "crowd") && W.dirty(start) && assigned_only(selected, 0, "legacy"))},
   Check{"Assigning or creating a tag replaces the old one, and Untagged clears it",
     (List.is_empty(&2, String, tags(cleared, 0)) && assigned_only(created, 0, "New tag") && assigned_only(created, 1, "crowd"))},
   Check{"A predefined tag cannot be deleted even if the editor receives a delete request for it",
     assigned_only(protected, 2, "player")},
   Check{"Deleting a custom tag clears every object using it and preserves tags on other objects",
     (List.is_empty(&2, String, tags(deleted, 0)) && List.is_empty(&2, String, tags(deleted, 1)) && assigned_only(deleted, 2, "player"))},
   Check{"Pasting a branch copied before a tag was deleted does not restore the removed tag",
     (Nat.is_eq(S.count(W.scene(pasted)), 4n) && List.is_empty(&2, String, tags(pasted, 3)))},
   Check{"Saving clears deleted assignments from authored objects and keeps only the remaining custom names",
     (String.contains(saved, "Save.Tagged{\"First\", []}") && String.contains(saved, "Save.Tagged{\"Second\", []}") &&
      String.contains(saved, "[\"legacy\"]") && Bool.not(String.contains(saved, "\"crowd\"")) && Bool.not(String.contains(saved, "\"Unused\"")))}]
