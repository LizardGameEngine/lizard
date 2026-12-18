# The workspace: the editor's windows, each in its place, as Unity's default layout has them.
#
#   top       the toolbar: the project's name (and "Not saved" when Save has something to write),
#             Play, Pause and Next tick in the middle, Save on the right
#   left      the Hierarchy: the scene's actors (Engine/Source/Editor/hierarchy/)
#   middle    the viewport: the editor's window, already on the page (Engine/Source/Editor/index.html); it shows
#             what the Animation tab plays over it (tags)
#   right     the Inspector: the actor or the asset selected last (Engine/Source/Editor/inspector/)
#   bottom    the dock, with three tabs: Project (the project's files and the library,
#             Engine/Source/Editor/project/), Console (Engine/Source/Editor/console/) and Animation (the transport,
#             Engine/Source/Editor/animation/)
#
# Every window stays where it is: choosing a dock tab changes the dock only. What the windows
# share is Engine/Source/Editor/workspace/state.bend: the state and the one kind of event. This file puts the
# windows in their places, holds the page's styles, and says what each event does (step). It is
# one page written in Bend (Bend-UI's Web.bend and UI.bend), drawn on the page's body, around the
# editor's window that is already there; nothing of it is in index.html, in editor.css or in
# JavaScript. Engine/Source/Editor/app.js only mounts it and hands the scene back and forth; what the page asks
# of the dev server (a folder made, a file read, the scene saved) is sent by Bend-UI's driver,
# as server.bend says, and the answer comes back as an event.
#
# The Hierarchy and dock use Bend-UI's side bar token. The Inspector adds spacing for inline
# fields, up to one of the workspace's three columns of screen width on a desktop.
#
# Accessibility (ACCESSIBILITY.bend): nothing here moves by itself (see each window). The body says
# data-motion="reduce" while reduce motion is on, so nothing moves under the pointer either
# (Engine/Source/Editor/icons/view.bend): only colors change.
#
# Limits now:
# - The windows cannot be resized, moved, closed or docked elsewhere (Unity's are): Bend-UI's
#   panes take their size from panes.js, which draws outside this page (a request for Bend-UI).
# - No layout for a narrow screen: the editor is laid out for a desktop.
# - The styles are one text in a <style> node, so a wrong token name in them is not caught by
#   Bend-UI's laws.
# - The Transform tools act on the selected object, one axis at a time.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../../../node_modules/bend-ui/SPEC.bend as Spec
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/id.bend as Id
import ../../Runtime/Engine/Scene/pick.bend as Pick
import ../../Runtime/Engine/Scene/camera.bend as Cam
import ../../Runtime/Core/transform.bend as Tr
import ../../Runtime/Animation/figure.bend as Fig
import ../../Runtime/Scripting/rule.bend as R
import ../../Runtime/Renderer/shader/asset.bend as A
import ./state.bend as W
import ./pieces.bend as P
import ../scene/view.bend as Sc
import ../scene/panels.bend as O
import ../hierarchy/view.bend as H
import ../hierarchy/tree.bend as Tree
import ../hierarchy/select.bend as Sel
import ../viewport/select.bend as Select
import ../inspector/view.bend as I
import ../inspector/rules.bend as Ru
import ../project/view.bend as Pj
import ../console/view.bend as C
import ../animation/view.bend as An
import ../shaders/view.bend as Sh
import ../icons/view.bend as Ic
import ../defaults/defaults.bend as D
import ../hierarchy/make.bend as Mk
import ../hierarchy/rename.bend as Rn
import ../hierarchy/duplicate.bend as Dup
import ../viewport/transform-gizmo.bend as G
import ../project/templates.bend as Tp
import ../../../../Projects/prefabs.bend as Pre
import ../../Runtime/Scripting/problem.bend as Pb
import ../code/view.bend as Ce
import ../code/code.bend as Cd
import ../code/completion.bend as Cp
import ../../Runtime/Scripting/attach.bend as At
import ../../Runtime/Scripting/value.bend as Val
import ../inspector/scripts.bend as Xs
import ../inspector/collider.bend as Co
import ../inspector/landscape.bend as Te
import ../../Runtime/Physics/bodies.bend as Bo
import ../inspector/objects.bend as Ob
import ./server.bend as Server

# ---------- What Engine/Source/Editor/app.js asks ----------
# A Bend module gives only its own defs, so what app.js asks of the state is named again here.

def start_with_tags(+scene: S.Scene, +still: Bool, +catalog: A.Catalog, +paths: List<&2, String>, +rules: List<&2, R.Rule>, +own: Bool, +name: String, +folder: String, +sc: String, +made: List<&2, Pre.Made>, +removed: List<&2, String>, +broken: List<&2, Pb.Problem>, +offers: List<&2, At.Offer>, +base: S.Scene, +tags: List<&2, String>) -> Web.Update<W.St, W.Ev>:
  +prepared = Ob.normalize(scene)
  W.start(Ob.prepared_scene(prepared), still, catalog, paths, rules, own, name, folder, sc, made, removed,
    broken, offers, base, Ob.custom_options(scene, tags), Ob.changed_tags(prepared))

def start_with_base(+scene: S.Scene, +still: Bool, +catalog: A.Catalog, +paths: List<&2, String>, +rules: List<&2, R.Rule>, +own: Bool, +name: String, +folder: String, +sc: String, +made: List<&2, Pre.Made>, +removed: List<&2, String>, +broken: List<&2, Pb.Problem>, +offers: List<&2, At.Offer>, +base: S.Scene) -> Web.Update<W.St, W.Ev>:
  start_with_tags(scene, still, catalog, paths, rules, own, name, folder, sc, made, removed, broken, offers, base, [])

