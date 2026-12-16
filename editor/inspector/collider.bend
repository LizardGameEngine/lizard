# The Collider of the thing selected, in the Inspector (engine/scene/part.bend): its shape, picked
# from a menu, its center, and the shape's own sizes, in the thing's own meters.
#
# A new Collider is a box around what the thing looks like, as Unity fits a BoxCollider to the mesh
# beside it; a character's is a capsule, as Unity's CharacterController and Unreal's Character are,
# fitted to the room its skeleton takes standing (engine/anim/figure.bend's room).
# Picking another shape fits that one; picking the one it has keeps its numbers.
#
# Every change marks the scene as not saved: Save writes the parts with the scene
# (engine/scene/save.bend's parted). In Play, nothing here changes.
#
# Limits now:
# - The shape is outlined over the scene (editor/viewport/collider-outline.bend) but not dragged
#   there: its numbers are typed or dragged here.
# - A shape does not follow a thing whose mesh changes after it was fitted.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../node_modules/bend-ui/UI.bend as Ui
import ../../engine/core/vec.bend as V
import ../../engine/core/ray.bend as R
import ../../engine/scene/scene.bend as S
import ../../engine/scene/pick.bend as Pick
import ../../engine/scene/part.bend as Part
import ../../engine/physics/shape.bend as Sh
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ../workspace/number.bend as Num

def thing(+st: W.St) -> S.Thing:
  S.at(W.scene(st), W.selected(st))

# ---------- What it shows ----------

def Co.number(+id: String, +name: String, +x: F32, +lowest: List<&2, Web.Attr<W.Ev>>, +msg: W.Ev) -> Web.HTML<W.Ev>:
  P.inspector_number(Num.fixed(x, 2), F32.show(x), "0.1", False{}, msg,
    Web.attr{"id", id} <> Web.attr{"aria-label", name} <> lowest)

def Co.center_axis(+a: U32, +axis: String, +x: F32) -> Web.HTML<W.Ev>:
  P.axis_field(axis, Co.number("collider-center-" ++ axis, "Center " ++ axis ++ ", in meters", x, [], W.o_center{a, ""}))

# Dragging a size stops at the smallest a drag can leave it.
def Co.lowest(+x: F32) -> List<&2, Web.Attr<W.Ev>>:
  [Web.attr{"data-inspector-min", F32.show(F32.min(x, 0.1))}]

def Co.size_input(+m: Sh.Number, +n: U32) -> Web.HTML<W.Ev>:
  Sh.Number{+name, +x} = m
  Co.number("collider-size-" ++ name, "Size " ++ name ++ ", in meters", x, Co.lowest(x), W.o_size{n, ""})

def Co.number_name(m: Sh.Number) -> String:
  Sh.Number{name, _} = m
  name

def Co.side_fields(ms: List<&2, Sh.Number>, +n: U32) -> List<&2, Web.HTML<W.Ev>>:
  match ms:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      P.axis_field(Co.number_name(h), Co.size_input(h, n)) <> Co.side_fields(t, (n + 1 : U32))

def Co.size_rows(ms: List<&2, Sh.Number>, +n: U32) -> List<&2, Web.HTML<W.Ev>>:
  match ms:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      P.property_row(P.property_label(Co.number_name(h) ++ " (m)", "collider-size-" ++ Co.number_name(h)), Co.size_input(h, n)) <> Co.size_rows(t, (n + 1 : U32))

# A box's three sides share a row, as a Transform's scale does; a radius or a height has its own.
def Co.sizes(+s: Sh.Shape) -> List<&2, Web.HTML<W.Ev>>:
  match s:
    case Sh.Shape.Box{v}:
      [P.vector_row("Size (m)", Co.side_fields(Sh.numbers(Sh.Shape.Box{v}), 0))]
    case other:
      Co.size_rows(Sh.numbers(other), 0)

def Co.shape_items(names: List<&2, String>, +n: U32, +now: U32) -> List<&2, Web.HTML<W.Ev>>:
  match names:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      Web.node{"button", [Web.attr{"class", "menu__item"}, Web.attr{"type", "button"}, Web.attr{"role", "menuitemradio"}, Web.attr{"aria-checked", Ui.bool_text(U32.is_eq(n, now))},
        Web.on{Web.click{W.o_shape{n}}}], [
        Web.node{"span", [], [Web.text{h}]}, Ui.icon_with(W.Ev, [Ui.icon_sm{}], "menu__check", [], "check")]} <> Co.shape_items(t, (n + 1 : U32), now)

# The parts of the thing selected, those that are off too: what is off is shown and changed as what
# is on.
def parts(+st: W.St) -> List<&2, Part.Part>:
  Part.inners(S.parts(thing(st)))

def Co.nth(names: List<&2, String>, +n: U32) -> String:
  match names:
    case Nil{}:
      ""
    case Con{+h, +t}:
      P.pick_text(U32.is_eq(n, 0), h, Co.nth(t, (n - 1 : U32)))

