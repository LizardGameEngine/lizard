# The workspace's small pieces, used by more than one window: a section of the Inspector, a fact,
# a help line, and the small choices every window makes.
#
# Limits now:
# - Inspector fields use the browser's native focus and commit events.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../Runtime/Engine/Scene/scene.bend as S
import ../defaults/defaults.bend as D
import ./number.bend as Num
import ./state.bend as W
import ../../Runtime/Core/transform.bend as Tr

# ---------- Small pieces ----------

def hidden(hide: Bool) -> List<&2, Web.Attr<W.Ev>>:
  match hide:
    case True{}:
      [Web.attr{"hidden", ""}]
    case False{}:
      Nil{}

def chevron(reduced: Bool) -> List<&2, Web.Attr<W.Ev>>:
  match reduced:
    case True{}:
      [Web.style{"transition", "none"}]
    case False{}:
      Nil{}

def pick_text(c: Bool, +a: String, +b: String) -> String:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_u(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_st(c: Bool, +a: W.St, +b: W.St) -> W.St:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_list(c: Bool, +a: List<&2, String>, +b: List<&2, String>) -> List<&2, String>:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_attrs(c: Bool, +a: List<&2, Web.Attr<W.Ev>>, +b: List<&2, Web.Attr<W.Ev>>) -> List<&2, Web.Attr<W.Ev>>:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_ev(c: Bool, +a: W.Ev, +b: W.Ev) -> W.Ev:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_one(c: Bool, +a: Web.HTML<W.Ev>, +b: Web.HTML<W.Ev>) -> Web.HTML<W.Ev>:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_cut(c: Bool, +a: W.Cut, +b: W.Cut) -> W.Cut:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_place(c: Bool, +a: Tr.Transform, +b: Tr.Transform) -> Tr.Transform:
  match c:
    case True{}:
      a
    case False{}:
      b

def pick_html(c: Bool, +a: List<&2, Web.HTML<W.Ev>>, +b: List<&2, Web.HTML<W.Ev>>) -> List<&2, Web.HTML<W.Ev>>:
  match c:
    case True{}:
      a
    case False{}:
      b

def seconds_text(+x: F32) -> String:
  Num.fixed(x, 1) ++ " s"

def plays_text(loop: Bool) -> String:
  match loop:
    case True{}:
      "loop"
    case False{}:
      "once"

# A row of the Details: a name and its value.
def property_row(+label: Web.HTML<W.Ev>, +control: Web.HTML<W.Ev>) -> Web.HTML<W.Ev>:
  Ui.box(W.Ev, "div", "editor-inspector__line", [], [label,
    Ui.box(W.Ev, "div", "editor-inspector__value", [], [control])])

def property(+label: String, +control: Web.HTML<W.Ev>) -> Web.HTML<W.Ev>:
  property_row(Ui.field_label(W.Ev, label), control)

def property_label(+label: String, +id: String) -> Web.HTML<W.Ev>:
  Web.node{"label", [Web.attr{"class", "field__label"}, Web.attr{"for", id}], [Web.text{label}]}

def fact(+k: String, +v: String) -> Web.HTML<W.Ev>:
  property(k, Ui.says(W.Ev, "span", "editor-inspector__read", v))

def property_menu(+label: String, +shown: String, +menu: String, +items: List<&2, Web.HTML<W.Ev>>) -> Web.HTML<W.Ev>:
  property(label, Ui.dropdown(W.Ev,
    Ui.trigger_with(W.Ev, [Ui.btn_bordered{}, Ui.btn_neutral{}, Ui.btn_sm{}], "",
      [Web.attr{"type", "button"}, Web.attr{"aria-label", label ++ ": " ++ shown}],
      [Ui.says(W.Ev, "span", "editor-inspector__choice", shown), Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "chevron-down")]),
    Ui.menu_with(W.Ev, [Ui.menu_end{}], "", [Web.attr{"role", "menu"}, Web.attr{"aria-label", menu}], items)))

