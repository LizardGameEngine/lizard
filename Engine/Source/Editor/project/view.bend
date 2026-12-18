# The Project window: the project's files and the engine's library, as Unity's two-column Project
# window shows them (Unreal: the Content Browser). Engine/Source/Editor/project/files.bend says what is listed.
#
#   left    the folders, as a tree (Bend-UI's TREE.bend makes its rows); a click shows a folder,
#           and a second click on the folder shown folds or unfolds it
#   top     the breadcrumbs of the folder shown, the search (any file, in any folder, by name),
#           and Create (Folder, Scene, Script, Shader), which a right click on the window opens too
#   right   what the folder holds, as tiles: a click picks an asset (the Inspector shows it), a
#           double click opens a folder
#
# Picking a clip tries it on the character selected, as the animation library always did
# (Mixamo's flow); Add in the Inspector keeps it. Picking a shader shows it in the Inspector, where
# Apply gives it to the actor selected. Picking a project file shows its text there.
#
# Limits now:
# - Only compiled component scripts can be dragged (Web.bend's drag): a tile carries its
#   script's name, and an actor's row, the Inspector or the scene takes the drop.
# - The folder tree takes clicks only: its keys (TREE.bend's key) are not wired yet.
# Create makes a folder in the folder shown, and a scene, a script or a shader in its project
# folder (Engine/Source/Editor/project/files.bend's target), from Engine/Source/Editor/project/templates.bend. A scene, a
# script or a shader is code the engine compiles, so the dev server restarts and the page opens
# again on the new file; with something not saved, they wait for Save (Unity also compiles a new
# script before it can be used).
#
# Limits now:
# - Delete permanently removes one project file after confirmation. While the dev server has not
#   answered, no other file can be deleted and the right click's menu does not open.
# - Folders and library assets cannot be deleted here. No renaming or moving.
# - Creating and showing a file's text need `bun run dev`.
# - The right click's menu and the drag are Web.bend events Bend-UI has merged (its pull request
#   3) and not released: package.json pins a commit, not a version.
# - A clip's tile shows the source rig's stick figure, not the character in that pose.
# - The icons are Engine/Source/Editor/icons/'s: a file's kind and its extension decide them.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../../../node_modules/bend-ui/TREE.bend as Tree
import ../../../../node_modules/bend-ui/PANES.bend as Pn
import ../../Runtime/Animation/library.bend as L
import ../../../Content/Library/catalog.bend as Cat
import ../../Runtime/Renderer/shader/asset.bend as A
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ../animation/view.bend as An
import ../shaders/view.bend as Sh
import ./files.bend as F
import ./templates.bend as Tp
import ../icons/icons.bend as I
import ../icons/view.bend as Ic
import ../code/code.bend as Cd
import ../../Runtime/Scripting/attach.bend as At

# Every path the window lists: the project's files and the library's clips.
def all(+st: W.St) -> List<&2, String>:
  F.all(W.paths(W.files(st)))

# ---------- The folder tree (left) ----------

# A level sits one tree_indent (PANES.bend) further in than the one above it.
def indent(+level: U32) -> String:
  "calc(var(--space-2) + " ++ U32.show(((level - 1 : U32) * Pn.tree_indent() : U32)) ++ "px)"

def tree_row(+r: Tree.Row, +at: String) -> Web.HTML<W.Ev>:
  Tree.Row{path, name, level, folder, open, shown, pos, size} = r
  Web.node{"div", [Web.attr{"class", "tree__row"}, Web.attr{"role", "treeitem"}, Web.attr{"title", path},
    Web.attr{"aria-level", U32.show(level)}, Web.attr{"aria-posinset", U32.show(pos)}, Web.attr{"aria-setsize", U32.show(size)},
    Web.attr{"aria-expanded", Ui.bool_text(open)}, Web.attr{"aria-current", Ui.bool_text(String.eq(path, at))},
    Web.style{"padding-left", indent(level)}, Web.on{Web.click{W.f_tree{path}}}], [
    Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], P.pick_text(open, "chevron-down", "chevron-right")),
    Ic.mini(F.Sort.Folder{}),
    Ui.says(W.Ev, "span", "tree__name", name)]}

