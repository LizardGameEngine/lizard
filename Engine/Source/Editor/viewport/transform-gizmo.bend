# The selected object's Transform handles. Move and Rotate use world axes.
# Scale follows the object's rotation and edits a single local scale value.
# The same screen-space paths are drawn (transform-view.bend) and picked.
# Dragging uses the Transform and handle direction captured at pointer down.
#
# Limits now:
# - Edits one axis of one object at a time in the editor. No snapping or
#   multi-object editing. Resize and turn affect the object's own pivot.
# - A nearly end-on move or scale axis is hidden until the camera turns.
# - Handles respond directly to input and never start an animation.

import Base
import ../../Runtime/Core/vector.bend as V
import ../../Runtime/Core/quat.bend as Q
import ../../Runtime/Core/transform.bend as Tr
import ../../Runtime/Engine/Scene/camera.bend as Cam
import ../../Runtime/Engine/Scene/world.bend as World
import ../../../../node_modules/bend-ui/TOKENS.bend as T

type TransformTool is Data:
  TransformTool.Move{}
  TransformTool.Rotate{}
  TransformTool.Scale{}

def key(tool: TransformTool) -> String:
  match tool:
    case TransformTool.Move{}:
      "KeyW"
    case TransformTool.Rotate{}:
      "KeyE"
    case TransformTool.Scale{}:
      "KeyR"

def key_choice(pressed: Bool, +tool: TransformTool, rest: Maybe<&2, TransformTool>) -> Maybe<&2, TransformTool>:
  match pressed:
    case True{}:
      Some{tool}
    case False{}:
      rest

def from_key(+code: String) -> Maybe<&2, TransformTool>:
  key_choice(String.eq(code, key(TransformTool.Move{})), TransformTool.Move{},
    key_choice(String.eq(code, key(TransformTool.Rotate{})), TransformTool.Rotate{},
      key_choice(String.eq(code, key(TransformTool.Scale{})), TransformTool.Scale{}, None{})))

type Point is Data:
  Point{x: F32, y: F32}

type Projection is Data:
  Projection{matrix: V.Matrix, w: F32, h: F32}

type Guide is Data:
  Guide{axis: U32, tone: String, path: List<&2, Point>, tip: List<&2, Point>}

type Drawing is Data:
  Drawing{center: Point, reach: F32, guides: List<&2, Guide>}

type Hit is Data:
  Hit{axis: U32, gap: F32, tangent: Point}

type Drag is Data:
  Drag{tool: TransformTool, axis: U32, place: Tr.Transform, start: Point, tangent: Point, factor: F32}

def none() -> U32: 3

def reach_pixels() -> F32: U32.to_f32(T.space_8())
def tolerance() -> F32: U32.to_f32(T.space_2())
def stroke() -> F32: U32.to_f32((2 * T.border_width() : U32))
def outline() -> F32: (stroke() + stroke() : F32)
def outline_tone() -> String: T.dark_bg()
def active_tone() -> String: T.dark_text()

def plus(a: Point, b: Point) -> Point:
  Point{ax, ay} = a
  Point{bx, by} = b
  Point{(ax + bx : F32), (ay + by : F32)}

def minus(a: Point, b: Point) -> Point:
  Point{ax, ay} = a
  Point{bx, by} = b
  Point{(ax - bx : F32), (ay - by : F32)}

def times(p: Point, +s: F32) -> Point:
  Point{x, y} = p
  Point{(x * s : F32), (y * s : F32)}

def dot(a: Point, b: Point) -> F32:
  Point{ax, ay} = a
  Point{bx, by} = b
  (ax * bx + ay * by : F32)

def across(p: Point) -> Point:
  Point{x, y} = p
  Point{(0.0 - y : F32), x}

def axis_vector(+axis: U32) -> V.Vector:
  match axis:
    case 0:
      V.Vector{1.0, 0.0, 0.0}
    case 1:
      V.Vector{0.0, 1.0, 0.0}
    case _:
      V.Vector{0.0, 0.0, 1.0}

def axis_tone(+axis: U32) -> String:
  match axis:
    case 0:
      World.x_tone()
    case 1:
      World.y_tone()
    case _:
      World.z_tone()

def direction(tool: TransformTool, +axis: U32, +place: Tr.Transform) -> V.Vector:
  match tool:
    case TransformTool.Scale{}:
      Q.rotate(Tr.rotation(place), axis_vector(axis))
    case _:
      axis_vector(axis)