def start(+scene: S.Scene, +still: Bool, +catalog: A.Catalog, +paths: List<&2, String>, +rules: List<&2, R.Rule>, +own: Bool, +name: String, +folder: String, +sc: String, +made: List<&2, Pre.Made>, +removed: List<&2, String>, +broken: List<&2, Pb.Problem>, +offers: List<&2, At.Offer>) -> Web.Update<W.St, W.Ev>:
  start_with_base(scene, still, catalog, paths, rules, own, name, folder, sc, made, removed, broken, offers, scene)

# The scene being edited, and how many times its list of actors changed (Engine/Source/Editor/app.js uploads
# them again: Engine/Source/Runtime/Platform/Web/gpu-driver.js's rebuild).
def scene_name(+st: W.St) -> String:
  W.scene_name(W.cut(st))

def built(+st: W.St) -> U32:
  W.built(W.cut(st))

# Save: the text of the scene's saved file (base: the scene as its code makes it; now: as edited),
# and where it goes.
def save_text(+st: W.St, +base: S.Scene, +now: S.Scene) -> String:
  Mk.save_text(st, base, now)

def save_path(+st: W.St) -> String:
  Mk.save_path(st)

# Save's text, made by Engine/Source/Editor/app.js with save_text (the scene before Play is Play's to give): the
# page sends it to the dev server (server.bend).
def save_event(+text: String) -> W.Ev:
  W.n_save{text}

# A right click in the Project window (the view's context_menu event, filled by on_input; a test
# makes one with this), and what Engine/Source/Editor/app.js hands over: the folder and the asset to show when
# the page opens on a file just made.
def menu_event(+x: F32, +y: F32, +h: F32, +path: String) -> W.Ev:
  W.f_menu{x, y, h, path}

def go_event(+path: String) -> W.Ev:
  W.f_go{path}

def pick_event(+path: String) -> W.Ev:
  W.f_pick{path}

def script_drop(+i: U32, +name: String) -> W.Ev:
  W.x_add_to{i, name}

def Work.on_script_hit(hit: Pick.Hit, +name: String) -> W.Ev:
  match hit:
    case Pick.Hit.Nothing{}:
      W.a_left{}
    case Pick.Hit.At{i, _}:
      script_drop(i, name)

def Work.excluded(hierarchy: W.Hierarchy) -> List<&2, Id.Id>:
  W.Hierarchy{_, hidden, locked, _, _, _, _} = hierarchy
  List.append(&2, Id.Id, hidden, locked)

def Work.script_dropped(move: Bool, +st: W.St, +cam: Cam.Cam, +x: F32, +y: F32, +w: F32, +h: F32, +name: String) -> W.Ev:
  match move:
    case True{}:
      W.a_left{}
    case False{}:
      Work.on_script_hit(Pick.at_except(W.scene(st), cam, x, y, w, h, Work.excluded(W.hierarchy(st))), name)

# Use the viewport's pick without the click fallback to the previous selection.
def script_drop_at(+st: W.St, +cam: Cam.Cam, +x: F32, +y: F32, +w: F32, +h: F32, +name: String) -> W.Ev:
  Work.script_dropped(Tree.is_move(name), st, cam, x, y, w, h, name)

def viewport_picked(+st: W.St, +cam: Cam.Cam, +x0: F32, +y0: F32, +x: F32, +y: F32, +w: F32, +h: F32) -> U32:
  Select.picked(W.scene(st), cam, x0, y0, x, y, w, h, W.selected(st), Work.excluded(W.hierarchy(st)))

def Work.preview_actors(xs: List<&2, S.Actor>, +st: W.St) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      +rest = Work.preview_actors(t, st)
      Bool.pick(S.Actor, W.hidden(st, S.id(h)), S.with_look(h, S.Hidden{}), h) <> rest

def Work.preview(filtered: Bool, +st: W.St, +s: S.Scene) -> S.Scene:
  match filtered:
    case True{}:
      S.with_actors(s, Work.preview_actors(S.actors(s), st))
    case False{}:
      s

# The renderer reads the viewport copy. Play and Save read the original scene.
def Work.preview_hierarchy(+st: W.St, +s: S.Scene, h: W.Hierarchy) -> S.Scene:
  W.Hierarchy{_, hidden, _, _, _, _, _} = h
  Work.preview((U32.is_eq(W.play_mode(st), 0) && Bool.not(List.is_empty(&2, Id.Id, hidden))), st, s)

def viewport_scene(+st: W.St, +s: S.Scene) -> S.Scene:
  Work.preview_hierarchy(st, s, W.hierarchy(st))

def viewport_version(+st: W.St) -> U32:
  W.viewport_version(st)

def scene(+st: W.St) -> S.Scene:
  W.scene(st)

def selected(+st: W.St) -> U32:
  W.selected(st)

def gizmo_target(+st: W.St) -> Maybe<&2, W.GizmoTarget>:
  W.gizmo_target(st)

def outlined(+st: W.St) -> Maybe<&2, Bo.Body>:
  W.outlined(st)

def transform_tool(+st: W.St) -> G.TransformTool:
  W.transform_tool(st)

def gizmo_key(+st: W.St, +code: String) -> Maybe<&2, W.Ev>:
  W.gizmo_key(st, code)

def hierarchy_tree_id() -> String:
  W.hierarchy_tree_id()

