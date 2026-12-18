# The laws of Engine/Source/Runtime/terrain (the ground of a scene). The hills are float math, which the law checker
# does not compute: Tests/terrain/ checks those numerically.
# `bend Engine/Source/Runtime/Landscape/PROOF.bend` must print ALL PROOFS CHECK.

import Base
import ../Core/transform.bend as Tr
import ../Engine/Scene/scene.bend as S
import ../Core/place.bend as Pl
import ./height.bend as Hi
import ./patch.bend as Pa
import ./lod.bend as Lod
import ./ground.bend as Gr

# LAW: without hills the ground is the World's plane, everywhere.
law flat_is_zero_everywhere:
  for p: Pl.Place
  {Hi.at(Hi.Ground.Flat{}, p) == 0.0 : F32}

# LAW: an actor with no Landscape leaves the World's plane as the ground.
law no_terrain_no_hills:
  for n: String
  for p: Tr.Transform
  for l: S.Look
  {Gr.of(S.scene([S.actor(n, p, l)])) == Hi.Ground.Flat{} : Hi.Ground}

# LAW: a patch keeps its corners and the rows added on each side.
law a_patch_has_its_rows_on_each_side:
  {Pa.points() == (Pa.side() + 1 + Pa.ring() * 2 : U32) : U32}

# LAW: each level has its points twice as far apart.
law a_level_is_twice_as_wide:
  {Pa.wide(3) == (Pa.wide(2) * 2 : U32) : U32}

# LAW: the eight places of a level on an axis are for eight squares that follow one another, each for
# the one that has that place: no square is asked for in two.
law a_place_is_for_a_square_of_its_own:
  {Lod.place(Lod.want_x(Lod.Span{13, 22}, 29), Lod.want_z(Lod.Span{13, 22}, 29)) == 29 : U32}

# LAW: the coarsest squares need no other one to be ready.
law the_coarsest_need_no_other:
  for x: U32
  for z: U32
  {Lod.parent_ready(Lod.nothing(), Lod.top(), x, z) == True{} : Bool}
