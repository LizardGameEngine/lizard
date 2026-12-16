# The Terrain of the thing selected, in the Inspector (engine/scene/part.bend): whether it is on,
# whether it is endless or the side of the ground it covers, how high its hills are, and how wide
# (engine/terrain/land.bend's numbers and limits).
#
# A World has one ground (engine/terrain/ground.bend), so Add Component offers a Terrain only while
# no thing of the scene has one. The Hierarchy's Create makes a thing with one, ready.
#
# Every change marks the scene as not saved: Save writes the parts with the scene
# (engine/scene/save.bend's parted). In Play, nothing here changes.
#
# Limits now:
# - The hills are numbers only: nothing is painted or sculpted over the scene.
# - A click on the ground selects nothing: its thing is selected in the Hierarchy.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../node_modules/bend-ui/UI.bend as Ui
import ../../engine/scene/scene.bend as S
import ../../engine/scene/part.bend as Part
import ../../engine/terrain/land.bend as Ld
import ../../engine/terrain/ground.bend as Gr
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ../workspace/number.bend as Num
import ./collider.bend as Co

# ---------- What it shows ----------

def Te.id(+name: String) -> String:
  "terrain-" ++ P.pick_text(String.eq(name, "Hill size"), "hill", P.pick_text(String.eq(name, "Height"), "height", "size"))

def Te.input(+l: Ld.Land, +n: U32, +name: String) -> Web.HTML<W.Ev>:
  +x = Ld.value(l, n)
  P.inspector_number(Num.fixed(x, 2), F32.show(x), P.pick_text(U32.is_eq(n, 1), "0.1", "1"), False{}, W.o_land_number{n, ""},
    [Web.attr{"id", Te.id(name)}, Web.attr{"aria-label", name ++ ", in meters"}, Web.attr{"data-inspector-min", F32.show(Ld.least(n))}])

def Te.rest(names: List<&2, String>) -> List<&2, String>:
  match names:
    case Nil{}:
      Nil{}
    case Con{_, t}:
      t

def Te.rows(names: List<&2, String>, +n: U32, +l: Ld.Land) -> List<&2, Web.HTML<W.Ev>>:
  match names:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      P.property_row(P.property_label(h ++ " (m)", Te.id(h)), Te.input(l, n, h)) <> Te.rows(t, (n + 1 : U32), l)

# An endless ground has no side, so its Size is not shown.
def Te.fields(endless: Bool, +l: Ld.Land) -> List<&2, Web.HTML<W.Ev>>:
  match endless:
    case True{}:
      Te.rows(Te.rest(Ld.names()), 1, l)
    case False{}:
      Te.rows(Ld.names(), 0, l)

def Te.land_in(ps: List<&2, Part.Part>) -> Maybe<&2, Ld.Land>:
  match ps:
    case Nil{}:
      None{}
    case Con{Part.Part.Terrain{l}, _}:
      Some{l}
    case Con{_, t}:
      Te.land_in(t)

# The terrain of the thing selected, on or off.
def Te.land(+st: W.St) -> Maybe<&2, Ld.Land>:
  Te.land_in(Co.parts(st))

def Te.section(l: Maybe<&2, Ld.Land>, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match l:
    case None{}:
      Nil{}
    case Some{+x}:
      +off = P.disabled(U32.is_ne(W.play_mode(st), 0))
      [P.switched_section("Terrain", W.still(st), Part.has_on(S.parts(Co.thing(st)), "Terrain"), W.o_switch{"Terrain"}, off, List.append(&2, Web.HTML<W.Ev>,
        P.checkbox("Endless", "terrain-endless", Ld.is_endless(x), W.o_land_endless{}, off) <> Te.fields(Ld.is_endless(x), x),
        [Ui.button_with(W.Ev, [Ui.btn_plain{}, Ui.btn_danger{}, Ui.btn_sm{}], "editor-inspector__remove", Web.on{Web.click{W.o_unland{}}} <> off, [
          Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "trash-2"), Web.text{"Remove terrain"}])]))]

def sections(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  Te.section(Te.land(st), st)

# Add Component's item: none when the scene has a ground of its own.
def menu_items(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  P.pick_html(Gr.has(W.scene(st)), Nil{}, [Ui.menu_item(W.Ev, "mountain", "Terrain", W.o_land{})])

# ---------- What its events do ----------

def Te.with(+st: W.St, +l: Ld.Land) -> W.St:
  Co.with_parts(st, Part.put(S.parts(Co.thing(st)), Part.Part.Terrain{l}))

def Te.add_if(has: Bool, +st: W.St) -> W.St:
  match has:
    case True{}:
      st
    case False{}:
      Te.with(st, Ld.new())

def added(+st: W.St) -> W.St:
  Te.add_if(Gr.has(W.scene(st)), st)

def dropped(+st: W.St) -> W.St:
  Co.with_parts(st, Part.without(S.parts(Co.thing(st)), "Terrain"))

def Te.number(l: Maybe<&2, Ld.Land>, +st: W.St, +n: U32, +x: F32) -> W.St:
  match l:
    case None{}:
      st
    case Some{+land}:
      Te.with(st, Ld.with_number(land, n, x))

def Te.endless_if(l: Maybe<&2, Ld.Land>, +st: W.St) -> W.St:
  match l:
    case None{}:
      st
    case Some{+land}:
      Te.with(st, Ld.with_endless(land, Bool.not(Ld.is_endless(land))))

def endless_switched(+st: W.St) -> W.St:
  Te.endless_if(Te.land(st), st)

def numbered(+st: W.St, +n: U32, got: Maybe<&2, F32>) -> W.St:
  match got:
    case Some{x}:
      Te.number(Te.land(st), st, n, x)
    case None{}:
      st