def Work.modified_row(i: Maybe<&2, U32>, +toggle: Bool, +range: Bool) -> Maybe<&2, W.Ev>:
  match i:
    case Some{n}:
      Bool.pick(Maybe<&2, W.Ev>, (toggle || range), Some{W.h_select{n, toggle, range}}, None{})
    case None{}:
      None{}

def modified_pick(+index: String, +toggle: Bool, +range: Bool) -> Maybe<&2, W.Ev>:
  Work.modified_row(U32.read(index), toggle, range)

def Work.hierarchy_command(duplicate: Bool, copy: Bool, paste: Bool, +id: Id.Id) -> Maybe<&2, W.Ev>:
  match duplicate copy paste:
    case True{} _ _:
      Some{W.h_duplicate{id}}
    case False{} True{} _:
      Some{W.h_copy{id}}
    case False{} False{} True{}:
      Some{W.h_paste{id}}
    case False{} False{} False{}:
      None{}

def Work.hierarchy_chord(valid: Bool, +key: String, +st: W.St) -> Maybe<&2, W.Ev>:
  match valid:
    case False{}:
      None{}
    case True{}:
      +selected = W.in_scene(st)
      +clip = W.has_clipboard(W.clipboard(W.cut(st)))
      Work.hierarchy_command((selected && String.eq(key, "d")), (selected && String.eq(key, "c")),
        (clip && String.eq(key, "v")), W.active_id(st))

# The browser keeps its clipboard and bookmark shortcuts unless the focused Hierarchy can act.
def hierarchy_shortcut(+st: W.St, +key: String, +ctrl: Bool, +meta: Bool, +shift: Bool, +alt: Bool) -> Maybe<&2, W.Ev>:
  Work.hierarchy_chord((Bool.not(shift || alt) && (ctrl || meta) && Bool.not(ctrl && meta) && Dup.allowed(st)),
    String.to_lower(key), st)

def inspector_key(+key: String) -> String:
  +name = String.to_lower(key)
  P.pick_text(String.eq(name, "enter"), "commit", P.pick_text(String.eq(name, "escape"), "cancel", ""))

def inspector_drag_key(+st: W.St) -> String:
  P.pick_text((W.in_scene(st) && Bool.not(W.shows_asset(st))), Id.key(W.active_id(st)) ++ "/" ++ U32.show(W.play_mode(st)), "")

def gizmo_event(index: U32, name: String, tool: G.TransformTool, place: Tr.Transform) -> W.Ev:
  W.g_place{index, name, tool, place}

def motion_event(+still: Bool) -> W.Ev:
  W.motion_event(still)

# Play, as the toolbar shows it (Engine/Source/Runtime/Play/play.bend's to_mode takes it), and how many times
# Step and Save were pressed.
def play_mode(+st: W.St) -> U32:
  W.play_mode(st)

def steps(+st: W.St) -> U32:
  W.steps(st)

def saves(+st: W.St) -> U32:
  W.saves(st)

# The scene's rules, and whether they are the editor's own (Engine/Source/Runtime/Engine/Scene/save.bend saves them).
def rules(+st: W.St) -> List<&2, R.Rule>:
  W.rules(st)

def own_rules(+st: W.St) -> Bool:
  W.own_rules(st)

def shader_of(+st: W.St) -> String:
  Sh.shader_of(st)

def failed(+before: W.St, +id: String, +message: String) -> W.St:
  W.logged(Sh.failed(before, id, message), "error", "The shader " ++ id ++ " could not be used: " ++ message)

def Work.follow_selected(changed: Bool, +st: W.St, +s: S.Scene, +i: U32) -> W.St:
  match changed:
    case True{}:
      W.reveal(W.chosen(W.follow_to(st, s, i), i), S.id(S.at(s, i)))
    case False{}:
      W.follow_to(st, s, i)

# The scene and the selection as the viewport left them (Engine/Source/Editor/app.js).
def follow(+st: W.St, +s: S.Scene, +i: U32) -> W.St:
  Sh.remembered(Work.follow_selected(Bool.not(U32.is_eq(i, W.selected(st))), st, s, i))

# What Engine/Source/Editor/app.js tells the script editor when the page opens on a script: open it.
def code_event(+path: String) -> W.Ev:
  W.k_open{path}

def code_completion(+before: String) -> W.Ev:
  W.k_complete{Cp.token(before)}


# ---------- The toolbar ----------

# Play, Pause and Step, as Unity's toolbar has them. Bend-UI has no stop or pause icon: while
# playing, the Play button is tinted and its name is Stop, and Pause is a toggle with its name
# written.
def play_button(editing: Bool) -> Web.HTML<W.Ev>:
  match editing:
    case True{}:
      Ui.icon_button(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}, Ui.btn_icon{}, Ui.btn_round{}], "Play", "play", W.p_play{})
    case False{}:
      Ui.icon_button(W.Ev, [Ui.btn_tinted{}, Ui.btn_sm{}, Ui.btn_icon{}, Ui.btn_round{}], "Stop", "play", W.p_play{})

def mode_tag(+m: U32) -> List<&2, Web.HTML<W.Ev>>:
  P.pick_html(U32.is_eq(m, 0), Nil{}, [Ui.says(W.Ev, "span", "tag tag--accent", P.pick_text(U32.is_eq(m, 1), "Playing", "Paused"))])

