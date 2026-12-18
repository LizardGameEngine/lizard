# Clip: an animation, as keys in time.
#
# A clip holds tracks. Each track drives one bone:
# - Turns   the bone's local rotation over time (most tracks)
# - Shifts  the bone's local position over time (the hips' bounce, root
#           motion)
# Keys are (time in seconds, value), in order. Between two keys a rotation
# moves along the shortest arc (Q.slerp) and a position along a straight
# line, as glTF's LINEAR sampler does. A clip that loops (a walk) starts
# again from 0 past its length; one that plays once (a throw) holds its
# last key.
#
# sample() turns a clip and a time into a pose: start from a base pose
# (usually the rest pose) and overwrite what each track drives. Bones
# without a track keep the base. This is stage 1 of Gregory's animation
# pipeline ("extract the poses from the clips").
#
# A clip also says the speed (m/s) at which its feet do not slide; the
# animator plays it faster or slower to match the character's speed.
#
# Limits now:
# - Linear keys only (glTF's STEP and CUBICSPLINE are not read).
# - Finding the keys around a time walks the track from the start: the longer the clip, the more its
#   end costs.
# - Only rotation and position: no scale tracks.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ./pose.bend as P

type Turn is Data:
  Turn{time: F32, rotation: Q.Quat}

type Shift is Data:
  Shift{time: F32, position: V.Vector}

type Track is Data:
  Turns{bone: U32, turns: List<&2, Turn>}
  Shifts{bone: U32, shifts: List<&2, Shift>}

type Clip is Data:
  Clip{name: String, seconds: F32, speed: F32, loop: Bool, tracks: List<&2, Track>}

def name(c: Clip) -> String:
  Clip{n, _, _, _, _} = c
  n

def seconds(c: Clip) -> F32:
  Clip{_, s, _, _, _} = c
  s

def speed(c: Clip) -> F32:
  Clip{_, _, v, _, _} = c
  v

def tracks(c: Clip) -> List<&2, Track>:
  Clip{_, _, _, _, ts} = c
  ts

def loops(c: Clip) -> Bool:
  Clip{_, _, _, l, _} = c
  l

def turn_time(k: Turn) -> F32:
  Turn{t, _} = k
  t

def turn_rotation(k: Turn) -> Q.Quat:
  Turn{_, r} = k
  r

def shift_time(k: Shift) -> F32:
  Shift{t, _} = k
  t

def shift_position(k: Shift) -> V.Vector:
  Shift{_, p} = k
  p

# Time inside the loop: 0 ≤ t < seconds.
def wrap(+t: F32, +seconds: F32) -> F32:
  (t - seconds * F32.floor((t / F32.max(seconds, 0.0001) : F32)) : F32)

# How far t is from a to b, from 0 to 1.
def between(+t: F32, +a: F32, +b: F32) -> F32:
  F32.clamp(((t - a) / F32.max((b - a : F32), 0.000001) : F32), 0.0, 1.0)

# Rotations
# =========

# The rotation at time t, from key h and the keys after it.
# `before`: t comes before the key n, so it is between h and n; if not, the keys after n are looked at.
def Clip.turn_between(rest: List<&2, Turn>, before: Bool, +h: Turn, +n: Turn, +t: F32) -> Q.Quat:
  match rest:
    case Nil{}:
      match before:
        case True{}:
          Q.slerp(turn_rotation(h), turn_rotation(n), between(t, turn_time(h), turn_time(n)))
        case False{}:
          turn_rotation(n)
    case +m <> more:
      match before:
        case True{}:
          Q.slerp(turn_rotation(h), turn_rotation(n), between(t, turn_time(h), turn_time(n)))
        case False{}:
          Clip.turn_between(more, F32.is_lt(t, turn_time(m)), n, m, t)

def turn_from(ks: List<&2, Turn>, +h: Turn, +t: F32) -> Q.Quat:
  match ks:
    case Nil{}:
      turn_rotation(h)
    case +n <> rest:
      Clip.turn_between(rest, F32.is_lt(t, turn_time(n)), h, n, t)

def turn_at(ks: List<&2, Turn>, +t: F32) -> Q.Quat:
  match ks:
    case Nil{}:
      Q.identity()
    case h <> rest:
      turn_from(rest, h, t)

# Positions
# =========

def lerp3(a: V.Vector, b: V.Vector, +t: F32) -> V.Vector:
  V.Vector{ax, ay, az} = a
  V.Vector{bx, by, bz} = b
  V.Vector{F32.lerp(ax, bx, t), F32.lerp(ay, by, t), F32.lerp(az, bz, t)}

