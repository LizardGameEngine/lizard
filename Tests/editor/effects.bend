# Tests of what follows an event in the editor (Engine/Source/Editor/workspace/effects.bend) and of the editor's
# camera page (Engine/Source/Editor/defaults/view.bend).
#
# Limits now:
# - A test is checked at a few chosen values, not for every value as a law is.
# - The pointer's events are made here by hand; the browser's are tried by driving the page
#   (not part of `bun run check`).

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Editor/viewport/transform-gizmo.bend as G
import ../../Engine/Source/Editor/viewport/gizmo.bend as Gz
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Editor/workspace/effects.bend as E
import ../../Engine/Source/Editor/defaults/view.bend as Info

type Check is Data:
  Check{name: String, ok: Bool}

def two() -> S.Scene:
  S.scene([S.actor("Box", Tr.identity(), S.Hidden{}), S.actor("Lamp", Tr.identity(), S.Hidden{})])

def state_of(u: Web.Update<W.St, W.Ev>) -> W.St:
  match u:
    case Web.update{next, _}:
      next

def opened() -> W.St:
  state_of(Work.start(two(), False{}, A.none(), ["scenes/Test.bend"], [], False{}, "Test", "test", "Test", [], [], [], []))

def after(+ev: W.Ev, +st: W.St) -> W.St:
  state_of(Work.on_event(ev, st))

# Effects
# =======

def name(e: E.Effect) -> String:
  match e:
    case E.FocusControl{id, select}:
      Bool.pick(String, select, "Select ", "Focus ") ++ id
    case E.Redraw{}:
      "Redraw"
    case E.Save{}:
      "Save"
    case E.Rules{}:
      "Rules"
    case E.Mode{step}:
      String.append("Mode", Bool.pick(String, step, "+step", ""))
    case E.Rebuild{}:
      "Rebuild"
    case E.Shader{_}:
      "Shader"
    case E.Edited{_}:
      "Edited"
    case E.Refused{_, _}:
      "Refused"

def names(es: List<&2, E.Effect>) -> String:
  match es:
    case Nil{}:
      ""
    case h <> t:
      String.concat([name(h), " ", names(t)])

# The effects of an event on the opened state, the scene being another value or the same one.
def effects(+ev: W.Ev, same: Bool) -> String:
  names(E.after(after(ev, opened()), opened(), same, True{}))

def finish_rename() -> String:
  +draft = after(W.h_key{"f2"}, opened())
  names(E.after(after(W.h_rename_key{"escape"}, draft), draft, True{}, True{}))

def menu_duplicate() -> String:
  +st = opened()
  +id = S.id(S.at(W.scene(st), 0))
  +menu = after(W.h_menu{0.0, 0.0, 0.0, id}, st)
  names(E.after(after(W.h_duplicate{id}, menu), menu, False{}, True{}))

# The camera
# ==========

def info_of(u: Web.Update<Info.St, Info.Ev>) -> Info.St:
  match u:
    case Web.update{next, _}:
      next

def info(+still: Bool) -> Info.St:
  info_of(Info.start(still, Cam.start()))

def then(+ev: Info.Ev, +st: Info.St) -> Info.St:
  info_of(Info.on_event(ev, st))

def same_cam(+a: Cam.Cam, +b: Cam.Cam) -> Bool:
  F32.is_lt(V.dist(Cam.eye(a), Cam.eye(b)), 0.0001)

# A press and a move of the pointer on the gizmo, as on_input fills them.
def pressed_at(+x: F32, +y: F32, +st: Info.St) -> Info.St:
  then(Info.on_input(Info.pressed{0.0, 0.0}, Web.point{x, y, 1, 0}), st)

def moved_to(+x: F32, +y: F32, +buttons: U32, +st: Info.St) -> Info.St:
  then(Info.on_input(Info.dragged{0.0, 0.0, 0}, Web.point{x, y, buttons, 0}), st)

def lifted_at(+x: F32, +y: F32, +st: Info.St) -> Info.St:
  then(Info.on_input(Info.lifted{0.0, 0.0}, Web.point{x, y, 0, 0}), st)

def middle() -> F32:
  (Gz.size() / 2.0 : F32)