# While a script does not compile, the toolbar says so beside Play (pressing Play says why).
def broken_tag(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  P.pick_html(W.scripts_compile(st), Nil{}, [Ui.says(W.Ev, "span", "tag tag--danger", "Script errors")])

def play_controls(+st: W.St) -> Web.HTML<W.Ev>:
  Web.node{"div", [Web.attr{"class", "editor-play"}, Web.attr{"role", "group"}, Web.attr{"aria-label", "Play"}], List.append(&2, Web.HTML<W.Ev>, [
    play_button(U32.is_eq(W.play_mode(st), 0)),
    Ui.toggle(W.Ev, [Ui.btn_ghost{}, Ui.btn_toggle{}, Ui.btn_sm{}], "", "Pause", U32.is_eq(W.play_mode(st), 2), W.p_pause{}),
    Ui.icon_button(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}, Ui.btn_icon{}, Ui.btn_round{}], "Next tick", "chevron-right", W.p_step{})],
    List.append(&2, Web.HTML<W.Ev>, mode_tag(W.play_mode(st)), broken_tag(st)))}

def save_button(dirty: Bool) -> Web.HTML<W.Ev>:
  match dirty:
    case True{}:
      Ui.button(W.Ev, [Ui.btn_filled{}, Ui.btn_sm{}], "Save", W.p_save{})
    case False{}:
      Ui.button(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}], "Save", W.p_save{})

def transform_button(+st: W.St, +tool: G.TransformTool, +label: String) -> Web.HTML<W.Ev>:
  +shortcut = String.drop(G.key(tool), 3n)
  +active = String.eq(G.key(tool), G.key(W.transform_tool(st)))
  Ui.button_with(W.Ev, [Ui.btn_plain{}, Ui.btn_toggle{}, Ui.btn_sm{}], "",
    List.append(&2, Web.Attr<W.Ev>, [Web.attr{"type", "button"}, Web.attr{"aria-pressed", Ui.bool_text(active)},
     Web.attr{"aria-keyshortcuts", shortcut}, Web.attr{"title", label ++ " (" ++ shortcut ++ ")"},
     Web.on{Web.click{W.g_tool{tool}}}], P.disabled(Bool.not(W.gizmo_enabled(st)))), [Web.text{label}])

