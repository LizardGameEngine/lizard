# Tests of the editor's workspace as a page (Engine/Source/Editor/workspace/view.bend): how a number is shown,
# what a typed number does to the scene, and what the Hierarchy, the Inspector's rules, the
# Project window, the Console and Save do to the state.
#
# Limits now:
# - A test is checked at a few chosen values, not for every value as a law
#   is. It catches mistakes; it does not prove there are none.
# - What is drawn is not checked here: the editor is looked at in the browser.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Editor/scene/panels.bend as O
import ../../Engine/Source/Editor/hierarchy/make.bend as Mk
import ../../Engine/Source/Editor/hierarchy/tree.bend as Tree
import ../../Engine/Source/Editor/viewport/transform-gizmo.bend as G
import ../../Engine/Source/Editor/workspace/number.bend as Num
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Editor/inspector/rules.bend as Ru
import ../../Projects/prefabs.bend as Pre
import ../../Engine/Source/Runtime/Scripting/problem.bend as Pb
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Engine/Source/Editor/code/code.bend as Cd
import ../../Engine/Source/Editor/project/view.bend as Pj

type Check is Data:
  Check{name: String, ok: Bool}

def two() -> S.Scene:
  S.scene([S.actor("Box", Tr.identity(), S.Hidden{}), S.actor("Lamp", Tr.identity(), S.Hidden{})])

def state_of(u: Web.Update<W.St, W.Ev>) -> W.St:
  match u:
    case Web.update{next, _}:
      next

def opened() -> W.St:
  state_of(Work.start(two(), False{}, A.none(), ["scenes/Test.bend", "shaders/"], [], False{}, "Test", "test", "Test", [], [], [], []))

def with_offer() -> W.St:
  state_of(Work.start(two(), False{}, A.none(), ["scripts/Mover.bend"], [], False{}, "Test", "test", "Test", [], [], [],
    [At.Offer{"Mover", Val.Value.Rec{[], []}, "Both"}]))

def attachments_at(+st: W.St, +i: U32) -> Nat:
  List.length(&2, At.Attached, S.scripts(S.at(W.scene(st), i)))

# The state after an event.
def after(+ev: W.Ev, +st: W.St) -> W.St:
  state_of(Work.on_event(ev, st))

def menu_is_closed(menu: W.ProjectMenu) -> Bool:
  match menu:
    case W.ProjectMenu.Closed{}:
      True{}
    case _:
      False{}

def background_menu() -> W.St:
  after(Work.menu_event(10.0, 20.0, 800.0, ""), opened())

def deleting_from_project() -> W.St:
  state_of(Work.start(two(), False{}, A.none(), ["scripts/Selected.bend", "scripts/nested/Other.bend", "shaders/"], [], False{}, "Test", "test", "Test", [], [], [], []))

def wants_delete(+st: W.St) -> Bool:
  String.eq(W.ask_what(W.ask(st)), "delete")

def request_nested(+st: W.St) -> W.St:
  after(W.f_delete{"Assets/scripts/nested/Other.bend"}, st)

def dropped_script() -> W.St:
  after(Work.script_drop(1, "Mover"), with_offer())

# The script editor: a project with a script that does not compile, and a script open in the editor.
def bad() -> Pb.Problem:
  Pb.Problem{"Mover", Pb.Fault.Type{}, 8, 3, 2, "expected S.Scene, found F32", ""}

def broken() -> W.St:
  state_of(Work.start(two(), False{}, A.none(), ["scenes/Test.bend", "scripts/Mover.bend"], [], False{}, "Test", "test", "Test", [], [], [bad()], []))

def code_opened() -> W.St:
  after(W.k_open{"scripts/Mover.bend"}, opened())

def code_read() -> W.St:
  after(W.f_text{"scripts/Mover.bend", "def x"}, code_opened())

def code_key(+text: String) -> W.Ev:
  Work.on_input(W.k_typed{""}, Web.typed{text})

def code_typed() -> W.St:
  after(code_key("def y"), code_read())

# The Console's first line.
def first_line_of(ls: List<&2, W.Line>) -> String:
  match ls:
    case Nil{}:
      ""
    case Con{h, _}:
      W.line_text(h)

# A keystroke as the driver sends it: the field's message, filled with the text.
def typed(+text: String) -> W.Ev:
  Work.on_input(W.d_typed{O.Pos{0}, ""}, Web.typed{text})

