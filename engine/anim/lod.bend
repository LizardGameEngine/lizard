# Lod: how often a character takes a new pose, by how big it is in the picture. "Level of detail",
# for motion: engine/terrain/lod.bend is the ground's.
#
# A pose is most of what a character costs. The ones that are biggest in the picture take one in every
# frame. Each of the others takes fewer, and the GPU mixes the last two, so it still moves in every
# frame (engine/render/frame/crowd.bend). Unreal does the same: its Animation Budget Allocator ranks
# characters and poses the first ones more often, and mixes between two poses for the others.
#
#   size(tall, far)        how big a character is in the picture: 1 is as tall as the picture
#   level(size, quick)     0: a pose in every frame; 1, 2 and 3: often, sometimes, seldom
#   wait(level)            seconds from a pose to the next
#   quick(clip)            does it move too fast to take few poses?
#   rank, bar              which ones are the biggest
#
# The levers, all here: full(), big(), middle(), the three rates, quick_turn() and margin(). A phone, or a
# choice of quality, is other values of them.
#
# Where the values come from: every bone of 40 mannequins walking, as the picture shows it and as the pose
# of the moment puts it, compared in every frame (docs/references/characters.md). With 30, 15 and 10
# poses a second half of them are wrong by 1, 5 and 12 mm or less; the worst, the toes as they meet the
# ground, by 18, 41 and 62 mm. In a picture 900 points high a point is 20 mm at 16 m and 28 mm at 22 m.
#
# Limits now:
# - The values are the same on every machine: nothing measures how long a frame takes, as Unreal's
#   budget does.
# - Every character has all its bones at any distance: leaving out the fingers and the helper bones was
#   tried, and saves too little (docs/references/characters.md).
# - Away from the biggest ones, a person closer than 16 m takes 30 poses a second however close.

import Base
import ../core/quat.bend as Q
import ../scene/camera.bend as Cam
import ./clip.bend as C

# ---------- The levers ----------

# How many characters, the biggest in the picture, take a pose in every frame.
def full() -> U32: 20

# The sizes where the level changes: a person of 1.7 m at 16 m, and at 22 m.
def big() -> F32: 0.092
def middle() -> F32: 0.067

# Poses a second of levels 1, 2 and 3.
def often() -> F32: 30.0
def sometimes() -> F32: 15.0
def seldom() -> F32: 10.0

# A clip where some bone turns faster than this, in radians a second, is quick. The walk gets to 5 and
# the library's swim to 9.6; its run, roll and punches are over 30, and 30 poses a second leave them
# wrong by 7 to 24 cm.
def quick_turn() -> F32: 10.0

# How much bigger a character must be to go to a finer level than to stay in it, so that one at the
# border does not go back and forth.
def margin() -> F32: 1.1

# ---------- Size and level ----------

# `far`: meters from the eye to its middle.
def size(+tall: F32, +far: F32) -> F32:
  (tall / (2.0 * F32.max(far, Cam.near()) * F32.tan((Cam.fov() / 2.0 : F32))) : F32)

