# The actor's own components in the Inspector: its Transform (position, rotation in degrees,
# scale) and, for a character, its Animation values. panels.bend says what they hold (the
# sections, rows and fields) and what typing does; this file says what is drawn for them, in the
# workspace's page (Engine/Source/Editor/inspector/ puts them in the Inspector), and what a typed number does.
#
# A property has its label on the left and its scalar or inline axis fields on the right.
#
# Typing a place (Transform) while editing marks the scene as changed.
#
# Limits now:
# - Values typed in fields are applied on commit.
# - Dragging a scale axis stops at its existing step or its starting value when that is smaller.
# - Rotation shows its current drag angle until release, then returns to the usual angle split.
# - A number is shown with Engine/Source/Editor/workspace/number.bend's fixed (see its limits).

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Animation/figure.bend as Fig
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ../workspace/number.bend as Num
import ./panels.bend as O

# A name as the Inspector shows it: "speed" is "Speed".
def nice(+name: String) -> String:
  String.to_upper(String.take(name, 1n)) ++ String.drop(name, 1n)

# A field's id: its section, row and place, so a label finds its field.
def field_id(+s: String, +r: U32, +k: U32) -> String:
  "inspector-" ++ s ++ "-" ++ U32.show(r) ++ "-" ++ U32.show(k)

def drag_attrs(edit: O.Edit, +value: F32, +step: F32, +decimals: U32) -> List<&2, Web.Attr<W.Ev>>:
  match edit:
    case O.Size{_}:
      [Web.attr{"data-inspector-min", F32.show(F32.min(value, step))}]
    case O.Rot{_}:
      [Web.attr{"data-inspector-angle", U32.show(decimals)}]
    case _:
      []

def input(+f: O.Field, +id: String, +name: String) -> Web.HTML<W.Ev>:
  O.Field{+edit, _, +value, +step, +decimals} = f
  P.inspector_number(Num.fixed(value, decimals), F32.show(value), F32.show(step), False{}, W.d_typed{edit, ""},
    Web.attr{"id", id} <> Web.attr{"aria-label", name} <> drag_attrs(edit, value, step, decimals))

def field_label(+f: O.Field) -> String:
  O.Field{_, label, _, _, _} = f
  label

def field(+f: O.Field, +id: String, +row: String) -> Web.HTML<W.Ev>:
  P.axis_field(field_label(f), input(f, id, row ++ " " ++ field_label(f)))

def fields(+fs: List<&2, O.Field>, +s: String, +r: U32, +k: U32, +row: String) -> List<&2, Web.HTML<W.Ev>>:
  match fs:
    case Nil{}:
      Nil{}
    case +h <> t:
      field(h, field_id(s, r, k), row) <> fields(t, s, r, (k + 1 : U32), row)

# One number: its name and its field on one line.
def line(+f: O.Field, +id: String, +label: String) -> Web.HTML<W.Ev>:
  P.property_row(P.property_label(nice(label), id), input(f, id, nice(label)))

def row_of(+fs: List<&2, O.Field>, +label: String, +s: String, +r: U32) -> Web.HTML<W.Ev>:
  match fs:
    case Con{+one, Nil{}}:
      line(one, field_id(s, r, 0), label)
    case _:
      P.vector_row(nice(label), fields(fs, s, r, 0, nice(label)))

def row(+x: O.Row, +s: String, +r: U32) -> Web.HTML<W.Ev>:
  O.Row{label, fs} = x
  row_of(fs, label, s, r)

def rows(+xs: List<&2, O.Row>, +s: String, +r: U32) -> List<&2, Web.HTML<W.Ev>>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      row(h, s, r) <> rows(t, s, (r + 1 : U32))

def section_rows(+x: O.Section) -> List<&2, O.Row>:
  O.Section{_, rs} = x
  rs

# ---------- The components ----------

def actor(+st: W.St) -> S.Actor:
  S.at(W.scene(st), W.selected(st))

def transform(+st: W.St) -> Web.HTML<W.Ev>:
  P.section("Transform", W.still(st), rows(section_rows(O.transform_section(S.place(actor(st)))), "transform", 0))

def visibility(+st: W.St) -> W.St:
  +t = actor(st)
  +next = W.with_scene(st, S.put(W.scene(st), W.selected(st), S.with_enabled(t, Bool.not(S.enabled(t)))))
  P.pick_st(U32.is_eq(W.play_mode(st), 0), W.with_dirty(next, True{}), next)

def clip_items(names: List<&2, String>, +n: U32, +shown: U32) -> List<&2, Web.HTML<W.Ev>>:
  match names:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      Ui.menu_radio(W.Ev, "play", h, U32.is_eq(n, shown), W.a_show{n}) <> clip_items(t, (n + 1 : U32), shown)

# A character's Animation: the clips it has (a click shows one) and its animation values.
def animation(+st: W.St) -> Web.HTML<W.Ev>:
  +f = W.figure(st)
  P.section("Animation", W.still(st),
    P.property_menu("Clip", Fig.shown_name(f), "Animation clips", clip_items("Locomotion" <> Fig.clip_names(f), 0, Fig.shown(f))) <>
      rows(O.value_rows(Fig.params(f)), "animation", 0))

# ---------- What typing does ----------

# Is this edit one Save writes (a place)?
def is_place(+e: O.Edit) -> Bool:
  match e:
    case O.Val{_, _}:
      False{}
    case _:
      True{}

def write(+st: W.St, got: Maybe<&2, F32>, +e: O.Edit) -> W.St:
  match got:
    case Some{x}:
      +now = W.with_scene(st, O.apply(W.scene(st), W.selected(st), e, x))
      P.pick_st((is_place(e) && U32.is_eq(W.play_mode(st), 0)), W.with_dirty(now, True{}), now)
    case None{}:
      st

# A number typed in the Inspector: the scene with that one value changed; a text that is not a
# number changes nothing.
def typed(+st: W.St, +e: O.Edit, +text: String) -> W.St:
  write(st, F32.read(text), e)
