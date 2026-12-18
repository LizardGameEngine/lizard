# Editor Defaults on screen, as a page written in Bend (Bend-UI's Web.bend and UI.bend): the axis
# gizmo and the info button under it. The page keeps the editor's camera, because the gizmo is
# what shows it and moves it: a click on a handle, a drag on the gizmo, a drag or the wheel on the
# scene, and a view shortcut all arrive here as events, and what is drawn asks cam().
#
# It creates no value of the scene: every text and tone comes from defaults.bend, which hands on
# Engine/Source/Runtime/Engine/Scene/world.bend, Engine/Source/Editor/viewport/gizmo.bend and ACCESSIBILITY.bend. The gizmo moves only
# the camera, the way we look; it never changes the World.
#
#   start(still, cam)        the page; `still` is the system asking for reduced motion, `cam`
#                            where the camera starts
#   render(state)            the gizmo (an SVG) and the dropdown, as children of the editor's
#                            <aside id="editor-defaults">
#   on_event(event, state)   a press, a drag, a click, a frame of the way to another view
#   on_input(msg, got)       where the pointer is
#   cam(state)               the editor's camera
#   flying(state)            the camera is on its way to another view: it wants frame_event(dt)
#
# The way to another view takes gizmo.bend's duration and is a cut when motion is reduced
# (defaults.bend's reduce_motion: ACCESSIBILITY.bend or the system).
#
# Limits now:
# - Reduce motion only shows the state (a segmented Off / On nobody can press): the setting is
#   written in ACCESSIBILITY.bend, and the interface can't change it yet.
# - The ring around the handle under the pointer and the gizmo's ground are the stylesheet's
#   (:hover in Engine/Source/Editor/editor.css): Web.bend has no event for the pointer entering or leaving.
# - A pointer the browser takes away during a drag (pointercancel) is noticed at its next move.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../node_modules/bend-ui/UI.bend as Ui
import ../../Runtime/Core/vector.bend as V
import ../../Runtime/Engine/Scene/world.bend as W
import ../../Runtime/Engine/Scene/camera.bend as Cam
import ../viewport/gizmo.bend as G
import ../viewport/keys.bend as Keys
import ./defaults.bend as D

# The pointer on the gizmo: whether it is down, where it last was, and whether it has travelled
# far enough to be a drag.
type Held is Data:
  Held{down: Bool, x: F32, y: F32, moved: Bool}

# The way to another view: `t` goes from 0 to 1.
type Flight is Data:
  Flight{on: Bool, from: Cam.Cam, to: Cam.Cam, t: F32}

type St is Data:
  Info{still: Bool, cam: Cam.Cam, press: Held, flight: Flight}

type Ev is Data:
  motion_is{still: Bool}                               # the system's reduced motion changed
  pressed{x: F32, y: F32}                              # the pointer went down on the gizmo
  dragged{x: F32, y: F32, buttons: U32}                # it moved over the gizmo
  lifted{x: F32, y: F32}                               # it was let go
  turned{dx: F32, dy: F32, pan: Bool, height: F32}     # a drag on the scene
  zoomed{wheel: F32}                                   # the wheel on the scene
  look{id: U32}                                        # a view shortcut: as a click on handle id
  home{}                                               # back to the view the editor starts with
  frame{dt: F32}                                       # a frame went by, dt seconds long

def up() -> Held:
  Held{False{}, 0.0, 0.0, False{}}

def landed(+cam: Cam.Cam) -> Flight:
  Flight{False{}, cam, cam, 1.0}

def start(+still: Bool, +cam: Cam.Cam) -> Web.Update<St, Ev>:
  Web.update{Info{still, cam, up(), landed(cam)}, Web.none{}}

def cam(+st: St) -> Cam.Cam:
  Info{_, c, _, _} = st
  c

def flying(+st: St) -> Bool:
  Info{_, _, _, Flight{on, _, _, _}} = st
  on

