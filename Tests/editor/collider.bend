# Tests of the Inspector's Collider (Engine/Source/Editor/inspector/collider.bend): adding it, its shape and its
# numbers, and what Save writes.
#
# Limits now:
# - The section's look and opening the saved file again are checked by hand, in the editor.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Content/Mannequin/scene.bend as Mannequin
import ../../Engine/Source/Runtime/Renderer/primitives.bend as Prim
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Physics/bodies.bend as Bo
import ../../Projects/prefabs.bend as Pre
import ../../Engine/Source/Runtime/Engine/Components/collider.bend as Col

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

def components(+st: W.St, +i: U32) -> String:
  Save.components_text(S.components(S.at(W.scene(st), i)))

def has_components(+st: W.St, +i: U32, +want: String) -> Bool:
  String.eq(components(st, i), want)

# A 1 m cube scaled twice as tall, an actor not drawn, and the standard character.
def source() -> S.Scene:
  S.scene([S.actor("Box", Tr.with_scale(Tr.identity(), V.Vector{1.0, 2.0, 1.0}), Pre.look(Pre.Prefab.Mesh{Prim.Primitive.Cube{}})),
    S.actor("Empty", Tr.identity(), S.Hidden{}),
    S.actor("Hero", Tr.identity(), Pre.look(Pre.Prefab.Character{}))])

# A capsule with its feet on the ground, about as tall as a person and narrower than tall.
def stands(ps: List<&2, Comp.Component>) -> Bool:
  match ps:
    case Con{Comp.Component.Collider{Col.Collider{+c, Sh.Shape.Capsule{+r, +h}}}, Nil{}}:
      (F32.is_eq(V.x(c), 0.0) && F32.is_eq(V.z(c), 0.0) && F32.is_lt(F32.abs(((V.y(c) * 2.0 : F32) - h : F32)), 0.001)
        && F32.is_gt(h, 1.4) && F32.is_lt(h, 2.0) && F32.is_gt(r, 0.15) && F32.is_lt(r, 0.35))
    case _:
      False{}

# The character component of the way through its walk.
def striding() -> S.Actor:
  +t = S.at(source(), 2)
  S.with_look(t, S.Rigged{Fig.advance(Fig.set_param(Mannequin.figure(), "speed", 1.3), 0.3, False{})})

def checks() -> List<&2, Check>:
  +start = opened(source())
  +boxed = send(start, W.o_add{})
  +empty = send(send(start, W.an_actor{1}), W.o_add{})
  +hero = send(send(start, W.an_actor{2}), W.o_add{})
  +walking = send(send(opened(S.put(source(), 2, striding())), W.an_actor{2}), W.o_add{})
  +moved = typed(boxed, W.o_center{1, ""}, "0.5")
  +sized = typed(moved, W.o_size{0, ""}, "3")
  +off = send(sized, W.o_switch{"Collider"})
  +round = send(sized, W.o_shape{1})
  +saved = Work.save_text(sized, source(), W.scene(sized))
  +restored = Save.components(source(), Save.components_changed(source(), W.scene(sized)))
  [Check{"Add Component puts a box around the mesh, in the actor's own meters, and marks the scene not saved",
     (has_components(boxed, 0, "Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}}}") && W.dirty(boxed) && has_components(boxed, 1, ""))},
   Check{"The switch makes the actor not solid and keeps its collider, and gives it back",
     (has_components(off, 0, "Comp.Component.Off{" ++ components(sized, 0) ++ "}") && W.dirty(off) && Nat.is_eq(List.length(&2, Bo.Body, Bo.bodies(W.scene(off))), 0n) &&
      Nat.is_eq(List.length(&2, Bo.Body, Bo.bodies(W.scene(sized))), 1n) && has_components(send(off, W.o_switch{"Collider"}), 0, components(sized, 0)))},
   Check{"A collider that is off is changed and stays off",
     has_components(typed(off, W.o_size{0, ""}, "2"), 0, "Comp.Component.Off{Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.5, 0.0}, Sh.Shape.Box{V.Vector{2.0, 1.0, 1.0}}}}}")},
   Check{"In Play nothing is switched", has_components(send(send(sized, W.p_play{}), W.o_switch{"Collider"}), 0, components(sized, 0))},
   Check{"An actor that is not drawn gets a one-meter box", has_components(empty, 1, "Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}}}")},
   Check{"A character gets a capsule that stands on its own axis, from the ground to the top of its skeleton", stands(S.components(S.at(W.scene(hero), 2)))},
   Check{"A character's capsule is the same whatever it is doing when the collider is added", has_components(walking, 2, components(hero, 2))},
   Check{"Adding a second collider keeps the one it has", has_components(send(sized, W.o_add{}), 0, components(sized, 0))},
   Check{"A typed center and a typed size change those numbers alone",
     has_components(sized, 0, "Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.5, 0.0}, Sh.Shape.Box{V.Vector{3.0, 1.0, 1.0}}}}")},
   Check{"What is not a number, or no size at all, changes nothing",
     (has_components(typed(sized, W.o_size{0, ""}, "-"), 0, components(sized, 0)) && has_components(typed(sized, W.o_size{0, ""}, "-1"), 0, components(sized, 0)) &&
      has_components(typed(sized, W.o_center{0, ""}, ""), 0, components(sized, 0)))},
   Check{"Another shape is fitted around the mesh, and the shape it has keeps its numbers",
     (has_components(round, 0, "Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Sphere{0.5}}}") && has_components(send(sized, W.o_shape{0}), 0, components(sized, 0)))},
   Check{"Remove takes the collider off", has_components(send(sized, W.o_drop{}), 0, "")},
   Check{"In Play nothing is added, changed or removed",
     (has_components(send(send(start, W.p_play{}), W.o_add{}), 0, "") && has_components(send(send(sized, W.p_play{}), W.o_drop{}), 0, components(sized, 0)))},
   Check{"A duplicate carries the collider", has_components(send(sized, W.h_duplicate{Id.Id{0, 0}}), 3, components(sized, 0))},
   Check{"Save writes the collider, and it is there when the scene opens again",
     (String.contains(saved, "Save.Parted{\"Box\", [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.5, 0.0}, Sh.Shape.Box{V.Vector{3.0, 1.0, 1.0}}}}]}") &&
      String.eq(Save.components_text(S.components(S.at(restored, 0))), components(sized, 0)))}]