def clip(p: Projection, world: V.Vector) -> V.Vector4:
  Projection{m, _, _} = p
  V.Vector{x, y, z} = world
  V.apply(m, V.Vector4{x, y, z, 1.0})

def depth(c: V.Vector4) -> F32:
  V.Vector4{_, _, _, w} = c
  w

def pixel(c: V.Vector4, +w: F32, +h: F32) -> Point:
  V.Vector4{x, y, _, +d} = c
  +k = F32.max(d, Cam.near())
  Point{((1.0 + x / k) * w / 2.0 : F32), ((1.0 - y / k) * h / 2.0 : F32)}

def project(+p: Projection, +world: V.Vector) -> Point:
  Projection{_, w, h} = p
  pixel(clip(p, world), w, h)

# Thirty-two sectors keep chord error below one pixel at the 64px radius.
def ring_steps() -> U32: 32
def angle_step() -> F32: (2.0 * F32.pi() / U32.to_f32(ring_steps()) : F32)

def ring(fuel: Nat, +i: U32, +p: Projection, +center: V.Vector, +u: V.Vector, +v: V.Vector) -> List<&2, Point>:
  match fuel:
    case 0n:
      [project(p, V.add(center, u))]
    case 1n+k:
      +angle = (U32.to_f32(i) * angle_step() : F32)
      +offset = V.add(V.scale(u, F32.cos(angle)), V.scale(v, F32.sin(angle)))
      project(p, V.add(center, offset)) <> ring(k, (i + 1 : U32), p, center, u, v)

def tip(tool: TransformTool, +end: Point, +dir: Point) -> List<&2, Point>:
  match tool:
    case TransformTool.Move{}:
      +base = minus(end, times(dir, U32.to_f32(T.space_3())))
      +side = times(across(dir), U32.to_f32(T.space_1()))
      [end, plus(base, side), minus(base, side)]
    case TransformTool.Scale{}:
      +r = U32.to_f32(T.space_1())
      [plus(end, Point{r, r}), minus(end, Point{r, (0.0 - r : F32)}),
       minus(end, Point{r, r}), plus(end, Point{r, (0.0 - r : F32)})]
    case TransformTool.Rotate{}:
      Nil{}

def shaft(show: Bool, +axis: U32, +tool: TransformTool, +start: Point, +end: Point, +delta: Point, +len: F32) -> Guide:
  match show:
    case True{}:
      +dir = times(delta, (1.0 / len : F32))
      Guide{axis, axis_tone(axis), [plus(start, times(dir, tolerance())), end], tip(tool, end, dir)}
    case False{}:
      Guide{axis, axis_tone(axis), Nil{}, Nil{}}

def guide(+tool: TransformTool, +axis: U32, +p: Projection, +place: Tr.Transform, +center: Point, +reach: F32) -> Guide:
  match tool:
    case TransformTool.Rotate{}:
      +u = V.scale(axis_vector(((axis + 1 : U32) % 3 : U32)), reach)
      +v = V.cross(axis_vector(axis), u)
      Guide{axis, axis_tone(axis), ring(U32.to_nat(ring_steps()), 0, p, Tr.position(place), u, v), Nil{}}
    case _:
      +end = project(p, V.add(Tr.position(place), V.scale(direction(tool, axis, place), reach)))
      +d = minus(end, center)
      +len = F32.sqrt(dot(d, d))
      shaft(F32.is_ge(len, U32.to_f32(T.space_5())), axis, tool, center, end, d, len)

def shown(show: Bool, +tool: TransformTool, +p: Projection, +place: Tr.Transform, +center: Point, +reach: F32) -> Drawing:
  match show:
    case True{}:
      Drawing{center, reach, [guide(tool, 0, p, place, center, reach), guide(tool, 1, p, place, center, reach),
        guide(tool, 2, p, place, center, reach)]}
    case False{}:
      Drawing{center, reach, Nil{}}

def drawing(+tool: TransformTool, +place: Tr.Transform, +cam: Cam.Cam, +w: F32, +h: F32) -> Drawing:
  +matrix = V.mul(Cam.proj((F32.max(w, 1.0) / F32.max(h, 1.0) : F32)), Cam.view(cam))
  +p = {Projection{matrix, w, h} : Projection}
  +c = clip(p, Tr.position(place))
  +d = depth(c)
  +reach = (reach_pixels() * Cam.per_pixel(d, h) : F32)
  shown((F32.is_gt(h, 0.0) && F32.is_gt(w, 0.0) && F32.is_gt(d, Cam.near()) && F32.is_lt(d, Cam.far())),
    tool, p, place, pixel(c, w, h), reach)