def row_shown(r: Tree.Row) -> Bool:
  Tree.Row{_, _, _, _, _, shown, _, _} = r
  shown

def tree_rows(rs: List<&2, Tree.Row>, +at: String) -> List<&2, Web.HTML<W.Ev>>:
  match rs:
    case Nil{}:
      Nil{}
    case +h <> t:
      List.append(&2, Web.HTML<W.Ev>, P.pick_html(row_shown(h), [tree_row(h, at)], Nil{}), tree_rows(t, at))

def folder_tree(+st: W.St) -> Web.HTML<W.Ev>:
  +f = W.files(st)
  Web.node{"div", [Web.attr{"class", "tree editor-project__tree"}, Web.attr{"role", "tree"}, Web.attr{"aria-label", "Folders"}],
    tree_rows(Tree.rows(F.folders(all(st)), W.open_folders(f)), W.at(f))}

# ---------- The bar (top) ----------

def crumbs(ps: List<&2, String>, +at: String) -> List<&2, Web.HTML<W.Ev>>:
  match ps:
    case Nil{}:
      Nil{}
    case +h <> Nil{}:
      [Web.node{"span", [Web.attr{"class", "breadcrumbs__item"}, Web.attr{"aria-current", "location"}], [Web.text{F.name(h)}]}]
    case +h <> t:
      Ui.button_with(W.Ev, [Ui.btn_link{}, Ui.btn_sm{}], "breadcrumbs__item", [Web.on{Web.click{W.f_go{h}}}], [Web.text{F.name(h)}]) <>
      Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "chevron-right") <> crumbs(t, at)

def search(+st: W.St) -> Web.HTML<W.Ev>:
  Ui.box(W.Ev, "div", "input-icon editor-project__search", [], [
    Ui.icon(W.Ev, "search"),
    Ui.input_with(W.Ev, [Ui.input_sm{}], "", [Web.attr{"type", "search"}, Web.attr{"placeholder", "Search"}, Web.attr{"aria-label", "Search the project"},
      Web.attr{"value", W.files_query(W.files(st))}, Web.on{Web.input{W.f_query{""}}}, Web.on{Web.change{W.a_left{}}}])])

# What Create offers: a kind, its label and the kind of file it makes (for its icon).
def create_item(+what: String, +label: String, +k: F.Sort) -> Web.HTML<W.Ev>:
  Web.node{"button", [Web.attr{"class", "menu__item"}, Web.attr{"type", "button"}, Web.attr{"role", "menuitem"}, Web.on{Web.click{W.f_new{what}}}], [
    Ic.mini(k), Web.node{"span", [], [Web.text{label}]}]}

def create_items() -> List<&2, Web.HTML<W.Ev>>:
  [create_item("folder", "Folder", F.Sort.Folder{}),
   create_item("scene", "Scene", F.Sort.Scene{}),
   create_item("script", "Script", F.Sort.Script{}),
   create_item("system", "System", F.Sort.Script{}),
   create_item("shader", "Shader", F.Sort.Shader{})]

def create_menu() -> Web.HTML<W.Ev>:
  Ui.dropdown(W.Ev,
    Ui.trigger_with(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}], "", [Web.attr{"type", "button"}], [
      Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "plus"), Web.node{"span", [], [Web.text{"Create"}]}, Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "chevron-down")]),
    Ui.menu_with(W.Ev, [Ui.menu_end{}], "", [Web.attr{"role", "menu"}, Web.attr{"aria-label", "Create"}], create_items()))

def is_project_file(+st: W.St, +path: String) -> Bool:
  (F.is_own(path) && F.has(W.paths(W.files(st)), F.on_disk(path)) && Bool.not(F.is_folder(all(st), path)))

