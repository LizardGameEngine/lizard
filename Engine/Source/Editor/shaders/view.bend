# Shaders: the material of the actor selected, as the Inspector's Material component (Unity's
# material inspector, with its Shader menu at the top), and a shader asset picked in the Project
# window.
#
# The shaders are the ones made for the project (Projects/<name>/shaders/, read by
# Engine/Source/Programs/shaders/catalog.js into Engine/Source/Editor/shaders/catalog_generated.bend as values of
# Engine/Source/Runtime/Renderer/shader/asset.bend), each under the name its own settings give it, and "Original
# graph", the actor's own material. The Shader menu, or Apply on a shader picked in the Project
# window, gives one to the actor; the Material component shows one control per parameter (a
# number, a color, a toggle, a slider, a menu). Nothing is shown that the shaders' files do not
# say. What a parameter may be worth is Engine/Source/Runtime/Renderer/shader/asset.bend's rule. A shader file that
# could not be used is a line in the Console, and cannot be chosen.
#
# Limits now:
# - The shaders are a project's: a project without a shaders folder has none.
# - Shaders have no picture.
# - A color is three number fields (R, G, B): Bend-UI has no color input.
# - A parameter's slider is the browser's own range input: Bend-UI has no slider.
# - After a shader is picked in a menu, the focus does not go back to the menu's button.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Renderer/material.bend as Mat
import ../../Runtime/Renderer/shader/asset.bend as A
import ../scene/panels.bend as O
import ../defaults/defaults.bend as D
import ../workspace/number.bend as Num
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P

# ---------- The Shaders screen ----------
# The same places as the Animation screen, for the material of the actor
# selected: on the left the Shader Library (this project's shader files,
# and the actor's own graph), a click applies one; on the right the
# shader's facts, its parameters as controls, and what is wrong with the
# files that could not be used.

def shade_catalog(h: W.Shade) -> A.Catalog:
  W.Shade{c, _} = h
  c

def shade_graphs(h: W.Shade) -> S.Scene:
  W.Shade{_, g} = h
  g

def catalog(+st: W.St) -> A.Catalog:
  shade_catalog(W.shade(st))

def graphs(+st: W.St) -> S.Scene:
  shade_graphs(W.shade(st))

def is_graph(m: Mat.Material) -> Bool:
  match m:
    case Mat.Material{_, _}:
      True{}
    case Mat.Imported{_, _}:
      False{}

# Is this a drawn actor whose material is a graph?
def actor_graph(+t: S.Actor) -> Bool:
  (S.is_shown(t) && is_graph(S.material(S.look(t))))

# Is an actor with a material selected? The screen works on it.
def has_material(+st: W.St) -> Bool:
  (W.in_scene(st) && S.is_shown(S.at(W.scene(st), W.selected(st))))

def material(+st: W.St) -> Mat.Material:
  S.material(S.look(S.at(W.scene(st), W.selected(st))))

# The actor as it was when its material was last a graph.
def original(+st: W.St) -> S.Actor:
  S.at(graphs(st), W.selected(st))

def has_original(+st: W.St) -> Bool:
  (U32.is_lt(W.selected(st), U32.from_nat(S.count(graphs(st)))) && actor_graph(original(st)))

# The shader of the selected actor's material: an asset's id, or "" for a
# graph or for no material at all. (Engine/Source/Editor/app.js asks, to know when the
# drawing code must take another shader.)
def shader_of(+st: W.St) -> String:
  P.pick_text(has_material(st), Mat.shader_id(material(st)), "")

def params(+st: W.St) -> List<&2, A.Param>:
  A.params_of(A.assets(catalog(st)), shader_of(st))

def pick_actor(c: Bool, a: S.Actor, b: S.Actor) -> S.Actor:
  match c:
    case True{}:
      a
    case False{}:
      b

# Each actor of `nows` when its material is a graph, the actor of `olds`
# in its place otherwise.
def keep_go(nows: List<&2, S.Actor>, olds: List<&2, S.Actor>) -> List<&2, S.Actor>:
  match nows:
    case Nil{}:
      Nil{}
    case +n <> nt:
      match olds:
        case Nil{}:
          n <> keep_go(nt, Nil{})
        case o <> ot:
          pick_actor(actor_graph(n), n, o) <> keep_go(nt, ot)

# The state with every graph material of the scene remembered.
def remembered(+st: W.St) -> W.St:
  W.with_shade(st, W.Shade{catalog(st), S.with_actors(W.scene(st), keep_go(S.actors(W.scene(st)), S.actors(graphs(st))))})

