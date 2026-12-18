# The workspace's state: what every window of the editor shares (the scene, the actor selected,
# the system asking for less motion) and what each window remembers (the desk: the dock's tab,
# the Project window's files, the Console's lines, the scene's rules, whether there is something
# to save, what the Inspector shows; the clip picked; the shader catalog; Play; the script editor),
# and the one kind of event every window sends. Each window (Engine/Source/Editor/hierarchy/, Engine/Source/Editor/inspector/,
# Engine/Source/Editor/project/, Engine/Source/Editor/console/, Engine/Source/Editor/animation/, Engine/Source/Editor/shaders/, Engine/Source/Editor/code/) reads and
# changes it; Engine/Source/Editor/workspace/view.bend puts the windows in their places and says what an event does.
#
# Play waits while a script of the project does not compile (Engine/Source/Runtime/Scripting/problem.bend): pressing
# it then says so in the Console and opens it, as Unity answers Play with a compiler error.
#
# Limits now:
# - The windows share one kind of event (Ev): a new window adds its events here.
# - Some shared classes are still named editor-anim__*, from when Animation was the only screen.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Physics/bodies.bend as Bo
import ../../Runtime/Engine/Scene/id.bend as Id
import ../../Runtime/Engine/Scene/spatial.bend as Sp
import ../../Runtime/Core/transform.bend as Tr
import ../../Runtime/Animation/figure.bend as Fig
import ../../Runtime/Renderer/shader/asset.bend as A
import ../../Runtime/Scripting/rule.bend as R
import ../../Runtime/Scripting/problem.bend as Pb
import ../scene/panels.bend as O
import ../viewport/transform-gizmo.bend as G
import ../code/code.bend as Cd
import ../../Runtime/Scripting/attach.bend as At
import ../../../../Projects/prefabs.bend as Pre

# The animation library's clip picked in the Project window (its collection and place in it,
# when `picked`), and Mirror.
type Lib is Data:
  Lib{folder: U32, k: U32, picked: Bool, mirror: Bool}

# What the Shaders screen remembers: the project's catalog of shaders (with
# the problems found so far), and every actor as it was when its material
# was last a graph (so "Original graph" can bring it back).
type Shade is Data:
  Shade{catalog: A.Catalog, graphs: S.Scene}

# Play, as the toolbar shows it: the mode (0 editing, 1 playing, 2 paused), how many times Step
# was pressed, and how many times Save was. Engine/Source/Runtime/Play/play.bend's session follows it (Engine/Source/Editor/app.js hands the mode
# over with to_mode, and runs one tick for each new Step).
type Run is Data:
  Run{mode: U32, steps: U32, saves: U32, transform_tool: G.TransformTool}

type GizmoTarget is Data:
  GizmoTarget{index: U32, name: String, place: Tr.Transform}

# A line of the Console: its tone ("error", "warning" or "info") and its text.
type Line is Data:
  Line{tone: String, text: String}

# The Project window: the project's folder on disk, its files (inside that folder, as
# Engine/Source/Programs/project/files.js lists them), the folders open in the tree, the folder shown, the asset
# picked ("" for none), the search, the New folder field (open, and its text), and the text of
# the file picked (as the dev server read it).
type Files is Data:
  Files{folder: String, paths: List<&2, String>, open: List<&2, String>, at: String, picked: String, query: String, naming: Bool, name: String, text: String}

# What the page asks of the dev server or of the browser (server.bend sends it): the n-th ask,
# the operation, and its project path.
type Ask is Data:
  Ask{n: U32, what: String, path: String}

# A Project file action. An empty context path is a right click on the background.
type ProjectMenu is Data:
  ProjectMenu.Closed{}
  ProjectMenu.At{x: F32, y: F32, height: F32, path: String}
  ProjectMenu.ConfirmDelete{path: String}
  ProjectMenu.Removing{}   # the dev server was asked to remove a file and has not answered

type HierarchyMenu is Data:
  HierarchyMenu.Closed{}
  HierarchyMenu.At{x: F32, y: F32, height: F32, parent: Id.Id}

type DropPosition is Data:
  DropPosition.Before{}
  DropPosition.Child{}
  DropPosition.After{}

type Rename is Data:
  Rename.Closed{}
  Rename.Draft{id: Id.Id, text: String, error: String}

# Session-only view settings. Generation-bearing ids keep recycled objects independent.
type Selection is Data:
  Selection{others: List<&2, Id.Id>, anchor: Id.Id}

type Hierarchy is Data:
  Hierarchy{folded: List<&2, Id.Id>, hidden: List<&2, Id.Id>, locked: List<&2, Id.Id>, menu: HierarchyMenu, visibility: U32, rename: Rename, selection: Selection}

# A session clipboard holds scene data as it was copied, including the recipe used by Save.
type ClipItem is Data:
  ClipItem{actor: S.Actor, root: Id.Id, recipe: Pre.Made, rules: List<&2, R.Rule>, pose: Maybe<&2, Sp.Pose>}

type Clipboard is Data:
  Clipboard{items: List<&2, ClipItem>, active: Id.Id}

# Which of the Inspector's inline tag controls is open.
type TagForm is Data:
  TagForm.Closed{}
  TagForm.Create{text: String}
  TagForm.ChooseDelete{}
  TagForm.ConfirmDelete{name: String}

# The Inspector's catalog for this scene, and its current field feedback.
type ObjectFields is Data:
  ObjectFields{tags: List<&2, String>, tag_form: TagForm, name_error: String}

# The scene being edited: its name, the actors made in the editor (Projects/prefabs.bend) and the
# actors of its code deleted (both saved, Engine/Source/Runtime/Engine/Scene/save.bend), how many times its list of
# actors changed (Engine/Source/Editor/app.js uploads them again: Engine/Source/Runtime/Platform/Web/gpu-driver.js's rebuild), the Project
# window's menu opened by a right click (and where), and what New is making ("folder",
# "scene", "script" or "shader"). The authored scene identifies renamed objects by their ids.
type Cut is Data:
  Cut{scene: String, made: List<&2, Pre.Made>, removed: List<&2, String>, built: U32, menu: ProjectMenu, what: String, hierarchy: Hierarchy, authored: S.Scene, clipboard: Clipboard, object_fields: ObjectFields}