def can_delete(+st: W.St, +path: String) -> Bool:
  (is_project_file(st, path) && U32.is_eq(W.play_mode(st), 0) &&
    Bool.not(W.dirty(st)) && Bool.not(Cd.dirty(W.code(st))) && Bool.not(W.removing(W.cut(st))))

def delete_button(+st: W.St, +path: String) -> Web.HTML<W.Ev>:
  Ui.button_with(W.Ev, [Ui.btn_plain{}, Ui.btn_danger{}, Ui.btn_sm{}], "",
    Web.attr{"title", P.pick_text((W.dirty(st) || Cd.dirty(W.code(st))), "Save your changes before deleting a file.", "Delete the selected file")} <>
    Web.on{Web.click{W.f_delete{path}}} <> P.disabled(Bool.not(can_delete(st, path))),
    [Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "trash-2"), Web.text{"Delete"}])

def bar(+st: W.St) -> Web.HTML<W.Ev>:
  +f = W.files(st)
  Ui.box(W.Ev, "div", "editor-dock__bar", [], [
    Web.node{"nav", [Web.attr{"class", "breadcrumbs editor-project__crumbs"}, Web.attr{"aria-label", "Folder"}], crumbs(F.trail(W.at(f)), W.at(f))},
    search(st),
    create_menu(),
    delete_button(st, W.picked_path(f))])

# Where the menu sits: under the pointer in the page's upper half; in the lower half it opens
# upward, its bottom at the pointer, so it stays on the page (Bend-UI's menu--up does the same for
# a menu near the bottom).
def menu_place(+x: F32, +y: F32, +h: F32) -> List<&2, Web.Attr<W.Ev>>:
  P.pick_attrs(F32.is_lt(y, (h / 2.0 : F32)),
    [Web.style{"left", F32.show(x) ++ "px"}, Web.style{"top", F32.show(y) ++ "px"}],
    [Web.style{"left", F32.show(x) ++ "px"}, Web.style{"bottom", F32.show((h - y : F32)) ++ "px"}])

def delete_item(+st: W.St, +path: String) -> Web.HTML<W.Ev>:
  Web.node{"button", Web.attr{"class", "menu__item"} <> Web.attr{"type", "button"} <> Web.attr{"role", "menuitem"} <>
    Web.on{Web.click{W.f_delete{path}}} <> P.disabled(Bool.not(can_delete(st, path))),
    [Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "trash-2"), Ui.says(W.Ev, "span", "", "Delete")]}

# A file's menu acts on that file. The background still opens Create.
def context_menu(menu: W.ProjectMenu, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match menu:
    case W.ProjectMenu.Closed{}:
      Nil{}
    case W.ProjectMenu.ConfirmDelete{_}:
      Nil{}
    case W.ProjectMenu.Removing{}:
      Nil{}
    case W.ProjectMenu.At{x, y, h, +path}:
      +file = is_project_file(st, path)
      [Web.node{"div", [Web.attr{"class", "editor-menu-layer"}, Web.on{Web.click{W.f_menu_close{}}}], []},
       Web.node{"div", List.append(&2, Web.Attr<W.Ev>, [Web.attr{"class", "menu editor-context-menu"}, Web.attr{"role", "menu"},
         Web.attr{"aria-label", P.pick_text(file, "File actions", "Create")}], menu_place(x, y, h)),
         P.pick_html(file, [delete_item(st, path)], create_items())}]

def delete_confirmation(menu: W.ProjectMenu, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match menu:
    case W.ProjectMenu.ConfirmDelete{+path}:
      [Ui.box(W.Ev, "div", "editor-dock__bar", [Web.attr{"role", "group"}, Web.attr{"aria-label", "Confirm file deletion"}], [
        P.help("Permanently delete " ++ path ++ "?"),
        Ui.button(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}], "Cancel", W.f_menu_close{}),
        Ui.button_with(W.Ev, [Ui.btn_filled{}, Ui.btn_danger{}, Ui.btn_sm{}], "",
          Web.on{Web.click{W.f_delete_confirm{}}} <> P.disabled(Bool.not(can_delete(st, path))), [Web.text{"Delete permanently"}])])]
    case _:
      Nil{}

