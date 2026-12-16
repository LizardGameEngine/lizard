# Tests of the Inspector's Collider (editor/inspector/collider.bend): adding it, its shape and its
# numbers, and what Save writes.
#
# Limits now:
# - The section's look and opening the saved file again are checked by hand, in the editor.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../editor/workspace/state.bend as W
import ../../editor/workspace/view.bend as Work
import ../../engine/core/vec.bend as V
import ../../engine/core/transform.bend as Tr
import ../../engine/anim/figure.bend as Fig
import ../../engine/physics/shape.bend as Sh
import ../../engine/scene/part.bend as Part
import ../../mannequin/scene.bend as Mannequin
import ../../engine/render/primitives.bend as Prim
import ../../engine/render/shader/asset.bend as A
import ../../engine/scene/id.bend as Id
import ../../engine/scene/scene.bend as S
import ../../engine/scene/save.bend as Save
import ../../engine/physics/bodies.bend as Bo
import ../../projects/prefabs.bend as Pre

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
def typed(+st: W.St, +event: W.Ev, +text: String) -> W.St:
  send(st, Work.on_input(event, Web.typed{text}))

def parts(+st: W.St, +i: U32) -> String:
  Save.parts_text(S.parts(S.at(W.scene(st), i)))

def has_parts(+st: W.St, +i: U32, +want: String) -> Bool:
  String.eq(parts(st, i), want)

# A 1 m cube scaled twice as tall, a thing not drawn, and the standard character.
def source() -> S.Scene:
  S.scene([S.thing("Box", Tr.with_scale(Tr.identity(), V.V3{1.0, 2.0, 1.0}), Pre.look(Pre.Prefab.Mesh{Prim.Primitive.Cube{}})),
    S.thing("Empty", Tr.identity(), S.Hidden{}),
    S.thing("Hero", Tr.identity(), Pre.look(Pre.Prefab.Character{}))])

# A capsule with its feet on the ground, about as tall as a person and narrower than tall.
def stands(ps: List<&2, Part.Part>) -> Bool:
  match ps:
    case Con{Part.Part.Collider{+c, Sh.Shape.Capsule{+r, +h}}, Nil{}}:
      (F32.is_eq(V.x(c), 0.0) && F32.is_eq(V.z(c), 0.0) && F32.is_lt(F32.abs(((V.y(c) * 2.0 : F32) - h : F32)), 0.001)
        && F32.is_gt(h, 1.4) && F32.is_lt(h, 2.0) && F32.is_gt(r, 0.15) && F32.is_lt(r, 0.35))
    case _:
      False{}

# The character part of the way through its walk.
def striding() -> S.Thing:
  +t = S.at(source(), 2)
  S.with_look(t, S.Rigged{Fig.advance(Fig.set_param(Mannequin.figure(), "speed", 1.3), 0.3, False{})})

def checks() -> List<&2, Check>:
  +start = opened(source())
  +boxed = send(start, W.o_add{})
  +empty = send(send(start, W.a_thing{1}), W.o_add{})
  +hero = send(send(start, W.a_thing{2}), W.o_add{})
  +walking = send(send(opened(S.put(source(), 2, striding())), W.a_thing{2}), W.o_add{})
  +moved = typed(boxed, W.o_center{1, ""}, "0.5")
  +sized = typed(moved, W.o_size{0, ""}, "3")
  +off = send(sized, W.o_switch{"Collider"})
  +round = send(sized, W.o_shape{1})
  +saved = Work.save_text(sized, source(), W.scene(sized))
  +restored = Save.part(source(), Save.parts_changed(source(), W.scene(sized)))
  [Check{"Add Component puts a box around the mesh, in the thing's own meters, and marks the scene not saved",
     (has_parts(boxed, 0, "Part.Part.Collider{V.V3{0.0, 0.0, 0.0}, Sh.Shape.Box{V.V3{1.0, 1.0, 1.0}}}") && W.dirty(boxed) && has_parts(boxed, 1, ""))},
   Check{"The switch makes the thing not solid and keeps its collider, and gives it back",
     (has_parts(off, 0, "Part.Part.Off{" ++ parts(sized, 0) ++ "}") && W.dirty(off) && Nat.is_eq(List.length(&2, Bo.Body, Bo.bodies(W.scene(off))), 0n) &&
      Nat.is_eq(List.length(&2, Bo.Body, Bo.bodies(W.scene(sized))), 1n) && has_parts(send(off, W.o_switch{"Collider"}), 0, parts(sized, 0)))},
   Check{"A collider that is off is changed and stays off",
     has_parts(typed(off, W.o_size{0, ""}, "2"), 0, "Part.Part.Off{Part.Part.Collider{V.V3{0.0, 0.5, 0.0}, Sh.Shape.Box{V.V3{2.0, 1.0, 1.0}}}}")},
   Check{"In Play nothing is switched", has_parts(send(send(sized, W.p_play{}), W.o_switch{"Collider"}), 0, parts(sized, 0))},
   Check{"A thing that is not drawn gets a one-meter box", has_parts(empty, 1, "Part.Part.Collider{V.V3{0.0, 0.0, 0.0}, Sh.Shape.Box{V.V3{1.0, 1.0, 1.0}}}")},
   Check{"A character gets a capsule that stands on its own axis, from the ground to the top of its skeleton", stands(S.parts(S.at(W.scene(hero), 2)))},
   Check{"A character's capsule is the same whatever it is doing when the collider is added", has_parts(walking, 2, parts(hero, 2))},
   Check{"Adding a second collider keeps the one it has", has_parts(send(sized, W.o_add{}), 0, parts(sized, 0))},
   Check{"A typed center and a typed size change those numbers alone",
     has_parts(sized, 0, "Part.Part.Collider{V.V3{0.0, 0.5, 0.0}, Sh.Shape.Box{V.V3{3.0, 1.0, 1.0}}}")},
   Check{"What is not a number, or no size at all, changes nothing",
     (has_parts(typed(sized, W.o_size{0, ""}, "-"), 0, parts(sized, 0)) && has_parts(typed(sized, W.o_size{0, ""}, "-1"), 0, parts(sized, 0)) &&
      has_parts(typed(sized, W.o_center{0, ""}, ""), 0, parts(sized, 0)))},
   Check{"Another shape is fitted around the mesh, and the shape it has keeps its numbers",
     (has_parts(round, 0, "Part.Part.Collider{V.V3{0.0, 0.0, 0.0}, Sh.Shape.Sphere{0.5}}") && has_parts(send(sized, W.o_shape{0}), 0, parts(sized, 0)))},
   Check{"Remove takes the collider off", has_parts(send(sized, W.o_drop{}), 0, "")},
   Check{"In Play nothing is added, changed or removed",
     (has_parts(send(send(start, W.p_play{}), W.o_add{}), 0, "") && has_parts(send(send(sized, W.p_play{}), W.o_drop{}), 0, parts(sized, 0)))},
   Check{"A duplicate carries the collider", has_parts(send(sized, W.h_duplicate{Id.Id{0, 0}}), 3, parts(sized, 0))},
   Check{"Save writes the collider, and it is there when the scene opens again",
     (String.contains(saved, "Save.Parted{\"Box\", [Part.Part.Collider{V.V3{0.0, 0.5, 0.0}, Sh.Shape.Box{V.V3{3.0, 1.0, 1.0}}}]}") &&
      String.eq(Save.parts_text(S.parts(S.at(restored, 0))), parts(sized, 0)))}]
