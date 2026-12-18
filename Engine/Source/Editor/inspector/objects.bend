# The object properties pinned above the Inspector's component list. Tags are named choices:
# the editor offers built-in choices, saved scene choices and names already used by its objects.
# The editor keeps at most one tag per object in the scene's existing string list.
#
# Limits now:
# - This edits the active object, including when several objects are selected.
# - Custom tag names are saved per scene. Removing one clears that scene's objects and clipboard.
# - Object renames and catalog changes are available only in Edit mode.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../Runtime/Engine/Scene/id.bend as Id
import ../../Runtime/Engine/Scene/scene.bend as S
import ../hierarchy/make.bend as Mk
import ../hierarchy/rename.bend as Rn
import ../icons/icons.bend as Icon
import ../icons/view.bend as Ic
import ../scene/view.bend as Sc
import ../workspace/pieces.bend as P
import ../workspace/state.bend as W

# Names used by the engine's examples, plus Unity's example for a collectible item.
def presets() -> List<&2, String>:
  ["player", "enemy", "boss", "collectable"]

def Ob.push_new(+added: List<&2, String>, +options: List<&2, String>) -> List<&2, String>:
  match added:
    case Nil{}:
      options
    case Con{+h, t}:
      +present = (String.is_empty(h) || Mk.has(options, h))
      Ob.push_new(t, P.pick_list(present, options, List.append(&2, String, options, [h])))

def Ob.scene_tags(actors: List<&2, S.Actor>, +options: List<&2, String>) -> List<&2, String>:
  match actors:
    case Nil{}:
      options
    case Con{h, t}:
      Ob.scene_tags(t, Ob.push_new(S.tags(h), options))

def custom_options(+s: S.Scene, +saved: List<&2, String>) -> List<&2, String>:
  +all = Ob.scene_tags(S.actors(s), Ob.push_new(saved, presets()))
  List.drop(&2, String, all, List.length(&2, String, presets()))

def Ob.options(+st: W.St) -> List<&2, String>:
  Ob.push_new(S.tags(Sc.actor(st)), List.append(&2, String, presets(), W.custom_tags(st)))

def Ob.tag_value(+name: String) -> List<&2, String>:
  P.pick_list(String.is_empty(name), [], [name])

def Ob.first_tag(tags: List<&2, String>) -> String:
  match tags:
    case Nil{}:
      ""
    case Con{+h, t}:
      P.pick_text(String.is_empty(h), Ob.first_tag(t), h)

def Ob.legacy(tags: List<&2, String>) -> Bool:
  match tags:
    case Nil{}:
      False{}
    case Con{h, Nil{}}:
      String.is_empty(h)
    case _:
      True{}

type Normalized is Data:
  Normalized{actors: List<&2, S.Actor>, changed: Bool}

type PreparedScene is Data:
  PreparedScene{scene: S.Scene, changed: Bool}

def Ob.kept_first(legacy: Bool, +t: S.Actor, rest: Normalized) -> Normalized:
  match legacy rest:
    case False{} Normalized{actors, changed}:
      Normalized{t <> actors, changed}
    case True{} Normalized{actors, _}:
      Normalized{S.with_tags(t, Ob.tag_value(Ob.first_tag(S.tags(t)))) <> actors, True{}}

def Ob.normalize_actors(actors: List<&2, S.Actor>) -> Normalized:
  match actors:
    case Nil{}:
      Normalized{[], False{}}
    case Con{+h, t}:
      Ob.kept_first(Ob.legacy(S.tags(h)), h, Ob.normalize_actors(t))

def Ob.normalized(+scene: S.Scene, result: Normalized) -> PreparedScene:
  Normalized{actors, +changed} = result
  PreparedScene{Bool.pick(S.Scene, changed, S.with_actors(scene, actors), scene), changed}

# Keep the first nonempty assignment from a scene saved with the old multi-tag Inspector.
def normalize(+scene: S.Scene) -> PreparedScene:
  Ob.normalized(scene, Ob.normalize_actors(S.actors(scene)))

def prepared_scene(+prepared: PreparedScene) -> S.Scene:
  PreparedScene{scene, _} = prepared
  scene