def path_after(hit: Bool, +axis: U32, +gap: F32, +tangent: Point, best: Hit) -> Hit:
  match hit:
    case True{}:
      Hit{axis, gap, tangent}
    case False{}:
      best

def gap(h: Hit) -> F32:
  Hit{_, d, _} = h
  d

def segment_hit(+a: Point, +b: Point, +at: Point, +axis: U32, +best: Hit) -> Hit:
  +v = minus(b, a)
  +length2 = dot(v, v)
  +p = minus(at, a)
  +t = F32.clamp((dot(p, v) / F32.max(length2, 1.0) : F32), 0.0, 1.0)
  +d = minus(p, times(v, t))
  +d2 = dot(d, d)
  path_after((F32.is_ge(length2, 1.0) && F32.is_lt(d2, gap(best))), axis, d2, v, best)

def path_hit(path: List<&2, Point>, +at: Point, +axis: U32, +best: Hit) -> Hit:
  match path:
    case +a <> +b <> rest:
      path_hit(b <> rest, at, axis, segment_hit(a, b, at, axis, best))
    case _:
      best

def nearest(guides: List<&2, Guide>, +at: Point, +best: Hit) -> Hit:
  match guides:
    case Con{Guide{axis, _, path, _}, rest}:
      nearest(rest, at, path_hit(path, at, axis, best))
    case Nil{}:
      best

def shaft_factor(+reach: F32, +tangent: Point) -> F32:
  +len = F32.sqrt(dot(tangent, tangent))
  (reach * len / (len + tolerance()) : F32)

def factor(tool: TransformTool, +reach: F32, +tangent: Point) -> F32:
  match tool:
    case TransformTool.Rotate{}:
      angle_step()
    case TransformTool.Move{}:
      shaft_factor(reach, tangent)
    case TransformTool.Scale{}:
      shaft_factor(1.0, tangent)

def drag_for(h: Hit, +tool: TransformTool, +place: Tr.Transform, +at: Point, +reach: F32) -> Maybe<&2, Drag>:
  Hit{axis, _, +tangent} = h
  match axis:
    case 3:
      None{}
    case _:
      Some{Drag{tool, axis, place, at, tangent, factor(tool, reach, tangent)}}

def outside_center(clear: Bool, +guides: List<&2, Guide>, +at: Point, empty: Hit) -> Hit:
  match clear:
    case True{}:
      nearest(guides, at, empty)
    case False{}:
      empty

def grab(d: Drawing, +tool: TransformTool, +place: Tr.Transform, +x: F32, +y: F32) -> Maybe<&2, Drag>:
  Drawing{center, reach, guides} = d
  +at = {Point{x, y} : Point}
  +slop2 = (tolerance() * tolerance() : F32)
  +offset = minus(at, center)
  +empty = {Hit{none(), slop2, Point{0.0, 0.0}} : Hit}
  drag_for(outside_center(F32.is_ge(dot(offset, offset), slop2), guides, at, empty), tool, place, at, reach)

def grabbed_axis(d: Drag) -> U32:
  Drag{_, axis, _, _, _, _} = d
  axis

def apply(tool: TransformTool, +axis: U32, +place: Tr.Transform, +amount: F32) -> Tr.Transform:
  match tool:
    case TransformTool.Move{}:
      Tr.with_position(place, V.add(Tr.position(place), V.scale(axis_vector(axis), amount)))
    case TransformTool.Rotate{}:
      Tr.with_rotation(place, Q.normalize(Q.mul(Q.axis_angle(axis_vector(axis), amount), Tr.rotation(place))))
    case TransformTool.Scale{}:
      Tr.with_scale(place, V.add(Tr.scale(place), V.scale(axis_vector(axis), amount)))

def moved(d: Drag, +x: F32, +y: F32) -> Tr.Transform:
  Drag{tool, axis, place, start, +tangent, factor} = d
  +delta = minus(Point{x, y}, start)
  apply(tool, axis, place, (dot(delta, tangent) * factor / dot(tangent, tangent) : F32))