# The desk: the dock's tab (0 Project, 1 Console, 2 Animation), the Project window, the Console's
# lines, the scene's rules (Engine/Source/Runtime/Scripting/rule.bend), whether they are the editor's own (saved in
# place of the code's), whether something Save writes was changed since the last Save, whether the
# Inspector shows the asset picked (or the actor selected), what is asked of the page, and the
# project's name.
type Desk is Data:
  Desk{dock: U32, files: Files, log: List<&2, Line>, rules: List<&2, R.Rule>, own: Bool, dirty: Bool, asset: Bool, ask: Ask, name: String, cut: Cut}

# The workspace: the scene, the actor selected, the system asking for less motion, the desk, the
# animation library's clip picked, the shader catalog, Play, and the script editor (with the
# project's scripts that do not compile).
type St is Data:
  Screen{scene: S.Scene, selected: U32, still: Bool, desk: Desk, lib: Lib, shade: Shade, run: Run, code: Cd.Code}

type Ev is Data:
  a_tab{n: U32}                      # the dock's tab: Project (0), Console (1) or Animation (2)
  a_left{}                           # a field was left (changes nothing)
  a_keep{}                           # Add to the character
  a_drop{}                           # Remove from the character
  a_show{n: U32}                     # a clip of the character was clicked (0: locomotion)
  a_play{on: Bool}                   # Play, or Stop
  a_step{ahead: Bool}                # one frame ahead, or back
  a_scrub{text: String}              # the time bar moved
  a_mirror{on: Bool}
  an_actor{i: U32}                    # an actor was clicked in the scene's list
  a_motion{still: Bool}              # the system's reduced motion changed
  s_apply{id: String}                # a shader was clicked ("": the original graph)
  s_number{name: String, k: U32, text: String}   # a number typed, or a slider moved, in a parameter
  s_set{name: String, value: F32}    # a toggle pressed, or a choice picked
  s_graph{name: String, k: U32, text: String}    # a number typed in a value of the original graph
  p_play{}                           # Play, or Stop
  p_pause{}                          # Pause, or go on
  p_step{}                           # one tick, while paused
  p_save{}                           # write the edited scene's places and rules to the project
  d_typed{edit: O.Edit, text: String}   # a number typed in the Inspector (Transform, Animation)
  g_tool{tool: G.TransformTool}         # a Transform tool chosen
  g_place{index: U32, name: String, tool: G.TransformTool, place: Tr.Transform}
  d_visible{}                       # toggle the object's own visibility
  d_name{id: Id.Id, text: String}    # object name committed in the Inspector
  d_tag{id: Id.Id, name: String}     # replace the object's tag, or clear it with an empty name
  d_tag_open{deleting: Bool}         # show the create field or the custom-tag picker
  d_tag_cancel{}                     # dismiss the inline tag control
  d_tag_text{text: String}           # a keystroke in the new-tag field
  d_tag_key{name: String}            # confirm or cancel the new-tag field from the keyboard
  d_tag_add{}                        # create the new tag and apply it to the selected object
  d_tag_delete_pick{name: String}    # show confirmation for the custom tag picked
  d_tag_delete{}                     # delete the confirmed choice from the whole scene
  h_key{name: String}                # a key on the Hierarchy
  h_extend{name: String}             # extend the range with the keyboard
  h_select{index: U32, toggle: Bool, range: Bool}
  h_fold{id: Id.Id}
  h_view{id: Id.Id}
  h_lock{id: Id.Id}
  h_menu{x: F32, y: F32, height: F32, parent: Id.Id}
  h_close{}
  h_menu_key{}
  h_drop{anchor: Id.Id, position: DropPosition, data: String}
  h_rename{id: Id.Id}
  h_duplicate{id: Id.Id}
  h_copy{id: Id.Id}
  h_paste{anchor: Id.Id}
  h_name{text: String}
  h_rename_key{name: String}
  r_add{}                            # Add Component: a Rule
  r_drop{k: U32}                     # rule k removed
  r_when{k: U32, n: U32}             # rule k's trigger: Clicked (0) or Started (1)
  r_does{k: U32, n: U32}             # rule k's response: Move (0), Turn (1) or Play (2)
  r_num{k: U32, axis: U32, text: String}   # a number of rule k: Move's X Y Z, or Turn's degrees
  r_clip{k: U32, n: U32}             # the clip rule k plays
  f_tree{path: String}               # a folder of the Project's tree clicked
  f_go{path: String}                 # a folder opened: a breadcrumb, or a double click
  f_pick{path: String}               # an asset clicked
  f_query{text: String}              # a keystroke in the Project's search
  f_naming{on: Bool}                 # New folder pressed, or the field closed
  f_name{text: String}               # a keystroke in the New folder field
  f_make{}                           # Create pressed
  f_listed{text: String}             # the project's files again, one per line
  f_text{path: String, text: String} # a file's text, as the dev server read it (server.bend)
  c_log{tone: String, text: String}  # a line for the Console
  c_clear{}                          # Clear pressed
  h_make{n: U32}                     # the Hierarchy's Create: index in the prefab catalog
  h_child{n: U32, parent: Id.Id}
  h_delete{}                         # remove the Hierarchy selection
  h_delete_at{id: Id.Id}             # remove the object or selection targeted by the menu
  f_new{what: String}                # Create: "folder", "scene", "script" or "shader"
  f_menu{x: F32, y: F32, h: F32, path: String}  # a right click in the Project window
  f_menu_close{}                     # the right click's menu closed
  f_key{path: String, name: String}   # a key on a Project tile
  f_delete{path: String}             # ask to remove this exact project file
  f_delete_confirm{}                  # remove the file shown in the confirmation
  f_open{name: String, force: Bool}  # open a scene; force: drop what is not saved
  k_open{path: String}               # open a script in the script editor ("scripts/Mover.bend")
  k_typed{text: String}              # a keystroke in the script editor: its whole text now
  k_complete{before: String}         # text before the code editor's caret
  k_checked{text: String, found: Bool, problem: Pb.Problem}   # Bend's checker answered for text (server.bend)
  k_save{}                           # Save the script (its button)
  k_close{force: Bool}               # Close the script editor; force: drop what is not saved
  o_add{}                            # Add Component > Collider, on the actor selected
  o_drop{}                           # its collider removed
  o_shape{n: U32}                    # its collider's shape picked: n among shape.bend's kinds
  o_center{a: U32, text: String}     # a number typed in the collider's center, on axis a
  o_size{n: U32, text: String}       # a number typed in the collider's shape: its number n
  o_switch{kind: String}             # its Collider or its Landscape switched on or off (component.bend's names)
  o_land{}                           # Add Component > Landscape, on the actor selected
  o_unland{}                         # its terrain removed
  o_land_endless{}                   # its terrain made endless, or given its side again
  o_land_number{n: U32, text: String}   # a number typed in the terrain: its number n (land.bend's names)
  x_add{name: String}                # Add Component > Script: this script, on the actor selected
  x_add_to{index: U32, name: String}  # script dropped on an actor
  x_drop{k: U32}                     # its script k removed
  x_num{k: U32, field: String, text: String}   # a number typed in a field of script k
  x_int{k: U32, field: String, text: String}   # a whole number typed in a field of script k
  x_flag{k: U32, field: String, on: Bool}      # a switch of script k pressed
  x_text{k: U32, field: String, text: String}  # a text typed in a field of script k
  x_vec{k: U32, field: String, axis: U32, text: String}   # an axis of a Vector field of script k
  x_ref{k: U32, field: String, n: U32}         # a reference of script k set to the scene's actor n
  n_save{text: String}               # Save's text is ready (Engine/Source/Editor/app.js hands it): send it to the dev server
  n_saved{path: String}              # the dev server wrote the scene's saved file there
  n_made{path: String, list: String} # the dev server made the folder; the project's files again
  n_failed{what: String, text: String}   # the dev server did not do `what`, and why
  n_removed{path: String}            # the dev server removed the file
  n_kept{text: String}               # the dev server did not remove the file, and why
  n_load{url: String}                # the page opens again at this address (after a create or a write)