def any_shown(xs: List<&2, S.Actor>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (S.is_shown(h) || any_shown(t))

# Does the project have presets to list?
def has_presets(+st: W.St) -> Bool:
  Bool.not((List.is_empty(&2, A.Asset, A.assets(catalog(st))) && List.is_empty(&2, A.Problem, A.problems(catalog(st)))))

# What the library says when it has nothing to offer: only what is true of
# this scene and this project.
def nothing_to_do(+st: W.St) -> String:
  P.pick_text(Bool.not(any_shown(S.actors(W.scene(st)))), "Nothing in this scene has a material.",
  P.pick_text(Bool.not(has_presets(st)), "This project has no shader presets.",
  "Select an actor with a material in the scene's list."))

# ----- The Material component

# A color's channel goes from 0 to 1, in hundredths; any other number is free.
def unit_range(rgb: Bool) -> List<&2, Web.Attr<W.Ev>>:
  match rgb:
    case True{}:
      [Web.attr{"min", "0"}, Web.attr{"max", "1"}]
    case False{}:
      []

def number_field(+label: String, +id: String, +value: F32, +name: String, +k: U32, +rgb: Bool) -> Web.HTML<W.Ev>:
  +exact = F32.show(value)
  +step = P.pick_text(rgb, F32.show(Num.fine_step()), "any")
  P.inspector_number(exact, exact, step, False{}, W.s_number{name, k, ""},
    Web.attr{"id", id} <> Web.attr{"aria-label", label} <> unit_range(rgb))

def nth(xs: List<&2, F32>, +k: U32) -> F32:
  match xs:
    case Nil{}:
      0.0
    case h <> t:
      match k:
        case 0:
          h
        case _:
          nth(t, (k - 1 : U32))

def other(on: Bool) -> F32:
  match on:
    case True{}:
      0.0
    case False{}:
      1.0

def choice_items(cs: List<&2, A.Choice>, +name: String, +now: F32) -> List<&2, Web.HTML<W.Ev>>:
  match cs:
    case Nil{}:
      Nil{}
    case h <> t:
      A.Choice{+l, +v} = h
      Web.node{"button", [Web.attr{"class", "menu__item"}, Web.attr{"type", "button"}, Web.attr{"role", "menuitemradio"}, Web.attr{"aria-checked", Ui.bool_text(F32.is_eq(v, now))}, Web.on{Web.click{W.s_set{name, v}}}], [
        Web.node{"span", [], [Web.text{l}]}, Ui.icon_with(W.Ev, [Ui.icon_sm{}], "menu__check", [], "check")]} <> choice_items(t, name, now)

# The control of one parameter, by its kind.
def control_field(c: A.Control, +name: String, +label: String, +v: List<&2, F32>, +id: String) -> Web.HTML<W.Ev>:
  match c:
    case A.AsNumber{}:
      P.property_row(P.property_label(label, id), number_field(label, id, nth(v, 0), name, 0, False{}))
    case A.AsColor{}:
      P.vector_row(label, [
        P.axis_field("R", number_field(label ++ " R", id ++ "-r", nth(v, 0), name, 0, True{})),
        P.axis_field("G", number_field(label ++ " G", id ++ "-g", nth(v, 1), name, 1, True{})),
        P.axis_field("B", number_field(label ++ " B", id ++ "-b", nth(v, 2), name, 2, True{}))])
    case A.AsToggle{}:
      +on = F32.is_eq(nth(v, 0), 1.0)
      P.checkbox(label, id, on, W.s_set{name, other(on)}, [])
    case A.AsSlider{lo, hi, step}:
      P.property_row(P.property_label(label, id),
        Ui.box(W.Ev, "span", "editor-material__slider", [], [
          Web.node{"input", [Web.attr{"class", "editor-material__range"}, Web.attr{"id", id}, Web.attr{"type", "range"}, Web.attr{"aria-label", label}, Web.attr{"min", F32.show(lo)}, Web.attr{"max", F32.show(hi)}, Web.attr{"step", F32.show(step)}, Web.prop{"value", F32.show(nth(v, 0))}, Web.on{Web.input{W.s_number{name, 0, ""}}}], []},
          Ui.says(W.Ev, "output", "meta mono", F32.show(nth(v, 0)))]))
    case A.AsDropdown{+cs}:
      P.property_menu(label, A.choice_label(cs, nth(v, 0)), label, choice_items(cs, name, nth(v, 0)))

def param_fields(ps: List<&2, A.Param>, +vs: List<&2, Mat.Value>) -> List<&2, Web.HTML<W.Ev>>:
  match ps:
    case Nil{}:
      Nil{}
    case +h <> t:
      control_field(A.control(h), A.param_name(h), A.param_label(h), A.value(h, vs), "editor-shaders-" ++ A.param_name(h)) <> param_fields(t, vs)

# A graph's values: a number, or R G B for three.
def graph_number(+name: String, +k: U32, +x: F32, +label: String) -> Web.HTML<W.Ev>:
  P.inspector_number(Num.fixed(x, 2), F32.show(x), F32.show(Num.fine_step()), False{}, W.s_graph{name, k, ""},
    [Web.attr{"aria-label", label}])

def graph_value_fields(xs: List<&2, F32>, +name: String, +k: U32) -> List<&2, Web.HTML<W.Ev>>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      +axis = O.label_for(True{}, name, k)
      P.axis_field(axis, graph_number(name, k, h, name ++ " " ++ axis)) <>
        graph_value_fields(t, name, (k + 1 : U32))

def graph_row(xs: List<&2, F32>, +name: String) -> Web.HTML<W.Ev>:
  match xs:
    case Con{h, Nil{}}:
      P.property(name, graph_number(name, 0, h, name))
    case _:
      P.vector_row(name, graph_value_fields(xs, name, 0))

def graph_values(vs: List<&2, Mat.Value>) -> List<&2, Web.HTML<W.Ev>>:
  match vs:
    case Nil{}:
      Nil{}
    case h <> t:
      Mat.Value{+name, +xs} = h
      graph_row(xs, name) <> graph_values(t)

# The preset applied, as its own settings describe it. The original graph
# has no settings to show.
def shader_facts(graph: Bool, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match graph:
    case True{}:
      Nil{}
    case False{}:
      +a = A.asset_of(A.assets(catalog(st)), shader_of(st))
      [P.section("Shader", W.still(st), [P.fact("Name", A.label(a)), P.fact("File", A.id(a)), P.fact("Language", A.language(a))])]

def menu_item(+id: String, +label: String, +on: Bool, +broken: Bool) -> Web.HTML<W.Ev>:
  Web.node{"button", List.append(&2, Web.Attr<W.Ev>, [Web.attr{"class", "menu__item"}, Web.attr{"type", "button"}, Web.attr{"role", "menuitemradio"}, Web.attr{"aria-checked", Ui.bool_text(on)}, Web.on{Web.click{W.s_apply{id}}}], P.disabled(broken)), [
    Web.node{"span", [], [Web.text{label}]}, Ui.icon_with(W.Ev, [Ui.icon_sm{}], "menu__check", [], "check")]}

def asset_items(xs: List<&2, A.Asset>, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      menu_item(A.id(h), A.label(h), String.eq(A.id(h), shader_of(st)), A.has_problem(A.problems(catalog(st)), A.id(h))) <> asset_items(t, st)

def graph_item(has: Bool, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match has:
    case True{}:
      [menu_item("", "Original graph", String.eq(shader_of(st), ""), False{})]
    case False{}:
      Nil{}

def shader_name(+st: W.St) -> String:
  P.pick_text(String.eq(shader_of(st), ""), "Original graph", A.label(A.asset_of(A.assets(catalog(st)), shader_of(st))))


# The Shader menu: the actor's original graph and the project's shaders; one that could not be
# used cannot be chosen.
def shader_menu(+st: W.St) -> Web.HTML<W.Ev>:
  P.property_menu("Shader", shader_name(st), "Shader",
    List.append(&2, Web.HTML<W.Ev>, graph_item(has_original(st), st), asset_items(A.assets(catalog(st)), st)))

def material_controls(graph: Bool, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match graph:
    case True{}:
      graph_values(Mat.values(material(st)))
    case False{}:
      param_fields(params(st), Mat.values(material(st)))

# The Material component of the actor selected: the Shader menu, then its parameters.
def material_section(+st: W.St) -> Web.HTML<W.Ev>:
  P.section("Material", W.still(st), shader_menu(st) <> material_controls(String.eq(shader_of(st), ""), st))

# ----- What the clicks mean

def pick_material(c: Bool, a: Mat.Material, b: Mat.Material) -> Mat.Material:
  match c:
    case True{}:
      a
    case False{}:
      b

def rematerial(go: Bool, +st: W.St, m: Mat.Material) -> W.St:
  match go:
    case True{}:
      W.with_scene(st, S.with_material(W.scene(st), W.selected(st), m))
    case False{}:
      st

def pick_bool(c: Bool, a: Bool, b: Bool) -> Bool:
  match c:
    case True{}:
      a
    case False{}:
      b

# May this shader be applied now? Not the one already applied, not one
# with a problem; the original graph only when there is one to go back to.
def may_apply(+st: W.St, +id: String) -> Bool:
  (has_material(st) && Bool.not(String.eq(shader_of(st), id)) && pick_bool(String.eq(id, ""), has_original(st), Bool.not(A.has_problem(A.problems(catalog(st)), id))))

# A shader applied to the selected actor: its material becomes that asset
# with its defaults, or the graph it had.
def applied(+st: W.St, +id: String) -> W.St:
  rematerial(may_apply(st, id), st, pick_material(String.eq(id, ""), S.material(S.look(original(st))), Mat.imported(id)))

def numbered(+st: W.St, +name: String, +k: U32, got: Maybe<&2, F32>) -> W.St:
  match got:
    case Some{x}:
      rematerial(has_material(st), st, A.edit(material(st), params(st), name, A.set_at(A.value_named(params(st), Mat.values(material(st)), name), k, x)))
    case None{}:
      st

def graphed(+st: W.St, +name: String, +k: U32, got: Maybe<&2, F32>) -> W.St:
  match got:
    case Some{x}:
      W.with_scene(st, O.apply(W.scene(st), W.selected(st), O.Val{name, k}, x))
    case None{}:
      st

# The drawing code could not use a shader (it did not link): the state as
# it was before, with the problem written down, so the shader cannot be
# chosen again. (Engine/Source/Editor/app.js calls this with the state before the click.)
def failed(+before: W.St, +id: String, +message: String) -> W.St:
  W.with_shade(before, W.Shade{A.with_problem(catalog(before), id, message), graphs(before)})
