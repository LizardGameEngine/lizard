# The camera: how we look at the World. It orbits a target point.
# Y is up. yaw turns around Y, pitch tilts up and down, dist is the distance
# to the target in meters. The browser only reads the mouse and passes the
# numbers here; every move is decided in this file.
#
# In Play the same camera follows the character (follow): its target goes
# where the character's hips are. It keeps the angle the person gave it and
# never turns or sways by itself: that is what makes people motion sick.
# How it goes up and down and keeps out of walls is Engine/Source/Runtime/Play/follow.bend.
# Drag and the wheel still work.
#
# The depth buffer is shared in two (lens): actors have the first 15 parts of 16, and the ground that
# is far away the last one, with clip planes of its own. One pair of planes for both would not do: with
# the near one 5 cm away, the 24 bits a depth has here cannot tell two hills 30 m apart at 5 km.
# Unreal and Unity turn the depth around and keep it in 32-bit floats instead, which WebGL2 has
# not for a canvas.
#
# Limits now:
# - While editing, the camera goes through everything.
# - An actor is drawn in front of all the far ground, even of a hill between it and the camera. That
#   ground starts 1,280 m away (Engine/Source/Runtime/Landscape/lod.bend).

import Base
import ../../Core/vector.bend as V
import ../../Core/ray.bend as R
import ../../Core/place.bend as Pl

type Cam is Data:
  Cam{target: V.Vector, yaw: F32, pitch: F32, dist: F32}

# Lens: vertical field of view (60°) and the clip planes, in meters.
def fov() -> F32: 1.0471976
def near() -> F32: 0.05
def far() -> F32: 2000.0

# The clip planes of the far ground (Engine/Source/Runtime/Landscape/lod.bend): it is never nearer than 1,280 m, of
# which a quarter is left for what is seen at the corners of a wide screen, and never farther than 16
# of the World's cells.
def ground_near() -> F32: 320.0
def ground_far() -> F32: 16384.0

# Where the depths of actors end and those of the far ground begin, of the -1 to 1 there is.
def shared() -> F32: 0.875

# What is w meters ahead of the camera has the depth p + q / w.
type Lens is Data:
  Lens{p: F32, q: F32}

# The lens that puts `near` at the depth lo and `far` at hi.
def Cam.lens(+near: F32, +far: F32, +lo: F32, +hi: F32) -> Lens:
  +q = ((lo - hi) * near * far / (far - near) : F32)
  Lens{(hi - q / far : F32), q}

def lens_p(l: Lens) -> F32:
  Lens{p, _} = l
  p

def lens_q(l: Lens) -> F32:
  Lens{_, q} = l
  q

def lens() -> Lens:
  Cam.lens(near(), far(), (0.0 - 1.0 : F32), shared())

def ground_lens() -> Lens:
  Cam.lens(ground_near(), ground_far(), shared(), 1.0)

# How the mouse maps to motion.
def orbit_speed() -> F32: 0.005    # radians per pixel
def zoom_speed() -> F32: 0.0015    # per wheel unit
def pitch_limit() -> F32: 1.55     # just short of straight up or down
def dist_min() -> F32: 0.5
def dist_max() -> F32: 500.0

# Where the editor starts: looking at the origin from above, at 45°.
def start() -> Cam:
  Cam{V.Vector{0.0, 0.0, 0.0}, 0.7853982, 0.4636476, 14.0}

# The point the camera looks at.
# A person standing at the World's origin, framed from head to feet: the
# camera looks at hip height from 3.4 m away, a little from above.
def close_up() -> Cam:
  Cam{V.Vector{0.0, 0.85, 0.0}, 0.7853982, 0.2, 3.4}

def target(cam: Cam) -> V.Vector:
  Cam{t, _, _, _} = cam
  t

def distance(cam: Cam) -> F32:
  Cam{_, _, _, d} = cam
  d

def Cam.anchor(near: Bool, +s: Pl.Place) -> Pl.Place:
  match near:
    case True{}:
      Pl.origin()
    case False{}:
      Pl.cell_origin(s)

# Retain the editor's origin around its first cells. Outside them the renderer
# and pixel picking use the same nearby cell to keep their F32 offsets small.
def render_origin(+cam: Cam) -> Pl.Place:
  +p = target(cam)
  +near = (F32.is_lt(F32.abs(V.x(p)), Pl.size()) && F32.is_lt(F32.abs(V.z(p)), Pl.size()))
  Cam.anchor(near, Pl.at(p))