def what_label(+what: String) -> String:
  P.pick_text(String.eq(what, "scene"), "Scene name", P.pick_text(String.eq(what, "script"), "Script name", P.pick_text(String.eq(what, "system"), "System name", P.pick_text(String.eq(what, "shader"), "Shader name", "Folder name"))))

# A scene, a script or a shader restarts the engine: with something not saved, they wait for Save.
def waits(+st: W.St, +what: String) -> Bool:
  (W.dirty(st) && Bool.not(String.eq(what, "folder")))

def may(+st: W.St) -> Bool:
  +f = W.files(st)
  +w = W.making(W.cut(st))
  (F.may_create(all(st), w, W.at(f), W.new_name(f)) && Bool.not(waits(st, w)))

def why(+st: W.St) -> String:
  +f = W.files(st)
  +w = W.making(W.cut(st))
  P.pick_text(waits(st, w), "Save the scene first: a new " ++ w ++ " restarts the engine.", F.why_not_create(all(st), w, W.at(f), W.new_name(f)))

# The name field, under the bar while Create waits for a name.
def naming(on: Bool, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match on:
    case False{}:
      Nil{}
    case True{}:
      +f = W.files(st)
      [Ui.box(W.Ev, "div", "editor-dock__bar editor-project__naming", [], [
        Web.node{"label", [Web.attr{"class", "field__label"}, Web.attr{"for", "editor-project-name"}], [Web.text{what_label(W.making(W.cut(st)))}]},
        Ui.input_with(W.Ev, [Ui.input_sm{}], "", [Web.attr{"id", "editor-project-name"}, Web.attr{"value", W.new_name(f)}, Web.attr{"autofocus", ""},
          Web.on{Web.input{W.f_name{""}}}, Web.on{Web.change{W.a_left{}}}]),
        Ui.button_with(W.Ev, [Ui.btn_filled{}, Ui.btn_sm{}], "", Web.on{Web.click{W.f_make{}}} <> P.disabled(Bool.not(may(st))), [Web.text{"Create"}]),
        Ui.button(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}], "Cancel", W.f_naming{False{}}),
        Ui.says(W.Ev, "span", "meta", why(st))])]

# ---------- The tiles (right) ----------

def shader_broken(+st: W.St, +path: String) -> Bool:
  A.has_problem(A.problems(Sh.catalog(st)), F.shader_id(path))

def warning_mark(on: Bool) -> List<&2, Web.HTML<W.Ev>>:
  P.pick_html(on, [Ui.icon_with(W.Ev, [Ui.icon_sm{}], "editor-project__warning", [Web.attr{"aria-label", "Could not be used"}], "triangle-alert")], Nil{})

# A tile's picture: a clip's stick figure, or the icon of its kind.
# A tile's picture (Engine/Source/Editor/icons/): a clip shows its own pose on its sheet.
def pose_by(c: Bool, +cl: F.Clip) -> List<&2, F32>:
  match c:
    case True{}:
      L.entry_thumb(An.entry_at(L.entries(An.collection_at(Cat.collections(), F.clip_folder(cl))), F.clip_k(cl)))
    case False{}:
      Nil{}

def picture(+st: W.St, +path: String) -> Web.HTML<W.Ev>:
  Ic.tile(F.kind(all(st), path), F.ext(all(st), path), pose_by(F.is_clip(F.clip_at(path)), F.clip_at(path)))

