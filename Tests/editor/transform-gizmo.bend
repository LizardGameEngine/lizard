# Transform gizmo math and picking on a fixed perspective view.
# Limits now:
# - DOM input, pointer capture and drawing are checked in the browser.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Editor/viewport/transform-gizmo.bend as G

type Check is Data:
  Check{name: String, ok: Bool}

def near(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.0001)

def same(+a: V.Vector, +b: V.Vector) -> Bool:
  (near(V.x(a), V.x(b)) && near(V.y(a), V.y(b)) && near(V.z(a), V.z(b)))

def place() -> Tr.Transform:
  Tr.Transform{V.Vector{1.0, 2.0, 3.0}, Q.identity(), V.Vector{2.0, 3.0, 4.0}}

def did_move(+axis: U32) -> Bool:
  +new = G.apply(G.TransformTool.Move{}, axis, place(), 2.0)
  (same(Tr.position(new), V.add(Tr.position(place()), V.scale(G.axis_vector(axis), 2.0))) &&
   same(Tr.scale(new), Tr.scale(place())))

def did_scale(+axis: U32) -> Bool:
  +new = G.apply(G.TransformTool.Scale{}, axis, place(), 2.0)
  (same(Tr.scale(new), V.add(Tr.scale(place()), V.scale(G.axis_vector(axis), 2.0))) &&
   same(Tr.position(new), Tr.position(place())))

def did_rotate(+axis: U32) -> Bool:
  +next = {((axis + 1 : U32) % 3 : U32) : U32}
  +last = {((axis + 2 : U32) % 3 : U32) : U32}
  +new = G.apply(G.TransformTool.Rotate{}, axis, place(), (F32.pi() / 2.0 : F32))
  (same(Q.rotate(Tr.rotation(new), G.axis_vector(next)), G.axis_vector(last)) &&
   same(Tr.position(new), Tr.position(place())) && same(Tr.scale(new), Tr.scale(place())))

def draw_move(+p: Tr.Transform) -> G.Drawing:
  G.drawing(G.TransformTool.Move{}, p, Cam.start(), 800.0, 600.0)

def grabbed(drag: Maybe<&2, G.Drag>, +axis: U32) -> Bool:
  match drag:
    case Some{x}:
      U32.is_eq(G.grabbed_axis(x), axis)
    case None{}:
      False{}

def at_end(+d: G.Drawing, +axis: U32, end: G.Point) -> Bool:
  G.Point{x, y} = end
  grabbed(G.grab(d, G.TransformTool.Move{}, Tr.identity(), x, y), axis)

def at_tips(guides: List<&2, G.Guide>, +d: G.Drawing) -> Bool:
  match guides:
    case Con{G.Guide{axis, _, _ <> end <> Nil{}, _}, rest}:
      (at_end(d, axis, end) && at_tips(rest, d))
    case Nil{}:
      True{}
    case _:
      False{}

def handles_hit(+d: G.Drawing) -> Bool:
  G.Drawing{_, _, gs} = d
  (Nat.is_eq(List.length(&2, G.Guide, gs), 3n) && at_tips(gs, d))

def missed(drag: Maybe<&2, G.Drag>) -> Bool:
  match drag:
    case None{}:
      True{}
    case Some{_}:
      False{}

def checks() -> List<&2, Check>:
  [Check{"Move changes only the chosen position axis", (did_move(0) && did_move(1) && did_move(2))},
   Check{"Scale changes only the chosen scale axis", (did_scale(0) && did_scale(1) && did_scale(2))},
   Check{"Rotate turns around each world axis and keeps position and scale", (did_rotate(0) && did_rotate(1) && did_rotate(2))},
   Check{"a rotated object's local X is used for its scale handle", same(
     G.direction(G.TransformTool.Scale{}, 0, G.apply(G.TransformTool.Rotate{}, 2, place(), (F32.pi() / 2.0 : F32))),
     V.Vector{0.0, 1.0, 0.0})},
   Check{"the three projected Move tips can each be picked", handles_hit(draw_move(Tr.identity()))},
   Check{"the object pivot stays available for scene selection", missed(G.grab(draw_move(Tr.identity()), G.TransformTool.Move{}, Tr.identity(), 400.0, 300.0))},
   Check{"a point away from the handles does not claim a drag", missed(G.grab(draw_move(Tr.identity()), G.TransformTool.Move{}, Tr.identity(), 0.0, 0.0))}]