def Cam.relative_to(cam: Cam, +origin: Pl.Place) -> Cam:
  Cam{p, yaw, pitch, dist} = cam
  Cam{Pl.delta(origin, Pl.at(p)), yaw, pitch, dist}

def Cam.rebased(same: Bool, cam: Cam, +origin: Pl.Place) -> Cam:
  match same:
    case True{}:
      cam
    case False{}:
      Cam.relative_to(cam, origin)

def relative(+cam: Cam, +origin: Pl.Place) -> Cam:
  Cam.rebased((U32.is_eq(Pl.cell_x(origin), Pl.center()) && U32.is_eq(Pl.cell_z(origin), Pl.center())), cam, origin)

# The height of a person's hips above their feet (close_up's target).
def hips() -> F32:
  V.y(target(close_up()))

# In Play: the camera looks at a character standing at `feet`, from `arm` (0 to 1) of the distance
# the person gave it.
def follow(+cam: Cam, +feet: V.Vector, +arm: F32) -> Cam:
  Cam{_, yaw, pitch, dist} = cam
  Cam{V.add(feet, V.Vector{0.0, hips(), 0.0}), yaw, pitch, (dist * arm : F32)}

# The same, looking at a point `by` meters higher.
def raised(+cam: Cam, +by: F32) -> Cam:
  Cam{p, yaw, pitch, dist} = cam
  Cam{V.add(p, V.Vector{0.0, by, 0.0}), yaw, pitch, dist}

# Where the camera looks, along the ground, one meter long: "ahead" for the person.
def ahead(+cam: Cam) -> V.Vector:
  Cam{_, +yaw, _, _} = cam
  V.Vector{(0.0 - F32.sin(yaw) : F32), 0.0, (0.0 - F32.cos(yaw) : F32)}

# The camera's position in the World.
def eye(cam: Cam) -> V.Vector:
  Cam{target, +yaw, +pitch, +dist} = cam
  V.add(target, V.Vector{(F32.cos(pitch) * F32.sin(yaw) * dist : F32), (F32.sin(pitch) * dist : F32), (F32.cos(pitch) * F32.cos(yaw) * dist : F32)})

# Drag to orbit: the World turns with the mouse.
def orbit(cam: Cam, +dx: F32, +dy: F32) -> Cam:
  Cam{target, yaw, pitch, dist} = cam
  +lim = pitch_limit()
  Cam{target, (yaw - dx * orbit_speed() : F32), F32.clamp((pitch + dy * orbit_speed() : F32), (0.0 - lim : F32), lim), dist}

# Meters the target moves per pixel, so the ground follows the mouse.
def per_pixel(+dist: F32, +height: F32) -> F32:
  (2.0 * dist * F32.tan((fov() / 2.0 : F32)) / F32.max(height, 1.0) : F32)

# Drag to pan: the target slides across the screen plane.
def pan(+cam: Cam, +dx: F32, +dy: F32, +height: F32) -> Cam:
  Cam{+target, +yaw, +pitch, +dist} = cam
  +f = V.norm(V.sub(target, eye(cam)))
  +right = V.norm(V.cross(f, V.Vector{0.0, 1.0, 0.0}))
  +up = V.cross(right, f)
  +k = per_pixel(dist, height)
  Cam{V.add(target, V.add(V.scale(right, (0.0 - dx * k : F32)), V.scale(up, (dy * k : F32)))), yaw, pitch, dist}

# Wheel to zoom: closer or farther, never through the target.
def zoom(cam: Cam, +wheel: F32) -> Cam:
  Cam{target, yaw, pitch, dist} = cam
  Cam{target, yaw, pitch, F32.clamp((dist * F32.exp((wheel * zoom_speed() : F32)) : F32), dist_min(), dist_max())}