def changed_tags(+prepared: PreparedScene) -> Bool:
  PreparedScene{_, changed} = prepared
  changed

def Ob.visible(+st: W.St) -> Bool:
  (W.in_scene(st) && Bool.not(W.shows_asset(st)))

def Ob.target(+st: W.St, +id: Id.Id) -> Bool:
  (Ob.visible(st) && Id.same(S.id(Sc.actor(st)), id))

def Ob.name_error(+st: W.St, +error: String) -> W.St:
  W.with_object_fields(st, W.ObjectFields{W.custom_tags(st), W.tag_form(st), error})

def Ob.name_result(result: W.Rename, +before: W.St, +after: W.St) -> W.St:
  match result:
    case W.Rename.Closed{}:
      Ob.name_error(after, "")
    case W.Rename.Draft{_, _, error}:
      Ob.name_error(before, error)

def Ob.rename_if(allowed: Bool, +st: W.St, +id: Id.Id, +text: String) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      +next = Rn.commit(W.Rename.Draft{id, text, ""}, st)
      Ob.name_result(W.rename(next), st, next)

def renamed(+st: W.St, +id: Id.Id, +text: String) -> W.St:
  Ob.rename_if((Mk.is_editing(st) && Ob.target(st, id)), st, id, text)

def Ob.without_tag(tags: List<&2, String>, +name: String) -> List<&2, String>:
  match tags:
    case Nil{}:
      []
    case Con{+h, t}:
      +rest = Ob.without_tag(t, name)
      P.pick_list(String.eq(h, name), rest, h <> rest)

def Ob.assigned(+st: W.St, +tags: List<&2, String>) -> W.St:
  +next = W.with_scene(st, S.put(W.scene(st), W.selected(st), S.with_tags(Sc.actor(st), tags)))
  P.pick_st(Mk.is_editing(st), W.with_dirty(next, True{}), next)

def Ob.select_if(allowed: Bool, +st: W.St, +name: String) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      Ob.assigned(st, Ob.tag_value(name))

def selected(+st: W.St, +id: Id.Id, +name: String) -> W.St:
  +tags = S.tags(Sc.actor(st))
  +changed = (Ob.legacy(tags) || Bool.not(String.eq(Ob.first_tag(tags), name)))
  Ob.select_if((Ob.target(st, id) && changed && (String.is_empty(name) || Mk.has(Ob.options(st), name))), st, name)

def Ob.with_form(+st: W.St, +form: W.TagForm) -> W.St:
  W.with_object_fields(st, W.ObjectFields{W.custom_tags(st), form, W.name_error(st)})

def tag_open(+st: W.St, +deleting: Bool) -> W.St:
  +has_custom = Bool.not(List.is_empty(&2, String, W.custom_tags(st)))
  +allowed = (Mk.is_editing(st) && Ob.visible(st) && (Bool.not(deleting) || has_custom))
  +form = Bool.pick(W.TagForm, deleting, W.TagForm.ChooseDelete{}, W.TagForm.Create{""})
  P.pick_st(allowed, Ob.with_form(st, form), st)

def tag_cancel(+st: W.St) -> W.St:
  Ob.with_form(st, W.TagForm.Closed{})

def Ob.typed(form: W.TagForm, +st: W.St, +text: String) -> W.St:
  match form:
    case W.TagForm.Create{_}:
      Ob.with_form(st, W.TagForm.Create{text})
    case _:
      st

def tag_typed(+st: W.St, +text: String) -> W.St:
  Ob.typed(W.tag_form(st), st, text)

def Ob.added(allowed: Bool, +st: W.St, +name: String) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      +custom = List.append(&2, String, W.custom_tags(st), [name])
      +next = W.with_object_fields(st, W.ObjectFields{custom, W.TagForm.Closed{}, W.name_error(st)})
      Ob.assigned(next, [name])

def Ob.add_draft(form: W.TagForm, +st: W.St) -> W.St:
  match form:
    case W.TagForm.Create{text}:
      +name = String.trim(text)
      Ob.added((Mk.is_editing(st) && Ob.visible(st) && Bool.not(String.is_empty(name) || Mk.has(Ob.options(st), name))), st, name)
    case _:
      st

def tag_added(+st: W.St) -> W.St:
  Ob.add_draft(W.tag_form(st), st)

