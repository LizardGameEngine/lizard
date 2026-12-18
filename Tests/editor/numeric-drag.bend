# Regression checks for numeric Inspector drag increments and the rotation baseline.
#
# Limits now:
# - Pointer capture, focus, and editing the rendered inputs are checked in a browser.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Editor/scene/panels.bend as O
import ../../Engine/Source/Editor/workspace/number.bend as Num
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S

type Check is Data:
  Check{name: String, ok: Bool}

def close(read: Maybe<&2, F32>, +expected: F32) -> Bool:
  match read:
    case None{}:
      False{}
    case Some{x}:
      F32.is_lt(F32.abs((x - expected : F32)), 0.0001)

def state_of(up: Web.Update<W.St, W.Ev>) -> W.St:
  Web.update{st, _} = up
  st

def started() -> W.St:
  +q = Q.from_degrees(V.Vector{10.0, 20.0, 30.0})
  +scene = S.scene([S.actor("Rotating object", Tr.with_rotation(Tr.identity(), q), S.Hidden{})])
  state_of(Work.start(scene, False{}, A.none(), [], [], False{}, "Test", "test", "Test", [], [], [], []))

def checks() -> List<&2, Check>:
  +start = started()
  +near = state_of(Work.inspector_drag_event(W.d_typed{O.Rot{0}, "95"}, start, start))
  +far = state_of(Work.inspector_drag_event(W.d_typed{O.Rot{0}, "100"}, near, start))
  +point : V.Vector = V.Vector{0.0, 1.0, 0.0}
  +actual = Q.rotate(Tr.rotation(S.place(S.at(W.scene(far), 0))), point)
  +expected = Q.rotate(Tr.rotation(S.place(O.edit_actor(S.at(W.scene(start), 0), O.Rot{0}, 100.0))), point)
  [Check{"A click can move within the slop without becoming a numeric drag",
     (Bool.not(Num.dragging(20.0, 27.0)) && Num.dragging(20.0, 28.0) && Num.dragging(20.0, 12.0))},
   Check{"Signed steps use the original full-precision value and moving back restores it",
     (close(F32.read(Num.dragged("1.125", "0.25", False{}, 50.0, 66.0, "", "")), 1.625) &&
      close(F32.read(Num.dragged("1.125", "0.25", False{}, 50.0, 34.0, "", "")), 0.625) &&
      close(F32.read(Num.dragged("1.125", "0.25", False{}, 50.0, 50.0, "", "")), 1.125))},
   Check{"Whole numbers remain exact at the upper end of U32 and clamp at both ends",
     (String.eq(Num.dragged("4294967293", "1", True{}, 0.0, 8.0, "", ""), "4294967294") &&
      String.eq(Num.dragged("4294967293", "1", True{}, 0.0, 32.0, "", ""), "4294967295") &&
      String.eq(Num.dragged("1", "1", True{}, 32.0, 0.0, "", ""), "0"))},
   Check{"A bounded decimal clamps and an any-step field uses the material increment",
     (close(F32.read(Num.dragged("0.99", "0.01", False{}, 0.0, 64.0, "0", "1")), 1.0) &&
      close(F32.read(Num.dragged("0.01", "0.01", False{}, 64.0, 0.0, "0", "1")), 0.0) &&
      close(F32.read(Num.dragged("0.25", "any", False{}, 0.0, 8.0, "", "")), 0.26))},
   Check{"Dragging rotation past 90 degrees continues from the angles at the press",
     F32.is_lt(V.dist(actual, expected), 0.0001)}]