# A double click opens a folder, and a script in the script editor (Engine/Source/Editor/code/), as Unity opens
# a script from its Project window.
def is_script(+path: String) -> Bool:
  ((String.starts_with(path, F.scripts() ++ "/") || String.starts_with(path, F.systems() ++ "/")) && String.ends_with(path, ".bend"))

def opens(folder: Bool, +path: String) -> List<&2, Web.Attr<W.Ev>>:
  P.pick_attrs(folder, [Web.on{Web.double_click{W.f_go{path}}}],
    P.pick_attrs(is_script(path), [Web.on{Web.double_click{W.k_open{F.on_disk(path)}}}], Nil{}))

def script_drag(+st: W.St, +path: String) -> List<&2, Web.Attr<W.Ev>>:
  +name = F.script_name(path)
  +offer = At.kind_of(Cd.offers(W.code(st)), name)
  P.pick_attrs((U32.is_eq(W.play_mode(st), 0) && At.offered(offer)),
    [Web.on{Web.drag{name}}], Nil{})

def tile(+st: W.St, +path: String, +folder: Bool) -> Web.HTML<W.Ev>:
  Ui.button_with(W.Ev, [Ui.btn_ghost{}, Ui.btn_toggle{}], "editor-project__tile",
    List.append(&2, Web.Attr<W.Ev>, [Web.attr{"type", "button"}, Web.attr{"title", path}, Web.on{Web.context_menu{W.f_menu{0.0, 0.0, 0.0, path}}},
     Web.attr{"aria-pressed", Ui.bool_text(String.eq(path, W.picked_path(W.files(st))))}, Web.on{Web.click{W.f_pick{path}}},
     Web.on{Web.key_down{W.f_key{path, ""}}}], List.append(&2, Web.Attr<W.Ev>, opens(folder, path), script_drag(st, path))), List.append(&2, Web.HTML<W.Ev>, [
    picture(st, path),
    Ui.says(W.Ev, "span", "editor-project__name", F.name(path))], warning_mark(shader_broken(st, path))))