# Position X of the scene's first actor.
def x_of(+st: W.St) -> F32:
  V.x(Tr.position(S.place(S.at(W.scene(st), 0))))

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.0001)

def count(+st: W.St) -> U32:
  U32.from_nat(List.length(&2, R.Rule, W.rules(st)))

def first_does(rs: List<&2, R.Rule>) -> R.Response:
  match rs:
    case Nil{}:
      R.Response.Play{7}
    case h <> _:
      R.does(h)

def first_actor(rs: List<&2, R.Rule>) -> String:
  match rs:
    case Nil{}:
      ""
    case h <> _:
      R.actor(h)

def turn_of(+d: R.Response) -> F32:
  match d:
    case R.Response.Turn{a}:
      a
    case _:
      0.0

def lines(+st: W.St) -> U32:
  U32.from_nat(List.length(&2, W.Line, W.log(st)))

def with_rule() -> W.St:
  after(W.r_add{}, opened())

def key(+name: String) -> W.Ev:
  Work.on_input(W.h_key{""}, Web.key{name, 0, 0})

# The native entries follow Empty, Plane, and Character in the catalog.
def two_cubes() -> W.St:
  after(W.h_make{3}, after(typed("2.5"), after(W.h_make{3}, opened())))

def drag_box() -> W.Ev:
  Work.gizmo_event(0, "Box", G.TransformTool.Move{}, Tr.at(V.Vector{3.0, 0.0, 0.0}))

def box_id() -> Id.Id:
  Id.Id{0, 0}

def lamp_id() -> Id.Id:
  Id.Id{1, 0}

def drop(+st: W.St, +from: Id.Id, +onto: Id.Id, +position: W.DropPosition) -> W.St:
  after(Work.on_input(W.h_drop{onto, position, ""}, Web.dropped{Tree.payload(from), 0.0, 0.0}), st)

def first_id(ids: List<&2, Id.Id>) -> Id.Id:
  match ids:
    case Nil{}:
      Id.none()
    case Con{h, _}:
      h

def row_count(+st: W.St) -> Nat:
  List.length(&2, Tree.Row, Tree.rows(st))

# With a Landscape made: the last kind of the menu.
def ground() -> W.St:
  after(W.h_make{9}, opened())

