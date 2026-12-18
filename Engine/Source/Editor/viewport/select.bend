# Selecting by clicking the viewport: a click (Engine/Source/Runtime/Input/pointer.bend) on an actor selects it,
# as a click does in Unity's Scene view, Unreal's viewport and Godot's (Node3DEditorViewport's
# _select_ray: the nearest actor under the mouse). The scene's list and the Details then show
# it. What is under the mouse is Engine/Source/Runtime/Engine/Scene/pick.bend's.
#
# Limits now:
# - A click on nothing keeps the selection (Unity and Godot clear it): the editor has no "nothing
#   selected" yet.
# - Only the nearest actor: a second click on the same place does not reach the one behind it
#   (Blender cycles through them).

import Base
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/camera.bend as Cam
import ../../Runtime/Engine/Scene/pick.bend as Pick
import ../../Runtime/Input/pointer.bend as Ptr
import ../../Runtime/Engine/Scene/id.bend as Id

def Sel.of(+hit: Pick.Hit, +now: U32) -> U32:
  match hit:
    case Pick.Hit.At{i, _}:
      i
    case Pick.Hit.Nothing{}:
      now

def Sel.if_click(c: Bool, +s: S.Scene, +cam: Cam.Cam, +px: F32, +py: F32, +w: F32, +h: F32, +now: U32, +excluded: List<&2, Id.Id>) -> U32:
  match c:
    case True{}:
      Sel.of(Pick.at_except(s, cam, px, py, w, h, excluded), now)
    case False{}:
      now

# The actor selected after the main button was pressed at (x0, y0) and let go at (px, py).
def picked(+s: S.Scene, +cam: Cam.Cam, +x0: F32, +y0: F32, +px: F32, +py: F32, +w: F32, +h: F32, +now: U32, +excluded: List<&2, Id.Id>) -> U32:
  Sel.if_click(Ptr.is_click(x0, y0, px, py), s, cam, px, py, w, h, now, excluded)
