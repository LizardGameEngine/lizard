# Skin: what the GPU needs to bend a mesh with a skeleton.
#
# Every vertex of a skinned mesh follows up to 4 bones, each with a weight.
# For each bone the GPU gets one "skinning matrix":
#
#   skin(bone) = world(bone) · inverse(rest(bone))
#
# The inverse of the rest matrix takes a vertex from where the mesh was
# modeled to the bone's own space; the bone's matrix now takes it back out,
# wherever the bone went. At rest the two cancel and the mesh stays as
# modeled. The vertex shader (Engine/Source/Runtime/Renderer/shader/glsl.bend, skinned_vert) mixes
# its bones' matrices by weight: linear blend skinning. This is stage 6 of
# Gregory's pipeline ("the matrix palette"), and the same matrix as Blender's
# chan_mat after BKE_pose_bone_done and glTF's joint matrix.
#
# Weights are whole numbers from 0 to 65535 that sum to exactly 65535 per
# vertex (Engine/Source/Programs/gltf.ts writes them so). As integers, "they sum to the
# whole" is an exact law the checker can compute; the GPU reads them as
# normalized 16-bit values, so it divides by 65535 on its own.
#
# Limits now:
# - Rest matrices are inverted as rotation + translation, which needs a
#   rest pose with scale 1 (the importer refuses others).
# - Linear blending only: a joint twisted far loses volume (the "candy
#   wrapper"). Twist bones (Engine/Source/Runtime/Animation/helpers.bend) spread the twist instead of
#   switching to dual quaternions.

import Base
import ../Core/vector.bend as V
import ../Core/transform.bend as Tr
import ../Core/matrix3x4.bend as A
import ./skeleton.bend as Sk
import ./pose.bend as P

def inverses_go(ms: List<&2, V.Matrix>) -> List<&2, A.Matrix3x4>:
  match ms:
    case Nil{}:
      Nil{}
    case h <> t:
      A.inverse(A.of_m4(h)) <> inverses_go(t)

# Every bone's inverse rest matrix (glTF's inverseBindMatrices).
def inverse_rest(+s: Sk.Skeleton) -> List<&2, A.Matrix3x4>:
  inverses_go(P.model(s, P.rest(s)))

# A bone that was walked: where it is, and its skinning matrix.
type Joined is Data:
  Joined{now: A.Matrix3x4, skin: A.Matrix3x4}

# Bone k of a list of them (the first is 0).
def Skin.at(xs: List<&2, Joined>, +k: U32) -> Joined:
  match xs:
    case Nil{}:
      Joined{A.identity(), A.identity()}
    case h <> t:
      match k:
        case 0:
          h
        case _:
          Skin.at(t, (k - 1 : U32))

def Skin.made(+now: A.Matrix3x4, v: A.Matrix3x4) -> Joined:
  Joined{now, A.mul(now, v)}

# A bone, from the one it hangs from. Nothing moves a Chain bone yet, and one at rest bends the mesh
# as the bone it hangs from does: now(parent) x rest x inverse(rest of the bone) is the parent's own
# skinning matrix. So with `short` it takes that one, with nothing to work out: the same but for the
# last digits (0.01 mm). No other bone hangs from a Chain bone (Sk.core_closed), so where it is is not
# asked for.
def Skin.bone(short: Bool, r: Sk.Role, over: Joined, l: Tr.Transform, v: A.Matrix3x4) -> Joined:
  match short r:
    case True{} Sk.Chain{}:
      over
    case _ _:
      Joined{up, _} = over
      Skin.made(A.mul(up, A.of(l)), v)

def Skin.put_one(d: Joined, +at: U32, buf: Array<F32>) -> Array<F32>:
  Joined{_, m} = d
  A.put(m, at, buf)

# How far back the bone that bone i hangs from is. The first is its own parent, and hangs from what is
# under them all.
def Skin.up(+i: U32, +parent: U32) -> U32:
  match i:
    case 0:
      0
    case _:
      ((i - 1 : U32) - parent : U32)