def motion_event(+still: Bool) -> Ev: motion_is{still}
def turn_event(+dx: F32, +dy: F32, +pan: Bool, +height: F32) -> Ev: turned{dx, dy, pan, height}
def zoom_event(+wheel: F32) -> Ev: zoomed{wheel}
# A view shortcut (Engine/Source/Editor/viewport/keys.bend's actions): home, or the handle it looks from.
def Info.shortcut(is_home: Bool, +id: U32) -> Ev:
  match is_home:
    case True{}:
      home{}
    case False{}:
      look{id}

def shortcut_event(+action: String) -> Ev:
  Info.shortcut(Keys.is_home(action), Keys.view_handle(action))
def frame_event(+dt: F32) -> Ev: frame{dt}

# The camera
# ==========

# To another view: a cut when motion is reduced, a flight otherwise.
def Info.go(cut: Bool, +still: Bool, +cam: Cam.Cam, +to: Cam.Cam) -> St:
  match cut:
    case True{}:
      Info{still, D.gizmo_between(cam, to, 1.0), up(), landed(to)}
    case False{}:
      Info{still, cam, up(), Flight{True{}, cam, to, 0.0}}

def Info.fly(+st: St, +to: Cam.Cam) -> St:
  Info{still, c, _, _} = st
  Info.go(D.reduce_motion(still), still, c, to)

def Info.let_go(+st: St) -> St:
  Info{still, c, _, f} = st
  Info{still, c, up(), f}

# A handle, or nothing, was under the pointer when it was let go without a drag.
def Info.clicked(hit: Bool, +st: St, +id: U32) -> St:
  match hit:
    case True{}:
      Info.fly(st, D.gizmo_snap(cam(st), id))
    case False{}:
      Info.let_go(st)

def Info.lifted(click: Bool, +st: St, +x: F32, +y: F32) -> St:
  match click:
    case True{}:
      +id = D.gizmo_hit(cam(st), x, y)
      Info.clicked(Bool.not(U32.is_eq(id, D.gizmo_none())), st, id)
    case False{}:
      Info.let_go(st)

# The pointer moved while down: a drag once it has travelled gizmo.bend's slop, and then the
# camera orbits and any flight ends.
def Info.orbited(far: Bool, +st: St, +x: F32, +y: F32, +dx: F32, +dy: F32) -> St:
  match far:
    case True{}:
      Info{still, c, _, _} = st
      +next = Cam.orbit(c, dx, dy)
      Info{still, next, Held{True{}, x, y, True{}}, landed(next)}
    case False{}:
      st

def Info.dragged(held: Bool, +st: St, +x: F32, +y: F32) -> St:
  match held:
    case True{}:
      Info{_, _, Held{_, px, py, moved}, _} = st
      +dx = (x - px : F32)
      +dy = (y - py : F32)
      Info.orbited((moved || F32.is_ge(F32.hypot(dx, dy), G.slop())), st, x, y, dx, dy)
    case False{}:
      Info.let_go(st)

def Info.down(+st: St) -> Bool:
  Info{_, _, Held{d, _, _, _}, _} = st
  d

def Info.is_click(+st: St) -> Bool:
  Info{_, _, Held{d, _, _, moved}, _} = st
  (d && Bool.not(moved))

# One frame of a flight: `dt` seconds of gizmo.bend's duration (milliseconds).
def Info.flown(on: Bool, +st: St, +dt: F32) -> St:
  match on:
    case True{}:
      Info{still, _, p, Flight{_, from, to, t}} = st
      +next = F32.min((t + dt * 1000.0 / D.gizmo_duration() : F32), 1.0)
      Info{still, D.gizmo_between(from, to, next), p, Flight{F32.is_lt(next, 1.0), from, to, next}}
    case False{}:
      st

def Info.with_cam(+st: St, +c: Cam.Cam) -> St:
  Info{still, _, p, f} = st
  Info{still, c, p, f}

def Info.with_still(+st: St, +still: Bool) -> St:
  Info{_, c, p, f} = st
  Info{still, c, p, f}

def Info.pressed(+st: St, +x: F32, +y: F32) -> St:
  Info{still, c, _, f} = st
  Info{still, c, Held{True{}, x, y, False{}}, f}