def no_ask() -> Ask:
  Ask{0, "", ""}

# The shader files that could not be used, as the Console's first lines.
def problem_lines(ps: List<&2, A.Problem>) -> List<&2, Line>:
  match ps:
    case Nil{}:
      Nil{}
    case +h <> t:
      Line{"warning", A.problem_label(h) ++ " (" ++ A.path(h) ++ "): " ++ A.message(h)} <> problem_lines(t)

# The scripts that do not compile, as Console lines: the engine reports each one when the
# project opens (Engine/Source/Programs/project/registry.js found them).
def script_lines(ps: List<&2, Pb.Problem>) -> List<&2, Line>:
  match ps:
    case Nil{}:
      Nil{}
    case +h <> t:
      Line{"error", Pb.said(h)} <> script_lines(t)

# The dock's tab when the editor opens: the Console when a script does not compile, so it is seen.
def first_tab(broken: Bool) -> U32:
  match broken:
    case True{}:
      1
    case False{}:
      0

# The workspace on a project: the scene as it opens, the system's reduced motion, the project's
# shader catalog and files, the scene's rules and whether they are the editor's own, the project's
# name and folder, the scene's name, what the editor made and deleted in it, and the project's
# scripts that do not compile.
def start(+scene: S.Scene, +still: Bool, +catalog: A.Catalog, +paths: List<&2, String>, +rules: List<&2, R.Rule>, +own: Bool, +name: String, +folder: String, +sc: String, +made: List<&2, Pre.Made>, +removed: List<&2, String>, +broken: List<&2, Pb.Problem>, +offers: List<&2, At.Offer>, +authored: S.Scene, +tags: List<&2, String>, +dirty: Bool) -> Web.Update<St, Ev>:
  +c : Cut = Cut{sc, made, removed, 0, ProjectMenu.Closed{}, "", Hierarchy{[], [], [], HierarchyMenu.Closed{}, 0, Rename.Closed{}, Selection{[], Id.none()}}, authored, Clipboard{[], Id.none()}, ObjectFields{tags, TagForm.Closed{}, ""}}
  Web.update{Screen{scene, 0, still, Desk{first_tab(Pb.any(broken)), Files{folder, paths, ["Assets"], "Assets", "", "", False{}, "", ""}, List.append(&2, Line, script_lines(broken), problem_lines(A.problems(catalog))), rules, own, dirty, False{}, no_ask(), name, c}, Lib{0, 0, False{}, False{}}, Shade{catalog, scene}, Run{0, 0, 0, G.TransformTool.Move{}}, Cd.start(broken, offers)}, Web.none{}}

# ---------- The state's components ----------

def scene(+st: St) -> S.Scene:
  match st:
    case Screen{s, _, _, _, _, _, _, _}:
      s

def selected(+st: St) -> U32:
  match st:
    case Screen{_, i, _, _, _, _, _, _}:
      i

def still(+st: St) -> Bool:
  match st:
    case Screen{_, _, b, _, _, _, _, _}:
      b

def desk(+st: St) -> Desk:
  match st:
    case Screen{_, _, _, d, _, _, _, _}:
      d

def with_desk(+st: St, +d: Desk) -> St:
  match st:
    case Screen{s, i, b, _, l, h, r, c}:
      Screen{s, i, b, d, l, h, r, c}

# ----- The desk's components

def dock.of(+d: Desk) -> U32:
  Desk{n, _, _, _, _, _, _, _, _, _} = d
  n

def dock(+st: St) -> U32:
  dock.of(desk(st))

def files.of(+d: Desk) -> Files:
  Desk{_, f, _, _, _, _, _, _, _, _} = d
  f

def files(+st: St) -> Files:
  files.of(desk(st))

def log.of(+d: Desk) -> List<&2, Line>:
  Desk{_, _, g, _, _, _, _, _, _, _} = d
  g

def log(+st: St) -> List<&2, Line>:
  log.of(desk(st))

