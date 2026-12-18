# The Landscape of the actor selected, in the Inspector (Engine/Source/Runtime/Engine/Components/component.bend): whether it is on,
# whether it is endless or the side of the ground it covers, how high its hills are, and how wide
# (Engine/Source/Runtime/Engine/Components/landscape.bend's numbers and limits).
#
# A World has one ground (Engine/Source/Runtime/Landscape/ground.bend), so Add Component offers a Landscape only while
# no actor of the scene has one. The Hierarchy's Create makes an actor with one, ready.
#
# Every change marks the scene as not saved: Save writes the components with the scene
# (Engine/Source/Runtime/Engine/Scene/save.bend's parted). In Play, nothing here changes.
#
# Limits now:
# - The hills are numbers only: nothing is painted or sculpted over the scene.
# - A click on the ground selects nothing: its actor is selected in the Hierarchy.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Components/component.bend as Comp
import ../../Runtime/Engine/Components/landscape.bend as Ls
import ../../Runtime/Landscape/ground.bend as Gr
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ../workspace/number.bend as Num
import ./collider.bend as Co

# ---------- What it shows ----------

def Te.id(+name: String) -> String:
  "terrain-" ++ P.pick_text(String.eq(name, "Hill size"), "hill", P.pick_text(String.eq(name, "Height"), "height", "size"))

def Te.input(+l: Ls.Landscape, +n: U32, +name: String) -> Web.HTML<W.Ev>:
  +x = Ls.value(l, n)
  P.inspector_number(Num.fixed(x, 2), F32.show(x), P.pick_text(U32.is_eq(n, 1), "0.1", "1"), False{}, W.o_land_number{n, ""},
    [Web.attr{"id", Te.id(name)}, Web.attr{"aria-label", name ++ ", in meters"}, Web.attr{"data-inspector-min", F32.show(Ls.least(n))}])

def Te.rest(names: List<&2, String>) -> List<&2, String>:
  match names:
    case Nil{}:
      Nil{}
    case Con{_, t}:
      t

def Te.rows(names: List<&2, String>, +n: U32, +l: Ls.Landscape) -> List<&2, Web.HTML<W.Ev>>:
  match names:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      P.property_row(P.property_label(h ++ " (m)", Te.id(h)), Te.input(l, n, h)) <> Te.rows(t, (n + 1 : U32), l)

# An endless ground has no side, so its Size is not shown.
def Te.fields(endless: Bool, +l: Ls.Landscape) -> List<&2, Web.HTML<W.Ev>>:
  match endless:
    case True{}:
      Te.rows(Te.rest(Ls.names()), 1, l)
    case False{}:
      Te.rows(Ls.names(), 0, l)

def Te.land_in(ps: List<&2, Comp.Component>) -> Maybe<&2, Ls.Landscape>:
  match ps:
    case Nil{}:
      None{}
    case Con{Comp.Component.Landscape{l}, _}:
      Some{l}
    case Con{_, t}:
      Te.land_in(t)

# The terrain of the actor selected, on or off.
def Te.land(+st: W.St) -> Maybe<&2, Ls.Landscape>:
  Te.land_in(Co.components(st))

def Te.section(l: Maybe<&2, Ls.Landscape>, +st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  match l:
    case None{}:
      Nil{}
    case Some{+x}:
      +off = P.disabled(U32.is_ne(W.play_mode(st), 0))
      [P.switched_section("Landscape", W.still(st), Comp.has_on(S.components(Co.actor(st)), "Landscape"), W.o_switch{"Landscape"}, off, List.append(&2, Web.HTML<W.Ev>,
        P.checkbox("Endless", "terrain-endless", Ls.is_endless(x), W.o_land_endless{}, off) <> Te.fields(Ls.is_endless(x), x),
        [Ui.button_with(W.Ev, [Ui.btn_plain{}, Ui.btn_danger{}, Ui.btn_sm{}], "editor-inspector__remove", Web.on{Web.click{W.o_unland{}}} <> off, [
          Ui.icon_with(W.Ev, [Ui.icon_sm{}], "", [], "trash-2"), Web.text{"Remove terrain"}])]))]

def sections(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  Te.section(Te.land(st), st)

# Add Component's item: none when the scene has a ground of its own.
def menu_items(+st: W.St) -> List<&2, Web.HTML<W.Ev>>:
  P.pick_html(Gr.has(W.scene(st)), Nil{}, [Ui.menu_item(W.Ev, "mountain", "Landscape", W.o_land{})])

# ---------- What its events do ----------

def Te.with(+st: W.St, +l: Ls.Landscape) -> W.St:
  Co.with_components(st, Comp.put(S.components(Co.actor(st)), Comp.Component.Landscape{l}))

def Te.add_if(has: Bool, +st: W.St) -> W.St:
  match has:
    case True{}:
      st
    case False{}:
      Te.with(st, Ls.new())

def added(+st: W.St) -> W.St:
  Te.add_if(Gr.has(W.scene(st)), st)

def dropped(+st: W.St) -> W.St:
  Co.with_components(st, Comp.without(S.components(Co.actor(st)), "Landscape"))

def Te.number(l: Maybe<&2, Ls.Landscape>, +st: W.St, +n: U32, +x: F32) -> W.St:
  match l:
    case None{}:
      st
    case Some{+land}:
      Te.with(st, Ls.with_number(land, n, x))

def Te.endless_if(l: Maybe<&2, Ls.Landscape>, +st: W.St) -> W.St:
  match l:
    case None{}:
      st
    case Some{+land}:
      Te.with(st, Ls.with_endless(land, Bool.not(Ls.is_endless(land))))

def endless_switched(+st: W.St) -> W.St:
  Te.endless_if(Te.land(st), st)

def numbered(+st: W.St, +n: U32, got: Maybe<&2, F32>) -> W.St:
  match got:
    case Some{x}:
      Te.number(Te.land(st), st, n, x)
    case None{}:
      st
