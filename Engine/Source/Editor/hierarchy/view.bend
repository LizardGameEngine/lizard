# The Hierarchy's scene heading, object tree, and per-object viewport controls.
#
# Limits now:
# - Editing and reparenting are available in Edit mode. Foldouts and viewport controls are
#   kept for the open editor session.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/id.bend as Id
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ../project/files.bend as F
import ../project/view.bend as Pj
import ../icons/icons.bend as I
import ../icons/view.bend as Ic
import ../../../../Projects/prefabs.bend as Pre
import ./make.bend as Mk
import ./tree.bend as T
import ./select.bend as Sel

def row_id(+i: Id.Id) -> String:
  "editor-hierarchy-" ++ Id.key(i)

def icon_button(+style: String, +label: String, +icon: String, +ev: W.Ev, +attrs: List<&2, Web.Attr<W.Ev>>) -> Web.HTML<W.Ev>:
  Ui.button_with(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}, Ui.btn_icon{}], "editor-hierarchy__button " ++ style,
    List.append(&2, Web.Attr<W.Ev>, [Web.attr{"aria-label", label}, Web.attr{"title", label}, Web.on{Web.click{ev}}], attrs),
    [Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], icon)])

def foldout(branch: Bool, +st: W.St, +i: Id.Id, +name: String) -> Web.HTML<W.Ev>:
  match branch:
    case True{}:
      +closed = W.folded(st, i)
      icon_button("editor-hierarchy__fold", P.pick_text(closed, "Expand ", "Collapse ") ++ name,
        P.pick_text(closed, "chevron-right", "chevron-down"), W.h_fold{i}, [Web.attr{"aria-expanded", Ui.bool_text(Bool.not(closed))}])
    case False{}:
      Ui.box(W.Ev, "span", "editor-hierarchy__fold", [Web.attr{"aria-hidden", "true"}], [])

def actions(+st: W.St, +i: Id.Id, +name: String) -> Web.HTML<W.Ev>:
  +hidden = W.hidden(st, i)
  +locked = W.locked(st, i)
  +disabled = P.disabled(Bool.not(Mk.is_editing(st)))
  Ui.box(W.Ev, "div", "editor-hierarchy__actions", [Web.attr{"role", "group"}, Web.attr{"aria-label", "Viewport controls for " ++ name}], [
    icon_button("editor-hierarchy__action", P.pick_text(hidden, "Show ", "Hide ") ++ name, P.pick_text(hidden, "eye-off", "eye"), W.h_view{i},
      Web.attr{"aria-pressed", Ui.bool_text(hidden)} <> disabled),
    icon_button("editor-hierarchy__action", P.pick_text(locked, "Unlock viewport selection for ", "Lock viewport selection for ") ++ name,
      P.pick_text(locked, "lock", "lock-open"), W.h_lock{i}, Web.attr{"aria-pressed", Ui.bool_text(locked)} <> disabled)])

def target(+i: Id.Id, +pos: W.DropPosition) -> Web.Attr<W.Ev>:
  Web.on{Web.drop{W.h_drop{i, pos, ""}}}

def edge(+i: Id.Id, +pos: W.DropPosition, +side: String) -> Web.HTML<W.Ev>:
  Ui.box(W.Ev, "span", "editor-hierarchy__edge editor-hierarchy__edge--" ++ side,
    [Web.attr{"aria-hidden", "true"}, target(i, pos)], [])

def rename_field(+t: S.Actor, +text: String, +error: String) -> Web.HTML<W.Ev>:
  +bad = Bool.not(String.is_empty(error))
  +description = P.pick_attrs(bad, [Web.attr{"aria-describedby", "editor-hierarchy-rename-error"}], [])
  +message = P.pick_html(bad, [
    Ui.box(W.Ev, "div", "editor-hierarchy__rename-error",
      [Web.attr{"id", "editor-hierarchy-rename-error"}, Web.attr{"role", "alert"}], [Web.text{error}])], [])
  Ui.box(W.Ev, "div", "editor-hierarchy__rename", [], Ic.glyph(I.actor_glyph(t), I.actor_color(t)) <>
    Ui.input_with(W.Ev, [Ui.input_sm{}], "editor-hierarchy__rename-input",
      List.append(&2, Web.Attr<W.Ev>, [
        Web.attr{"id", W.rename_field_id()}, Web.attr{"value", text}, Web.attr{"aria-label", "Object name"},
        Web.attr{"aria-invalid", Ui.bool_text(bad)}, Web.on{Web.input{W.h_name{""}}}, Web.on{Web.key_down{W.h_rename_key{""}}}], description)) <> message)

