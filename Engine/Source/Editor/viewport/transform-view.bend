# The selected object's Transform handles on screen, and its Collider's outline under them, as a page written in Bend (Bend-UI's
# Web.bend): an SVG over the scene, drawn from transform-gizmo.bend's paths. The page keeps what
# it draws from (the selected actor, the tool, the camera and the scene's size, handed over
# before each picture) and the drag that owns the pointer.
#
#   start()                           nothing selected
#   seen(state, target, tool, solid, cam, w, h)   what the next picture is drawn from: `solid` is the
#                                     Collider to outline (collider-outline.bend), or none
#   press_event(x, y)                 the pointer went down on the scene at (x, y)
#   holding(state)                    a handle took that press
#   moved(state, x, y)                the pointer moved to (x, y) while a handle is held: the
#                                     event the workspace gets (the actor's new Transform)
#   release_event()                   the pointer was let go
#
# Limits now:
# - The overlay never takes the pointer: the scene hands each press over (Engine/Source/Runtime/Platform/Web/input.js).
# - Handles respond directly to input and never start an animation.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../Runtime/Core/transform.bend as Tr
import ../../Runtime/Engine/Scene/camera.bend as Cam
import ../workspace/state.bend as W
import ./transform-gizmo.bend as G
import ./collider-outline.bend as Co
import ../../Runtime/Physics/bodies.bend as B

type St is Data:
  Seen{target: Maybe<&2, W.GizmoTarget>, tool: G.TransformTool, cam: Cam.Cam, w: F32, h: F32, drag: Maybe<&2, G.Drag>, outline: String}

type Ev is Data:
  press{x: F32, y: F32}
  release{}

def start() -> Web.Update<St, Ev>:
  Web.update{Seen{None{}, G.TransformTool.Move{}, Cam.start(), 0.0, 0.0, None{}, ""}, Web.none{}}

def seen(+st: St, +target: Maybe<&2, W.GizmoTarget>, +tool: G.TransformTool, +solid: Maybe<&2, B.Body>, +cam: Cam.Cam, +w: F32, +h: F32) -> St:
  Seen{_, _, _, _, _, drag, _} = st
  Seen{target, tool, cam, w, h, drag, Co.path(solid, cam, w, h)}

def press_event(+x: F32, +y: F32) -> Ev: press{x, y}
def release_event() -> Ev: release{}

def View.is_some(d: Maybe<&2, G.Drag>) -> Bool:
  match d:
    case Some{_}:
      True{}
    case None{}:
      False{}

def holding(+st: St) -> Bool:
  Seen{_, _, _, _, _, drag, _} = st
  View.is_some(drag)

# The handle under a press, if the selected actor has one there.
def View.grabbed(target: Maybe<&2, W.GizmoTarget>, +tool: G.TransformTool, +cam: Cam.Cam, +w: F32, +h: F32, +x: F32, +y: F32) -> Maybe<&2, G.Drag>:
  match target:
    case Some{W.GizmoTarget{_, _, +place}}:
      G.grab(G.drawing(tool, place, cam, w, h), tool, place, x, y)
    case None{}:
      None{}

def View.target_event(target: Maybe<&2, W.GizmoTarget>, +tool: G.TransformTool, +place: Tr.Transform) -> Maybe<&2, W.Ev>:
  match target:
    case Some{W.GizmoTarget{index, name, _}}:
      Some{W.g_place{index, name, tool, place}}
    case None{}:
      None{}

def View.moved(drag: Maybe<&2, G.Drag>, +target: Maybe<&2, W.GizmoTarget>, +tool: G.TransformTool, +x: F32, +y: F32) -> Maybe<&2, W.Ev>:
  match drag:
    case Some{d}:
      View.target_event(target, tool, G.moved(d, x, y))
    case None{}:
      None{}

def moved(+st: St, +x: F32, +y: F32) -> Maybe<&2, W.Ev>:
  Seen{target, tool, _, _, _, drag, _} = st
  View.moved(drag, target, tool, x, y)

def View.held(+st: St, +x: F32, +y: F32) -> St:
  Seen{+target, +tool, +cam, +w, +h, _, o} = st
  Seen{target, tool, cam, w, h, View.grabbed(target, tool, cam, w, h, x, y), o}

def View.let_go(+st: St) -> St:
  Seen{target, tool, cam, w, h, _, o} = st
  Seen{target, tool, cam, w, h, None{}, o}

def step(+ev: Ev, +st: St) -> St:
  match ev:
    case press{x, y}:
      View.held(st, x, y)
    case release{}:
      View.let_go(st)