def Ob.deletable(+st: W.St, +name: String) -> Bool:
  (Mk.is_editing(st) && Ob.visible(st) && Mk.has(W.custom_tags(st), name) && Bool.not(Mk.has(presets(), name)))

def Ob.picked_delete(form: W.TagForm, +st: W.St, +name: String) -> W.St:
  match form:
    case W.TagForm.ChooseDelete{}:
      P.pick_st(Ob.deletable(st, name), Ob.with_form(st, W.TagForm.ConfirmDelete{name}), st)
    case _:
      st

def delete_pick(+st: W.St, +name: String) -> W.St:
  Ob.picked_delete(W.tag_form(st), st, name)

def Ob.untag(+t: S.Actor, +name: String) -> S.Actor:
  Bool.pick(S.Actor, S.has_tag(t, name), S.with_tags(t, Ob.without_tag(S.tags(t), name)), t)

def Ob.untag_actors(actors: List<&2, S.Actor>, +name: String) -> List<&2, S.Actor>:
  match actors:
    case Nil{}:
      []
    case Con{h, t}:
      Ob.untag(h, name) <> Ob.untag_actors(t, name)

def Ob.untag_items(items: List<&2, W.ClipItem>, +name: String) -> List<&2, W.ClipItem>:
  match items:
    case Nil{}:
      []
    case Con{W.ClipItem{t, root, recipe, rules, pose}, rest}:
      W.ClipItem{Ob.untag(t, name), root, recipe, rules, pose} <> Ob.untag_items(rest, name)

def Ob.untag_clip(clip: W.Clipboard, +name: String) -> W.Clipboard:
  W.Clipboard{items, active} = clip
  W.Clipboard{Ob.untag_items(items, name), active}

def Ob.removed(allowed: Bool, +st: W.St, +name: String) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      +scene = W.scene(st)
      +cut = W.cut(st)
      +untagged = W.with_scene(st, S.with_actors(scene, Ob.untag_actors(S.actors(scene), name)))
      +with_clip = W.with_cut(untagged, W.with_clipboard(cut, Ob.untag_clip(W.clipboard(cut), name)))
      +fields : W.ObjectFields = W.ObjectFields{Ob.without_tag(W.custom_tags(st), name), W.TagForm.Closed{}, W.name_error(st)}
      W.with_dirty(W.with_object_fields(with_clip, fields), True{})

def Ob.confirmed(form: W.TagForm, +st: W.St) -> W.St:
  match form:
    case W.TagForm.ConfirmDelete{+name}:
      Ob.removed(Ob.deletable(st, name), st, name)
    case _:
      st

def tag_deleted(+st: W.St) -> W.St:
  Ob.confirmed(W.tag_form(st), st)

def Ob.key(escape: Bool, enter: Bool, +st: W.St) -> W.St:
  match escape enter:
    case True{} _:
      tag_cancel(st)
    case False{} True{}:
      tag_added(st)
    case False{} False{}:
      st

def tag_key(+st: W.St, +key: String) -> W.St:
  Ob.key(String.eq(key, "escape"), String.eq(key, "enter"), st)

def Ob.name(+t: S.Actor, +error: String, +editing: Bool) -> Web.HTML<W.Ev>:
  +bad = Bool.not(String.is_empty(error))
  +attrs : List<&2, Web.Attr<W.Ev>> = [Web.attr{"id", "inspector-name"}, Web.attr{"aria-invalid", Ui.bool_text(bad)}]
  +description = P.pick_attrs(bad, [Web.attr{"aria-describedby", "inspector-name-error"}], [])
  P.property_row(P.property_label("Name", "inspector-name"), Ui.box(W.Ev, "div", "editor-inspector__field-stack", [],
    P.inspector_input(S.name(t), W.d_name{S.id(t), ""}, List.concat(&2, Web.Attr<W.Ev>, [attrs, description, P.disabled(Bool.not(editing))])) <>
    P.pick_html(bad, [Ui.box(W.Ev, "p", "editor-inspector__error", [Web.attr{"id", "inspector-name-error"}, Web.attr{"role", "alert"}], [Web.text{error}])], [])))