def rename_or_label(active: Bool, +t: S.Actor, +text: String, +error: String, +label: Web.HTML<W.Ev>) -> Web.HTML<W.Ev>:
  match active:
    case True{}:
      rename_field(t, text, error)
    case False{}:
      label

def name_field(draft: W.Rename, +t: S.Actor, +label: Web.HTML<W.Ev>) -> Web.HTML<W.Ev>:
  match draft:
    case W.Rename.Closed{}:
      label
    case W.Rename.Draft{id, text, error}:
      rename_or_label(Id.same(id, S.id(t)), t, text, error, label)

def row(+r: T.Row, +st: W.St, +selection: Map<&2, Bool>) -> Web.HTML<W.Ev>:
  T.Row{T.Entry{+t, +i}, depth, pos, size, +branch} = r
  +id = S.id(t)
  +name = S.name(t)
  +selected = Ui.bool_text(T.contains(selection, id))
  +expanded = P.pick_attrs(branch, [Web.attr{"aria-expanded", Ui.bool_text(Bool.not(W.folded(st, id)))}], [])
  +drag = P.pick_attrs(Mk.is_editing(st), [Web.on{Web.drag{T.payload(id)}}], [])
  Web.node{"div", List.append(&2, Web.Attr<W.Ev>, [
    Web.attr{"class", "tree__row editor-hierarchy__row"}, Web.attr{"role", "treeitem"}, Web.attr{"id", row_id(id)},
    Web.attr{"aria-label", name}, Web.attr{"aria-level", U32.show((depth + 1 : U32))}, Web.attr{"aria-posinset", U32.show(pos)},
    Web.attr{"aria-setsize", U32.show(size)}, Web.attr{"aria-selected", selected},
    Web.attr{"aria-current", Ui.bool_text(U32.is_eq(i, W.selected(st)))},
    Web.attr{"data-hidden", Ui.bool_text(W.hidden(st, id))},
    Web.on{Web.context_menu{W.h_menu{0.0, 0.0, 0.0, id}}}, target(id, W.DropPosition.Child{})], expanded), [
    actions(st, id, name),
    Ui.box(W.Ev, "div", "editor-hierarchy__object", [Web.style{"--hierarchy-depth", U32.show(depth)}], [
      foldout(branch, st, id, name),
      name_field(W.rename(st), t, Web.node{"button", List.append(&2, Web.Attr<W.Ev>, [Web.attr{"class", "editor-hierarchy__label"},
        Web.attr{"type", "button"}, Web.attr{"tabindex", "-1"}, Web.attr{"title", name},
        Web.attr{"data-hierarchy-index", U32.show(i)}, Web.on{Web.click{W.an_actor{i}}}], drag),
        [Ic.glyph(I.actor_glyph(t), I.actor_color(t)), Ui.says(W.Ev, "span", "tree__name", name)]}),
      edge(id, W.DropPosition.Before{}, "before"), edge(id, W.DropPosition.After{}, "after")])]}

def rows(rs: List<&2, T.Row>, +st: W.St, +selection: Map<&2, Bool>) -> List<&2, Web.HTML<W.Ev>>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      row(h, st, selection) <> rows(t, st, selection)