def step(+ev: Ev, +st: St) -> St:
  match ev:
    case motion_is{b}:
      Info.with_still(st, b)
    case pressed{x, y}:
      Info.pressed(st, x, y)
    case dragged{x, y, buttons}:
      Info.dragged((Info.down(st) && Bool.not(U32.is_eq(buttons, 0))), st, x, y)
    case lifted{x, y}:
      Info.lifted(Info.is_click(st), st, x, y)
    case turned{dx, dy, pan, height}:
      Info.with_cam(st, Cam.drag(cam(st), dx, dy, pan, height))
    case zoomed{wheel}:
      Info.with_cam(st, Cam.zoom(cam(st), wheel))
    case look{id}:
      Info.fly(st, D.gizmo_snap(cam(st), id))
    case home{}:
      Info.fly(st, D.gizmo_home())
    case frame{dt}:
      Info.flown(flying(st), st, dt)

def on_event(+ev: Ev, +st: St) -> Web.Update<St, Ev>:
  Web.update{step(ev, st), Web.none{}}

def on_input(+msg: Ev, +got: Web.Input) -> Ev:
  match msg got:
    case pressed{_, _} Web.point{x, y, _, _}:
      pressed{x, y}
    case dragged{_, _, _} Web.point{x, y, buttons, _}:
      dragged{x, y, buttons}
    case lifted{_, _} Web.point{x, y, _, _}:
      lifted{x, y}
    case m _:
      m

# The gizmo
# =========

def num(+x: F32) -> String:
  F32.show(x)

def circle(+class: String, +x: F32, +y: F32, +r: F32, +more: List<&2, Web.Attr<Ev>>) -> Web.HTML<Ev>:
  Web.node{"circle", Web.attr{"class", class} <> Web.attr{"cx", num(x)} <> Web.attr{"cy", num(y)} <> Web.attr{"r", num(r)} <> more, []}

# The + side: a line from the middle, a filled handle and its letter. The - side: a faint
# handle with an outline.
def side(positive: Bool, +x: F32, +y: F32, +tone: String, +label: String) -> List<&2, Web.HTML<Ev>>:
  match positive:
    case True{}:
      +c = (D.gizmo_size() / 2.0 : F32)
      [Web.node{"line", [Web.attr{"class", "editor-defaults__spoke"}, Web.attr{"x1", num(c)}, Web.attr{"y1", num(c)}, Web.attr{"x2", num(x)}, Web.attr{"y2", num(y)},
         Web.attr{"stroke", tone}, Web.attr{"stroke-width", num(G.spoke())}], []},
       circle("editor-defaults__knob", x, y, D.gizmo_radius(), [Web.attr{"fill", tone}]),
       Web.node{"text", [Web.attr{"class", "editor-defaults__letter"}, Web.attr{"x", num(x)}, Web.attr{"y", num((y + G.letter_drop() : F32))}], [Web.text{label}]}]
    case False{}:
      [circle("editor-defaults__knob", x, y, D.gizmo_radius(), [Web.attr{"fill", tone}, Web.attr{"fill-opacity", num(G.faint())}]),
       circle("editor-defaults__edge", x, y, G.inner(), [Web.attr{"stroke", tone}, Web.attr{"stroke-width", num(G.ring_width())}])]

# A handle, and the ring the stylesheet shows while the pointer is on it.
def handle_view(+h: G.Handle) -> Web.HTML<Ev>:
  G.Handle{_, x, y, _, tone, label, positive} = h
  Web.node{"g", [Web.attr{"class", "editor-defaults__handle"}],
    List.append(&2, Web.HTML<Ev>, side(positive, x, y, tone, label),
      [circle("editor-defaults__ring", x, y, G.outer(), [Web.attr{"stroke-width", num(G.ring_width())}])])}

def handle_views(hs: List<&2, G.Handle>) -> List<&2, Web.HTML<Ev>>:
  match hs:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      handle_view(h) <> handle_views(t)