def rules.of(+d: Desk) -> List<&2, R.Rule>:
  Desk{_, _, _, rs, _, _, _, _, _, _} = d
  rs

def rules(+st: St) -> List<&2, R.Rule>:
  rules.of(desk(st))

def own_rules.of(+d: Desk) -> Bool:
  Desk{_, _, _, _, o, _, _, _, _, _} = d
  o

def own_rules(+st: St) -> Bool:
  own_rules.of(desk(st))

def dirty.of(+d: Desk) -> Bool:
  Desk{_, _, _, _, _, y, _, _, _, _} = d
  y

def dirty(+st: St) -> Bool:
  dirty.of(desk(st))

# Does the Inspector show the asset picked in the Project window (or the actor selected)?
def shows_asset.of(+d: Desk) -> Bool:
  Desk{_, _, _, _, _, _, a, _, _, _} = d
  a

def shows_asset(+st: St) -> Bool:
  shows_asset.of(desk(st))

def ask.of(+d: Desk) -> Ask:
  Desk{_, _, _, _, _, _, _, k, _, _} = d
  k

def ask(+st: St) -> Ask:
  ask.of(desk(st))

def project_name.of(+d: Desk) -> String:
  Desk{_, _, _, _, _, _, _, _, n, _} = d
  n

def project_name(+st: St) -> String:
  project_name.of(desk(st))

def cut.of(+d: Desk) -> Cut:
  Desk{_, _, _, _, _, _, _, _, _, c} = d
  c

def cut(+st: St) -> Cut:
  cut.of(desk(st))

def with_cut.of(+d: Desk, +c: Cut) -> Desk:
  Desk{n, f, g, rs, o, y, a, k, nm, _} = d
  Desk{n, f, g, rs, o, y, a, k, nm, c}

def with_cut(+st: St, +c: Cut) -> St:
  with_desk(st, with_cut.of(desk(st), c))

# ----- The scene being edited (Cut)

def scene_name(+c: Cut) -> String:
  Cut{n, _, _, _, _, _, _, _, _, _} = c
  n

def made(+c: Cut) -> List<&2, Pre.Made>:
  Cut{_, m, _, _, _, _, _, _, _, _} = c
  m

def removed(+c: Cut) -> List<&2, String>:
  Cut{_, _, r, _, _, _, _, _, _, _} = c
  r

def built(+c: Cut) -> U32:
  Cut{_, _, _, b, _, _, _, _, _, _} = c
  b

def project_menu(+c: Cut) -> ProjectMenu:
  Cut{_, _, _, _, menu, _, _, _, _, _} = c
  menu

def making(+c: Cut) -> String:
  Cut{_, _, _, _, _, w, _, _, _, _} = c
  w

def authored(+c: Cut) -> S.Scene:
  Cut{_, _, _, _, _, _, _, base, _, _} = c
  base

def clipboard(+c: Cut) -> Clipboard:
  Cut{_, _, _, _, _, _, _, _, clip, _} = c
  clip

def object_fields.of(+c: Cut) -> ObjectFields:
  Cut{_, _, _, _, _, _, _, _, _, fields} = c
  fields

def object_fields(+st: St) -> ObjectFields:
  object_fields.of(cut(st))

def with_object_fields.of(+c: Cut, +fields: ObjectFields) -> Cut:
  Cut{n, m, r, b, menu, what, h, base, clip, _} = c
  Cut{n, m, r, b, menu, what, h, base, clip, fields}

def with_object_fields(+st: St, +fields: ObjectFields) -> St:
  with_cut(st, with_object_fields.of(cut(st), fields))

def custom_tags.of(+fields: ObjectFields) -> List<&2, String>:
  ObjectFields{tags, _, _} = fields
  tags

def custom_tags(+st: St) -> List<&2, String>:
  custom_tags.of(object_fields(st))

def tag_form.of(+fields: ObjectFields) -> TagForm:
  ObjectFields{_, form, _} = fields
  form

def tag_form(+st: St) -> TagForm:
  tag_form.of(object_fields(st))

def new_tag_field_id() -> String:
  "inspector-new-tag"

def tag_picker_id() -> String:
  "inspector-tag-picker"

def tag_delete_picker_id() -> String:
  "inspector-delete-tag-picker"

def tag_delete_cancel_id() -> String:
  "inspector-delete-tag-cancel"

def tag_form_focus(form: TagForm) -> String:
  match form:
    case TagForm.Closed{}:
      tag_picker_id()
    case TagForm.Create{_}:
      new_tag_field_id()
    case TagForm.ChooseDelete{}:
      tag_delete_picker_id()
    case TagForm.ConfirmDelete{_}:
      tag_delete_cancel_id()

def name_error.of(+fields: ObjectFields) -> String:
  ObjectFields{_, _, error} = fields
  error

def name_error(+st: St) -> String:
  name_error.of(object_fields(st))

def clear_object_fields(+st: St) -> St:
  with_object_fields(st, ObjectFields{custom_tags(st), TagForm.Closed{}, ""})

def with_clipboard(+c: Cut, +clip: Clipboard) -> Cut:
  Cut{n, m, r, b, menu, w, h, base, _, fields} = c
  Cut{n, m, r, b, menu, w, h, base, clip, fields}

def has_clipboard(clip: Clipboard) -> Bool:
  Clipboard{items, _} = clip
  Bool.not(List.is_empty(&2, ClipItem, items))

def with_made(+c: Cut, +m: List<&2, Pre.Made>) -> Cut:
  Cut{n, _, r, b, menu, w, h, base, clip, fields} = c
  Cut{n, m, r, b, menu, w, h, base, clip, fields}

def with_removed(+c: Cut, +r: List<&2, String>) -> Cut:
  Cut{n, m, _, b, menu, w, h, base, clip, fields} = c
  Cut{n, m, r, b, menu, w, h, base, clip, fields}

# The list of actors changed: what was made and deleted now, and one more change to upload.
def rebuilt(+c: Cut, +m: List<&2, Pre.Made>, +r: List<&2, String>) -> Cut:
  Cut{n, _, _, b, menu, w, h, base, clip, fields} = c
  Cut{n, m, r, (b + 1 : U32), menu, w, h, base, clip, fields}