def transform_tools(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  P.pick_html(U32.is_eq(W.play_mode(st), 0),
    [Ui.box(W.Ev, "div", "editor-transform-tools", [Web.attr{"role", "group"}, Web.attr{"aria-label", "Transform tools"}],
      [transform_button(st, G.TransformTool.Move{}, "Move"), transform_button(st, G.TransformTool.Rotate{}, "Rotate"),
       transform_button(st, G.TransformTool.Scale{}, "Scale")])], Nil{})

def toolbar(+st: W.St) -> Web.HTML<W.Ev>:
  Web.node{"header", [Web.attr{"class", "toolbar editor-toolbar"}], [
    Ui.box(W.Ev, "div", "editor-toolbar__start", [], List.append(&2, Web.HTML<W.Ev>, [Ui.says(W.Ev, "span", "item-title", W.project_name(st)), Ui.says(W.Ev, "span", "meta", "/"), Ui.says(W.Ev, "span", "item-title", W.scene_name(W.cut(st)))],
      P.pick_html(W.dirty(st), [Ui.says(W.Ev, "span", "meta", "Not saved")], Nil{}))),
    play_controls(st),
    Ui.box(W.Ev, "div", "editor-toolbar__end", [], List.append(&2, Web.HTML<W.Ev>, transform_tools(st), [save_button(W.dirty(st))]))]}

# ---------- The dock ----------

def dock_view(+n: U32, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match n:
    case 1:
      C.view(st)
    case 2:
      An.view(st)
    case _:
      Pj.view(st)

def dock(+st: W.St) -> Web.HTML<W.Ev>:
  Ui.panel_as(W.Ev, "section", "editor-window editor-dock", [Web.attr{"aria-label", "Project, Console and Animation"}],
    Ui.panel_header(W.Ev, [
      Ui.segmented(W.Ev, [], "Dock", [
        Ui.choice(W.Ev, "Project", U32.is_eq(W.dock(st), 0), W.a_tab{0}),
        Ui.choice(W.Ev, C.tab_name(st), U32.is_eq(W.dock(st), 1), W.a_tab{1}),
        Ui.choice(W.Ev, "Animation", U32.is_eq(W.dock(st), 2), W.a_tab{2})])]) <> dock_view(W.dock(st), st))

# ---------- Over the viewport ----------

# What the Animation tab plays, over the viewport: the character, its clip, in place.
def showing(+st: W.St) -> Web.HTML<W.Ev>:
  Web.node{"div", [Web.attr{"class", "editor-showing"}], P.pick_html((W.is_open(st) && Bool.not(Cd.is_open(W.code(st)))), An.showing_kids(W.has_character(st), st), Nil{})}

# ---------- The page ----------

# The screen's styles, with Bend-UI's tokens. The body becomes a grid of three columns
# (Hierarchy, viewport, Inspector) and three rows (toolbar, viewport, dock); the editor's window,
# which is already on the page, takes the middle.
def styles() -> String:
  "body[data-editor] { --inspector-width: min(calc(var(--side-width) + var(--space-8) + var(--space-6)), max(var(--side-width), calc(100vw / 3))); display: grid; grid-template-columns: var(--side-width) minmax(0, 1fr) var(--inspector-width); grid-template-rows: auto minmax(0, 1fr) var(--side-width); height: 100dvh; overflow: hidden; gap: 0; }" ++
  "body[data-editor] > .window { grid-column: 2; grid-row: 2; min-width: 0; min-height: 0; border-radius: 0; }" ++
  ".editor-toolbar { grid-column: 1 / 4; grid-row: 1; display: grid; grid-template-columns: 1fr auto 1fr; align-items: center; gap: var(--space-2); padding: var(--space-1) var(--space-3); border-bottom: var(--border-width) solid var(--border); background: var(--bg); }" ++
  ".editor-toolbar__start { display: flex; align-items: center; gap: var(--space-2); min-width: 0; }" ++
  ".editor-toolbar__end { display: flex; flex-wrap: wrap; justify-content: flex-end; align-items: center; gap: var(--space-2); }" ++
  ".editor-transform-tools { display: flex; gap: var(--space-1); }" ++
  ".editor-play { display: flex; align-items: center; gap: var(--space-1); }" ++
  ".editor-window { display: flex; flex-direction: column; min-height: 0; min-width: 0; border-radius: 0; border: 0; background: var(--bg); }" ++
  ".editor-window__body { flex: 1; overflow: auto; min-height: 0; }" ++
  ".editor-hierarchy { grid-column: 1; grid-row: 2; border-right: var(--border-width) solid var(--border); }" ++
  ".editor-hierarchy__tree:focus-visible { outline: var(--focus-width) solid var(--accent); outline-offset: var(--focus-offset); border-radius: var(--radius-sm); }" ++
  ".editor-dock { grid-column: 1 / 3; grid-row: 3; border-top: var(--border-width) solid var(--border); }" ++
  ".editor-dock__bar { display: flex; align-items: center; gap: var(--space-2); padding: var(--space-1) var(--space-2); border-bottom: var(--border-width) solid var(--border); min-width: 0; }" ++
  ".editor-dock__scroll { flex: 1; overflow: auto; min-height: 0; padding: var(--space-2); }" ++
  ".editor-project { flex: 1; display: grid; grid-template-columns: var(--side-width) minmax(0, 1fr); min-height: 0; }" ++
  ".editor-project__folders { border-right: var(--border-width) solid var(--border); }" ++
  ".editor-project__crumbs { flex: 1; }" ++
  ".editor-project__search { width: calc(var(--side-width) * 3 / 4); }" ++
  ".editor-project__naming .input { width: var(--side-width); }" ++
  ".editor-project__tiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(calc(var(--space-8) + var(--space-5)), 1fr)); gap: var(--space-1); align-content: start; }" ++
  ".editor-project__tile { height: auto; flex-direction: column; align-items: center; gap: var(--space-1); padding: var(--space-2) var(--space-1); border-radius: var(--radius-md); position: relative; min-width: 0; }" ++
  ".editor-project__name { font-size: var(--text-xs); max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }" ++
  ".editor-project__warning { position: absolute; top: var(--space-1); right: var(--space-1); color: var(--warning-text); }" ++
  ".editor-console__lines { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: var(--space-hairline); font-size: var(--text-sm); }" ++
  ".editor-console__line { display: flex; align-items: baseline; gap: var(--space-2); padding: var(--space-1) var(--space-2); border-radius: var(--radius-sm); }" ++
  ".editor-console__line:nth-child(odd) { background: var(--surface-2); }" ++
  ".editor-console__line[data-tone='error'] .editor-console__icon, .editor-console__line[data-tone='error'] .editor-console__tone { color: var(--danger-text); }" ++
  ".editor-console__line[data-tone='warning'] .editor-console__icon, .editor-console__line[data-tone='warning'] .editor-console__tone { color: var(--warning-text); }" ++
  ".editor-console__icon { flex: none; align-self: center; }" ++
  ".editor-console__tone { flex: none; font-weight: var(--weight-medium); }" ++
  ".editor-console__text { min-width: 0; overflow-wrap: anywhere; white-space: pre-wrap; }" ++
  ".editor-showing { grid-column: 2; grid-row: 2; align-self: start; justify-self: start; margin: var(--space-4); z-index: var(--layer-foot); pointer-events: none; display: flex; flex-wrap: wrap; gap: var(--space-1); }" ++
  ".editor-transport { gap: var(--space-2); flex-wrap: wrap; }" ++
  ".editor-transport__time { flex: 1; min-width: var(--space-8); accent-color: var(--accent); }" ++
  ".editor-transport__read { font-family: var(--font-mono); font-size: var(--text-sm); color: var(--text-2); font-variant-numeric: tabular-nums; }" ++
  ".editor-transport__motion { display: flex; align-items: center; gap: var(--space-2); font-size: var(--text-sm); color: var(--text-2); }" ++
  ".editor-anim__list { display: flex; flex-direction: column; gap: var(--space-1); }" ++
  ".editor-anim__picture { width: var(--control-lg); height: var(--control-lg); flex: none; border-radius: var(--radius-md); background: var(--bg); border: var(--border-width) solid var(--border); stroke: var(--text-2); stroke-width: var(--space-hairline); stroke-linecap: round; fill: none; }" ++
  ".editor-anim__picture circle { fill: var(--text-2); stroke: none; }" ++
  ".editor-anim__help { margin: 0; font-size: var(--text-sm); line-height: var(--leading-ui); color: var(--text-detail); }" ++
  ".editor-anim__foot { display: flex; flex-direction: column; padding: var(--space-2); }" ++
  ".editor-menu-layer { position: fixed; inset: 0; z-index: var(--layer-menu); }" ++
  ".editor-context-menu { position: fixed; top: auto; z-index: var(--layer-menu); }" ++
  Ic.styles() ++ Ce.styles() ++ H.styles() ++ I.styles()

def Work.menu_keys(menu: W.HierarchyMenu) -> List<&2, Web.Attr<W.Ev>>:
  match menu:
    case W.HierarchyMenu.Closed{}:
      []
    case W.HierarchyMenu.At{_, _, _, _}:
      [Web.on{Web.key_down{W.h_menu_key{}}}]

# The windows, as children of the page's body, around the editor's window.
def render(+st: W.St) -> Web.HTML<W.Ev>:
  +menu = W.hierarchy_menu(st)
  Web.node{"body", Web.attr{"data-editor", ""} <> Web.attr{"data-motion", P.pick_text(D.reduce_motion(W.still(st)), "reduce", "")} <> Work.menu_keys(menu), List.append(&2, Web.HTML<W.Ev>, [
    Web.node{"style", [], [Web.text{styles()}]},
    toolbar(st), H.panel(st), showing(st), I.panel(st), dock(st)], List.concat(&2, Web.HTML<W.Ev>, [Ce.panel(st), Pj.context_menu(W.project_menu(W.cut(st)), st), H.context_menu(menu, st)]))}

# Is the page showing a time that moves by itself now? Then it is drawn every frame (Engine/Source/Editor/app.js
# asks before drawing it again): the Animation tab's time bar, while a character is selected.
def draws_frames(+st: W.St) -> Bool:
  (W.is_open(st) && W.has_character(st))

# ---------- What clicks and keystrokes mean ----------

# A keystroke, a key or a move of a bar carries what it has: the message comes back holding it.
def on_input(+msg: W.Ev, +got: Web.Input) -> W.Ev:
  match msg got:
    case W.a_scrub{_} Web.typed{v}:
      W.a_scrub{v}
    case W.s_number{n, k, _} Web.typed{v}:
      W.s_number{n, k, v}
    case W.s_graph{n, k, _} Web.typed{v}:
      W.s_graph{n, k, v}
    case W.d_name{id, _} Web.typed{v}:
      W.d_name{id, v}
    case W.d_tag_text{_} Web.typed{v}:
      W.d_tag_text{v}
    case W.d_tag_key{_} Web.key{name, _, _}:
      W.d_tag_key{name}
    case W.d_typed{e, _} Web.typed{v}:
      W.d_typed{e, v}
    case W.r_num{k, a, _} Web.typed{v}:
      W.r_num{k, a, v}
    case W.f_query{_} Web.typed{v}:
      W.f_query{v}
    case W.o_center{a, _} Web.typed{v}:
      W.o_center{a, v}
    case W.o_size{n, _} Web.typed{v}:
      W.o_size{n, v}
    case W.o_land_number{n, _} Web.typed{v}:
      W.o_land_number{n, v}
    case W.x_num{k, f, _} Web.typed{v}:
      W.x_num{k, f, v}
    case W.x_int{k, f, _} Web.typed{v}:
      W.x_int{k, f, v}
    case W.x_text{k, f, _} Web.typed{v}:
      W.x_text{k, f, v}
    case W.x_vec{k, f, a, _} Web.typed{v}:
      W.x_vec{k, f, a, v}
    case W.k_typed{_} Web.typed{v}:
      W.k_typed{v}
    case W.f_name{_} Web.typed{v}:
      W.f_name{v}
    case W.h_key{_} Web.key{+name, mods, _}:
      +shift = U32.is_eq((mods .&. Spec.shift() : U32), Spec.shift())
      Bool.pick(W.Ev, (shift && H.range_key(name)), W.h_extend{name}, W.h_key{name})
    case W.h_name{_} Web.typed{text}:
      W.h_name{text}
    case W.h_rename_key{_} Web.key{name, _, _}:
      W.h_rename_key{name}
    case W.h_menu_key{} Web.key{name, _, _}:
      Bool.pick(W.Ev, String.eq(name, "escape"), W.h_close{}, W.a_left{})
    case W.h_menu{_, _, _, parent} Web.spot{x, y, _, h}:
      W.h_menu{x, y, h, parent}
    case W.h_drop{anchor, pos, _} Web.dropped{data, _, _}:
      W.h_drop{anchor, pos, data}
    case W.f_key{path, _} Web.key{name, _, _}:
      W.f_key{path, name}
    case W.f_menu{_, _, _, path} Web.spot{x, y, _, h}:
      W.f_menu{x, y, h, path}
    case W.x_add_to{i, _} Web.dropped{name, _, _}:
      W.x_add_to{i, name}
    case W.k_complete{_} Web.edited{before, _}:
      W.k_complete{Cp.token(before)}
    case _ _:
      msg

# An actor's place typed in Play changes the running copy only; Stop forgets it (Engine/Source/Runtime/Play/).
# A rule's change is the editor's: it is kept, and Save writes it.
#
# a_left is the last case on purpose, and must stay last: Bend-UI's driver hands this page the
# events of any page mounted inside it (Editor Defaults, in the editor's window;
# Engine/Docs/bend-ui-requests.txt), and Bend's JS takes a constructor it does not know as the last case
# of a match. a_left changes nothing, so a foreign event changes nothing.
def Work.hierarchy_drop(move: Bool, +st: W.St, +anchor: Id.Id, +pos: W.DropPosition, +data: String) -> W.St:
  match move:
    case True{}:
      Tree.moved(st, anchor, pos, data)
    case False{}:
      P.pick_st(Id.is_none(anchor), st, Xs.added_to(st, S.index_of(W.scene(st), anchor), data))

def Work.hierarchy_key(draft: Bool, f2: Bool, +st: W.St, +name: String) -> W.St:
  match draft f2:
    case True{} _:
      st
    case False{} True{}:
      Rn.begin(st, S.id(S.at(W.scene(st), W.selected(st))))
    case False{} False{}:
      H.key(st, name)

def step(+ev: W.Ev, +st: W.St) -> W.St:
  match ev:
    case W.a_tab{n}:
      W.opened(st, n)
    case W.a_mirror{m}:
      An.tried((W.has_character(st) && W.picked(W.lib(st))), W.with_lib(st, W.with_mirror(W.lib(st), m)))
    case W.a_keep{}:
      W.on_character((W.has_character(st) && Fig.shows_trial(W.figure(st))), st, Fig.keep(W.figure(st)))
    case W.a_drop{}:
      W.with_lib(W.on_character((W.has_character(st) && Bool.not(Fig.shows_trial(W.figure(st)))), st, Fig.remove_shown(W.figure(st))), W.unpicked(W.lib(st)))
    case W.a_show{n}:
      W.with_lib(W.on_character(W.has_character(st), st, Fig.show(W.figure(st), n)), W.unpicked(W.lib(st)))
    case W.a_play{on}:
      W.on_character(W.has_character(st), st, Fig.set_on(W.figure(st), on))
    case W.a_step{ahead}:
      W.on_character(W.has_character(st), st, Fig.step_frame(Fig.set_on(W.figure(st), False{}), ahead))
    case W.a_scrub{text}:
      An.seeked(st, F32.read(text))
    case W.an_actor{i}:
      W.chosen(st, i)
    case W.a_motion{b}:
      W.stilled(st, b)
    case W.s_apply{id}:
      Sh.applied(st, id)
    case W.s_number{name, k, text}:
      Sh.numbered(st, name, k, F32.read(text))
    case W.s_set{name, value}:
      Sh.rematerial(Sh.has_material(st), st, A.edit(Sh.material(st), Sh.params(st), name, [value]))
    case W.s_graph{name, k, text}:
      Sh.graphed(st, name, k, F32.read(text))
    case W.p_play{}:
      W.played(Rn.cancel(W.clear_object_fields(st)))
    case W.p_pause{}:
      W.paused(st)
    case W.p_step{}:
      W.stepped(st)
    case W.p_save{}:
      W.saved(st)
    case W.d_name{id, text}:
      Ob.renamed(st, id, text)
    case W.d_tag{id, name}:
      Ob.selected(st, id, name)
    case W.d_tag_open{deleting}:
      Ob.tag_open(st, deleting)
    case W.d_tag_cancel{}:
      Ob.tag_cancel(st)
    case W.d_tag_text{text}:
      Ob.tag_typed(st, text)
    case W.d_tag_key{name}:
      Ob.tag_key(st, name)
    case W.d_tag_add{}:
      Ob.tag_added(st)
    case W.d_tag_delete_pick{name}:
      Ob.delete_pick(st, name)
    case W.d_tag_delete{}:
      Ob.tag_deleted(st)
    case W.d_typed{e, text}:
      Sc.typed(st, e, text)
    case W.g_tool{tool}:
      W.set_tool(st, tool)
    case W.g_place{i, name, tool, place}:
      W.gizmo_place(st, i, name, tool, place)
    case W.d_visible{}:
      Sc.visibility(st)
    case W.h_key{name}:
      Work.hierarchy_key(W.renaming(W.rename(st)), String.eq(name, "f2"), st, name)
    case W.h_extend{name}:
      P.pick_st(W.renaming(W.rename(st)), st, H.extend(st, name))
    case W.h_select{i, toggle, range}:
      Sel.pick(Rn.cancel(st), i, toggle, range)
    case W.h_rename{id}:
      Rn.begin(st, id)
    case W.h_duplicate{id}:
      Dup.duplicate(Dup.allowed(st), st, id)
    case W.h_copy{id}:
      Dup.copied(Dup.allowed(st), st, id)
    case W.h_paste{id}:
      Dup.pasted(Dup.allowed(st), st, id)
    case W.h_name{text}:
      Rn.typed(W.rename(st), st, text)
    case W.h_rename_key{name}:
      Rn.key(String.eq(name, "escape"), String.eq(name, "enter"), st)
    case W.h_fold{id}:
      H.fold(st, id)
    case W.h_view{id}:
      P.pick_st(Mk.is_editing(st), W.toggle_view(st, id), st)
    case W.h_lock{id}:
      P.pick_st(Mk.is_editing(st), W.toggle_lock(st, id), st)
    case W.h_menu{x, y, h, parent}:
      P.pick_st(Mk.is_editing(st), W.with_hierarchy_menu(Rn.cancel(st), W.HierarchyMenu.At{x, y, h, parent}), st)
    case W.h_close{}:
      W.with_hierarchy_menu(st, W.HierarchyMenu.Closed{})
    case W.h_menu_key{}:
      st
    case W.h_drop{anchor, pos, data}:
      Work.hierarchy_drop(Tree.is_move(data), st, anchor, pos, data)
    case W.r_add{}:
      I.rule_added(st)
    case W.r_drop{k}:
      I.ruled(st, Ru.dropped(W.rules(st), k))
    case W.r_when{k, n}:
      I.ruled(st, Ru.with_when(W.rules(st), k, n))
    case W.r_does{k, n}:
      I.ruled(st, Ru.with_does(W.rules(st), k, n))
    case W.r_num{k, a, text}:
      I.rule_number(st, k, a, F32.read(text))
    case W.r_clip{k, n}:
      I.ruled(st, Ru.with_clip(W.rules(st), k, n))
    case W.f_tree{path}:
      Pj.treed(st, path)
    case W.f_go{path}:
      Pj.went(st, path)
    case W.f_pick{path}:
      Pj.picked(st, path)
    case W.f_query{text}:
      W.with_files(st, W.with_files_query(W.files(st), text))
    case W.f_naming{on}:
      W.with_files(st, W.with_naming(W.files(st), on))
    case W.f_name{text}:
      W.with_files(st, W.with_new_name(W.files(st), text))
    case W.f_make{}:
      Pj.made(st)
    case W.f_listed{text}:
      Pj.listed(st, text)
    case W.f_text{path, text}:
      Ce.text_in(Pj.read(st, path, text), path, text)
    case W.c_log{tone, text}:
      W.logged(st, tone, text)
    case W.c_clear{}:
      W.with_log(st, Nil{})
    case W.h_make{n}:
      Mk.made(W.with_hierarchy_menu(st, W.HierarchyMenu.Closed{}), n)
    case W.h_child{n, parent}:
      Mk.made_under(W.with_hierarchy_menu(st, W.HierarchyMenu.Closed{}), n, parent)
    case W.h_delete{}:
      Mk.deleted(st)
    case W.h_delete_at{id}:
      Mk.deleted_at(st, id)
    case W.f_new{what}:
      Pj.started(st, what)
    case W.f_menu{x, y, h, path}:
      W.with_cut(st, W.with_menu(W.cut(st), W.ProjectMenu.At{x, y, h, path}))
    case W.f_menu_close{}:
      W.with_cut(st, W.with_menu(W.cut(st), W.ProjectMenu.Closed{}))
    case W.f_key{path, name}:
      P.pick_st(String.eq(String.to_lower(name), "delete"), Pj.delete_requested(st, path), st)
    case W.f_delete{path}:
      Pj.delete_requested(st, path)
    case W.f_delete_confirm{}:
      Pj.delete_confirmed(W.project_menu(W.cut(st)), st)
    case W.f_open{name, force}:
      P.pick_st((force || Bool.not(W.dirty(st))), W.asked(st, "open", name), st)
    case W.k_open{path}:
      Ce.opened(st, path)
    case W.k_typed{text}:
      Ce.typed(st, text)
    case W.k_complete{before}:
      W.with_code(st, Cd.with_prefix(W.code(st), before))
    case W.k_checked{text, found, p}:
      Ce.checked(st, text, found, p)
    case W.k_save{}:
      Ce.save(st)
    case W.k_close{force}:
      Ce.close(st, force)
    case W.o_add{}:
      Co.added(st)
    case W.o_drop{}:
      Co.dropped(st)
    case W.o_shape{n}:
      Co.shaped(st, n)
    case W.o_center{a, text}:
      Co.centered(st, a, F32.read(text))
    case W.o_size{n, text}:
      Co.sized(st, n, F32.read(text))
    case W.o_switch{kind}:
      Co.switched(st, kind)
    case W.o_land{}:
      Te.added(st)
    case W.o_unland{}:
      Te.dropped(st)
    case W.o_land_endless{}:
      Te.endless_switched(st)
    case W.o_land_number{n, text}:
      Te.numbered(st, n, F32.read(text))
    case W.x_add{name}:
      Xs.added(st, name)
    case W.x_add_to{i, name}:
      Xs.added_to(st, i, name)
    case W.x_drop{k}:
      Xs.dropped(st, k)
    case W.x_num{k, f, text}:
      Xs.numbered(st, k, f, text)
    case W.x_int{k, f, text}:
      Xs.counted(st, k, f, text)
    case W.x_flag{k, f, on}:
      Xs.set_field(st, k, f, Val.Value.Flag{on})
    case W.x_text{k, f, text}:
      Xs.set_field(st, k, f, Val.Value.Text{text})
    case W.x_vec{k, f, a, text}:
      Xs.axised(st, k, f, a, text)
    case W.x_ref{k, f, n}:
      Xs.referred(st, k, f, n)
    case W.a_left{}:
      st
    case W.n_save{_}:
      st
    case W.n_load{_}:
      st
    case W.n_saved{path}:
      Server.saved(st, path)
    case W.n_made{path, list}:
      Server.made(st, path, list)
    case W.n_failed{what, why}:
      Server.failed(st, what, why)
    case W.n_removed{path}:
      Server.removed(st, path)
    case W.n_kept{why}:
      Server.kept(st, why)

# The state after an event, with every graph material remembered.
def View.sent(+ev: W.Ev, +next: W.St, +before: W.St) -> Web.Update<W.St, W.Ev>:
  Web.update{next, Server.after(ev, next, before)}

# What is asked of the dev server and of the browser's address goes with it (server.bend).
def on_event(+ev: W.Ev, +st: W.St) -> Web.Update<W.St, W.Ev>:
  View.sent(ev, Sh.remembered(step(ev, st)), st)

# Each rotation sample edits the angles at the press, so a quaternion split near 90 degrees
# cannot feed different angles into the next sample of the same drag.
def inspector_drag_event(+ev: W.Ev, +st: W.St, +origin: W.St) -> Web.Update<W.St, W.Ev>:
  match ev:
    case W.d_typed{O.Rot{axis}, text}:
      +actor = Sc.actor(st)
      +place = Tr.with_rotation(S.place(actor), Tr.rotation(S.place(Sc.actor(origin))))
      +seed = W.with_scene(st, S.put(W.scene(st), W.selected(st), S.with_place(actor, place)))
      on_event(W.d_typed{O.Rot{axis}, text}, seed)
    case _:
      on_event(ev, st)