def Lod.pick(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

# A quick clip is posed in every frame for as long as another would be at level 1 or 2.
def level(+size: F32, quick: Bool) -> U32:
  match quick:
    case True{}:
      Lod.pick(F32.is_ge(size, middle()), 0, 1)
    case False{}:
      Lod.pick(F32.is_ge(size, big()), 1, Lod.pick(F32.is_ge(size, middle()), 2, 3))

# The level of a character that is at `old` now.
def next_level(+old: U32, +size: F32, +quick: Bool) -> U32:
  U32.min(U32.max(old, level((size * margin() : F32), quick)), level(size, quick))

def wait(+level: U32) -> F32:
  match level:
    case 0:
      0.0
    case 1:
      (1.0 / often() : F32)
    case 2:
      (1.0 / sometimes() : F32)
    case _:
      (1.0 / seldom() : F32)

# The part of its first wait that character i waits, so that those that came into the picture at once
# do not all take their poses in the same frames: multiples of the golden ratio fall evenly.
def stagger(+i: U32) -> F32:
  +x = (U32.to_f32((i % 1024 : U32)) * 0.618034 : F32)
  (1.0 - (x - F32.floor(x)) : F32)

# ---------- The biggest ----------

# The biggest sizes so far, the smallest of them first, and how many more there is room for.
type Biggest is Data:
  Biggest{room: U32, sizes: List<&2, F32>}

def none() -> Biggest:
  Biggest{full(), Nil{}}

def Lod.put(xs: List<&2, F32>, +x: F32) -> List<&2, F32>:
  match xs:
    case Nil{}:
      [x]
    case +h <> +t:
      Bool.pick(List<&2, F32>, F32.is_le(x, h), x <> h <> t, h <> Lod.put(t, x))

def Lod.put_if(bigger: Bool, xs: List<&2, F32>, +x: F32) -> List<&2, F32>:
  match bigger:
    case True{}:
      Lod.put(xs, x)
    case False{}:
      xs

# The smallest goes out when a bigger one comes in.
def Lod.in_full(xs: List<&2, F32>, +x: F32) -> List<&2, F32>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> +t:
      Bool.pick(List<&2, F32>, F32.is_gt(x, h), Lod.put_if(F32.is_gt(x, h), t, x), h <> t)

def rank(b: Biggest, +x: F32) -> Biggest:
  Biggest{+room, +xs} = b
  match room:
    case 0:
      Biggest{0, Lod.in_full(xs, x)}
    case _:
      Biggest{(room - 1 : U32), Lod.put(xs, x)}

def Lod.first(xs: List<&2, F32>) -> F32:
  match xs:
    case Nil{}:
      0.0
    case h <> _:
      h

# The size from which a character is one of the biggest. While there is room, all are.
def bar(b: Biggest) -> F32:
  Biggest{room, xs} = b
  Bool.pick(F32, U32.is_eq(room, 0), Lod.first(xs), 0.0)

# How big a character counts for its rank: a little more when it is one of the biggest already.
def weight(+size: F32, was: Bool) -> F32:
  (size * Bool.pick(F32, was, margin(), 1.0) : F32)

# ---------- Quick clips ----------

# Two turns `seconds` apart: is the angle between them more than quick_turn() makes? The product of two
# turns is the cosine of half the angle.
def Lod.turns_fast(+a: Q.Q, +b: Q.Q, +seconds: F32) -> Bool:
  F32.is_lt(F32.abs(Q.dot(a, b)), F32.cos(F32.min((quick_turn() * seconds / 2.0 : F32), (Q.pi() / 2.0 : F32))))

def Lod.quick_keys(ks: List<&2, C.Turn>, +before: C.Turn) -> Bool:
  match ks:
    case Nil{}:
      False{}
    case +h <> t:
      (Lod.turns_fast(C.turn_rotation(before), C.turn_rotation(h), (C.turn_time(h) - C.turn_time(before) : F32)) || Lod.quick_keys(t, h))

def Lod.quick_turns(ks: List<&2, C.Turn>) -> Bool:
  match ks:
    case Nil{}:
      False{}
    case h <> t:
      Lod.quick_keys(t, h)

def Lod.quick_track(tr: C.Track) -> Bool:
  match tr:
    case C.Turns{_, ks}:
      Lod.quick_turns(ks)
    case C.Shifts{_, _}:
      False{}

def Lod.quick_tracks(ts: List<&2, C.Track>) -> Bool:
  match ts:
    case Nil{}:
      False{}
    case h <> t:
      (Lod.quick_track(h) || Lod.quick_tracks(t))

# It looks at every key of the clip: once for a clip, not in every frame.
def quick(c: C.Clip) -> Bool:
  Lod.quick_tracks(C.tracks(c))