# While a file is being removed the menu stays as it is: no other menu opens, and no second
# file is asked to be removed, until the dev server answers (settled).
def Cut.menu_after(now: ProjectMenu, +next: ProjectMenu) -> ProjectMenu:
  match now:
    case ProjectMenu.Removing{}:
      ProjectMenu.Removing{}
    case _:
      next

def Cut.is_removing(menu: ProjectMenu) -> Bool:
  match menu:
    case ProjectMenu.Removing{}:
      True{}
    case _:
      False{}

def removing(+c: Cut) -> Bool:
  Cut.is_removing(project_menu(c))

# The right click's menu: open or closed, where it was asked (x, y) and how tall the page is (h).
def with_menu(+c: Cut, +menu: ProjectMenu) -> Cut:
  Cut{n, m, r, b, now, w, h, base, clip, fields} = c
  Cut{n, m, r, b, Cut.menu_after(now, menu), w, h, base, clip, fields}

def with_making(+c: Cut, +w: String) -> Cut:
  Cut{n, m, r, b, now, _, h, base, clip, fields} = c
  Cut{n, m, r, b, Cut.menu_after(now, ProjectMenu.Closed{}), w, h, base, clip, fields}

# The dev server answered about the file being removed.
def settled(+c: Cut) -> Cut:
  Cut{n, m, r, b, _, w, h, base, clip, fields} = c
  Cut{n, m, r, b, ProjectMenu.Closed{}, w, h, base, clip, fields}

def hierarchy.of(c: Cut) -> Hierarchy:
  Cut{_, _, _, _, _, _, h, _, _, _} = c
  h

def hierarchy(+st: St) -> Hierarchy:
  hierarchy.of(cut(st))

def with_hierarchy.of(c: Cut, +h: Hierarchy) -> Cut:
  Cut{n, m, r, b, menu, w, _, base, clip, fields} = c
  Cut{n, m, r, b, menu, w, h, base, clip, fields}

def with_hierarchy(+st: St, +h: Hierarchy) -> St:
  with_cut(st, with_hierarchy.of(cut(st), h))

def hierarchy_menu.of(h: Hierarchy) -> HierarchyMenu:
  Hierarchy{_, _, _, menu, _, _, _} = h
  menu

def hierarchy_menu(+st: St) -> HierarchyMenu:
  hierarchy_menu.of(hierarchy(st))

def with_hierarchy_menu.of(panel: Hierarchy, +menu: HierarchyMenu) -> Hierarchy:
  Hierarchy{f, h, l, _, v, r, s} = panel
  Hierarchy{f, h, l, menu, v, r, s}

def with_hierarchy_menu(+st: St, +menu: HierarchyMenu) -> St:
  with_hierarchy(st, with_hierarchy_menu.of(hierarchy(st), menu))

def viewport_version.of(h: Hierarchy) -> U32:
  Hierarchy{_, _, _, _, v, _, _} = h
  v

def viewport_version(+st: St) -> U32:
  viewport_version.of(hierarchy(st))

def rename.of(h: Hierarchy) -> Rename:
  Hierarchy{_, _, _, _, _, r, _} = h
  r

def rename(+st: St) -> Rename:
  rename.of(hierarchy(st))

def with_rename.of(panel: Hierarchy, +rename: Rename) -> Hierarchy:
  Hierarchy{f, h, l, m, v, _, s} = panel
  Hierarchy{f, h, l, m, v, rename, s}

def with_rename(+st: St, +rename: Rename) -> St:
  with_hierarchy(st, with_rename.of(hierarchy(st), rename))

def renaming(r: Rename) -> Bool:
  match r:
    case Rename.Closed{}:
      False{}
    case Rename.Draft{_, _, _}:
      True{}

def rename_field_id() -> String:
  "editor-hierarchy-rename"

def hierarchy_tree_id() -> String:
  "editor-hierarchy-tree"

def W.selection_of(panel: Hierarchy) -> Selection:
  Hierarchy{_, _, _, _, _, _, s} = panel
  s

def selection(+st: St) -> Selection:
  W.selection_of(hierarchy(st))

def W.with_selection_of(panel: Hierarchy, +selection: Selection) -> Hierarchy:
  Hierarchy{f, h, l, m, v, r, _} = panel
  Hierarchy{f, h, l, m, v, r, selection}

def with_selection(+st: St, +selection: Selection) -> St:
  with_hierarchy(st, W.with_selection_of(hierarchy(st), selection))

def W.others_of(sel: Selection) -> List<&2, Id.Id>:
  Selection{xs, _} = sel
  xs

def other_selected(+st: St) -> List<&2, Id.Id>:
  W.others_of(selection(st))

def W.anchor_of(sel: Selection) -> Id.Id:
  Selection{_, id} = sel
  id

def anchor(+st: St) -> Id.Id:
  W.anchor_of(selection(st))

def W.toggle_id(was: Bool, +xs: List<&2, Id.Id>, +i: Id.Id) -> List<&2, Id.Id>:
  match was:
    case True{}:
      Id.without(xs, i)
    case False{}:
      i <> xs

def folded.of(panel: Hierarchy, +i: Id.Id) -> Bool:
  Hierarchy{f, _, _, _, _, _, _} = panel
  Id.contains(f, i)

def folded(+st: St, +i: Id.Id) -> Bool:
  folded.of(hierarchy(st), i)

def hidden.of(panel: Hierarchy, +i: Id.Id) -> Bool:
  Hierarchy{_, h, _, _, _, _, _} = panel
  Id.contains(h, i)

def hidden(+st: St, +i: Id.Id) -> Bool:
  hidden.of(hierarchy(st), i)

def locked.of(panel: Hierarchy, +i: Id.Id) -> Bool:
  Hierarchy{_, _, l, _, _, _, _} = panel
  Id.contains(l, i)

def locked(+st: St, +i: Id.Id) -> Bool:
  locked.of(hierarchy(st), i)

def toggle_fold.of(panel: Hierarchy, +i: Id.Id) -> Hierarchy:
  Hierarchy{+f, h, l, menu, v, r, s} = panel
  Hierarchy{W.toggle_id(Id.contains(f, i), f, i), h, l, menu, v, r, s}