def Ob.visibility(+t: S.Actor) -> Web.HTML<W.Ev>:
  +on = S.enabled(t)
  P.property_row(P.property_label("Visibility", "inspector-visible"), Ui.box(W.Ev, "div", "editor-inspector__visibility", [], [
    P.checkbox_control("inspector-visible", on, W.d_visible{}, [Web.attr{"aria-label", "Visibility"}]),
    Web.node{"label", [Web.attr{"for", "inspector-visible"}, Web.attr{"aria-hidden", "true"}], [Web.text{P.pick_text(on, "Visible", "Invisible")}]}]))

def Ob.tag_label(+name: String) -> String:
  P.pick_text(String.is_empty(name), "Untagged", name)

def Ob.tag_option(+name: String, +selected: String, +id: Id.Id) -> Web.HTML<W.Ev>:
  +label = Ob.tag_label(name)
  +empty = P.pick_attrs(String.is_empty(name), [Web.attr{"aria-label", "Untagged (clear tag)"}], [])
  Web.node{"button", List.append(&2, Web.Attr<W.Ev>, [Web.attr{"class", "menu__item"}, Web.attr{"type", "button"}, Web.attr{"title", label},
    Web.attr{"role", "menuitemradio"}, Web.attr{"aria-checked", Ui.bool_text(String.eq(selected, name))}, Web.on{Web.click{W.d_tag{id, name}}}], empty), [
    Ui.says(W.Ev, "span", "editor-inspector__choice", label), Ui.icon_with(W.Ev, [Ui.icon_sm{}], "menu__check", [], "check")]}

def Ob.tag_items(options: List<&2, String>, +selected: String, +id: Id.Id) -> List<&2, Web.HTML<W.Ev>>:
  match options:
    case Nil{}:
      []
    case Con{+h, t}:
      Ob.tag_option(h, selected, id) <> Ob.tag_items(t, selected, id)

def Ob.menu_action(+icon: String, +label: String, +msg: W.Ev, +disabled: Bool) -> Web.HTML<W.Ev>:
  Web.node{"button", Web.attr{"class", "menu__item"} <> Web.attr{"type", "button"} <> Web.attr{"role", "menuitem"} <>
    Web.on{Web.click{msg}} <> P.disabled(disabled), [Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], icon),
    Ui.says(W.Ev, "span", "editor-inspector__choice", label)]}

def Ob.tag_menu(+st: W.St, +t: S.Actor) -> Web.HTML<W.Ev>:
  +selected = Ob.first_tag(S.tags(t))
  +read_only = Bool.not(Mk.is_editing(st))
  +menu = Ui.dropdown(W.Ev,
    Ui.trigger_with(W.Ev, [Ui.btn_bordered{}, Ui.btn_neutral{}, Ui.btn_sm{}], "", [Web.attr{"type", "button"}, Web.attr{"id", W.tag_picker_id()}, Web.attr{"aria-label", "Tags"}], [
      Ui.says(W.Ev, "span", "editor-inspector__choice", Ob.tag_label(selected)), Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "chevron-down")]),
    Ui.menu_with(W.Ev, [Ui.menu_end{}], "editor-inspector__tag-menu", [Web.attr{"role", "menu"}, Web.attr{"aria-label", "Tags"}],
      Ob.menu_action("plus", "Add Tag…", W.d_tag_open{False{}}, read_only) <>
      Ob.menu_action("trash-2", "Delete Tag…", W.d_tag_open{True{}}, (read_only || List.is_empty(&2, String, W.custom_tags(st)))) <>
      Web.node{"div", [Web.attr{"class", "editor-inspector__tag-divider"}, Web.attr{"role", "separator"}], []} <>
      Ob.tag_option("", selected, S.id(t)) <> Ob.tag_items(Ob.options(st), selected, S.id(t))))
  P.property("Tag", menu)

def Ob.cancel_button(+id: String) -> Web.HTML<W.Ev>:
  Ui.button_with(W.Ev, [Ui.btn_plain{}, Ui.btn_sm{}], "", [Web.attr{"id", id}, Web.on{Web.click{W.d_tag_cancel{}}}], [Web.text{"Cancel"}])

