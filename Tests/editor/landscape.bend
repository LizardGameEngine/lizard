# Tests of the Inspector's Landscape (Engine/Source/Editor/inspector/landscape.bend): adding it, its numbers, removing
# it, and what Save writes.
#
# Limits now:
# - The section's look and opening the saved file again are checked by hand, in the editor.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Landscape/ground.bend as Gr
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Core/place.bend as Pl

type Check is Data:
  Check{name: String, ok: Bool}

def state_of(up: Web.Update<W.St, W.Ev>) -> W.St:
  Web.update{st, _} = up
  st

def opened(+scene: S.Scene) -> W.St:
  state_of(Work.start_with_tags(scene, False{}, A.none(), [], [], False{},
    "Test", "test", "Test", [], [], [], [], scene, []))

def send(+st: W.St, +event: W.Ev) -> W.St:
  state_of(Work.on_event(event, st))

# What a field sends when something is typed in it.
def typed(+st: W.St, +n: U32, +text: String) -> W.St:
  send(st, Work.on_input(W.o_land_number{n, ""}, Web.typed{text}))

def has_components(+st: W.St, +i: U32, +want: String) -> Bool:
  String.eq(Save.components_text(S.components(S.at(W.scene(st), i))), want)

def source() -> S.Scene:
  S.scene([S.actor("Ground", Tr.identity(), S.Hidden{}), S.actor("Other", Tr.identity(), S.Hidden{})])

def sized_first(+st: W.St) -> W.St:
  typed(st, 0, "128")

def checks() -> List<&2, Check>:
  +start = opened(source())
  +new = send(start, W.o_land{})
  +land = send(new, W.o_land_endless{})
  +off = send(sized_first(land), W.o_switch{"Landscape"})
  +sized = typed(typed(typed(land, 0, "128"), 1, "7.5"), 2, "64")
  +saved = Work.save_text(sized, source(), W.scene(sized))
  [Check{"Add Component puts a new Landscape on the actor, and marks the scene not saved",
     (has_components(new, 0, "Comp.Component.Landscape{Ls.Landscape{256.0, 12.0, 128.0, True{}}}") && W.dirty(new) && has_components(new, 1, ""))},
   Check{"a new Landscape is endless; Endless gives it its side, and takes it again",
     (has_components(land, 0, "Comp.Component.Landscape{Ls.Landscape{256.0, 12.0, 128.0, False{}}}") && has_components(send(land, W.o_land_endless{}), 0, "Comp.Component.Landscape{Ls.Landscape{256.0, 12.0, 128.0, True{}}}"))},
   Check{"the switch takes the ground away and keeps its numbers, and gives both back",
     (has_components(off, 0, "Comp.Component.Off{Comp.Component.Landscape{Ls.Landscape{128.0, 12.0, 128.0, False{}}}}") && Hi.is_flat(Gr.under(W.scene(off), Pl.origin())) && Bool.not(Hi.is_flat(Gr.under(W.scene(land), Pl.origin()))) &&
      has_components(send(off, W.o_switch{"Landscape"}), 0, "Comp.Component.Landscape{Ls.Landscape{128.0, 12.0, 128.0, False{}}}"))},
   Check{"a Landscape that is off is changed and stays off", has_components(typed(off, 1, "5"), 0, "Comp.Component.Off{Comp.Component.Landscape{Ls.Landscape{128.0, 5.0, 128.0, False{}}}}")},
   Check{"while there is one, on or off, no other is added", has_components(send(send(off, W.an_actor{1}), W.o_land{}), 1, "")},
   Check{"the scene has a ground from then on", (Gr.has(W.scene(land)) && Bool.not(Gr.has(W.scene(start))))},
   Check{"typed numbers change those numbers alone", has_components(sized, 0, "Comp.Component.Landscape{Ls.Landscape{128.0, 7.5, 64.0, False{}}}")},
   Check{"a number past its limit becomes the limit", has_components(typed(land, 0, "9999"), 0, "Comp.Component.Landscape{Ls.Landscape{512.0, 12.0, 128.0, False{}}}")},
   Check{"what is not a number changes nothing", (has_components(typed(land, 1, "-"), 0, "Comp.Component.Landscape{Ls.Landscape{256.0, 12.0, 128.0, False{}}}") && has_components(typed(land, 2, ""), 0, "Comp.Component.Landscape{Ls.Landscape{256.0, 12.0, 128.0, False{}}}"))},
   Check{"Remove takes the Landscape off", has_components(send(sized, W.o_unland{}), 0, "")},
   Check{"in Play nothing is added, changed or removed",
     (has_components(send(send(start, W.p_play{}), W.o_land{}), 0, "") && has_components(send(send(sized, W.p_play{}), W.o_unland{}), 0, "Comp.Component.Landscape{Ls.Landscape{128.0, 7.5, 64.0, False{}}}"))},
   Check{"Save writes the Landscape with its actor", String.contains(saved, "Save.Parted{\"Ground\", [Comp.Component.Landscape{Ls.Landscape{128.0, 7.5, 64.0, False{}}}]}")}]