# One pass over the bones, their local transforms and their inverses together. `done` holds the
# bones so far, newest first, so bone i's parent p sits at position i - 1 - p; under them all is
# where the character stands, which the first bone hangs from.
def Skin.put_go(n: Nat, +short: Bool, bs: List<&2, Sk.Bone>, ls: List<&2, Tr.Transform>, vs: List<&2, A.Matrix3x4>, +i: U32, +done: List<&2, Joined>, +at: U32, buf: Array<F32>) -> Array<F32>:
  match n:
    case 0n:
      buf
    case 1n+m:
      match bs:
        case Nil{}:
          buf
        case +b <> bt:
          match ls:
            case Nil{}:
              buf
            case l <> lt:
              match vs:
                case Nil{}:
                  buf
                case v <> vt:
                  +d = Skin.bone(short, Sk.role(b), Skin.at(done, Skin.up(i, Sk.parent(b))), l, v)
                  Skin.put_go(m, short, bt, lt, vt, (i + 1 : U32), d <> done, (at + 16 : U32), Skin.put_one(d, at, buf))

# The skinning matrices of a pose, 16 numbers per bone in the skeleton's order, written straight into
# the frame's block from `at` on, with the character standing where `m` puts it. At most `bones` of
# them: a place in the block never grows past what was laid out. `inverse` is inverse_rest(s),
# computed once per skeleton (Engine/Source/Runtime/Animation/figure.bend keeps it). `short`: see Skin.bone.
def put(+s: Sk.Skeleton, p: P.Pose, +m: V.Matrix, inverse: List<&2, A.Matrix3x4>, +short: Bool, +bones: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  Skin.put_go(U32.to_nat(bones), short, Sk.bones(s), P.locals(p), inverse, 0, [Joined{A.of_m4(m), A.identity()}], at, buf)

# Weights
# =======

def whole() -> U32: 65535

def pick_b(c: Bool, a: Bool, b: Bool) -> Bool:
  match c:
    case True{}:
      a
    case False{}:
      b

# One vertex: 4 joints and 4 weights. The weights sum to the whole, at
# least one is above 0, every joint with weight is a bone of the skeleton,
# and no bone appears twice with weight.
def vertex_ok(+j0: U32, +j1: U32, +j2: U32, +j3: U32, +w0: U32, +w1: U32, +w2: U32, +w3: U32, +bones: U32) -> Bool:
  (U32.is_eq((w0 + w1 + w2 + w3 : U32), whole())
   && U32.is_gt(U32.max(U32.max(w0, w1), U32.max(w2, w3)), 0)
   && pick_b(U32.is_gt(w0, 0), U32.is_lt(j0, bones), True{})
   && pick_b(U32.is_gt(w1, 0), U32.is_lt(j1, bones), True{})
   && pick_b(U32.is_gt(w2, 0), U32.is_lt(j2, bones), True{})
   && pick_b(U32.is_gt(w3, 0), U32.is_lt(j3, bones), True{})
   && pick_b((U32.is_gt(w0, 0) && U32.is_gt(w1, 0)), U32.is_ne(j0, j1), True{})
   && pick_b((U32.is_gt(w0, 0) && U32.is_gt(w2, 0)), U32.is_ne(j0, j2), True{})
   && pick_b((U32.is_gt(w0, 0) && U32.is_gt(w3, 0)), U32.is_ne(j0, j3), True{})
   && pick_b((U32.is_gt(w1, 0) && U32.is_gt(w2, 0)), U32.is_ne(j1, j2), True{})
   && pick_b((U32.is_gt(w1, 0) && U32.is_gt(w3, 0)), U32.is_ne(j1, j3), True{})
   && pick_b((U32.is_gt(w2, 0) && U32.is_gt(w3, 0)), U32.is_ne(j2, j3), True{}))

# Every vertex of a skin: 8 numbers each, joints then weights, in a row.
def weights_ok(xs: List<&2, U32>, +bones: U32) -> Bool:
  match xs:
    case j0 <> j1 <> j2 <> j3 <> w0 <> w1 <> w2 <> w3 <> rest:
      (vertex_ok(j0, j1, j2, j3, w0, w1, w2, w3, bones) && weights_ok(rest, bones))
    case _:
      True{}