def tiles(es: List<&2, Tree.Entry>, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match es:
    case Nil{}:
      Nil{}
    case +h <> t:
      tile(st, F.entry_path(h), F.entry_folder(h)) <> tiles(t, st)

def content(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  +f = W.files(st)
  +es = F.shown(all(st), W.at(f), W.files_query(f))
  P.pick_html(List.is_empty(&2, Tree.Entry, es),
    [P.help(P.pick_text(String.is_empty(String.trim(W.files_query(f))), "This folder is empty.", "Nothing matches the search."))],
    [Web.node{"div", [Web.attr{"class", "editor-project__tiles"}, Web.attr{"role", "list"}], tiles(es, st)}])

def view(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  bar(st) <> List.append(&2, Web.HTML<W.Ev>, delete_confirmation(W.project_menu(W.cut(st)), st),
    List.append(&2, Web.HTML<W.Ev>, naming(W.naming(W.files(st)), st), [
    Ui.box(W.Ev, "div", "editor-project", [Web.on{Web.context_menu{W.f_menu{0.0, 0.0, 0.0, ""}}}], [
      Ui.box(W.Ev, "div", "editor-dock__scroll editor-project__folders", [], [folder_tree(st)]),
      Ui.box(W.Ev, "div", "editor-dock__scroll editor-project__content", [], content(st))])]))

# ---------- What its clicks mean ----------

def on_files(+st: W.St, +f: W.Files) -> W.St:
  W.with_files(st, f)

# A folder of the tree clicked: the folder shown; clicked again, it folds or unfolds.
def treed(+st: W.St, +path: String) -> W.St:
  +f = W.files(st)
  +again = String.eq(W.at(f), path)
  +open = W.open_folders(f)
  on_files(st, W.with_files_query(W.with_at(W.with_open(f,
    P.pick_list(again, P.pick_list(F.has(open, path), Tree.closed(open, path), Tree.opened(open, path)), F.opened_to(open, path))), path), ""))

# A folder opened from the breadcrumbs or the tiles: shown, and open in the tree.
def went(+st: W.St, +path: String) -> W.St:
  +f = W.files(st)
  on_files(st, W.with_files_query(W.with_at(W.with_open(f, F.opened_to(W.open_folders(f), path)), path), ""))

# An asset picked: the Inspector shows it. A clip is tried on the character; a project file is
# read (the dev server is asked, and its text comes back with f_text: workspace/server.bend).
def clip_tried(+now: W.St, +c: F.Clip) -> W.St:
  An.tried(W.has_character(now), W.with_lib(now, W.with_pick(W.lib(now), F.clip_folder(c), F.clip_k(c))))

def file_read(+now: W.St, +path: String) -> W.St:
  P.pick_st((F.is_own(path) && Bool.not(F.is_folder(all(now), path))), W.asked(now, "read", F.on_disk(path)), now)

def picked_on(+now: W.St, +path: String) -> W.St:
  P.pick_st(F.is_clip(F.clip_at(path)), clip_tried(now, F.clip_at(path)), file_read(now, path))

def picked(+st: W.St, +path: String) -> W.St:
  picked_on(W.with_asset(on_files(st, W.with_picked(W.files(st), path)), True{}), path)

def delete_requested(+st: W.St, +path: String) -> W.St:
  P.pick_st(can_delete(st, path), W.with_cut(st, W.with_menu(W.cut(st), W.ProjectMenu.ConfirmDelete{path})), st)

def delete_confirmed(menu: W.ProjectMenu, +st: W.St) -> W.St:
  match menu:
    case W.ProjectMenu.ConfirmDelete{+path}:
      +waiting = W.with_cut(st, W.with_menu(W.cut(st), W.ProjectMenu.Removing{}))
      P.pick_st(can_delete(st, path), W.asked(waiting, "delete", F.on_disk(path)), st)
    case _:
      st

# Create chosen (the bar's menu, or the right click's): the name field opens for that kind.
def started(+st: W.St, +what: String) -> W.St:
  W.with_cut(W.with_files(st, W.with_naming(W.files(st), True{})), W.with_making(W.cut(st), what))

# Create pressed: a folder is asked of the dev server; a scene, a script or a shader too, with the
# files Engine/Source/Editor/project/templates.bend writes (workspace/server.bend sends create_files). The field
# closes.
def made_with(+st: W.St, +f: W.Files, +w: String) -> W.St:
  P.pick_st(String.eq(w, "folder"),
    W.asked(on_files(st, W.with_naming(f, False{})), "folder", F.on_disk(F.made(W.at(f), W.new_name(f)))),
    W.asked(on_files(st, W.with_naming(f, False{})), "create", String.trim(W.new_name(f))))

def made(+st: W.St) -> W.St:
  P.pick_st(may(st), made_with(st, W.files(st), W.making(W.cut(st))), st)

# What a Create of a scene, a script or a shader writes, each file inside the project's folder.
def create_files(+st: W.St) -> List<&2, Tp.Written>:
  Tp.files(W.making(W.cut(st)), W.ask_path(W.ask(st)))

# Where the Project window shows the new file once the page opens again: its folder, and itself.
def created_at(+st: W.St) -> String:
  F.target(W.making(W.cut(st)), W.at(W.files(st)))

def created_file(+st: W.St) -> String:
  F.new_file(W.making(W.cut(st)), W.ask_path(W.ask(st)))

# The project's files again, after a folder was made.
def listed(+st: W.St, +text: String) -> W.St:
  on_files(st, W.with_paths(W.files(st), F.listed(text)))

# A file's text, when it is the file still picked.
def read(+st: W.St, +path: String, +text: String) -> W.St:
  +f = W.files(st)
  P.pick_st(String.eq(F.on_disk(W.picked_path(f)), path), on_files(st, W.with_text(f, text)), st)