def toggle_fold(+st: St, +i: Id.Id) -> St:
  with_hierarchy(st, toggle_fold.of(hierarchy(st), i))

def W.reveal_ancestors(xs: List<&2, Id.Id>, +s: S.Scene, +i: Id.Id) -> List<&2, Id.Id>:
  match xs:
    case Nil{}:
      []
    case Con{+p, t}:
      +rest = W.reveal_ancestors(t, s, i)
      +ancestor = (Bool.not(Id.same(p, i)) && S.includes_ancestor(s, p, i))
      Bool.pick(List<&2, Id.Id>, ancestor, rest, p <> rest)

def reveal.of(panel: Hierarchy, +s: S.Scene, +i: Id.Id) -> Hierarchy:
  Hierarchy{f, h, l, menu, v, r, sel} = panel
  Hierarchy{W.reveal_ancestors(f, s, i), h, l, menu, v, r, sel}

def reveal(+st: St, +i: Id.Id) -> St:
  with_hierarchy(st, reveal.of(hierarchy(st), scene(st), i))

def toggle_view.of(panel: Hierarchy, +i: Id.Id) -> Hierarchy:
  Hierarchy{f, +h, l, menu, v, r, s} = panel
  Hierarchy{f, W.toggle_id(Id.contains(h, i), h, i), l, menu, (v + 1 : U32), r, s}

def toggle_view(+st: St, +i: Id.Id) -> St:
  with_hierarchy(st, toggle_view.of(hierarchy(st), i))

def toggle_lock.of(panel: Hierarchy, +i: Id.Id) -> Hierarchy:
  Hierarchy{f, h, +l, menu, v, r, s} = panel
  Hierarchy{f, h, W.toggle_id(Id.contains(l, i), l, i), menu, v, r, s}

def toggle_lock(+st: St, +i: Id.Id) -> St:
  with_hierarchy(st, toggle_lock.of(hierarchy(st), i))

def with_dock.of(+d: Desk, +n: U32) -> Desk:
  Desk{_, f, g, rs, o, y, a, k, nm, c} = d
  Desk{n, f, g, rs, o, y, a, k, nm, c}

def with_dock(+st: St, +n: U32) -> St:
  with_desk(st, with_dock.of(desk(st), n))

def with_files.of(+d: Desk, +f: Files) -> Desk:
  Desk{n, _, g, rs, o, y, a, k, nm, c} = d
  Desk{n, f, g, rs, o, y, a, k, nm, c}

def with_files(+st: St, +f: Files) -> St:
  with_desk(st, with_files.of(desk(st), f))

def with_log.of(+d: Desk, +g: List<&2, Line>) -> Desk:
  Desk{n, f, _, rs, o, y, a, k, nm, c} = d
  Desk{n, f, g, rs, o, y, a, k, nm, c}

def with_log(+st: St, +g: List<&2, Line>) -> St:
  with_desk(st, with_log.of(desk(st), g))

# The scene's rules changed by the editor: they are its own now, and there is something to save.
def with_rules.of(+d: Desk, +rs: List<&2, R.Rule>) -> Desk:
  Desk{n, f, g, _, _, _, a, k, nm, c} = d
  Desk{n, f, g, rs, True{}, True{}, a, k, nm, c}

def with_rules(+st: St, +rs: List<&2, R.Rule>) -> St:
  with_desk(st, with_rules.of(desk(st), rs))

def with_dirty.of(+d: Desk, +y: Bool) -> Desk:
  Desk{n, f, g, rs, o, _, a, k, nm, c} = d
  Desk{n, f, g, rs, o, y, a, k, nm, c}

def with_dirty(+st: St, +y: Bool) -> St:
  with_desk(st, with_dirty.of(desk(st), y))

def with_asset.of(+d: Desk, +a: Bool) -> Desk:
  Desk{n, f, g, rs, o, y, _, k, nm, c} = d
  Desk{n, f, g, rs, o, y, a, k, nm, c}

def with_asset(+st: St, +a: Bool) -> St:
  with_desk(st, with_asset.of(desk(st), a))

def with_ask.of(+d: Desk, +k: Ask) -> Desk:
  Desk{n, f, g, rs, o, y, a, _, nm, c} = d
  Desk{n, f, g, rs, o, y, a, k, nm, c}

def with_ask(+st: St, +k: Ask) -> St:
  with_desk(st, with_ask.of(desk(st), k))

def ask_n(+k: Ask) -> U32:
  Ask{n, _, _} = k
  n

# One more ask of the page: `what` for `path`.
def asked(+st: St, +what: String, +path: String) -> St:
  with_ask(st, Ask{(ask_n(ask(st)) + 1 : U32), what, path})

def ask_what(+k: Ask) -> String:
  Ask{_, w, _} = k
  w

def ask_path(+k: Ask) -> String:
  Ask{_, _, p} = k
  p

# A line at the end of the Console.
def logged(+st: St, +tone: String, +text: String) -> St:
  with_log(st, List.append(&2, Line, log(st), [Line{tone, text}]))

def line_tone(+l: Line) -> String:
  Line{t, _} = l
  t

def line_text(+l: Line) -> String:
  Line{_, x} = l
  x

# Is the Animation tab of the dock open?
def is_open(+st: St) -> Bool:
  U32.is_eq(dock(st), 2)

# ----- The Project window's components

def project_folder(+f: Files) -> String:
  Files{d, _, _, _, _, _, _, _, _} = f
  d

def paths(+f: Files) -> List<&2, String>:
  Files{_, ps, _, _, _, _, _, _, _} = f
  ps

def open_folders(+f: Files) -> List<&2, String>:
  Files{_, _, o, _, _, _, _, _, _} = f
  o

def at(+f: Files) -> String:
  Files{_, _, _, a, _, _, _, _, _} = f
  a

def picked_path(+f: Files) -> String:
  Files{_, _, _, _, p, _, _, _, _} = f
  p

def files_query(+f: Files) -> String:
  Files{_, _, _, _, _, q, _, _, _} = f
  q

