# Picking: which actor of the scene is under a point of the screen.
#
# The ray from the camera through the pixel (Engine/Source/Runtime/Engine/Scene/camera.bend's ray) is tested against
# the box around each actor that is drawn, and the nearest hit wins: the broad phase Godot's
# editor runs before anything finer (Node3DEditorViewport::_select_ray, which ranks hits by
# distance). A shown actor's box holds its mesh's vertices, placed by its Transform; a
# character's holds the lines of its skeleton in the pose it has now. A hidden actor is never
# picked. References: Engine/Docs/references/picking-and-gizmo.md.
#
# The editor selects with it (a click on the viewport), and Play gives the actor clicked to the
# scripts (Engine/Source/Runtime/Scripting/).
#
# Limits now:
# - Boxes, not triangles: a click on the empty corner of an actor's box picks it. Godot then
#   tests the mesh's triangles (TriangleMesh::intersect_ray); that is not built.
# - Every actor is tested, one by one: no tree of boxes (Godot keeps a BVH).
# - A character's box is its skeleton's, which leaves out the skin's thickness.

import Base
import ../../Core/vector.bend as V
import ../../Core/transform.bend as Tr
import ../../Core/ray.bend as R
import ../../Renderer/mesh.bend as M
import ../../Animation/figure.bend as Fig
import ./scene.bend as S
import ./camera.bend as Cam
import ./hierarchy.bend as H
import ./spatial.bend as Sp
import ../../Core/place.bend as Pl
import ./id.bend as Id
import ../../Animation/pose.bend as P

def Pick.placed(vs: List<&2, F32>, +t: Tr.Transform, +b: R.Box) -> R.Box:
  match vs:
    case x <> y <> z <> rest:
      Pick.placed(rest, t, R.grow(b, Tr.point(t, V.Vector{x, y, z})))
    case _:
      b

# The box around an actor in the World (empty for a hidden actor).
def Pick.box_of(l: S.Look, +p: Tr.Transform) -> R.Box:
  match l:
    case S.Shown{sh, m}:
      Pick.placed(M.vertices(sh), p, R.nothing())
    case S.Rigged{f}:
      R.around6(Fig.lines(f, p))
    case S.Hidden{}:
      R.nothing()

def box(+t: S.Actor) -> R.Box:
  Pick.box_of(S.look(t), S.place(t))

# The room an actor takes in its own meters, before its place moves, turns or scales it: the box
# around its mesh, or what a character takes standing (Fig.room), whatever it is doing now.
def Pick.room_of(l: S.Look) -> R.Box:
  match l:
    case S.Rigged{f}:
      Fig.room(f)
    case +other:
      Pick.box_of(other, Tr.identity())

def room(+t: S.Actor) -> R.Box:
  Pick.room_of(S.look(t))

# What a pick found: nothing, or the actor at a place of the list, at a distance along the ray.
type Hit is Data:
  Hit.Nothing{}
  Hit.At{index: U32, t: F32}

def Pick.keep_if(c: Bool, +a: Hit, +b: Hit) -> Hit:
  match c:
    case True{}:
      a
    case False{}:
      b

def Pick.nearer(+i: U32, +t: F32, best: Hit) -> Hit:
  match best:
    case Hit.Nothing{}:
      Pick.keep_if(R.misses(t), Hit.Nothing{}, Hit.At{i, t})
    case Hit.At{+j, +u}:
      Pick.keep_if(F32.is_lt(t, u), Hit.At{i, t}, Hit.At{j, u})

def Pick.placed_matrix(vs: List<&2, F32>, +m: V.Matrix, +b: R.Box) -> R.Box:
  match vs:
    case x <> y <> z <> rest:
      Pick.placed_matrix(rest, m, R.grow(b, P.at_point(m, x, y, z)))
    case _:
      b

def Pick.world_box(l: S.Look, +m: V.Matrix) -> R.Box:
  match l:
    case S.Shown{sh, _}:
      Pick.placed_matrix(M.vertices(sh), m, R.nothing())
    case S.Rigged{f}:
      R.around6(Fig.lines_matrix(f, m))
    case S.Hidden{}:
      R.nothing()

def Pick.test(eligible: Bool, +s: S.Scene, +h: S.Actor, +r: R.Ray, +origin: Pl.Place, +i: U32, +best: Hit) -> Hit:
  match eligible:
    case True{}:
      +b = Pick.world_box(S.look(h), Sp.matrix(H.world(s, h), origin))
      Pick.nearer(i, R.hit(r, b), best)
    case False{}:
      best

def Pick.go(xs: List<&2, S.Actor>, +s: S.Scene, +r: R.Ray, +origin: Pl.Place, +i: U32, +best: Hit, +excluded: List<&2, Id.Id>) -> Hit:
  match xs:
    case Nil{}:
      best
    case Con{+h, t}:
      +eligible = (Bool.not(Id.contains(excluded, S.id(h))) && H.enabled(s, h))
      Pick.go(t, s, r, origin, (i + 1 : U32), Pick.test(eligible, s, h, r, origin, i, best), excluded)

# The nearest actor the ray meets.
def along(+s: S.Scene, +r: R.Ray) -> Hit:
  Pick.go(S.actors(s), s, r, Pl.origin(), 0, Hit.Nothing{}, [])

# The editor can omit objects from a ray without losing the indices of the other hits.
def at_except(+s: S.Scene, +cam: Cam.Cam, +x: F32, +y: F32, +w: F32, +h: F32, +excluded: List<&2, Id.Id>) -> Hit:
  +origin = Cam.render_origin(cam)
  Pick.go(S.actors(s), s, Cam.ray(Cam.relative(cam, origin), x, y, w, h), origin, 0, Hit.Nothing{}, excluded)

# The actor under the pixel (x, y) of a canvas w × h, seen by `cam`.
def at(+s: S.Scene, +cam: Cam.Cam, +x: F32, +y: F32, +w: F32, +h: F32) -> Hit:
  at_except(s, cam, x, y, w, h, [])

def found(+h: Hit) -> Bool:
  match h:
    case Hit.Nothing{}:
      False{}
    case Hit.At{_, _}:
      True{}

def index(+h: Hit) -> U32:
  match h:
    case Hit.Nothing{}:
      0
    case Hit.At{i, _}:
      i