def checks() -> List<&2, Check>:
  +child = after(W.h_child{3, box_id()}, opened())
  +folded = after(W.h_fold{box_id()}, child)
  +nested = drop(opened(), lamp_id(), box_id(), W.DropPosition.Child{})
  +cycle = drop(nested, box_id(), lamp_id(), W.DropPosition.Child{})
  +before = drop(nested, lamp_id(), box_id(), W.DropPosition.Before{})
  +after_box = drop(before, lamp_id(), box_id(), W.DropPosition.After{})
  +plane = after(W.h_make{1}, opened())
  +plane_id = S.id(S.at(W.scene(plane), 2))
  +hidden = after(W.h_view{plane_id}, plane)
  +locked = after(W.h_lock{plane_id}, plane)
  [Check{"2.5 with two decimals is 2.50", String.eq(Num.fixed(2.5, 2), "2.50")},
   Check{"0 with two decimals is 0.00", String.eq(Num.fixed(0.0, 2), "0.00")},
   Check{"1 with one decimal is 1.0", String.eq(Num.fixed(1.0, 1), "1.0")},
   Check{"-0.75 with two decimals is -0.75", String.eq(Num.fixed((0.0 - 0.75 : F32), 2), "-0.75")},
   Check{"12.345 with one decimal is 12.3", String.eq(Num.fixed(12.345, 1), "12.3")},
   Check{"3 with no decimals is 3", String.eq(Num.fixed(3.0, 0), "3")},
   Check{"0.05 with two decimals keeps its zero: 0.05", String.eq(Num.fixed(0.05, 2), "0.05")},
   Check{"the workspace opens with nothing to save", Bool.not(W.dirty(opened()))},
   Check{"typing 2.5 in Position X puts the actor at x = 2.5", close(x_of(after(typed("2.5"), opened())), 2.5)},
   Check{"typing a place marks the scene as not saved", W.dirty(after(typed("2.5"), opened()))},
   Check{"the gizmo edits a hidden object's Transform and marks the scene dirty",
     (close(x_of(after(drag_box(), opened())), 3.0) && W.dirty(after(drag_box(), opened())))},
   Check{"a drag cannot edit after switching selection",
     close(x_of(after(drag_box(), after(W.an_actor{1}, opened()))), 0.0)},
   Check{"a drag cannot edit during Play", close(x_of(after(drag_box(), after(W.p_play{}, opened()))), 0.0)},
   Check{"Play keeps the editor's current Transform tool",
     String.eq(G.key(W.transform_tool(after(W.g_tool{G.TransformTool.Scale{}}, after(W.p_play{}, opened())))), "KeyW")},
   Check{"Save records a gizmo edit like an Inspector edit",
     String.eq(Work.save_text(after(drag_box(), opened()), two(), W.scene(after(drag_box(), opened()))),
       Work.save_text(after(typed("3.0"), opened()), two(), W.scene(after(typed("3.0"), opened()))))},
   Check{"a text that is not a number changes nothing", close(x_of(after(typed("abc"), opened())), 0.0)},
   Check{"an empty field changes nothing", close(x_of(after(typed(""), opened())), 0.0)},
   Check{"leaving a field changes nothing", close(x_of(after(W.a_left{}, after(typed("4"), opened()))), 4.0)},
   Check{"Save leaves nothing to save", Bool.not(W.dirty(after(W.p_save{}, after(typed("2.5"), opened()))))},
   Check{"picking an actor in the Hierarchy selects it", U32.is_eq(W.selected(after(W.an_actor{1}, opened())), 1)},
   Check{"Down on the Hierarchy selects the next actor", U32.is_eq(W.selected(after(key("arrowdown"), opened())), 1)},
   Check{"Down on the last actor stays on it", U32.is_eq(W.selected(after(key("arrowdown"), after(W.an_actor{1}, opened()))), 1)},
   Check{"Up on the first actor stays on it", U32.is_eq(W.selected(after(key("arrowup"), opened())), 0)},
   Check{"End selects the last actor", U32.is_eq(W.selected(after(key("end"), opened())), 1)},
   Check{"a context-created object is attached and selected",
     (Id.same(S.parent(S.at(W.scene(child), 2)), box_id()) && U32.is_eq(W.selected(child), 2))},
   Check{"folding hides descendants and leaves keyboard navigation on visible rows",
     (Nat.is_eq(row_count(folded), 2n) && U32.is_eq(W.selected(folded), 0) &&
       U32.is_eq(W.selected(after(key("arrowdown"), folded)), 1) && Id.same(S.parent(S.at(W.scene(folded), 2)), box_id()))},
   Check{"a drop on an object changes its parent and rejects cycles",
     (Id.same(S.parent(S.at(W.scene(nested), 1)), box_id()) && Id.is_none(S.parent(S.at(W.scene(cycle), 0))))},
   Check{"a drop before a root detaches and reorders without changing storage indices",
     (Id.is_none(S.parent(S.at(W.scene(before), 1))) && Id.same(first_id(S.order(W.scene(before))), lamp_id()) &&
       Id.same(S.id(S.at(W.scene(before), 1)), lamp_id()))},
   Check{"a drop after a sibling moves down", Id.same(first_id(S.order(W.scene(after_box))), box_id())},
   Check{"the viewport eye hides one look while preserving the scene for Play and Save",
     (S.is_shown(S.at(W.scene(hidden), 2)) && S.is_shown(S.at(Work.viewport_scene(after(W.p_play{}, hidden), W.scene(hidden)), 2)) &&
       Bool.not(S.is_shown(S.at(Work.viewport_scene(hidden, W.scene(hidden)), 2))))},
   Check{"a locked object remains selectable in the hierarchy with no viewport handle",
     (W.locked(locked, plane_id) && U32.is_eq(W.selected(after(W.an_actor{2}, locked)), 2) && Bool.not(W.gizmo_enabled(locked)))},
   Check{"Add Component > Rule adds a rule", U32.is_eq(count(with_rule()), 1)},
   Check{"a new rule names the actor selected", String.eq(first_actor(W.rules(with_rule())), "Box")},
   Check{"a rule added makes the rules the editor's own", W.own_rules(with_rule())},
   Check{"a rule added marks the scene as not saved", W.dirty(with_rule())},
   Check{"typing 90 in Turn turns a quarter turn", close(turn_of(first_does(W.rules(after(Work.on_input(W.r_num{0, 0, ""}, Web.typed{"90"}), with_rule())))), 1.5707964)},
   Check{"Do > Move makes the rule a move by nothing", U32.is_eq(Ru.response_n(first_does(W.rules(after(W.r_does{0, 0}, with_rule())))), 0)},
   Check{"Remove rule takes it off", U32.is_eq(count(after(W.r_drop{0}, with_rule())), 0)},
   Check{"an actor selected again shows in the Inspector", Bool.not(W.shows_asset(after(W.an_actor{0}, after(W.f_pick{"Assets/scenes/Test.bend"}, opened()))))},
   Check{"a project file picked shows in the Inspector", W.shows_asset(after(W.f_pick{"Assets/scenes/Test.bend"}, opened()))},
   Check{"a project file picked is asked of the dev server", String.eq(W.ask_what(W.ask(after(W.f_pick{"Assets/scenes/Test.bend"}, opened()))), "read")},
   Check{"a clip picked is the library's clip picked", W.picked(W.lib(after(W.f_pick{"Library/Animations/Universal Animation Library/Jog"}, opened())))},
   Check{"a folder opened is the folder shown", String.eq(W.at(W.files(after(W.f_go{"Assets/shaders"}, opened()))), "Assets/shaders")},
   Check{"Create asks for the folder named", String.eq(W.ask_path(W.ask(after(W.f_make{}, after(Work.on_input(W.f_name{""}, Web.typed{"Water"}), after(W.f_new{"folder"}, opened()))))), "Water")},
   Check{"Create with a taken name asks nothing", U32.is_eq(W.ask_n(W.ask(after(W.f_make{}, after(Work.on_input(W.f_name{""}, Web.typed{"shaders"}), after(W.f_new{"folder"}, opened()))))), 0)},
   Check{"a line for the Console is kept", U32.is_eq(lines(after(W.c_log{"info", "Saved."}, opened())), 1)},
   Check{"Clear empties the Console", U32.is_eq(lines(after(W.c_clear{}, after(W.c_log{"info", "Saved."}, opened()))), 0)},
   Check{"the dock's tab is the one chosen", U32.is_eq(W.dock(after(W.a_tab{1}, opened())), 1)},
   Check{"Create > Plane adds an actor", Nat.is_eq(S.count(W.scene(after(W.h_make{1}, opened()))), 3n)},
   Check{"Create > Landscape makes an actor with an endless ground, ready",
     (String.eq(Save.components_text(S.components(S.at(W.scene(ground()), 2))), "Comp.Component.Landscape{Ls.Landscape{256.0, 12.0, 128.0, True{}}}") && String.eq(S.name(S.at(W.scene(ground()), 2)), "Landscape") && U32.is_eq(W.selected(ground()), 2))},
   Check{"it is saved as an Empty with its component, so a Landscape taken off does not come back",
     (String.contains(Work.save_text(ground(), two(), W.scene(ground())), "Pre.Made{\"Landscape\", Pre.Prefab.Empty{}") && String.contains(Work.save_text(ground(), two(), W.scene(ground())), "Save.Parted{\"Landscape\", [Comp.Component.Landscape{"))},
   Check{"a scene has one ground: Create makes no second Landscape, and its menu has none",
     (Nat.is_eq(S.count(W.scene(after(W.h_make{9}, ground()))), 3n) && Mk.offered(opened(), Pre.Prefab.Landscape{}) && Bool.not(Mk.offered(ground(), Pre.Prefab.Landscape{})) && Mk.offered(ground(), Pre.Prefab.Plane{}))},
   Check{"an actor made is selected", U32.is_eq(W.selected(after(W.h_make{1}, opened())), 2)},
   Check{"an actor made takes a free name", String.eq(S.name(S.at(W.scene(after(W.h_make{0}, after(W.h_make{0}, opened()))), 3)), "Empty 2")},
   Check{"an actor made is saved as made", String.contains(Work.save_text(after(W.h_make{1}, opened()), two(), W.scene(after(W.h_make{1}, opened()))), "Pre.Made{\"Plane\", Pre.Prefab.Plane{}")},
   Check{"making an actor marks the scene as not saved", W.dirty(after(W.h_make{0}, opened()))},
   Check{"the list of actors changed once per actor made", U32.is_eq(Work.built(after(W.h_make{0}, opened())), 1)},
   Check{"nothing is made in Play", Nat.is_eq(S.count(W.scene(after(W.h_make{1}, after(W.p_play{}, opened())))), 2n)},
   Check{"the second native cube is selected and has a free name",
     (U32.is_eq(W.selected(two_cubes()), 3) && String.eq(S.name(S.at(W.scene(two_cubes()), 3)), "Cube 2"))},
   Check{"two native cubes have independent transforms",
     (close(V.x(Tr.position(S.place(S.at(W.scene(two_cubes()), 2)))), 2.5) &&
      close(V.x(Tr.position(S.place(S.at(W.scene(two_cubes()), 3)))), 0.0))},
   Check{"Save records the native prefab's kind and name",
     String.contains(Work.save_text(two_cubes(), two(), W.scene(two_cubes())), "Pre.Made{\"Cube 2\", Pre.Prefab.Mesh{Prim.Primitive.Cube{}}")},
   Check{"the native plane uses its own catalog entry", String.eq(Pre.menu_name(Mk.kind_at(Pre.kinds(), 7)), "Mesh Plane")},
   Check{"Delete removes the actor selected", Nat.is_eq(S.count(W.scene(after(W.h_delete{}, opened()))), 1n)},
   Check{"an actor of the code deleted is saved as removed", String.contains(Work.save_text(after(W.h_delete{}, opened()), two(), W.scene(after(W.h_delete{}, opened()))), "[\"Box\"]")},
   Check{"deleting an actor made forgets it", Bool.not(String.contains(Work.save_text(after(W.h_delete{}, after(W.h_make{1}, opened())), two(), W.scene(after(W.h_delete{}, after(W.h_make{1}, opened())))), "Pre.Made{"))},
   Check{"deleting an actor deletes its rules", U32.is_eq(count(after(W.h_delete{}, with_rule())), 0)},
   Check{"Delete on the Hierarchy deletes", Nat.is_eq(S.count(W.scene(after(key("delete"), opened()))), 1n)},
   Check{"the scene saves beside itself", String.eq(Work.save_path(opened()), "Projects/test/scenes/saved/Test.bend")},
   Check{"Create > Script asks for the script's files", String.eq(W.ask_what(W.ask(after(W.f_make{}, after(Work.on_input(W.f_name{""}, Web.typed{"Spin"}), after(W.f_new{"script"}, opened()))))), "create")},
   Check{"a new script is a file in scripts/", String.eq(Pj.created_file(after(W.f_make{}, after(Work.on_input(W.f_name{""}, Web.typed{"Spin"}), after(W.f_new{"script"}, opened())))), "Assets/scripts/Spin.bend")},
   Check{"a script waits for Save while something is not saved", U32.is_eq(W.ask_n(W.ask(after(W.f_make{}, after(Work.on_input(W.f_name{""}, Web.typed{"Spin"}), after(W.f_new{"script"}, after(W.h_make{0}, opened())))))), 0)},
   Check{"a folder does not wait for Save", U32.is_eq(W.ask_n(W.ask(after(W.f_make{}, after(Work.on_input(W.f_name{""}, Web.typed{"Art"}), after(W.f_new{"folder"}, after(W.h_make{0}, opened())))))), 1)},
   Check{"a scene opens when nothing waits for Save", String.eq(W.ask_what(W.ask(after(W.f_open{"Beach", False{}}, opened()))), "open")},
   Check{"a scene does not open over what is not saved", U32.is_eq(W.ask_n(W.ask(after(W.f_open{"Beach", False{}}, after(W.h_make{0}, opened())))), 0)},
   Check{"Discard and open opens anyway", String.eq(W.ask_path(W.ask(after(W.f_open{"Beach", True{}}, after(W.h_make{0}, opened())))), "Beach")},
   Check{"a right click opens the menu", Bool.not(menu_is_closed(W.project_menu(W.cut(background_menu()))))},
   Check{"choosing in the menu closes it", menu_is_closed(W.project_menu(W.cut(after(W.f_new{"scene"}, background_menu()))))},
   Check{"file deletion waits for confirmation and keeps the exact nested path",
     (Bool.not(wants_delete(request_nested(deleting_from_project()))) &&
       String.eq(W.ask_path(W.ask(after(W.f_delete_confirm{}, request_nested(after(W.f_pick{"Assets/scripts/Selected.bend"}, deleting_from_project()))))), "scripts/nested/Other.bend"))},
   Check{"Delete on a Project tile uses the same confirmation",
     wants_delete(after(W.f_delete_confirm{}, after(Work.on_input(W.f_key{"Assets/scripts/Selected.bend", ""}, Web.key{"delete", 0, 0}), deleting_from_project())))},
   Check{"cancelling a file deletion asks nothing",
     Bool.not(wants_delete(after(W.f_delete_confirm{}, after(W.f_menu_close{}, request_nested(deleting_from_project())))))},
   Check{"a folder, a missing file, and an unsaved scene cannot delete a file",
     Bool.not((wants_delete(after(W.f_delete_confirm{}, after(W.f_delete{"Assets/shaders"}, deleting_from_project()))) ||
       wants_delete(after(W.f_delete_confirm{}, after(W.f_delete{"Assets/scripts/Unknown.bend"}, deleting_from_project()))) ||
       wants_delete(after(W.f_delete_confirm{}, request_nested(after(W.h_make{0}, deleting_from_project()))))))},
   Check{"the Console reports a script that does not compile when the project opens", U32.is_eq(lines(broken()), 1)},
   Check{"the Console line names the script, the kind of error and its line", String.eq(first_line_of(W.log(broken())), "Mover.bend — Type error on line 8, column 3: expected S.Scene, found F32")},
   Check{"the editor opens on the Console when a script does not compile", U32.is_eq(W.dock(broken()), 1)},
   Check{"Play does not start while a script does not compile", U32.is_eq(W.play_mode(after(W.p_play{}, broken())), 0)},
   Check{"Play refused says why in the Console", U32.is_eq(lines(after(W.p_play{}, broken())), 2)},
   Check{"Play starts when every script compiles", U32.is_eq(W.play_mode(after(W.p_play{}, opened())), 1)},
   Check{"opening a script asks for its text", (String.eq(W.ask_what(W.ask(code_opened())), "read") && String.eq(W.ask_path(W.ask(code_opened())), "scripts/Mover.bend"))},
   Check{"Add Component attaches the offered script to the selected actor", Nat.is_eq(attachments_at(after(W.x_add{"Mover"}, with_offer()), 0), 1n)},
   Check{"a script drop selects and changes only its target",
     (Nat.is_eq(attachments_at(dropped_script(), 0), 0n) && Nat.is_eq(attachments_at(dropped_script(), 1), 1n) &&
       U32.is_eq(W.selected(dropped_script()), 1) && W.dirty(dropped_script()))},
   Check{"a drop with an unknown script, a missing target, or during Play leaves the scene clean",
     Bool.not((W.dirty(after(Work.script_drop(1, "Missing"), with_offer())) ||
       W.dirty(after(Work.script_drop(2, "Mover"), with_offer())) ||
       W.dirty(after(Work.script_drop(1, "Mover"), after(W.p_play{}, with_offer())))))},
   Check{"its text arriving fills the editor and asks for a check", (String.eq(Cd.text(W.code(code_read())), "def x") && String.eq(W.ask_what(W.ask(code_read())), "check"))},
   Check{"a keystroke while a check is on its way asks nothing new", U32.is_eq(W.ask_n(W.ask(code_typed())), W.ask_n(W.ask(code_read())))},
   Check{"an answer for an older text asks for the new one", U32.is_eq(W.ask_n(W.ask(after(W.k_checked{"def x", False{}, Cd.no_problem()}, code_typed()))), (W.ask_n(W.ask(code_typed())) + 1 : U32))},
   Check{"an answer for the text shown is the problem shown", Cd.failing(W.code(after(W.k_checked{"def x", True{}, bad()}, code_read())))},
   Check{"Save asks to write the script", String.eq(W.ask_what(W.ask(after(W.k_save{}, code_typed()))), "write")},
   Check{"Save waits while the scene has changes not saved", Bool.not(String.eq(W.ask_what(W.ask(after(W.k_save{}, after(code_key("def y"), after(W.f_text{"scripts/Mover.bend", "def x"}, after(W.k_open{"scripts/Mover.bend"}, after(W.h_make{0}, opened()))))))), "write"))},
   Check{"Close with changes not saved asks first", (Cd.is_open(W.code(after(W.k_close{False{}}, code_typed()))) && Cd.closing(W.code(after(W.k_close{False{}}, code_typed()))))},
   Check{"Discard and close closes", Bool.not(Cd.is_open(W.code(after(W.k_close{True{}}, code_typed()))))}]