def vector_row(+label: String, +fields: List<&2, Web.HTML<W.Ev>>) -> Web.HTML<W.Ev>:
  property(label, Ui.box(W.Ev, "div", "editor-inspector__axes",
    [Web.attr{"role", "group"}, Web.attr{"aria-label", label}], fields))

def axis_field(+axis: String, +control: Web.HTML<W.Ev>) -> Web.HTML<W.Ev>:
  Ui.box(W.Ev, "div", "editor-inspector__axis", [Web.attr{"data-axis", axis}], [
    Web.node{"span", [Web.attr{"aria-hidden", "true"}], [Web.text{axis}]}, control])

def inspector_input(+value: String, +msg: W.Ev, +attrs: List<&2, Web.Attr<W.Ev>>) -> Web.HTML<W.Ev>:
  Ui.input_with(W.Ev, [Ui.input_sm{}], "", List.append(&2, Web.Attr<W.Ev>, attrs,
    [Web.attr{"value", value}, Web.prop{"defaultValue", value}, Web.attr{"data-inspector-edit", ""}, Web.on{Web.change{msg}}]))

# The value the drag starts from may have more precision than the text on screen.
def inspector_number(+text: String, +exact: String, +step: String, +whole: Bool, +msg: W.Ev, +attrs: List<&2, Web.Attr<W.Ev>>) -> Web.HTML<W.Ev>:
  inspector_input(text, msg, List.append(&2, Web.Attr<W.Ev>, [Web.attr{"type", "number"}, Web.attr{"step", step},
    Web.attr{"data-inspector-number", exact}, Web.attr{"data-inspector-whole", Ui.bool_text(whole)},
    Web.attr{"title", "Drag horizontally to adjust"}], attrs))

def checkbox_control(+id: String, +on: Bool, +msg: W.Ev, +attrs: List<&2, Web.Attr<W.Ev>>) -> Web.HTML<W.Ev>:
  # Web.prop carries a String. The browser coerces an empty string to false and a nonempty one to true.
  Web.node{"input", List.append(&2, Web.Attr<W.Ev>,
    [Web.attr{"type", "checkbox"}, Web.attr{"class", "editor-inspector__checkbox"}, Web.attr{"id", id},
     Web.prop{"checked", pick_text(on, "checked", "")}, Web.on{Web.click{msg}}], attrs), []}

def checkbox(+label: String, +id: String, +on: Bool, +msg: W.Ev, +attrs: List<&2, Web.Attr<W.Ev>>) -> Web.HTML<W.Ev>:
  property_row(property_label(label, id), checkbox_control(id, on, msg, attrs))

def help(+text: String) -> Web.HTML<W.Ev>:
  Ui.says(W.Ev, "p", "editor-anim__help", text)

def section(+title: String, +still: Bool, +kids: List<&2, Web.HTML<W.Ev>>) -> Web.HTML<W.Ev>:
  Ui.disclosure_with(W.Ev, "editor-inspector__section", [Web.attr{"open", ""}], chevron(D.reduce_motion(still)),
    [Ui.disclosure_title(W.Ev, title)], [Ui.box(W.Ev, "div", "editor-inspector__properties", [], kids)])

# The section of a component that can be off: the switch comes before its name, as Unity's Inspector
# has it. A press on it does not open or close the section: the browser keeps the two apart.
def switched_section(+title: String, +still: Bool, +on: Bool, +msg: W.Ev, +off: List<&2, Web.Attr<W.Ev>>, +kids: List<&2, Web.HTML<W.Ev>>) -> Web.HTML<W.Ev>:
  Ui.disclosure_with(W.Ev, "editor-inspector__section", [Web.attr{"open", ""}], chevron(D.reduce_motion(still)),
    [checkbox_control("editor-on-" ++ title, on, msg, Web.attr{"aria-label", title ++ " on"} <> off), Ui.disclosure_title(W.Ev, title)],
    [Ui.box(W.Ev, "div", "editor-inspector__properties", [], kids)])

def disabled(off: Bool) -> List<&2, Web.Attr<W.Ev>>:
  match off:
    case True{}:
      [Web.attr{"disabled", ""}]
    case False{}:
      Nil{}

def pick_f(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b
