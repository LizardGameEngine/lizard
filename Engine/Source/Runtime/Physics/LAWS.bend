# The laws of Engine/Source/Runtime/physics (shapes, solids and walking against them). Distances and walking are
# float math, which the law checker does not compute: Tests/physics/ checks those numerically.
# `bend Engine/Source/Runtime/Physics/PROOF.bend` must print ALL PROOFS CHECK.

import Base
import ../Core/vector.bend as V
import ../Core/transform.bend as Tr
import ../Engine/Scene/scene.bend as S
import ./shape.bend as Sh
import ./walk.bend as W
import ./bodies.bend as B

# LAW: a shape's kind is its place among the names a menu shows.
law a_box_is_the_first_kind:
  {Sh.kind(Sh.Shape.Box{V.Vector{1.0, 1.0, 1.0}}) == 0 : U32}

law a_sphere_is_the_second_kind:
  {Sh.kind(Sh.Shape.Sphere{1.0}) == 1 : U32}

law a_capsule_is_the_third_kind:
  {Sh.kind(Sh.Shape.Capsule{1.0, 2.0}) == 2 : U32}

# LAW: with no solid, nothing is pushed.
law no_solid_no_push:
  for x: W.Slid
  {W.Walk.round([], x) == x : W.Slid}

# LAW: an actor with no Collider is not solid, whatever it looks like.
law no_collider_no_body:
  for n: String
  for p: Tr.Transform
  for l: S.Look
  {B.bodies(S.scene([S.actor(n, p, l)])) == [] : List<&2, B.Body>}
