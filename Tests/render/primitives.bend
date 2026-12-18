# Covers the full-size meshes through the scene's existing bounds calculation.
# Limits now:
# - These checks use default geometry and identity Transform.

import Base
import ../../Engine/Source/Runtime/Core/ray.bend as Ray
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Renderer/material.bend as Mat
import ../../Engine/Source/Runtime/Renderer/mesh.bend as Mesh
import ../../Engine/Source/Runtime/Renderer/primitives.bend as Prim
import ../../Engine/Source/Runtime/Engine/Scene/pick.bend as Pick
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S

type Check is Data:
  Check{name: String, ok: Bool}

def near(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.0001)

def corner(+v: V.Vector, +x: F32, +y: F32) -> Bool:
  (near(V.x(v), x) && near(V.y(v), y) && near(V.z(v), x))

def box_matches(box: Ray.Box, +y: F32) -> Bool:
  Ray.Box{lo, hi} = box
  (corner(lo, (0.0 - 0.5 : F32), (0.0 - y : F32)) && corner(hi, 0.5, y))

def check_mesh(+kind: Prim.Primitive, +vertices: Nat, +triangles: Nat, +half_height: F32) -> Check:
  +mesh = Prim.mesh(kind)
  +actor = S.actor(Prim.name(kind), Tr.identity(), {S.Shown{mesh, Mat.missing()} : S.Look})
  Check{Prim.name(kind) ++ " has the expected topology and bounds",
    (Nat.is_eq(Mesh.vertex_count(mesh), vertices) && Nat.is_eq(Mesh.triangle_count(mesh), triangles) &&
      U32.is_eq(Mesh.max_index(Mesh.indices(mesh)), (U32.from_nat(vertices) - 1 : U32)) &&
      box_matches(Pick.box(actor), half_height))}

def checks() -> List<&2, Check>:
  [check_mesh(Prim.Primitive.Cube{}, 8n, 12n, 0.5),
   check_mesh(Prim.Primitive.Sphere{}, 114n, 224n, 0.5),
   check_mesh(Prim.Primitive.Capsule{}, 130n, 256n, 1.0),
   check_mesh(Prim.Primitive.Cylinder{}, 34n, 64n, 1.0),
   check_mesh(Prim.Primitive.Plane{}, 4n, 2n, 0.0),
   check_mesh(Prim.Primitive.Cone{}, 18n, 32n, 1.0)]
