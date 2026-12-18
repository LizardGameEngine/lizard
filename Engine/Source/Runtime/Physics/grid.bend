# Grid: which bodies are near a point, without asking every one.
#
# The World's ground is cut in squares of `side()` meters. A body no larger than a square goes in the
# one its middle is in; a larger one (a floor, a house) goes in a list of its own that is always
# looked at. What is near a point is then in the few squares around it. With every character looking
# at every body, the work grows with the square of how many there are; with this, the work of one
# depends on who is beside it.
#
# The squares repeat: 32 of them along X and along Z, 64 m, and after them the same ones again (as
# the ground's levels do, Engine/Source/Runtime/Landscape/lod.bend). So there are never more than 1,024 and none is
# kept for empty ground; a body 64 m away comes up as if it were near and the caller's own distance
# check drops it.
#
#   of(xs)               the grid of a list of items, each with where it is and how far it reaches
#   near(g, p, far)      those that may touch something within `far` meters of p, each once
#
# It is made again every tick, from where actors are: nothing is remembered and nothing has to be
# kept in step.
#
# References: Engine/Docs/references/characters.md.
#
# Limits now:
# - Squares on the ground, not cubes: people on every floor of a tower share the same ones.
# - Many bodies in one square all look at each other, as without it.
# - An actor that looks farther than 29 m around itself looks at everything.

import Base
import ../Core/vector.bend as V
import ../Core/place.bend as Pl

# One square holds a person: judged by eye. Smaller, and a step looks at more of them; larger, and
# each holds more people. A cell of the World (1,024 m) is a whole number of turns
# of the grid, so the squares go on over its border.
def side() -> F32: 2.0

def Grid.turn() -> U32: 32

# An item, its number in the list, where its middle is and how far it goes from there.
type Item<-T: Data> is Data:
  Item{n: U32, at: Pl.Place, reach: F32, it: T}

# A tree with one leaf for a square: 5 levels along X and 5 along Z.
type Squares<-T: Data> is Data:
  Empty{}
  Leaf{items: List<&2, Item<T>>}
  Fork{lo: Squares<T>, hi: Squares<T>}

type Grid<-T: Data> is Data:
  Grid{all: List<&2, Item<T>>, large: List<&2, Item<T>>, squares: Squares<T>}

def all(-T: Data, g: Grid<T>) -> List<&2, Item<T>>:
  match g:
    case Grid{xs, _, _}:
      xs

# ---------- Squares ----------

# The number of the square a coordinate is in, from 0 to 31. `v` is in meters inside a cell of the
# World; up to a cell before it is fine too.
def Grid.square(+v: F32) -> U32:
  (F32.to_u32(((v + Pl.size()) / side() : F32)) % Grid.turn() : U32)

# A square's way down the tree: ten bits.
def Grid.key(+x: U32, +z: U32) -> U32:
  ((x % Grid.turn()) * Grid.turn() + (z % Grid.turn()) : U32)

def Grid.levels() -> Nat: 10n

def Grid.odd(+k: U32) -> Bool:
  U32.is_eq((k % 2 : U32), 1)

def Grid.put(-T: Data, n: Nat, q: Squares<T>, hi: Bool, +k: U32, i: Item<T>) -> Squares<T>:
  match n:
    case 0n:
      match q:
        case Leaf{xs}:
          Leaf{i <> xs}
        case _:
          Leaf{[i]}
    case 1n+m:
      match q:
        case Fork{a, b}:
          match hi:
            case True{}:
              Fork{a, Grid.put(T, m, b, Grid.odd((k / 2 : U32)), (k / 2 : U32), i)}
            case False{}:
              Fork{Grid.put(T, m, a, Grid.odd((k / 2 : U32)), (k / 2 : U32), i), b}
        case _:
          match hi:
            case True{}:
              Fork{Empty{}, Grid.put(T, m, Empty{}, Grid.odd((k / 2 : U32)), (k / 2 : U32), i)}
            case False{}:
              Fork{Grid.put(T, m, Empty{}, Grid.odd((k / 2 : U32)), (k / 2 : U32), i), Empty{}}

def Grid.onto(-T: Data, xs: List<&2, Item<T>>, rest: List<&2, Item<T>>) -> List<&2, Item<T>>:
  match xs:
    case Nil{}:
      rest
    case h <> t:
      Grid.onto(T, t, h <> rest)