def body(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  +title = W.scene_name(W.cut(st))
  +s = W.scene(st)
  +root = Id.none()
  +visible = T.rows(st)
  +active = W.active_id(st)
  +selection = T.add_ids(W.selected_ids(st), Map.new(&2, Bool))
  [Ui.box(W.Ev, "div", "editor-hierarchy__scene", [
     Web.attr{"aria-label", "Scene: " ++ title}, target(root, W.DropPosition.Child{})], [
     Ic.glyph(I.scene_glyph(), I.color(F.Sort.Scene{})),
     Ui.says(W.Ev, "span", "tree__name", title ++ P.pick_text(W.dirty(st), "*", ""))]),
   Web.node{"div", [Web.attr{"class", "tree editor-hierarchy__tree"}, Web.attr{"role", "tree"}, Web.attr{"id", W.hierarchy_tree_id()},
     Web.attr{"aria-label", "Scene objects"}, Web.attr{"tabindex", "0"}, Web.attr{"aria-multiselectable", "true"},
     Web.attr{"aria-activedescendant", P.pick_text(Sel.visible(visible, active), row_id(active), "")},
     Web.on{Web.key_down{W.h_key{""}}}], rows(visible, st, selection)},
   Ui.box(W.Ev, "div", "editor-hierarchy__space", [target(root, W.DropPosition.Child{})],
     P.pick_html(Nat.is_eq(S.count(s), 0n), [P.help("The scene is empty.")], []))]

def make_event(root: Bool, +n: U32, +parent: Id.Id) -> W.Ev:
  match root:
    case True{}:
      W.h_make{n}
    case False{}:
      W.h_child{n, parent}

def make_items(ks: List<&2, Pre.Prefab>, +n: U32, +parent: Id.Id, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match ks:
    case Nil{}:
      []
    case Con{+h, t}:
      List.append(&2, Web.HTML<W.Ev>, P.pick_html(Mk.offered(st, h),
        [Web.node{"button", [Web.attr{"class", "menu__item"}, Web.attr{"type", "button"}, Web.attr{"role", "menuitem"},
          Web.on{Web.click{make_event(Id.is_none(parent), n, parent)}}], [Web.text{Pre.menu_name(h)}]}], []),
        make_items(t, (n + 1 : U32), parent, st))

def create(+st: W.St) -> Web.HTML<W.Ev>:
  Ui.dropdown(W.Ev,
    Ui.trigger_with(W.Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}], "",
      Web.attr{"type", "button"} <> Web.attr{"aria-label", "Create an actor"} <> P.disabled(Bool.not(Mk.is_editing(st))),
      [Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "plus"), Web.text{"Create"}]),
    Ui.menu_with(W.Ev, [Ui.menu_end{}], "", [Web.attr{"role", "menu"}, Web.attr{"aria-label", "Create an actor"}], make_items(Pre.kinds(), 0, Id.none(), st)))

def paste_item(+st: W.St, +anchor: Id.Id) -> Web.HTML<W.Ev>:
  +off = Bool.not(W.has_clipboard(W.clipboard(W.cut(st))))
  Web.node{"button", List.append(&2, Web.Attr<W.Ev>, [Web.attr{"class", "menu__item"},
    Web.attr{"role", "menuitem"}, Web.attr{"type", "button"}, Web.on{Web.click{W.h_paste{anchor}}}], P.disabled(off)),
    [Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "file-text"), Web.node{"span", [], [Web.text{"Paste"}]}]}

