# Tests of the selected Collider's outline (Engine/Source/Editor/viewport/collider-outline.bend).
#
# Limits now:
# - Its look over the scene is checked by hand, in the editor.

import Base
import ../../Engine/Source/Editor/viewport/collider-outline.bend as O
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Physics/bodies.bend as B
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Components/collider.bend as Col

type Check is Data:
  Check{name: String, ok: Bool}

def body(+shape: Sh.Shape) -> Maybe<&2, B.Body>:
  +t = S.with_components(S.actor("a", Tr.at(V.Vector{1.0, 0.0, 0.0}), S.Hidden{}), [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.5, 0.0}, shape}}])
  B.of_actor(S.scene([t]), t)

def seen(+shape: Sh.Shape) -> String:
  O.path(body(shape), Cam.start(), 800.0, 600.0)

def count_lines(b: Maybe<&2, B.Body>) -> Nat:
  match b:
    case Some{B.Body{_, _, _, s}}:
      List.length(&2, O.Line, O.lines(s))
    case None{}:
      0n

def checks() -> List<&2, Check>:
  [Check{"a box is its 12 edges", Nat.is_eq(count_lines(body(Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}})), 12n)},
   Check{"a box, a sphere and a capsule in front of the camera are drawn",
     (String.starts_with(seen(Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}), "M") && String.starts_with(seen(Sh.Shape.Sphere{0.5}), "M") && String.starts_with(seen(Sh.Shape.Capsule{0.25, 1.7}), "M"))},
   Check{"no Collider, nothing drawn", String.is_empty(O.path(None{}, Cam.start(), 800.0, 600.0))},
   Check{"what is behind the camera is not drawn",
     String.is_empty(O.path(body(Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}), Cam.Cam{V.Vector{0.0, 0.0, 100.0}, 3.1415927, 0.0, 10.0}, 800.0, 600.0))}]
