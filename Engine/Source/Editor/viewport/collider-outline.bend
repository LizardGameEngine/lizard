# The outline of the selected actor's Collider, over the scene: what is solid, which may not be what
# is drawn. Unity and Godot draw it too, for the same reason: a character that stops where nothing
# is seen. It shows while editing and in Play, where the collider stands now.
#
# The lines come from the solid the character really meets (Engine/Source/Runtime/Physics/bodies.bend), never from
# the shape again: if the outline is right, so is the collision. They are drawn as one path by the
# page of the Transform handles (transform-view.bend).
#
#   path(target, cam, w, h)   the SVG path, empty when there is nothing to draw
#
# Limits now:
# - It is drawn over everything, also where the actor hides it.
# - Only the selected actor's. A character with no Collider has a capsule in Play that is not drawn.
# - A round shape is drawn as circles, not as the edge the camera sees.

import Base
import ../../Runtime/Core/vector.bend as V
import ../../Runtime/Engine/Scene/camera.bend as Cam
import ../../Runtime/Core/place.bend as Pl
import ../../Runtime/Physics/solid.bend as So
import ../../Runtime/Physics/bodies.bend as B
import ../../../../node_modules/bend-ui/TOKENS.bend as T
import ./transform-gizmo.bend as G

# Green, the tone collider outlines have in Unity; the engine's Y axis has the same token.
def tone() -> String: T.color_success()

# ---------- Lines in the World ----------

type Line is Data:
  Line{a: V.Vector, b: V.Vector}

# The point at (x, y, z) of the solid's own axes, each from -1 to 1 of its half.
def Outline.at(+s: So.Solid, +x: F32, +y: F32, +z: F32) -> V.Vector:
  So.Solid{_, _, _, _, +h, _} = s
  So.outside(s, V.Vector{(V.x(h) * x : F32), (V.y(h) * y : F32), (V.z(h) * z : F32)})

def Outline.low() -> F32: (0.0 - 1.0 : F32)

# The four edges along one axis and the sides they join, for the four corners around it.
def Outline.edges(+s: So.Solid, +a: F32, +b: F32, rest: List<&2, Line>) -> List<&2, Line>:
  +l = Outline.low()
  Line{Outline.at(s, l, a, b), Outline.at(s, 1.0, a, b)} <>
    Line{Outline.at(s, a, l, b), Outline.at(s, a, 1.0, b)} <>
    Line{Outline.at(s, a, b, l), Outline.at(s, a, b, 1.0)} <> rest

def box(+s: So.Solid) -> List<&2, Line>:
  +l = Outline.low()
  Outline.edges(s, l, l, Outline.edges(s, l, 1.0, Outline.edges(s, 1.0, l, Outline.edges(s, 1.0, 1.0, []))))

# Part of a circle around c: from angle `from`, `n` steps of the Transform ring's.
def Outline.arc(n: Nat, +i: F32, +c: V.Vector, +u: V.Vector, +v: V.Vector, +from: F32, rest: List<&2, Line>) -> List<&2, Line>:
  match n:
    case 0n:
      rest
    case 1n+k:
      +a = (from + i * G.angle_step() : F32)
      +b = (a + G.angle_step() : F32)
      Line{V.add(c, V.add(V.scale(u, F32.cos(a)), V.scale(v, F32.sin(a)))), V.add(c, V.add(V.scale(u, F32.cos(b)), V.scale(v, F32.sin(b))))}
        <> Outline.arc(k, (i + 1.0 : F32), c, u, v, from, rest)

# A capsule, and a sphere as one with no middle: a circle around each end of the line, half a circle
# over each end both ways, and the four sides.
def Outline.round(+s: So.Solid) -> List<&2, Line>:
  So.Solid{_, +x, +y, +z, _, +r} = s
  +top = Outline.at(s, 0.0, 1.0, 0.0)
  +end = Outline.at(s, 0.0, Outline.low(), 0.0)
  +u = V.scale(x, r)
  +v = V.scale(z, r)
  +w = V.scale(y, r)
  +whole = U32.to_nat(G.ring_steps())
  +half = U32.to_nat((G.ring_steps() / 2 : U32))
  Line{V.add(top, u), V.add(end, u)} <> Line{V.sub(top, u), V.sub(end, u)} <>
    Line{V.add(top, v), V.add(end, v)} <> Line{V.sub(top, v), V.sub(end, v)} <>
    Outline.arc(whole, 0.0, top, u, v, 0.0, Outline.arc(whole, 0.0, end, u, v, 0.0,
      Outline.arc(half, 0.0, top, u, w, 0.0, Outline.arc(half, 0.0, top, v, w, 0.0,
      Outline.arc(half, 0.0, end, u, w, F32.pi(), Outline.arc(half, 0.0, end, v, w, F32.pi(), []))))))

def Outline.lines_if(round: Bool, +s: So.Solid) -> List<&2, Line>:
  match round:
    case True{}:
      Outline.round(s)
    case False{}:
      box(s)

def lines(+s: So.Solid) -> List<&2, Line>:
  Outline.lines_if(F32.is_gt(So.round(s), 0.0), s)

# ---------- On the screen ----------

def Outline.between(+a: V.Vector4, +b: V.Vector4, +k: F32) -> V.Vector4:
  V.add4(a, V.scale4(V.add4(b, V.scale4(a, (0.0 - 1.0 : F32))), k))

# The end `a` of a line, brought to the camera's near plane when it is behind it.
def Outline.front(+a: V.Vector4, +b: V.Vector4) -> V.Vector4:
  +da = G.depth(a)
  +db = G.depth(b)
  Outline.between(a, b, F32.clamp(((Cam.near() - da) / F32.max((db - da : F32), 0.000001) : F32), 0.0, 1.0))

def Outline.point(p: G.Point) -> String:
  G.Point{x, y} = p
  F32.show(x) ++ " " ++ F32.show(y)

def Outline.drawn(seen: Bool, +a: V.Vector4, +b: V.Vector4, +w: F32, +h: F32) -> String:
  match seen:
    case True{}:
      String.concat(["M", Outline.point(G.pixel(Outline.front(a, b), w, h)), "L", Outline.point(G.pixel(Outline.front(b, a), w, h))])
    case False{}:
      ""

def Outline.segment(+a: V.Vector4, +b: V.Vector4, +w: F32, +h: F32) -> String:
  Outline.drawn((F32.is_gt(G.depth(a), Cam.near()) || F32.is_gt(G.depth(b), Cam.near())), a, b, w, h)

def Outline.segments(ls: List<&2, Line>, +p: G.Projection, +w: F32, +h: F32) -> String:
  match ls:
    case Nil{}:
      ""
    case Con{Line{a, b}, t}:
      Outline.segment(G.clip(p, a), G.clip(p, b), w, h) ++ Outline.segments(t, p, w, h)

# The solid where it stands from the camera's render origin, as the scene is drawn.
def Outline.body(+b: B.Body, +cam: Cam.Cam, +w: F32, +h: F32) -> String:
  B.Body{_, _, at, s} = b
  +origin = Cam.render_origin(cam)
  +c = Cam.relative(cam, origin)
  +m = V.mul(Cam.proj((F32.max(w, 1.0) / F32.max(h, 1.0) : F32)), Cam.view(c))
  Outline.segments(lines(So.carried(s, Pl.delta(origin, at))), G.Projection{m, w, h}, w, h)

def path(target: Maybe<&2, B.Body>, +cam: Cam.Cam, +w: F32, +h: F32) -> String:
  match target:
    case Some{+b}:
      Outline.body(b, cam, w, h)
    case None{}:
      ""