def naming(+f: Files) -> Bool:
  Files{_, _, _, _, _, _, n, _, _} = f
  n

def new_name(+f: Files) -> String:
  Files{_, _, _, _, _, _, _, n, _} = f
  n

def file_text(+f: Files) -> String:
  Files{_, _, _, _, _, _, _, _, x} = f
  x

def with_paths(+f: Files, +ps: List<&2, String>) -> Files:
  Files{d, _, o, a, p, q, n, nm, x} = f
  Files{d, ps, o, a, p, q, n, nm, x}

def with_open(+f: Files, +o: List<&2, String>) -> Files:
  Files{d, ps, _, a, p, q, n, nm, x} = f
  Files{d, ps, o, a, p, q, n, nm, x}

def with_at(+f: Files, +a: String) -> Files:
  Files{d, ps, o, _, p, q, n, nm, x} = f
  Files{d, ps, o, a, p, q, n, nm, x}

def with_picked(+f: Files, +p: String) -> Files:
  Files{d, ps, o, a, _, q, n, nm, _} = f
  Files{d, ps, o, a, p, q, n, nm, ""}

def with_files_query(+f: Files, +q: String) -> Files:
  Files{d, ps, o, a, p, _, n, nm, x} = f
  Files{d, ps, o, a, p, q, n, nm, x}

def with_naming(+f: Files, +n: Bool) -> Files:
  Files{d, ps, o, a, p, q, _, _, x} = f
  Files{d, ps, o, a, p, q, n, "", x}

def with_new_name(+f: Files, +nm: String) -> Files:
  Files{d, ps, o, a, p, q, n, _, x} = f
  Files{d, ps, o, a, p, q, n, nm, x}

def with_text(+f: Files, +x: String) -> Files:
  Files{d, ps, o, a, p, q, n, nm, _} = f
  Files{d, ps, o, a, p, q, n, nm, x}

def shade(+st: St) -> Shade:
  match st:
    case Screen{_, _, _, _, _, h, _, _}:
      h

def with_shade(+st: St, +h: Shade) -> St:
  match st:
    case Screen{s, i, b, n, l, _, r, c}:
      Screen{s, i, b, n, l, h, r, c}

def lib(+st: St) -> Lib:
  match st:
    case Screen{_, _, _, _, l, _, _, _}:
      l

def with_scene(+st: St, +s: S.Scene) -> St:
  match st:
    case Screen{_, i, b, o, l, h, r, c}:
      Screen{s, i, b, o, l, h, r, c}

def with_lib(+st: St, +l: Lib) -> St:
  match st:
    case Screen{s, i, b, o, _, h, r, c}:
      Screen{s, i, b, o, l, h, r, c}

def folder(+l: Lib) -> U32:
  match l:
    case Lib{f, _, _, _}:
      f

def place(+l: Lib) -> U32:
  match l:
    case Lib{_, k, _, _}:
      k

def picked(+l: Lib) -> Bool:
  match l:
    case Lib{_, _, p, _}:
      p

def mirror(+l: Lib) -> Bool:
  match l:
    case Lib{_, _, _, m}:
      m

def follow_to(+st: St, +s: S.Scene, +i: U32) -> St:
  match st:
    case Screen{_, _, b, o, l, h, r, c}:
      Screen{s, i, b, o, l, h, r, c}

def motion_event(+still: Bool) -> Ev:
  a_motion{still}

# ---------- The character ----------

def in_scene(+st: St) -> Bool:
  U32.is_lt(selected(st), U32.from_nat(S.count(scene(st))))

def W.active_when(in_scene: Bool, +st: St) -> Id.Id:
  match in_scene:
    case True{}:
      S.id(S.at(scene(st), selected(st)))
    case False{}:
      Id.none()

def active_id(+st: St) -> Id.Id:
  W.active_when(in_scene(st), st)

def selected_ids(+st: St) -> List<&2, Id.Id>:
  Bool.pick(List<&2, Id.Id>, in_scene(st), active_id(st) <> other_selected(st), other_selected(st))

# Is a character selected? The screen works on it.
def has_character(+st: St) -> Bool:
  (in_scene(st) && S.is_rigged(S.at(scene(st), selected(st))))

def figure(+st: St) -> Fig.Figure:
  S.figure(S.look(S.at(scene(st), selected(st))))

def character_name(+st: St) -> String:
  S.name(S.at(scene(st), selected(st)))

def refigure(+st: St, f: Fig.Figure) -> St:
  with_scene(st, S.put(scene(st), selected(st), S.with_figure(S.at(scene(st), selected(st)), f)))

# The state after `f` is done to the character; nothing, with no character.
def on_character(has: Bool, +st: St, f: Fig.Figure) -> St:
  match has:
    case True{}:
      refigure(st, f)
    case False{}:
      st


def with_pick(+l: Lib, +f: U32, +k: U32) -> Lib:
  match l:
    case Lib{_, _, _, m}:
      Lib{f, k, True{}, m}

def unpicked(+l: Lib) -> Lib:
  match l:
    case Lib{f, k, _, m}:
      Lib{f, k, False{}, m}

def with_mirror(+l: Lib, +m: Bool) -> Lib:
  match l:
    case Lib{f, k, p, _}:
      Lib{f, k, p, m}

def opened(+st: St, +n: U32) -> St:
  with_dock(st, n)

def stilled(+st: St, +b: Bool) -> St:
  match st:
    case Screen{s, i, _, o, l, h, r, c}:
      Screen{s, i, b, o, l, h, r, c}

# An actor selected (in the Hierarchy or the viewport): the Inspector shows it again.
def chosen(+st: St, +i: U32) -> St:
  match st:
    case Screen{s, _, b, o, l, h, r, c}:
      +active = with_asset(Screen{s, i, b, o, unpicked(l), h, r, c}, False{})
      with_selection(with_rename(clear_object_fields(active), Rename.Closed{}), Selection{[], Id.none()})

# ---------- The script editor ----------

def code(+st: St) -> Cd.Code:
  match st:
    case Screen{_, _, _, _, _, _, _, c}:
      c