def Ob.delete_items(options: List<&2, String>) -> List<&2, Web.HTML<W.Ev>>:
  match options:
    case Nil{}:
      []
    case Con{+name, rest}:
      Ob.menu_action("trash-2", name, W.d_tag_delete_pick{name}, False{}) <> Ob.delete_items(rest)

def Ob.delete_picker(+st: W.St) -> Web.HTML<W.Ev>:
  Ui.dropdown(W.Ev,
    Ui.trigger_with(W.Ev, [Ui.btn_bordered{}, Ui.btn_neutral{}, Ui.btn_sm{}], "", [Web.attr{"type", "button"}, Web.attr{"id", W.tag_delete_picker_id()}], [
      Web.text{"Choose custom tag"}, Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "chevron-down")]),
    Ui.menu_with(W.Ev, [Ui.menu_end{}], "editor-inspector__tag-menu", [Web.attr{"role", "menu"}, Web.attr{"aria-label", "Custom tags"}],
      Ob.delete_items(W.custom_tags(st))))

def Ob.tag_form(form: W.TagForm, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match form:
    case W.TagForm.Closed{}:
      []
    case W.TagForm.Create{+text}:
      +name = String.trim(text)
      +exists = Mk.has(Ob.options(st), name)
      [P.property_row(P.property_label("New tag", W.new_tag_field_id()), Ui.box(W.Ev, "div", "editor-inspector__field-stack", [],
        Ui.input_with(W.Ev, [Ui.input_sm{}], "", [Web.attr{"id", W.new_tag_field_id()}, Web.attr{"value", text}, Web.attr{"data-inspector-tag-input", ""},
          Web.on{Web.input{W.d_tag_text{""}}}, Web.on{Web.key_down{W.d_tag_key{""}}}]) <>
        Ui.box(W.Ev, "div", "editor-inspector__tag-actions", [], [
          Ob.cancel_button("inspector-new-tag-cancel"),
          Ui.button_with(W.Ev, [Ui.btn_primary{}, Ui.btn_sm{}], "", Web.on{Web.click{W.d_tag_add{}}} <> P.disabled((String.is_empty(name) || exists)), [Web.text{"Add tag"}])]) <>
        P.pick_html(exists, [Ui.says(W.Ev, "p", "editor-inspector__error", "This tag already exists.")], [])))]
    case W.TagForm.ChooseDelete{}:
      [P.property("Delete tag", Ui.box(W.Ev, "div", "editor-inspector__field-stack", [Web.on{Web.key_down{W.d_tag_key{""}}}], [
        Ob.delete_picker(st), Ui.box(W.Ev, "div", "editor-inspector__tag-actions", [], [Ob.cancel_button(W.tag_delete_cancel_id())])]))]
    case W.TagForm.ConfirmDelete{name}:
      [P.property("Delete tag", Ui.box(W.Ev, "div", "editor-inspector__field-stack", [Web.attr{"role", "group"},
        Web.attr{"aria-label", "Confirm tag deletion"}, Web.on{Web.key_down{W.d_tag_key{""}}}], [
        P.help("Delete “" ++ name ++ "” from the scene and all objects using it?"),
        Ui.box(W.Ev, "div", "editor-inspector__tag-actions", [], [Ob.cancel_button(W.tag_delete_cancel_id()),
          Ui.button(W.Ev, [Ui.btn_filled{}, Ui.btn_danger{}, Ui.btn_sm{}], "Delete tag", W.d_tag_delete{})])]))]

def header(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  +t = Sc.actor(st)
  P.pick_html(Ob.visible(st), [Ui.box(W.Ev, "section", "editor-inspector__object", [Web.attr{"aria-labelledby", "inspector-object-title"}],
    Ui.box(W.Ev, "div", "editor-inspector__object-title", [], [Ic.glyph(Icon.actor_glyph(t), Icon.actor_color(t)),
      Web.node{"h3", [Web.attr{"id", "inspector-object-title"}], [Web.text{"Object Properties"}]}]) <>
    Ob.name(t, W.name_error(st), Mk.is_editing(st)) <> Ob.tag_menu(st, t) <>
    List.append(&2, Web.HTML<W.Ev>, Ob.tag_form(W.tag_form(st), st), [Ob.visibility(t)]))], [])
