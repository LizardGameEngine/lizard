# Landscape: the ground of hills an actor puts in place of the World's flat one, in meters. The name
# is Unreal's (ALandscape, its Landscape module); the hills themselves are Engine/Source/Runtime/Landscape/, the
# system that reads this component.
#
#   endless  the ground goes on everywhere: it has no side and no border, and size is kept only for
#            when this is off
#   size     the side of the square of ground it covers, centered on its actor
#   height   how high the highest hill can be above the lowest ground
#   hill     how wide a hill is: from one top to the next, about
#
# A new Landscape is endless: the World is a planet to walk across, not a board. Unity's Terrain has
# the same two sizes (Terrain Width and Length, and Height); the hill's width is the scale every
# noise generator asks for. What the hills look like with these numbers is Engine/Source/Runtime/Landscape/height.bend.
#
# Limits now:
# - One kind of hill: no mountains, cliffs, rivers or plains of their own.
# - The side is at most 512 m: a larger ground is an endless one.
# - Endless ground has the same hills everywhere.

import Base

type Landscape is Data:
  Landscape{size: F32, height: F32, hill: F32, endless: Bool}

def size(+l: Landscape) -> F32:
  Landscape{s, _, _, _} = l
  s

def height(+l: Landscape) -> F32:
  Landscape{_, h, _, _} = l
  h

def hill(+l: Landscape) -> F32:
  Landscape{_, _, w, _} = l
  w

def is_endless(+l: Landscape) -> Bool:
  Landscape{_, _, _, e} = l
  e

def with_endless(+l: Landscape, +e: Bool) -> Landscape:
  Landscape{s, h, w, _} = l
  Landscape{s, h, w, e}

# The smallest side is one square of ground (Engine/Source/Runtime/Landscape/patch.bend).
def size_min() -> F32: 64.0
def size_max() -> F32: 512.0

# Actors are placed to be seen from as far as Engine/Source/Runtime/Engine/Scene/camera.bend's far, so nothing is higher.
def height_max() -> F32: 2000.0

# The narrowest hill still has a point every meter on its smaller shapes; the widest is one of the
# World's cells (Engine/Source/Runtime/Core/place.bend).
def hill_min() -> F32: 16.0
def hill_max() -> F32: 1024.0

# A new Landscape: endless, or four squares a side when that is taken off it, with hills twice as wide as a square and a little more than
# three stories high. Its steepest slope is far from what stops a character
# (Engine/Source/Runtime/Physics/solid.bend's steepest), and Tests/terrain/ measures it.
def new() -> Landscape:
  Landscape{256.0, 12.0, 128.0, True{}}

# ---------- Its numbers ----------

# The names, in the order an editor shows them; a number is known by its place among them.
def names() -> List<&2, String>:
  ["Size", "Height", "Hill size"]

def value(+l: Landscape, +n: U32) -> F32:
  match n:
    case 0:
      size(l)
    case 1:
      height(l)
    case _:
      hill(l)

def least(+n: U32) -> F32:
  match n:
    case 0:
      size_min()
    case 1:
      0.0
    case _:
      hill_min()

def most(+n: U32) -> F32:
  match n:
    case 0:
      size_max()
    case 1:
      height_max()
    case _:
      hill_max()

def Landscape.set(+l: Landscape, +n: U32, +x: F32) -> Landscape:
  Landscape{+s, +h, +w, e} = l
  match n:
    case 0:
      Landscape{x, h, w, e}
    case 1:
      Landscape{s, x, w, e}
    case _:
      Landscape{s, h, x, e}

# The side and a hill's width are whole meters: the ground has a point on every meter of the World.
def Landscape.whole(+n: U32, +x: F32) -> F32:
  match n:
    case 1:
      x
    case _:
      F32.floor((x + 0.5 : F32))

# The land with its number n set to x, or to the nearest it can be.
def with_number(+l: Landscape, +n: U32, +x: F32) -> Landscape:
  Landscape.set(l, n, F32.clamp(Landscape.whole(n, x), least(n), most(n)))