def with_code(+st: St, +c: Cd.Code) -> St:
  match st:
    case Screen{s, i, b, o, l, h, r, _}:
      Screen{s, i, b, o, l, h, r, c}

# Do the project's scripts compile? (When the page opened.)
def scripts_compile(+st: St) -> Bool:
  Bool.not(Pb.any(Cd.broken(code(st))))

# ---------- Play ----------

def run(+st: St) -> Run:
  match st:
    case Screen{_, _, _, _, _, _, r, _}:
      r

def W.mode_of(+r: Run) -> U32:
  Run{m, _, _, _} = r
  m

def W.steps_of(+r: Run) -> U32:
  Run{_, n, _, _} = r
  n

def W.saves_of(+r: Run) -> U32:
  Run{_, _, n, _} = r
  n

def W.tool_of(+r: Run) -> G.TransformTool:
  Run{_, _, _, tool} = r
  tool

def transform_tool(+st: St) -> G.TransformTool:
  W.tool_of(run(st))

def saves(+st: St) -> U32:
  W.saves_of(run(st))

def play_mode(+st: St) -> U32:
  W.mode_of(run(st))

def steps(+st: St) -> U32:
  W.steps_of(run(st))

def with_run(+st: St, +r: Run) -> St:
  match st:
    case Screen{s, i, b, o, l, h, _, c}:
      Screen{s, i, b, o, l, h, r, c}

def W.pick(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def W.toggled(+st: St) -> St:
  with_run(st, Run{W.pick(U32.is_eq(play_mode(st), 0), 1, 0), steps(st), saves(st), transform_tool(st)})

# Play refused: a script does not compile. The Console says so, and opens.
def W.refused(+st: St) -> St:
  with_dock(logged(st, "error", "Play waits until every script compiles: fix the errors above, save, and press Play again."), 1)

def W.play_if(broken: Bool, +st: St) -> St:
  match broken:
    case True{}:
      W.refused(st)
    case False{}:
      W.toggled(st)

# Play pressed: Play while editing, Stop while playing or paused. While a script of the project
# does not compile, Play does not start (Engine/Source/Runtime/Play/play.bend's to_mode_checked says the same).
def played(+st: St) -> St:
  W.play_if((U32.is_eq(play_mode(st), 0) && Pb.any(Cd.broken(code(st)))), st)

# Pause pressed: pause while playing, go on while paused, nothing while editing.
def paused(+st: St) -> St:
  with_run(st, Run{W.pick(U32.is_eq(play_mode(st), 1), 2, W.pick(U32.is_eq(play_mode(st), 2), 1, 0)), steps(st), saves(st), transform_tool(st)})

# Step pressed: one tick, only while paused.
def stepped(+st: St) -> St:
  with_run(st, Run{play_mode(st), W.pick(U32.is_eq(play_mode(st), 2), (steps(st) + 1 : U32), steps(st)), saves(st), transform_tool(st)})

# Save pressed: the edited scene's places and its rules are written (Engine/Source/Editor/app.js asks
# Engine/Source/Runtime/Engine/Scene/save.bend for the text). Nothing is left to save.
def saved(+st: St) -> St:
  with_dirty(with_run(st, Run{play_mode(st), steps(st), (saves(st) + 1 : U32), transform_tool(st)}), False{})

# ---------- Transform gizmo ----------

def gizmo_enabled(+st: St) -> Bool:
  +s = scene(st)
  +t = S.at(s, selected(st))
  (U32.is_eq(play_mode(st), 0) && in_scene(st) && Bool.not(shows_asset(st))
    && Bool.not(hidden(st, S.id(t))) && Bool.not(locked(st, S.id(t))))

# The Collider outlined over the scene (Engine/Source/Editor/viewport/collider-outline.bend): the selected
# actor's, in Play too, unless the actor is hidden in the editor.
def outlined(+st: St) -> Maybe<&2, Bo.Body>:
  +s = scene(st)
  +t = S.at(s, selected(st))
  Bool.pick(Maybe<&2, Bo.Body>, (in_scene(st) && Bool.not(shows_asset(st)) && Bool.not(hidden(st, S.id(t)))), Bo.of_actor(s, t), None{})

def W.target_if(enabled: Bool, +st: St) -> Maybe<&2, GizmoTarget>:
  match enabled:
    case True{}:
      +i = selected(st)
      +actor = S.at(scene(st), i)
      Some{GizmoTarget{i, S.name(actor), S.place(actor)}}
    case False{}:
      None{}

def gizmo_target(+st: St) -> Maybe<&2, GizmoTarget>:
  W.target_if(gizmo_enabled(st), st)

def W.choose_tool(enabled: Bool, +st: St, tool: G.TransformTool) -> St:
  match enabled:
    case True{}:
      with_run(st, Run{play_mode(st), steps(st), saves(st), tool})
    case False{}:
      st

def set_tool(+st: St, tool: G.TransformTool) -> St:
  W.choose_tool(gizmo_enabled(st), st, tool)

def W.tool_event(enabled: Bool, key_tool: Maybe<&2, G.TransformTool>) -> Maybe<&2, Ev>:
  match enabled:
    case True{}:
      match key_tool:
        case Some{tool}:
          Some{g_tool{tool}}
        case None{}:
          None{}
    case False{}:
      None{}

def gizmo_key(+st: St, +code: String) -> Maybe<&2, Ev>:
  W.tool_event((gizmo_enabled(st) && Bool.not(String.eq(code, G.key(transform_tool(st))))), G.from_key(code))

def W.write_gizmo(enabled: Bool, +st: St, +i: U32, +place: Tr.Transform) -> St:
  match enabled:
    case True{}:
      +s = scene(st)
      with_dirty(with_scene(st, S.put(s, i, S.with_place(S.at(s, i), place))), True{})
    case False{}:
      st

def gizmo_place(+st: St, +i: U32, +name: String, +tool: G.TransformTool, +place: Tr.Transform) -> St:
  W.write_gizmo((gizmo_enabled(st) && U32.is_eq(i, selected(st)) &&
    String.eq(name, S.name(S.at(scene(st), i))) && String.eq(G.key(tool), G.key(transform_tool(st)))), st, i, place)