def Clip.shift_between(rest: List<&2, Shift>, before: Bool, +h: Shift, +n: Shift, +t: F32) -> V.Vector:
  match rest:
    case Nil{}:
      match before:
        case True{}:
          lerp3(shift_position(h), shift_position(n), between(t, shift_time(h), shift_time(n)))
        case False{}:
          shift_position(n)
    case +m <> more:
      match before:
        case True{}:
          lerp3(shift_position(h), shift_position(n), between(t, shift_time(h), shift_time(n)))
        case False{}:
          Clip.shift_between(more, F32.is_lt(t, shift_time(m)), n, m, t)

def shift_from(ks: List<&2, Shift>, +h: Shift, +t: F32) -> V.Vector:
  match ks:
    case Nil{}:
      shift_position(h)
    case +n <> rest:
      Clip.shift_between(rest, F32.is_lt(t, shift_time(n)), h, n, t)

def shift_at(ks: List<&2, Shift>, +t: F32) -> V.Vector:
  match ks:
    case Nil{}:
      V.Vector{0.0, 0.0, 0.0}
    case h <> rest:
      shift_from(rest, h, t)

# Sampling
# ========

# The bone a track drives.
def track_bone(tr: Track) -> U32:
  match tr:
    case Turns{b, _}:
      b
    case Shifts{b, _}:
      b

# A bone as its track has it at time t.
def Clip.driven(tr: Track, old: Tr.Transform, +t: F32) -> Tr.Transform:
  match tr:
    case Turns{_, ks}:
      Tr.with_rotation(old, turn_at(ks, t))
    case Shifts{_, ks}:
      Tr.with_position(old, shift_at(ks, t))

# Does the next track drive bone i?
def Clip.next_is(ts: List<&2, Track>, +i: U32) -> Bool:
  match ts:
    case Nil{}:
      False{}
    case h <> _:
      U32.is_eq(track_bone(h), i)

# The pose and the tracks walked together: a bone may have a track of each kind. Past the last track
# the pose is as it was.
def Clip.apply_go(ts: List<&2, Track>, ls: List<&2, Tr.Transform>, here: Bool, +i: U32, +t: F32) -> List<&2, Tr.Transform>:
  match ts:
    case Nil{}:
      ls
    case +h <> +rest:
      match ls:
        case Nil{}:
          Nil{}
        case l <> lt:
          match here:
            case False{}:
              l <> Clip.apply_go(h <> rest, lt, U32.is_eq(track_bone(h), (i + 1 : U32)), (i + 1 : U32), t)
            case True{}:
              Clip.apply_go(rest, Clip.driven(h, l, t) <> lt, Clip.next_is(rest, i), i, t)

def Clip.before(a: Track, b: Track) -> Bool:
  U32.is_le(track_bone(a), track_bone(b))

def Clip.in_order(ts: List<&2, Track>, +least: U32) -> Bool:
  match ts:
    case Nil{}:
      True{}
    case h <> t:
      +b = track_bone(h)
      (U32.is_le(least, b) && Clip.in_order(t, b))

def Clip.ordered_if(already: Bool, ts: List<&2, Track>) -> List<&2, Track>:
  match already:
    case True{}:
      ts
    case False{}:
      List.sort(~Track, ~Clip.before, ts)

def Clip.ordered(+ts: List<&2, Track>) -> List<&2, Track>:
  Clip.ordered_if(Clip.in_order(ts, 0), ts)

# The clip with its tracks in the skeleton's order, so sample() does not put them in order each time.
def ordered(c: Clip) -> Clip:
  Clip{n, s, v, l, ts} = c
  Clip{n, s, v, l, Clip.ordered(ts)}

# The time inside the clip: wrapped for a clip that loops, held at the
# end for one that plays once.
def inside(loop: Bool, +t: F32, +seconds: F32) -> F32:
  match loop:
    case True{}:
      wrap(t, seconds)
    case False{}:
      F32.clamp(t, 0.0, seconds)

def Clip.sampled(+ts: List<&2, Track>, base: P.Pose, +t: F32) -> P.Pose:
  P.Pose{Clip.apply_go(ts, P.locals(base), Clip.next_is(ts, 0), 0, t)}

# The pose of a clip at time t (in seconds), on top of a base pose: one walk of it for every track.
def sample(+c: Clip, +base: P.Pose, +t: F32) -> P.Pose:
  Clip.sampled(Clip.ordered(tracks(c)), base, inside(loops(c), t, seconds(c)))

# The bones a clip drives (for the laws: a clip must drive only bones that exist, and a bone at most
# once per kind of track).
def bones_go(ts: List<&2, Track>) -> List<&2, U32>:
  match ts:
    case Nil{}:
      Nil{}
    case h <> rest:
      track_bone(h) <> bones_go(rest)

def bones(c: Clip) -> List<&2, U32>:
  bones_go(tracks(c))
