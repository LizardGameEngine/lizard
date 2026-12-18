# The ball that holds a character (Engine/Source/Runtime/Animation/figure.bend's middle and reach), checked with every
# clip of the library on the mannequin: a bone out of it would leave the picture while it still shows.
#
# Limits now:
# - Nine moments of each clip, and the ends of the bones: the skin goes a few centimeters past them.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Animation/skeleton.bend as Sk
import ../../Engine/Source/Runtime/Animation/pose.bend as P
import ../../Engine/Source/Runtime/Animation/clip.bend as C
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Content/Library/catalog.bend as Catalog
import ../../Engine/Content/Library/quaternius/gen/motions.bend as Ual
import ../../Engine/Content/Mannequin/scene.bend as M

type Check is Data:
  Check{name: String, ok: Bool}

def man() -> Fig.Figure: M.figure()

def all_in(ms: List<&2, V.Matrix>, +c: V.Vector, +r: F32) -> Bool:
  match ms:
    case Nil{}:
      True{}
    case h <> t:
      (F32.is_lt(V.dist(P.head(h), c), r) && all_in(t, c, r))

def inside(+f: Fig.Figure, +p: P.Pose) -> Bool:
  +still = Tr.to_m4(Tr.identity())
  all_in(P.model(Fig.skeleton(f), p), Fig.middle(f, still), Fig.reach(f, still))

def moments(n: Nat, +f: Fig.Figure, +c: C.Clip, +rest: P.Pose) -> Bool:
  match n:
    case 0n:
      inside(f, C.sample(c, rest, 0.0))
    case 1n++m:
      (inside(f, C.sample(c, rest, (C.seconds(c) * 0.999 * (U32.to_f32(U32.from_nat(m)) + 1.0) / 8.0 : F32))) && moments(m, f, c, rest))

def clips(n: Nat, +f: Fig.Figure, +rest: P.Pose) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n++m:
      (moments(8n, f, Catalog.clip(Fig.skeleton(f), 0, U32.from_nat(m), False{}), rest) && clips(m, f, rest))

def wide() -> Tr.Transform:
  Tr.with_scale(Tr.at(V.Vector{5.0, 0.0, 0.0}), V.Vector{1.0, 3.0, 1.0})

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

# The camera that looks at a person at the origin.
def sides() -> List<&2, V.Vector>:
  Cam.sides(Cam.close_up(), 1.6)

def ahead(+far: F32) -> V.Vector:
  V.scale(V.norm(V.sub(Cam.target(Cam.close_up()), Cam.eye(Cam.close_up()))), far)

def checks() -> List<&2, Check>:
  +f = man()
  [Check{"every clip of the library stays inside the character's ball", clips(U32.to_nat(Ual.count()), f, P.rest(Fig.skeleton(f)))},
   Check{"the mannequin is as tall as a person", (F32.is_gt(Fig.tall(f), 1.5) && F32.is_lt(Fig.tall(f), 2.0))},
   Check{"the ball grows with the largest scale", close(Fig.reach(f, Tr.to_m4(wide())), (6.0 * Fig.tall(f) : F32))},
   Check{"and goes where the character stands", close(V.x(Fig.middle(f, Tr.to_m4(wide()))), 5.0)},
   Check{"a ball ahead of the camera is seen", Cam.sees(sides(), ahead(10.0), 1.0)},
   Check{"one behind it is not", Bool.not(Cam.sees(sides(), ahead((0.0 - 10.0 : F32)), 1.0))},
   Check{"one behind it that reaches past the eye is", Cam.sees(sides(), ahead((0.0 - 1.0 : F32)), 2.0)},
   Check{"one far to the side is not", Bool.not(Cam.sees(sides(), V.add(ahead(5.0), V.Vector{40.0, 0.0, (0.0 - 40.0 : F32)}), 1.0))}]