# What is in one square, put before `rest`.
def Grid.get(-T: Data, n: Nat, q: Squares<T>, hi: Bool, +k: U32, rest: List<&2, Item<T>>) -> List<&2, Item<T>>:
  match n:
    case 0n:
      match q:
        case Leaf{xs}:
          Grid.onto(T, xs, rest)
        case _:
          rest
    case 1n+m:
      match q:
        case Fork{a, b}:
          match hi:
            case True{}:
              Grid.get(T, m, b, Grid.odd((k / 2 : U32)), (k / 2 : U32), rest)
            case False{}:
              Grid.get(T, m, a, Grid.odd((k / 2 : U32)), (k / 2 : U32), rest)
        case _:
          rest

# ---------- Made ----------

def Grid.with(-T: Data, small: Bool, g: Grid<T>, +i: Item<T>, +k: U32) -> Grid<T>:
  match small:
    case True{}:
      match g:
        case Grid{xs, large, q}:
          Grid{xs, large, Grid.put(T, Grid.levels(), q, Grid.odd(k), k, i)}
    case False{}:
      match g:
        case Grid{xs, large, q}:
          Grid{xs, i <> large, q}

def Grid.add(-T: Data, g: Grid<T>, +i: Item<T>) -> Grid<T>:
  Item{_, +at, +reach, _} = i
  Grid.with(T, F32.is_le(reach, (side() / 2.0 : F32)), g, i, Grid.key(Grid.square(V.x(Pl.local(at))), Grid.square(V.z(Pl.local(at)))))

def Grid.fill(-T: Data, xs: List<&2, Item<T>>, g: Grid<T>) -> Grid<T>:
  match xs:
    case Nil{}:
      g
    case +h <> t:
      Grid.fill(T, t, Grid.add(T, g, h))

def of(-T: Data, +xs: List<&2, Item<T>>) -> Grid<T>:
  Grid.fill(T, xs, Grid{xs, Nil{}, Empty{}})

# ---------- Asked ----------

def Grid.row(-T: Data, n: Nat, +q: Squares<T>, +x: U32, +z: U32, rest: List<&2, Item<T>>) -> List<&2, Item<T>>:
  match n:
    case 0n:
      rest
    case 1n+m:
      +k = Grid.key(x, z)
      Grid.row(T, m, q, x, (z + 1 : U32), Grid.get(T, Grid.levels(), q, Grid.odd(k), k, rest))

def Grid.rows(-T: Data, n: Nat, +q: Squares<T>, +x: U32, +z: U32, +nz: U32, rest: List<&2, Item<T>>) -> List<&2, Item<T>>:
  match n:
    case 0n:
      rest
    case 1n+m:
      Grid.rows(T, m, q, (x + 1 : U32), z, nz, Grid.row(T, U32.to_nat(nz), q, x, z, rest))

# How many squares there are from coordinate a to b, with both ends.
def Grid.span(+a: F32, +b: F32) -> U32:
  (F32.to_u32((F32.floor((b / side() : F32)) - F32.floor((a / side() : F32)) : F32)) + 1 : U32)

def Grid.around(-T: Data, wide: Bool, g: Grid<T>, +x: F32, +z: F32, +r: F32) -> List<&2, Item<T>>:
  match wide:
    case True{}:
      all(T, g)
    case False{}:
      match g:
        case Grid{_, large, q}:
          Grid.rows(T, U32.to_nat(Grid.span((x - r : F32), (x + r : F32))), q, Grid.square((x - r : F32)), Grid.square((z - r : F32)), Grid.span((z - r : F32), (z + r : F32)), large)

# Every item that may touch something within `far` meters of p, each once, in no order. Some are
# not near: they are for the caller to measure. An item goes past its square by half of one.
def near(-T: Data, g: Grid<T>, +p: Pl.Place, +far: F32) -> List<&2, Item<T>>:
  +r = (far + side() / 2.0 : F32)
  Grid.around(T, F32.is_gt(r, ((U32.to_f32(Grid.turn()) / 2.0 - 1.0) * side() : F32)), g, V.x(Pl.local(p)), V.z(Pl.local(p)), r)