def context_menu(menu: W.HierarchyMenu, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match menu:
    case W.HierarchyMenu.Closed{}:
      []
    case W.HierarchyMenu.At{x, y, h, +parent}:
      +name = S.name(S.at(W.scene(st), S.index_of(W.scene(st), parent)))
      +root = Id.is_none(parent)
      +items = make_items(Pre.kinds(), 0, parent, st)
      +paste = paste_item(st, parent)
      [Ui.box(W.Ev, "div", "editor-menu-layer", [Web.on{Web.click{W.h_close{}}}, Web.on{Web.context_menu{W.h_close{}}}], []),
       Ui.box(W.Ev, "div", "menu editor-context-menu editor-hierarchy__context-menu",
         List.append(&2, Web.Attr<W.Ev>, [Web.attr{"role", "menu"}, Web.attr{"aria-label", P.pick_text(root, "Create a root object", "Object actions for " ++ name)}], Pj.menu_place(x, y, h)),
         P.pick_html(root, paste <> items, Ui.menu_item(W.Ev, "pencil", "Rename", W.h_rename{parent}) <>
           Ui.menu_item(W.Ev, "copy", "Copy", W.h_copy{parent}) <> paste <>
           Ui.menu_item(W.Ev, "copy", "Duplicate", W.h_duplicate{parent}) <>
           Ui.menu_item(W.Ev, "trash-2", "Delete", W.h_delete_at{parent}) <> items))]

def panel(+st: W.St) -> Web.HTML<W.Ev>:
  Ui.panel_as(W.Ev, "section", "editor-window editor-hierarchy", [Web.attr{"aria-labelledby", "editor-hierarchy-title"}], [
    Ui.panel_header(W.Ev, [
      Web.node{"span", [Web.attr{"id", "editor-hierarchy-title"}], [Web.text{"Hierarchy"}]}, create(st)]),
    Ui.panel_body_with(W.Ev, "editor-window__body editor-hierarchy__body",
      P.pick_attrs(Mk.is_editing(st), [Web.on{Web.context_menu{W.h_menu{0.0, 0.0, 0.0, Id.none()}}}], []), body(st))])

def styles() -> String:
  ".editor-hierarchy__body { display: flex; flex-direction: column; }" ++
  ".editor-hierarchy__scene { display: flex; align-items: center; gap: var(--space-2); flex: none; min-height: var(--tree-row); padding: var(--space-1) var(--space-2); border-bottom: var(--border-width) solid var(--border); color: var(--text-detail); font-size: var(--text-xs); }" ++
  ".editor-hierarchy__tree { flex: none; padding: var(--space-1); }" ++
  ".editor-hierarchy__row { gap: 0; padding: 0; }" ++
  ".editor-hierarchy__row[aria-selected='true'] { background: var(--surface-2); color: var(--text); font-weight: var(--weight-medium); }" ++
  ".editor-hierarchy__object { display: flex; align-items: center; position: relative; flex: 1; min-width: 0; height: 100%; padding-inline-start: min(calc(var(--tree-indent) * var(--hierarchy-depth)), 45%); }" ++
  ".editor-hierarchy__label { display: flex; align-items: center; gap: var(--space-1); flex: 1; min-width: 0; height: 100%; text-align: start; border: 0; background: transparent; color: inherit; font: inherit; cursor: inherit; }" ++
  ".editor-hierarchy__label[draggable='true'] { cursor: grab; }" ++
  ".editor-hierarchy__rename { display: flex; align-items: center; gap: var(--space-1); flex: 1; min-width: 0; position: relative; }" ++
  ".editor-hierarchy__rename-input.input { flex: 1; min-width: 0; height: var(--tree-row); padding-inline: var(--space-1); border-radius: var(--radius-sm); }" ++
  ".editor-hierarchy__rename-error { position: absolute; inset-block-start: 100%; inset-inline: 0; z-index: var(--layer-menu); white-space: normal; padding: var(--space-1); border-radius: var(--radius-sm); background: var(--surface); color: var(--danger-text); font-size: var(--text-xs); }" ++
  ".editor-hierarchy__row[data-hidden='true'] .editor-hierarchy__label { opacity: var(--disabled-opacity); }" ++
  ".editor-hierarchy__fold, .editor-hierarchy__button { flex: none; inline-size: var(--tree-row); }" ++
  ".editor-hierarchy__button.btn { min-height: 0; height: var(--tree-row); width: var(--tree-row); min-width: 0; padding: 0; }" ++
  ".editor-hierarchy__actions { display: flex; flex: none; padding-inline-end: var(--space-hairline); }" ++
  ".editor-hierarchy__action.btn { width: calc(var(--space-4) + var(--space-hairline)); border-radius: var(--radius-sm); color: var(--text-3); }" ++
  ".editor-hierarchy__action.btn > .icon { width: var(--space-3); height: var(--space-3); }" ++
  ".editor-hierarchy__action.btn[aria-pressed='true'] { color: var(--text-2); }" ++
  ".editor-hierarchy__action.btn:is(:hover, :focus-visible) { background: transparent; color: var(--text); }" ++
  "@media (hover: hover) and (pointer: fine) { .editor-hierarchy__row:not(:hover, [aria-selected='true']) .editor-hierarchy__action[aria-pressed='false']:not(:focus-visible) > .icon { opacity: 0; } }" ++
  "@media (pointer: coarse) { .editor-hierarchy__action.btn { width: var(--tree-row); } }" ++
  ".editor-hierarchy__edge { position: absolute; inset-inline: 0; height: var(--space-1); }" ++
  ".editor-hierarchy__edge--before { inset-block-start: 0; } .editor-hierarchy__edge--after { inset-block-end: 0; }" ++
  ".editor-hierarchy__edge:hover { box-shadow: inset 0 0 0 var(--border-width) var(--accent); }" ++
  ".editor-hierarchy__context-menu { max-block-size: calc(50dvh - var(--space-2)); overflow: auto; }" ++
  ".editor-hierarchy__context-menu .menu__item { flex: none; }" ++
  ".editor-hierarchy__space { flex: 1; min-height: var(--tree-row); padding: var(--space-2); }"

# ---------- Keys ----------

def first(rs: List<&2, T.Row>, +fallback: U32) -> U32:
  match rs:
    case Nil{}:
      fallback
    case Con{T.Row{T.Entry{_, i}, _, _, _, _}, _}:
      i

def last(rs: List<&2, T.Row>, +previous: U32) -> U32:
  match rs:
    case Nil{}:
      previous
    case Con{T.Row{T.Entry{_, i}, _, _, _, _}, t}:
      last(t, i)

def neighbor(rs: List<&2, T.Row>, +selected: U32, +previous: U32, +down: Bool, +fallback: U32) -> U32:
  match rs:
    case Nil{}:
      fallback
    case Con{T.Row{T.Entry{_, +i}, _, _, _, _}, +t}:
      P.pick_u(U32.is_eq(i, selected), P.pick_u(down, first(t, i), previous), neighbor(t, selected, i, down, fallback))

def fold(+st: W.St, +id: Id.Id) -> W.St:
  +s = W.scene(st)
  +selected = S.id(S.at(s, W.selected(st)))
  +now = W.toggle_fold(st, id)
  P.pick_st((Nat.is_eq(List.length(&2, Id.Id, W.other_selected(st)), 0n) && Bool.not(W.folded(st, id))
    && S.includes_ancestor(s, id, selected) && Bool.not(Id.same(id, selected))),
    W.chosen(now, S.index_of(s, id)), now)

def lateral_selected(right: Bool, +st: W.St, +t: S.Actor, +i: U32, +branch: Bool, +tail: List<&2, T.Row>) -> W.St:
  match right:
    case True{}:
      P.pick_st(branch, P.pick_st(W.folded(st, S.id(t)), fold(st, S.id(t)), W.chosen(st, first(tail, i))), st)
    case False{}:
      P.pick_st((branch && Bool.not(W.folded(st, S.id(t)))), fold(st, S.id(t)),
        P.pick_st(Id.is_none(S.parent(t)), st, W.chosen(st, S.index_of(W.scene(st), S.parent(t)))))

def lateral(rs: List<&2, T.Row>, +st: W.St, +right: Bool) -> W.St:
  match rs:
    case Nil{}:
      st
    case Con{T.Row{T.Entry{+t, +i}, _, _, _, +branch}, +tail}:
      act = Bool.pick(Unit -> W.St, U32.is_eq(i, W.selected(st)),
        _ => lateral_selected(right, st, t, i, branch, tail),
        _ => lateral(tail, st, right))
      act(Unit{})

def cursor_index(+st: W.St, +name: String) -> U32:
  +rs = T.rows(st)
  +i = W.selected(st)
  +start = first(rs, i)
  P.pick_u(String.eq(name, "home"), start,
    P.pick_u(String.eq(name, "end"), last(rs, i),
      neighbor(rs, i, start, String.eq(name, "arrowdown"), start)))

def cursor(+st: W.St, +name: String) -> W.St:
  Sel.pick(st, cursor_index(st, name), False{}, False{})

def extend(+st: W.St, +name: String) -> W.St:
  Sel.pick(st, cursor_index(st, name), False{}, True{})

def range_key(+name: String) -> Bool:
  (String.eq(name, "arrowdown") || String.eq(name, "arrowup") || String.eq(name, "home") || String.eq(name, "end"))

def key_action(del: Bool, left: Bool, right: Bool, walk: Bool, close: Bool, +st: W.St, +name: String) -> W.St:
  match del left right walk close:
    case True{} _ _ _ _:
      Mk.deleted(st)
    case False{} True{} _ _ _:
      lateral(T.rows(st), st, False{})
    case False{} False{} True{} _ _:
      lateral(T.rows(st), st, True{})
    case False{} False{} False{} True{} _:
      cursor(st, name)
    case False{} False{} False{} False{} True{}:
      W.with_hierarchy_menu(st, W.HierarchyMenu.Closed{})
    case False{} False{} False{} False{} False{}:
      st

def key(+st: W.St, +name: String) -> W.St:
  key_action((String.eq(name, "delete") || String.eq(name, "backspace")),
    String.eq(name, "arrowleft"), String.eq(name, "arrowright"),
    range_key(name),
    String.eq(name, "escape"), st, name)
