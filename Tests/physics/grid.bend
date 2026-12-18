# The grid of bodies (Engine/Source/Runtime/Physics/grid.bend) against looking at every one: the same solids, in the
# same order, wherever the asker stands.
#
# Limits now:
# - 120 bodies thrown over 140 m (the grid repeats every 64) by a fixed rule, asked from beside 40 of them; not proven for all.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/quat.bend as Q
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../Engine/Source/Runtime/Physics/solid.bend as So
import ../../Engine/Source/Runtime/Physics/bodies.bend as B
import ../../Engine/Source/Runtime/Physics/grid.bend as G
import ../../Engine/Source/Runtime/Engine/Components/collider.bend as Col

type Check is Data:
  Check{name: String, ok: Bool}

# A number from 0 to 1 that looks like chance and is the same on every run.
def chance(+i: U32, +k: U32) -> F32:
  (U32.to_f32((((i * 7919 + k * 104729 + i * i * 31) * 2654435 : U32) % 1000 : U32)) / 1000.0 : F32)

# Boxes, from a hand wide to a floor 12 m long, turned any way, some over others.
def actor(+i: U32, +x: F32, +z: F32) -> S.Actor:
  +wide = Bool.pick(F32, U32.is_eq((i % 9 : U32), 0), 12.0, (0.2 + chance(i, 4) : F32))
  S.with_components(S.actor("B", Tr.with_rotation(Tr.at(V.Vector{(x + chance(i, 1) * 140.0 - 70.0 : F32), (chance(i, 2) * 3.0 : F32), (z + chance(i, 3) * 140.0 - 70.0 : F32)}), Q.axis_angle(V.Vector{0.3, 1.0, 0.1}, (chance(i, 5) * 6.0 : F32))), S.Hidden{}),
    [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.5, 0.0}, Sh.Shape.Box{V.Vector{wide, 1.0, 0.8}}}}])

def actors(n: Nat, +x: F32, +z: F32) -> List<&2, S.Actor>:
  match n:
    case 0n:
      []
    case 1n++m:
      actor(U32.from_nat(m), x, z) <> actors(m, x, z)

def scene(+x: F32, +z: F32) -> S.Scene:
  S.scene(actors(120n, x, z))

# The grid with every item in the list that is always looked at.
def whole(g: G.Grid<B.Body>) -> G.Grid<B.Body>:
  match g:
    case G.Grid{+xs, _, _}:
      G.Grid{xs, xs, G.Empty{}}

def same(a: List<&2, So.Solid>, b: List<&2, So.Solid>) -> Bool:
  match a:
    case Nil{}:
      match b:
        case Nil{}:
          True{}
        case _:
          False{}
    case x <> s:
      match b:
        case Nil{}:
          False{}
        case y <> t:
          (F32.is_lt(V.dist(So.center(x), So.center(y)), 0.0001) && same(s, t))

# Beside body i.
def from_place(+i: U32, +x: F32, +z: F32) -> Pl.Place:
  Pl.at(V.Vector{(x + chance(i, 1) * 140.0 - 69.5 : F32), 0.0, (z + chance(i, 3) * 140.0 - 70.3 : F32)})

def asked(+g: G.Grid<B.Body>, +s: S.Scene, +p: Pl.Place, +half: V.Vector) -> List<&2, So.Solid>:
  B.among(g, s, Id.none(), p, V.Vector{0.0, 0.85, 0.0}, half)

def agree(n: Nat, +g: G.Grid<B.Body>, +s: S.Scene, +x: F32, +z: F32, +half: V.Vector) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n++m:
      +p = from_place(U32.from_nat(m), x, z)
      (same(asked(g, s, p, half), asked(whole(g), s, p, half)) && agree(m, g, s, x, z, half))

def everywhere(+x: F32, +z: F32, +half: V.Vector) -> Bool:
  +s = scene(x, z)
  agree(40n, B.crowd(s), s, x, z, half)

# How many the grid hands over to be measured.
def handed(+x: F32, +z: F32) -> U32:
  U32.from_nat(List.length(&2, G.Item<B.Body>, G.near(B.Body, B.crowd(scene(x, z)), from_place(3, x, z), 1.1)))

def met(n: Nat, +g: G.Grid<B.Body>, +s: S.Scene) -> U32:
  match n:
    case 0n:
      0
    case 1n++m:
      (U32.from_nat(List.length(&2, So.Solid, asked(g, s, from_place(U32.from_nat(m), 0.0, 0.0), V.Vector{1.1, 1.8, 1.1}))) + met(m, g, s) : U32)

def checks() -> List<&2, Check>:
  +step : V.Vector = V.Vector{1.1, 1.8, 1.1}
  [Check{"a step meets the same solids with the grid as with every body", everywhere(0.0, 0.0, step)},
   Check{"and over the corner of four cells of the World", everywhere(1024.0, 1024.0, step)},
   Check{"and west and north of the origin", everywhere((0.0 - 3000.0 : F32), (0.0 - 1024.0 : F32), step)},
   Check{"and for someone as wide as a house", everywhere(1024.0, 0.0, V.Vector{9.0, 9.0, 9.0})},
   Check{"and for someone wider than the grid", everywhere(0.0, 0.0, V.Vector{40.0, 9.0, 40.0})},
   Check{"there are solids to meet in those places", U32.is_gt(met(40n, B.crowd(scene(0.0, 0.0)), scene(0.0, 0.0)), 20)},
   Check{"few of the 120 are looked at", U32.is_lt(handed(0.0, 0.0), 40)}]