def checks() -> List<&2, Check>:
  [Check{"an event that changes nothing asks nothing of the page",
     String.is_empty(names(E.after(opened(), opened(), True{}, True{})))},
   Check{"F2 selects the name and Escape restores keyboard focus to the tree",
     (String.eq(effects(W.h_key{"f2"}, True{}), "Select " ++ W.rename_field_id() ++ " ") &&
       String.eq(finish_rename(), "Focus " ++ W.hierarchy_tree_id() ++ " "))},
   Check{"Duplicate in the context menu restores keyboard focus to the tree",
     String.eq(menu_duplicate(), "Focus " ++ W.hierarchy_tree_id() ++ " Redraw Rebuild ")},
   Check{"another Transform tool: the scene is drawn again, and nothing else",
     String.eq(effects(W.g_tool{G.TransformTool.Rotate{}}, True{}), "Redraw ")},
   Check{"Play: the Transform handles go (the scene is drawn again) and the session goes to the toolbar's mode, without a tick of its own",
     String.eq(effects(W.p_play{}, True{}), "Redraw Mode ")},
   Check{"an actor's place changed: the selected actor is edited",
     String.eq(names(E.after(opened(), opened(), False{}, True{})), "Edited ")},
   Check{"other rules: Play gets them",
     String.eq(names(E.after(opened(), opened(), True{}, False{})), "Rules ")},
   Check{"a shader the renderer takes: the actor is edited",
     String.eq(names(E.tried(0, "")), "Edited ")},
   Check{"a shader with a problem: the state before comes back",
     String.eq(names(E.tried(0, "It did not link.")), "Refused ")},
   Check{"the camera starts where it was told, at rest",
     (same_cam(Info.cam(info(False{})), Cam.start()) && Bool.not(Info.flying(info(False{}))))},
   Check{"a view shortcut starts a flight", Info.flying(then(Info.shortcut_event("view.x"), info(False{})))},
   Check{"with reduced motion the same shortcut is a cut: the camera is there, and nothing is on its way",
     (Bool.not(Info.flying(then(Info.shortcut_event("view.x"), info(True{}))))
       && same_cam(Info.cam(then(Info.shortcut_event("view.x"), info(True{}))), Gz.snap(Cam.start(), 0)))},
   Check{"a flight ends at the view it was going to, after the gizmo's duration",
     (Bool.not(Info.flying(then(Info.frame_event(1.0), then(Info.shortcut_event("view.x"), info(False{})))))
       && same_cam(Info.cam(then(Info.frame_event(1.0), then(Info.shortcut_event("view.x"), info(False{})))), Gz.snap(Cam.start(), 0)))},
   Check{"half a duration in, the camera is on its way",
     Info.flying(then(Info.frame_event((Gz.duration() / 2000.0 : F32)), then(Info.shortcut_event("view.x"), info(False{}))))},
   Check{"a press that travels less than the slop does not move the camera",
     same_cam(Info.cam(moved_to((middle() + 1.0 : F32), middle(), 1, pressed_at(middle(), middle(), info(False{})))), Cam.start())},
   Check{"a press that travels further orbits it",
     Bool.not(same_cam(Info.cam(moved_to((middle() + 30.0 : F32), middle(), 1, pressed_at(middle(), middle(), info(False{})))), Cam.start()))},
   Check{"the pointer moving with no button down does not orbit, even after a press that was never let go",
     same_cam(Info.cam(moved_to((middle() + 30.0 : F32), middle(), 0, pressed_at(middle(), middle(), info(False{})))), Cam.start())},
   Check{"a click in the middle of the gizmo, on no handle, goes nowhere",
     Bool.not(Info.flying(lifted_at(1.0, 1.0, pressed_at(1.0, 1.0, info(False{})))))},
   Check{"a drag on the scene orbits the camera; the wheel moves it",
     (Bool.not(same_cam(Info.cam(then(Info.turn_event(40.0, 0.0, False{}, 600.0), info(False{}))), Cam.start()))
       && Bool.not(same_cam(Info.cam(then(Info.zoom_event(200.0), info(False{}))), Cam.start())))}]