# The ray from the camera through the pixel (x, y) of a canvas w × h pixels, y pointing down:
# Godot's Camera3D::project_ray_normal for a perspective camera (scene/3d/camera_3d.cpp), a
# point on the near plane's half extents turned by the camera's basis, with no matrix inverse.
# References: Engine/Docs/references/picking-and-gizmo.md.
def ray(+cam: Cam, +x: F32, +y: F32, +w: F32, +h: F32) -> R.Ray:
  +e = eye(cam)
  +f = V.norm(V.sub(target(cam), e))
  +right = V.norm(V.cross(f, V.Vector{0.0, 1.0, 0.0}))
  +up = V.cross(right, f)
  +k = F32.tan((fov() / 2.0 : F32))
  +nx = ((2.0 * x / F32.max(w, 1.0) - 1.0) * k * (w / F32.max(h, 1.0)) : F32)
  +ny = ((1.0 - 2.0 * y / F32.max(h, 1.0)) * k : F32)
  R.Ray{e, V.norm(V.add(f, V.add(V.scale(right, nx), V.scale(up, ny))))}

# World to camera space (a right-handed look-at).
def Cam.pick(c: Bool, +a: Cam, +b: Cam) -> Cam:
  match c:
    case True{}:
      a
    case False{}:
      b

# A drag of the pointer: it pans with the right button or Shift held (`pan`), and orbits
# otherwise. `height` is the canvas's height in pixels.
def drag(+cam: Cam, +dx: F32, +dy: F32, +pan_it: Bool, +height: F32) -> Cam:
  Cam.pick(pan_it, pan(cam, dx, dy, height), orbit(cam, dx, dy))

def view(+cam: Cam) -> V.Matrix:
  Cam{+target, _, _, _} = cam
  +e = eye(cam)
  +f = V.norm(V.sub(target, e))
  +s = V.norm(V.cross(f, V.Vector{0.0, 1.0, 0.0}))
  +u = V.cross(s, f)
  V.Matrix{
    V.Vector4{V.x(s), V.x(u), (0.0 - V.x(f) : F32), 0.0},
    V.Vector4{V.y(s), V.y(u), (0.0 - V.y(f) : F32), 0.0},
    V.Vector4{V.z(s), V.z(u), (0.0 - V.z(f) : F32), 0.0},
    V.Vector4{(0.0 - V.dot(s, e) : F32), (0.0 - V.dot(u, e) : F32), V.dot(f, e), 1.0}}

# The five sides of what is seen, each by the direction into it: the point p from the eye is inside
# when its product with every one is not below 0. The last is the one the camera looks along. The far
# plane is not among them: the ground (Engine/Source/Runtime/Renderer/frame/land.bend) goes past it.
def sides(+cam: Cam, +aspect: F32) -> List<&2, V.Vector>:
  +f = V.norm(V.sub(target(cam), eye(cam)))
  +s = V.norm(V.cross(f, V.Vector{0.0, 1.0, 0.0}))
  +u = V.cross(s, f)
  +k = F32.tan((fov() / 2.0 : F32))
  +across = V.scale(f, (k * aspect : F32))
  +along = V.scale(f, k)
  [V.add(across, s), V.sub(across, s), V.add(along, u), V.sub(along, u), f]

# Is any of a ball inside those sides? `c` is its middle, seen from the eye, and `r` its radius.
def sees(sides: List<&2, V.Vector>, +c: V.Vector, +r: F32) -> Bool:
  match sides:
    case Nil{}:
      True{}
    case +n <> t:
      (F32.is_ge((V.dot(n, c) + r * F32.sqrt(V.dot(n, n)) : F32), 0.0) && sees(t, c, r))

# Camera space to the screen (perspective).
def proj(+aspect: F32) -> V.Matrix:
  +f = (1.0 / F32.tan((fov() / 2.0 : F32)) : F32)
  V.Matrix{
    V.Vector4{(f / aspect : F32), 0.0, 0.0, 0.0},
    V.Vector4{0.0, f, 0.0, 0.0},
    V.Vector4{0.0, 0.0, (0.0 - lens_p(lens()) : F32), (0.0 - 1.0 : F32)},
    V.Vector4{0.0, 0.0, lens_q(lens()), 0.0}}

# Everything the GPU needs from the camera, in one list:
# the view-projection matrix (16, column-major), then the eye (3).
def frame(+cam: Cam, +aspect: F32) -> List<F32>:
  +e = eye(cam)
  List.append(&1, F32, V.flat(V.mul(proj(aspect), view(cam))), [V.x(e), V.y(e), V.z(e)])
