# The laws of engine/terrain (the ground of a scene). The hills are float math, which the law checker
# does not compute: tests/terrain/ checks those numerically.
# `bend engine/terrain/PROOF.bend` must print ALL PROOFS CHECK.

import Base
import ../core/transform.bend as Tr
import ../scene/scene.bend as S
import ../scene/place.bend as Pl
import ./height.bend as Hi
import ./patch.bend as Pa
import ./ground.bend as Gr

# LAW: without hills the ground is the World's plane, everywhere.
law flat_is_zero_everywhere:
  for p: Pl.Place
  {Hi.at(Hi.Ground.Flat{}, p) == 0.0 : F32}

# LAW: a thing with no Terrain leaves the World's plane as the ground.
law no_terrain_no_hills:
  for n: String
  for p: Tr.Transform
  for l: S.Look
  {Gr.of(S.scene([S.thing(n, p, l)])) == Hi.Ground.Flat{} : Hi.Ground}

# LAW: a patch keeps its corners and one row more on each side.
law a_patch_has_one_row_more_on_each_side:
  {Pa.points() == (Pa.side() + 3 : U32) : U32}