def on_event(+ev: Ev, +st: St) -> Web.Update<St, Ev>:
  Web.update{step(ev, st), Web.none{}}

# The picture
# ===========

def num(+x: F32) -> String:
  F32.show(x)

def points(ps: List<&2, G.Point>) -> String:
  match ps:
    case Nil{}:
      ""
    case Con{G.Point{x, y}, t}:
      String.concat([num(x), ",", num(y), " ", points(t)])

def View.has_points(ps: List<&2, G.Point>) -> Bool:
  match ps:
    case Nil{}:
      False{}
    case Con{_, _}:
      True{}

# The axis a drag holds, or transform-gizmo.bend's none().
def View.active(drag: Maybe<&2, G.Drag>) -> U32:
  match drag:
    case Some{d}:
      G.grabbed_axis(d)
    case None{}:
      G.none()

# The held axis is drawn in the active tone, the others in their own.
def View.tone(held: Bool, +tone: String) -> String:
  match held:
    case True{}:
      G.active_tone()
    case False{}:
      tone

def line(+class: String, +ps: String, +tone: String, +width: F32) -> Web.HTML<Ev>:
  Web.node{"polyline", [Web.attr{"class", class}, Web.attr{"points", ps}, Web.attr{"stroke", tone}, Web.attr{"stroke-width", num(width)}], []}

# A path is drawn twice: a wider line in the outline tone, and the axis's line over it.
def View.path(shown: Bool, +ps: String, +tone: String) -> List<&2, Web.HTML<Ev>>:
  match shown:
    case True{}:
      [line("transform-gizmo__line", ps, G.outline_tone(), G.outline()), line("transform-gizmo__line", ps, tone, G.stroke())]
    case False{}:
      Nil{}

def View.tip(shown: Bool, +ps: String, +tone: String) -> List<&2, Web.HTML<Ev>>:
  match shown:
    case True{}:
      [Web.node{"polygon", [Web.attr{"points", ps}, Web.attr{"fill", tone}], []}]
    case False{}:
      Nil{}

def View.guide(+g: G.Guide, +active: U32) -> List<&2, Web.HTML<Ev>>:
  G.Guide{axis, tone, +path, +tip} = g
  +color = View.tone(U32.is_eq(axis, active), tone)
  List.append(&2, Web.HTML<Ev>, View.path(View.has_points(path), points(path), color), View.tip(View.has_points(tip), points(tip), color))

def View.guides(gs: List<&2, G.Guide>, +active: U32) -> List<&2, Web.HTML<Ev>>:
  match gs:
    case Nil{}:
      Nil{}
    case Con{+g, t}:
      List.append(&2, Web.HTML<Ev>, View.guide(g, active), View.guides(t, active))

def View.drawn(d: G.Drawing, +active: U32) -> List<&2, Web.HTML<Ev>>:
  G.Drawing{_, _, guides} = d
  View.guides(guides, active)

def View.handles(target: Maybe<&2, W.GizmoTarget>, +tool: G.TransformTool, +cam: Cam.Cam, +w: F32, +h: F32, +active: U32) -> List<&2, Web.HTML<Ev>>:
  match target:
    case Some{W.GizmoTarget{_, _, +place}}:
      View.drawn(G.drawing(tool, place, cam, w, h), active)
    case None{}:
      Nil{}

def View.outlined(+d: String, +tone: String, +width: F32) -> Web.HTML<Ev>:
  Web.node{"path", [Web.attr{"class", "transform-gizmo__line"}, Web.attr{"d", d}, Web.attr{"stroke", tone}, Web.attr{"stroke-width", num(width)}], []}

# The Collider's outline, drawn as the handles' lines are: a wider one under its own tone.
def View.outline(+d: String) -> List<&2, Web.HTML<Ev>>:
  Bool.pick(List<&2, Web.HTML<Ev>>, String.is_empty(d), [], [View.outlined(d, G.outline_tone(), G.outline()), View.outlined(d, Co.tone(), G.stroke())])

# The overlay, as the child of the editor's <div id="transform-gizmo">: an SVG the size of the
# scene, in the scene's pixels.
def render(+st: St) -> Web.HTML<Ev>:
  Seen{target, tool, cam, w, h, drag, outline} = st
  Web.node{"div", [], [
    Web.node{"svg", [Web.attr{"class", "transform-gizmo__picture"}, Web.attr{"viewBox", String.concat(["0 0 ", num(F32.max(w, 1.0)), " ", num(F32.max(h, 1.0))])}],
      List.append(&2, Web.HTML<Ev>, View.outline(outline), View.handles(target, tool, cam, w, h, View.active(drag)))}]}
