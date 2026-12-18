# Lod: how often a character takes a new pose, by how big it is in the picture. "Level of detail",
# for motion: Engine/Source/Runtime/Landscape/lod.bend is the ground's.
#
# A pose is most of what a character costs. The ones that are biggest in the picture take one in every
# frame: all of them when there are no more than full(), and in a crowd those of them that are also
# near. Each of the others takes fewer, and the GPU mixes the last two, so it still moves in every
# frame (Engine/Source/Runtime/Renderer/frame/crowd.bend). Unreal does the same: its Animation Budget Allocator ranks
# characters and poses the first ones more often, and mixes between two poses for the others.
#
#   size(tall, far)        how big a character is in the picture: 1 is as tall as the picture
#   level(size, quick)     0: a pose in every frame; 1: a quick clip far away; 2 to 5: often,
#                          sometimes, seldom, rarely
#   wait(level)            seconds from a pose to the next
#   quick(clip)            does it move too fast to take few poses?
#   rank, bar              which ones are the biggest
#
# The levers, all here: full(), close(), big(), middle(), small(), the five rates, quick_turn() and
# margin(). A phone, or a choice of quality, is other values of them.
#
# Where the values come from: every bone of 40 mannequins walking, as the picture shows it and as the pose
# of the moment puts it, compared in every frame (Engine/Docs/references/characters.md). The worst bone, the toes
# as they meet the ground, is wrong by about two points of a picture 900 points high at the near end of
# each level, and the rest by much less:
#
#   level   from    poses a second   half wrong by at most   the worst   a point there
#   2       10 m    20               3 mm                    31 mm       13 mm
#   3       16 m    15               5 mm                    41 mm       20 mm
#   4       22 m    10               12 mm                   62 mm       28 mm
#   5       60 m    5                46 mm                   145 mm      77 mm
#
# A quick clip is not measured so: see quick_turn().
#
# Limits now:
# - The values are the same on every machine: nothing measures how long a frame takes, as Unreal's
#   budget does.
# - Every character has all its bones at any distance: leaving out the fingers and the helper bones was
#   tried, and saves too little (Engine/Docs/references/characters.md).
# - In a crowd, a person closer than 10 m that is not one of the biggest full() takes 20 poses a second
#   however close.

import Base
import ../Core/quat.bend as Q
import ../Engine/Scene/camera.bend as Cam
import ./clip.bend as C

# ---------- The levers ----------

# How many characters, the biggest in the picture, take a pose in every frame. With more than these in
# the picture, those of them smaller than close() take fewer too.
def full() -> U32: 20

# A person of 1.7 m at 10 m. Farther, a pose in every frame is not seen: at 20 a second the worst bone is
# two points off, and half of them a fifth of one.
def close() -> F32: 0.147

# The sizes where the level changes: a person of 1.7 m at 16 m, at 22 m and at 60 m.
def big() -> F32: 0.092
def middle() -> F32: 0.067
def small() -> F32: 0.0245

# Poses a second of levels 1 (a quick clip) and 2, 3, 4 and 5.
def hurried() -> F32: 30.0
def often() -> F32: 20.0
def sometimes() -> F32: 15.0
def seldom() -> F32: 10.0
def rarely() -> F32: 5.0

# The level of a character nothing is known of: the one with the fewest poses.
def coarsest() -> U32: 5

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

# A quick clip is posed in every frame for as long as another would be at level 2 or 3. Level 2 starts
# at close(): nearer, a character not posed in every frame is one of a crowd.
def level(+size: F32, quick: Bool) -> U32:
  match quick:
    case True{}:
      Lod.pick(F32.is_ge(size, middle()), 0, 1)
    case False{}:
      Lod.pick(F32.is_ge(size, big()), 2, Lod.pick(F32.is_ge(size, middle()), 3, Lod.pick(F32.is_ge(size, small()), 4, 5)))

# The level of a character that is at `old` now.
def next_level(+old: U32, +size: F32, +quick: Bool) -> U32:
  U32.min(U32.max(old, level((size * margin() : F32), quick)), level(size, quick))

def wait(+level: U32) -> F32:
  match level:
    case 0:
      0.0
    case 1:
      (1.0 / hurried() : F32)
    case 2:
      (1.0 / often() : F32)
    case 3:
      (1.0 / sometimes() : F32)
    case 4:
      (1.0 / seldom() : F32)
    case _:
      (1.0 / rarely() : F32)

# The part of its first wait that character i waits, so that those that came into the picture at once
# do not all take their poses in the same frames: multiples of the golden ratio fall evenly.
def stagger(+i: U32) -> F32:
  +x = (U32.to_f32((i % 1024 : U32)) * 0.618034 : F32)
  (1.0 - (x - F32.floor(x)) : F32)

# ---------- The biggest ----------

# The biggest sizes so far, the smallest of them first, how many more there is room for, and whether one
# was left out: a crowd.
type Biggest is Data:
  Biggest{room: U32, sizes: List<&2, F32>, crowd: Bool}

def none() -> Biggest:
  Biggest{full(), Nil{}, False{}}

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
  Biggest{+room, +xs, +crowd} = b
  match room:
    case 0:
      Biggest{0, Lod.in_full(xs, x), True{}}
    case _:
      Biggest{(room - 1 : U32), Lod.put(xs, x), crowd}

def Lod.first(xs: List<&2, F32>) -> F32:
  match xs:
    case Nil{}:
      0.0
    case h <> _:
      h

# The size from which a character takes a pose in every frame. While none was left out, all do; in a
# crowd, the biggest that are close.
def bar(b: Biggest) -> F32:
  Biggest{_, xs, crowd} = b
  Bool.pick(F32, crowd, F32.max(close(), Lod.first(xs)), 0.0)

# How big a character counts for its rank: a little more when it is one of the biggest already.
def weight(+size: F32, was: Bool) -> F32:
  (size * Bool.pick(F32, was, margin(), 1.0) : F32)

# ---------- Quick clips ----------

# Two turns `seconds` apart: is the angle between them more than quick_turn() makes? The product of two
# turns is the cosine of half the angle.
def Lod.turns_fast(+a: Q.Quat, +b: Q.Quat, +seconds: F32) -> Bool:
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
