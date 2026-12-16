# Tests of the Inspector's Terrain (editor/inspector/terrain.bend): adding it, its numbers, removing
# it, and what Save writes.
#
# Limits now:
# - The section's look and opening the saved file again are checked by hand, in the editor.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../editor/workspace/state.bend as W
import ../../editor/workspace/view.bend as Work
import ../../engine/core/transform.bend as Tr
import ../../engine/render/shader/asset.bend as A
import ../../engine/scene/scene.bend as S
import ../../engine/scene/save.bend as Save
import ../../engine/terrain/ground.bend as Gr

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

def has_parts(+st: W.St, +i: U32, +want: String) -> Bool:
  String.eq(Save.parts_text(S.parts(S.at(W.scene(st), i))), want)

def source() -> S.Scene:
  S.scene([S.thing("Ground", Tr.identity(), S.Hidden{}), S.thing("Other", Tr.identity(), S.Hidden{})])

def checks() -> List<&2, Check>:
  +start = opened(source())
  +land = send(start, W.o_land{})
  +sized = typed(typed(typed(land, 0, "128"), 1, "7.5"), 2, "64")
  +saved = Work.save_text(sized, source(), W.scene(sized))
  [Check{"Add Component puts a new Terrain on the thing, and marks the scene not saved",
     (has_parts(land, 0, "Part.Part.Terrain{Ld.Land{256.0, 12.0, 128.0}}") && W.dirty(land) && has_parts(land, 1, ""))},
   Check{"the scene has a ground from then on", (Gr.has(W.scene(land)) && Bool.not(Gr.has(W.scene(start))))},
   Check{"typed numbers change those numbers alone", has_parts(sized, 0, "Part.Part.Terrain{Ld.Land{128.0, 7.5, 64.0}}")},
   Check{"a number past its limit becomes the limit", has_parts(typed(land, 0, "9999"), 0, "Part.Part.Terrain{Ld.Land{512.0, 12.0, 128.0}}")},
   Check{"what is not a number changes nothing", (has_parts(typed(land, 1, "-"), 0, "Part.Part.Terrain{Ld.Land{256.0, 12.0, 128.0}}") && has_parts(typed(land, 2, ""), 0, "Part.Part.Terrain{Ld.Land{256.0, 12.0, 128.0}}"))},
   Check{"Remove takes the Terrain off", has_parts(send(sized, W.o_unland{}), 0, "")},
   Check{"in Play nothing is added, changed or removed",
     (has_parts(send(send(start, W.p_play{}), W.o_land{}), 0, "") && has_parts(send(send(sized, W.p_play{}), W.o_unland{}), 0, "Part.Part.Terrain{Ld.Land{128.0, 7.5, 64.0}}"))},
   Check{"Save writes the Terrain with its thing", String.contains(saved, "Save.Parted{\"Ground\", [Part.Part.Terrain{Ld.Land{128.0, 7.5, 64.0}}]}")}]