def Co.section(+st: W.St, +center: V.V3, +shape: Sh.Shape) -> Web.HTML<W.Ev>:
  +k = Sh.kind(shape)
  P.switched_section("Collider", W.still(st), Part.has_on(S.parts(thing(st)), "Collider"), W.o_switch{"Collider"}, P.disabled(U32.is_ne(W.play_mode(st), 0)), List.concat(&2, Web.HTML<W.Ev>, [
    [P.property_menu("Shape", Co.nth(Sh.kinds(), k), "Shape", Co.shape_items(Sh.kinds(), 0, k)),
     P.vector_row("Center (m)", [Co.center_axis(0, "X", V.x(center)), Co.center_axis(1, "Y", V.y(center)), Co.center_axis(2, "Z", V.z(center))])],
    Co.sizes(shape),
    [Ui.button_with(W.Ev, [Ui.btn_plain{}, Ui.btn_danger{}, Ui.btn_sm{}], "editor-inspector__remove", Web.on{Web.click{W.o_drop{}}} <> P.disabled(U32.is_ne(W.play_mode(st), 0)), [
      Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "trash-2"), Web.text{"Remove collider"}])]]))

def Co.sections_go(ps: List<&2, Part.Part>, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match ps:
    case Nil{}:
      Nil{}
    case Con{Part.Part.Collider{c, s}, t}:
      Co.section(st, c, s) <> Co.sections_go(t, st)
    case Con{_, t}:
      Co.sections_go(t, st)

# A section for each part of the thing selected.
def sections(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  Co.sections_go(parts(st), st)

# Add Component's item: none when the thing has a collider (a thing has one part of each kind).
def menu_items(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  P.pick_html(Part.has(S.parts(thing(st)), "Collider"), Nil{}, [Ui.menu_item(W.Ev, "maximize", "Collider", W.o_add{})])

# ---------- What its events do ----------

# The thing selected with these parts: the scene changed, and something to save. Not in Play.
def with_parts(+st: W.St, +ps: List<&2, Part.Part>) -> W.St:
  +ok = (U32.is_eq(W.play_mode(st), 0) && U32.is_lt(W.selected(st), U32.from_nat(S.count(W.scene(st)))))
  P.pick_st(ok, W.with_dirty(W.with_scene(st, S.put(W.scene(st), W.selected(st), S.with_parts(thing(st), ps))), True{}), st)

# The collider of kind k around what the thing looks like.
def fitted(+t: S.Thing, +k: U32) -> Part.Part:
  +b = Pick.room(t)
  Part.Part.Collider{Sh.middle(b), Sh.fit(k, b)}

def Co.first_kind(+t: S.Thing) -> U32:
  P.pick_u(S.is_rigged(t), 2, 0)

def Co.add_if(has: Bool, +st: W.St, +t: S.Thing) -> W.St:
  match has:
    case True{}:
      st
    case False{}:
      with_parts(st, Part.put(S.parts(t), fitted(t, Co.first_kind(t))))

def added(+st: W.St) -> W.St:
  +t = thing(st)
  Co.add_if(Part.has(S.parts(t), "Collider"), st, t)

def dropped(+st: W.St) -> W.St:
  with_parts(st, Part.without(S.parts(thing(st)), "Collider"))

# The component of this kind switched on or off.
def switched(+st: W.St, +kind: String) -> W.St:
  with_parts(st, Part.switched(S.parts(thing(st)), kind))

# What an event makes of the collider the thing has; a thing without one stays as it is.
def Co.reshape_if(same: Bool, +st: W.St, +t: S.Thing, +k: U32) -> W.St:
  match same:
    case True{}:
      st
    case False{}:
      with_parts(st, Part.put(S.parts(t), fitted(t, k)))

def Co.shaped_in(ps: List<&2, Part.Part>, +st: W.St, +k: U32) -> W.St:
  match ps:
    case Nil{}:
      st
    case Con{Part.Part.Collider{_, s}, _}:
      Co.reshape_if(U32.is_eq(Sh.kind(s), k), st, thing(st), k)
    case Con{_, t}:
      Co.shaped_in(t, st, k)

def shaped(+st: W.St, +k: U32) -> W.St:
  Co.shaped_in(parts(st), st, k)

def Co.set_center(ps: List<&2, Part.Part>, +st: W.St, +a: U32, +x: F32) -> W.St:
  match ps:
    case Nil{}:
      st
    case Con{Part.Part.Collider{+c, s}, _}:
      +at : V.V3 = V.V3{P.pick_f(U32.is_eq(a, 0), x, V.x(c)), P.pick_f(U32.is_eq(a, 1), x, V.y(c)), P.pick_f(U32.is_eq(a, 2), x, V.z(c))}
      with_parts(st, Part.put(S.parts(thing(st)), Part.Part.Collider{at, s}))
    case Con{_, t}:
      Co.set_center(t, st, a, x)

def Co.set_size(ps: List<&2, Part.Part>, +st: W.St, +n: U32, +x: F32) -> W.St:
  match ps:
    case Nil{}:
      st
    case Con{Part.Part.Collider{c, +s}, _}:
      with_parts(st, Part.put(S.parts(thing(st)), Part.Part.Collider{c, Sh.with_number(s, n, x)}))
    case Con{_, t}:
      Co.set_size(t, st, n, x)

def centered(+st: W.St, +a: U32, got: Maybe<&2, F32>) -> W.St:
  match got:
    case Some{x}:
      Co.set_center(parts(st), st, a, x)
    case None{}:
      st

def sized(+st: W.St, +n: U32, got: Maybe<&2, F32>) -> W.St:
  match got:
    case Some{x}:
      Co.set_size(parts(st), st, n, x)
    case None{}:
      st