# The gizmo: its ground (shown by the stylesheet while the pointer is on it) and the six
# handles, back to front.
def gizmo(+c: Cam.Cam) -> Web.HTML<Ev>:
  +side = num(D.gizmo_size())
  +half = (D.gizmo_size() / 2.0 : F32)
  Web.node{"svg", [Web.attr{"class", "editor-defaults__gizmo"}, Web.attr{"width", side}, Web.attr{"height", side},
      Web.attr{"viewBox", String.concat(["0 0 ", side, " ", side])}, Web.attr{"role", "img"},
      Web.attr{"aria-label", "Axis gizmo. Click an axis to look along it; drag to orbit."},
      Web.on{Web.pointer_down{pressed{0.0, 0.0}}}, Web.on{Web.pointer_move{dragged{0.0, 0.0, 0}}}, Web.on{Web.pointer_up{lifted{0.0, 0.0}}}],
    circle("editor-defaults__ground", half, half, half, []) <> handle_views(D.gizmo_handles(c))}

# The info button
# ===============

def about() -> String:
  "About the scene and accessibility"

# "0, 0, 0": the origin as a person reads it.
def point_text(+p: V.Vector) -> String:
  F32.show(V.x(p)) ++ ", " ++ F32.show(V.y(p)) ++ ", " ++ F32.show(V.z(p))

def info_row(+left: Web.HTML<Ev>, +right: Web.HTML<Ev>) -> Web.HTML<Ev>:
  Ui.box(Ev, "div", "editor-defaults__row", [], [left, right])

# An axis: its tone as a dot, its name, and where it points.
def axis_row(+a: W.Axis) -> Web.HTML<Ev>:
  match a:
    case W.Axis{name, points, tone}:
      info_row(
        Ui.box(Ev, "span", "outline__row", [], [
          Ui.dot_with(Ev, [], [Web.style{"background", tone}, Web.style{"border-color", tone}]),
          Ui.says(Ev, "span", "item-title", name)]),
        Ui.says(Ev, "span", "detail", points))

def axis_rows(+xs: List<&2, W.Axis>) -> List<&2, Web.HTML<Ev>>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      axis_row(h) <> axis_rows(t)

# A choice nobody can press: it shows the state.
def shown(+label: String, on: Bool) -> Web.HTML<Ev>:
  Ui.choice_with(Ev, on, [Web.attr{"type", "button"}, Web.attr{"tabindex", "-1"}], [Web.text{label}])

# Accessibility (ACCESSIBILITY.bend): whether motion is reduced. It springs when the state changes.
def motion_field(+reduced: Bool) -> Web.HTML<Ev>:
  Ui.box(Ev, "div", "field", [], [
    Web.node{"span", [Web.attr{"class", "field__label"}, Web.attr{"id", "editor-defaults-motion"}], [Web.text{"Reduce motion"}]},
    Ui.segmented_with(Ev, [Ui.seg_slide{}], "editor-defaults__readonly",
      [Web.attr{"data-motion", "spring"}, Web.attr{"role", "group"}, Web.attr{"aria-labelledby", "editor-defaults-motion"}],
      [shown("Off", Bool.not(reduced)), shown("On", reduced)])])

def info_menu(+still: Bool) -> Web.HTML<Ev>:
  Ui.menu_with(Ev, [Ui.menu_end{}], "editor-defaults__info", [Web.attr{"role", "dialog"}, Web.attr{"aria-label", about()}],
    info_row(Ui.says(Ev, "span", "item-title", "Origin"), Ui.says(Ev, "span", "mono detail", point_text(D.origin())))
    <> List.append(&2, Web.HTML<Ev>, axis_rows(D.axes()),
      [Ui.separator(Ev), Ui.says(Ev, "h3", "group-title", "Accessibility"), motion_field(D.reduce_motion(still))]))

def info_button() -> Web.HTML<Ev>:
  Ui.trigger_with(Ev, [Ui.btn_plain{}, Ui.btn_neutral{}, Ui.btn_sm{}, Ui.btn_icon{}, Ui.btn_round{}], "", [Web.attr{"aria-label", about()}], [Ui.icon(Ev, "info")])

# The gizmo and, under it, the dropdown: children of the editor's <aside id="editor-defaults">.
def render(+st: St) -> Web.HTML<Ev>:
  Info{still, c, _, _} = st
  Web.node{"aside", [], [gizmo(c), Ui.dropdown(Ev, info_button(), info_menu(still))]}
