# What the editor does after an event of the workspace changed its state: the actors a page
# cannot do by itself (draw the scene, hand the scene to Play and to the renderer). This file
# decides which, and in which order; Engine/Source/Editor/app.js carries each one out and decides nothing.
# What is asked of the dev server and of the browser's address is not here: Bend-UI's driver
# sends it (server.bend).
#
#   after(state, before, same_scene, same_rules)   the effects of one event
#   tried(i, problem)                              after the renderer tried an actor's new shader
#
# `same_scene` and `same_rules` are facts the page hands over: whether the state's scene and its
# rules are the very values the state before had (an event that leaves them alone hands the same
# value on).
#
# Limits now:
# - Whether the scene changed is asked of the page (the same value or another one): comparing two
#   scenes actor by actor after every event would cost more than the event.

import Base
import ../../Runtime/Engine/Scene/id.bend as Id
import ../viewport/transform-gizmo.bend as G
import ./state.bend as W
import ./view.bend as Work

type Effect is Data:
  FocusControl{id: String, select: Bool}  # focus an editor control and optionally select its text
  Redraw{}                          # draw the scene again
  Save{}                            # make the scene's saved file's text (Work.save_text) and hand it to the page (Work.save_event)
  Rules{}                           # Play gets the state's rules
  Mode{step: Bool}                  # Play goes to the toolbar's mode; `step`: and runs one tick
  Rebuild{}                         # an actor was made or deleted: the renderer takes the whole scene
  Shader{i: U32}                    # actor i got another shader: the renderer tries it, then tried()
  Edited{i: U32}                    # actor i changed: Play and the renderer take the scene
  Refused{i: U32, problem: String}  # actor i's shader has a problem: the state before, with it written down

def Effects.when(c: Bool, +e: Effect) -> List<&2, Effect>:
  match c:
    case True{}:
      [e]
    case False{}:
      Nil{}

def Effects.is_some(t: Maybe<&2, W.GizmoTarget>) -> Bool:
  match t:
    case Some{_}:
      True{}
    case None{}:
      False{}

def Effects.same_bool(a: Bool, b: Bool) -> Bool:
  match a:
    case True{}:
      b
    case False{}:
      Bool.not(b)

# The Transform handles are drawn from the selection, the tool, and whether there is a target.
def Effects.handles_changed(+st: W.St, +before: W.St) -> Bool:
  (Bool.not(U32.is_eq(Work.selected(st), Work.selected(before)))
    || Bool.not(String.eq(G.key(Work.transform_tool(st)), G.key(Work.transform_tool(before))))
    || Bool.not(Effects.same_bool(Effects.is_some(Work.gizmo_target(st)), Effects.is_some(Work.gizmo_target(before)))))

# The scene itself: nothing when it is the same value; the actor's new shader is tried when the
# selected actor got another one; any other change is the selected actor's.
def Effects.scene(same: Bool, shader: Bool, +i: U32) -> List<&2, Effect>:
  match same:
    case True{}:
      Nil{}
    case False{}:
      match shader:
        case True{}:
          [Shader{i}]
        case False{}:
          [Edited{i}]

# After the list of actors changed nothing else is looked at: the renderer takes the whole scene.
def Effects.actors(built: Bool, +st: W.St, +before: W.St, same: Bool) -> List<&2, Effect>:
  match built:
    case True{}:
      [Rebuild{}]
    case False{}:
      Effects.scene(same, (Bool.not(String.eq(Work.shader_of(st), Work.shader_of(before))) && U32.is_eq(Work.selected(st), Work.selected(before))), Work.selected(st))

# After the toolbar's mode changed (or Step was pressed) the scene shown is Play's: nothing else
# is looked at.
def Effects.play(mode: Bool, step: Bool, +st: W.St, +before: W.St, same: Bool) -> List<&2, Effect>:
  match mode:
    case True{}:
      [Mode{step}]
    case False{}:
      Effects.actors(Bool.not(U32.is_eq(Work.built(st), Work.built(before))), st, before, same)

def Effects.rest(+st: W.St, +before: W.St, same: Bool, same_rules: Bool) -> List<&2, Effect>:
  +step = Bool.not(U32.is_eq(Work.steps(st), Work.steps(before)))
  List.concat(&2, Effect, [
    Effects.when(Bool.not(same_rules), Rules{}),
    Effects.play((step || Bool.not(U32.is_eq(Work.play_mode(st), Work.play_mode(before)))), step, st, before, same)])

# After Save nothing else is looked at.
def Effects.saved(saved: Bool, +st: W.St, +before: W.St, same: Bool, same_rules: Bool) -> List<&2, Effect>:
  match saved:
    case True{}:
      [Save{}]
    case False{}:
      Effects.rest(st, before, same, same_rules)

def Effects.menu_closed(before: W.HierarchyMenu, now: W.HierarchyMenu) -> Bool:
  match before now:
    case W.HierarchyMenu.At{_, _, _, _} W.HierarchyMenu.Closed{}:
      True{}
    case _ _:
      False{}

def Effects.hierarchy_focus(open: Bool, was_open: Bool, menu_action: Bool) -> List<&2, Effect>:
  match open was_open menu_action:
    case True{} False{} _:
      [FocusControl{W.rename_field_id(), True{}}]
    case False{} True{} _:
      [FocusControl{W.hierarchy_tree_id(), False{}}]
    case False{} False{} True{}:
      [FocusControl{W.hierarchy_tree_id(), False{}}]
    case _ _ _:
      []

def Effects.tag_focus(changed: Bool, +id: String, +st: W.St, +before: W.St) -> List<&2, Effect>:
  match changed:
    case True{}:
      Effects.when((Bool.not(W.shows_asset(st)) && U32.is_eq(W.play_mode(st), 0) && Id.same(W.active_id(st), W.active_id(before))),
        FocusControl{id, False{}})
    case False{}:
      []

def after(+st: W.St, +before: W.St, +same_scene: Bool, +same_rules: Bool) -> List<&2, Effect>:
  +preview = Bool.not(U32.is_eq(Work.viewport_version(st), Work.viewport_version(before)))
  +menu_closed = Effects.menu_closed(W.hierarchy_menu(before), W.hierarchy_menu(st))
  +tag_focus = W.tag_form_focus(W.tag_form(st))
  +prior_tag_focus = W.tag_form_focus(W.tag_form(before))
  List.concat(&2, Effect, [
    Effects.hierarchy_focus(W.renaming(W.rename(st)), W.renaming(W.rename(before)), menu_closed),
    Effects.tag_focus(Bool.not(String.eq(tag_focus, prior_tag_focus)), tag_focus, st, before),
    Effects.when((preview || Effects.handles_changed(st, before)), Redraw{}),
    Effects.saved(Bool.not(U32.is_eq(Work.saves(st), Work.saves(before))), st, before, same_scene, same_rules)])

# The renderer tried actor i's new shader and said what is wrong with it ("" when nothing is).
def Effects.tried(fine: Bool, +i: U32, +problem: String) -> List<&2, Effect>:
  match fine:
    case True{}:
      [Edited{i}]
    case False{}:
      [Refused{i, problem}]

def tried(+i: U32, +problem: String) -> List<&2, Effect>:
  Effects.tried(String.is_empty(problem), i, problem)
