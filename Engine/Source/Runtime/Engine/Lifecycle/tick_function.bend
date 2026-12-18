# A tick function: one function of a script that the engine calls again and again in Play, and
# when. It is data, as Unreal's FTickFunction is: a script says which of its functions tick, and the
# engine's scheduler (Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend) reads that.
#
# A script declares its tick functions in ticks(), each made by the group it runs in:
#
#   def ticks() -> List<&2, Tick.Function>:
#     [Tick.pre_physics("steer"), Tick.every(Tick.post_physics("scan"), 0.5)]
#
#   pre_physics(name)        the start of the frame, before the fixed steps (Unreal's TG_PrePhysics)
#   during_physics(name)     while the fixed steps run: it reads the World as it was before them
#                            (TG_DuringPhysics)
#   post_physics(name)       this frame's fixed steps are done (TG_PostPhysics)
#   post_update_work(name)   after the camera moved (TG_PostUpdateWork)
#   every(f, seconds)        not in every frame: once each `seconds` (TickInterval)
#   off(f)                   it starts turned off (bStartWithTickEnabled false)
#   high_priority(f)         before the others of its group, and never held back (bHighPriority)
#   within(f, meters)        only while its actor is this close to the player's character
#
# A script with no ticks() has Unity's two, update() and late_update() below: update in PrePhysics
# and late_update in PostUpdateWork, each when the script has that function.
#
#   numbered(fs, names)      what a script declares, running: each function's slot is the place of
#                            its name in `names`, the script's functions as the project's registry
#                            numbers them (Engine/Source/Programs/script/shape.js)
#
# Running is one declared function on one attachment, in Play: what Unreal keeps inside the same
# FTickFunction (its cooldown, its prerequisites).
#
#   planned(r, dt, reach, per, turn)   the start of a frame of `dt` seconds: is it due in this
#                                frame? `reach` says its actor is within its range, `per` in how
#                                many frames a held-back function runs once (1: the machine keeps
#                                up), `turn` that this is the frame of those its actor has: it
#                                runs in its turn, and never waits more than `per` frames
#   dt_of(r)                     the seconds since it last ran: what the script is given as dt
#   ran(r)                       after the script's function was called
#
# A function with an interval is given the whole time since it last ran, so no second is lost, and
# a run that comes late makes the next wait shorter by as much, so the runs do not drift. One that
# is off, or out of its range, counts nothing: when it is back it is due at once, with one frame's
# dt.
#
# References: Engine/Docs/references/lifecycle.md.
#
# Limits now:
# - A function with an interval runs first in the frame it starts, then each time the interval
#   passed. This is what Unreal does as remembered, not as read: its source could not be opened
#   (Engine/Docs/references/lifecycle.md).
# - fixed_update is not a tick function: it has no group, no interval and no switch of its own.
# - A function waits for actors (after), not for one tick function of an actor.
# - A name declared twice is two functions of one slot: both call the same function of the script,
#   and its switch and its interval are set on both.

import Base
import ../Scene/id.bend as Id

type Group is Data:
  PrePhysics{}        # the start of the frame
  DuringPhysics{}     # while the fixed steps run
  PostPhysics{}       # this frame's physics is done
  PostUpdateWork{}    # after the camera moved

# The groups in the order a frame runs them.
def order(g: Group) -> U32:
  match g:
    case PrePhysics{}:
      0
    case DuringPhysics{}:
      1
    case PostPhysics{}:
      2
    case PostUpdateWork{}:
      3

def same_group(a: Group, b: Group) -> Bool:
  U32.is_eq(order(a), order(b))

#   interval   seconds between two runs; 0 runs in every frame
#   range      meters from the player's character; 0 is any distance
type Function is Data:
  Function{name: String, group: Group, interval: F32, enabled: Bool, high: Bool, range: F32}

def pre_physics(+name: String) -> Function:
  Function{name, PrePhysics{}, 0.0, True{}, False{}, 0.0}

def during_physics(+name: String) -> Function:
  Function{name, DuringPhysics{}, 0.0, True{}, False{}, 0.0}

def post_physics(+name: String) -> Function:
  Function{name, PostPhysics{}, 0.0, True{}, False{}, 0.0}

def post_update_work(+name: String) -> Function:
  Function{name, PostUpdateWork{}, 0.0, True{}, False{}, 0.0}

def every(+f: Function, +seconds: F32) -> Function:
  Function{n, g, _, e, h, r} = f
  Function{n, g, F32.max(seconds, 0.0), e, h, r}

def off(+f: Function) -> Function:
  Function{n, g, i, _, h, r} = f
  Function{n, g, i, False{}, h, r}

def on(+f: Function) -> Function:
  Function{n, g, i, _, h, r} = f
  Function{n, g, i, True{}, h, r}

def high_priority(+f: Function) -> Function:
  Function{n, g, i, e, _, r} = f
  Function{n, g, i, e, True{}, r}

def within(+f: Function, +meters: F32) -> Function:
  Function{n, g, i, e, h, _} = f
  Function{n, g, i, e, h, F32.max(meters, 0.0)}

def name(+f: Function) -> String:
  Function{n, _, _, _, _, _} = f
  n

def group(+f: Function) -> Group:
  Function{_, g, _, _, _, _} = f
  g

def interval(+f: Function) -> F32:
  Function{_, _, i, _, _, _} = f
  i

def enabled(+f: Function) -> Bool:
  Function{_, _, _, e, _, _} = f
  e

def high(+f: Function) -> Bool:
  Function{_, _, _, _, h, _} = f
  h

def range(+f: Function) -> F32:
  Function{_, _, _, _, _, r} = f
  r

# Unity's two, for a script that declares no ticks(): update at the start of the frame, and
# late_update after the camera moved.
def update() -> Function:
  pre_physics("update")

def late_update() -> Function:
  post_update_work("late_update")

# ---------- One function on one attachment, in Play ----------

#   slot    which of its script's functions it calls (the project's registry gives the number)
#   wait    seconds until its interval has passed
#   since   seconds since it last ran
#   held    frames it was held back since it last ran
#   due     it runs in this frame, and has not run yet
#   after   the actors whose tick functions run before it
type Running is Data:
  Running{function: Function, slot: U32, wait: F32, since: F32, held: U32, due: Bool, after: List<&2, Id.Id>}

def running(+f: Function, +slot: U32) -> Running:
  Running{f, slot, 0.0, 0.0, 0, False{}, []}

def function(+r: Running) -> Function:
  Running{f, _, _, _, _, _, _} = r
  f

def slot(+r: Running) -> U32:
  Running{_, s, _, _, _, _, _} = r
  s

def dt_of(+r: Running) -> F32:
  Running{_, _, _, n, _, _, _} = r
  n

def due(+r: Running) -> Bool:
  Running{_, _, _, _, _, d, _} = r
  d

def after(+r: Running) -> List<&2, Id.Id>:
  Running{_, _, _, _, _, _, a} = r
  a

# Stopped: nothing is counted, so it is due at once when it goes again.
def Tick.stopped(+r: Running) -> Running:
  Running{f, s, _, _, _, _, a} = r
  Running{f, s, 0.0, 0.0, 0, False{}, a}

def Tick.counted(due: Bool, +f: Function, +s: U32, +left: F32, +late: F32, +since: F32, +held: U32, +a: List<&2, Id.Id>) -> Running:
  match due:
    case True{}:
      Running{f, s, F32.max((interval(f) + late : F32), 0.0), since, 0, True{}, a}
    case False{}:
      Running{f, s, left, since, held, False{}, a}

# How late a run is: what the wait went below zero by. A function that was not waiting (it just
# started) is not late, so its first interval is a whole one.
def Tick.late(waited: Bool, +left: F32) -> F32:
  match waited:
    case True{}:
      F32.min(left, 0.0)
    case False{}:
      0.0

def Tick.goes(goes: Bool, +r: Running, +dt: F32, +per: U32, +turn: Bool) -> Running:
  match goes:
    case True{}:
      Running{+f, +s, +w, n, h, _, +a} = r
      +left = (w - dt : F32)
      +held = (h + 1 : U32)
      Tick.counted((F32.is_le(left, 0.0) && (high(f) || turn || U32.is_ge(held, per))), f, s, left, Tick.late(F32.is_gt(w, 0.0), left), (n + dt : F32), held, a)
    case False{}:
      Tick.stopped(r)

def planned(+r: Running, +dt: F32, +reach: Bool, +per: U32, +turn: Bool) -> Running:
  Tick.goes((enabled(function(r)) && reach), r, dt, per, turn)

def ran(+r: Running) -> Running:
  Running{f, s, w, _, h, _, a} = r
  Running{f, s, w, 0.0, h, False{}, a}

def Tick.pick(c: Bool, +a: Running, +b: Running) -> Running:
  match c:
    case True{}:
      a
    case False{}:
      b

def Tick.switched(+r: Running, +to: Bool) -> Running:
  Running{Function{n, g, i, _, h, m}, s, _, _, _, _, a} = r
  Running{Function{n, g, i, to, h, m}, s, 0.0, 0.0, 0, False{}, a}

# Turned on or off. One that already is what it is turned to does not change: its count goes on
# (Unreal's SetTickFunctionEnable does nothing then).
def with_enabled(+r: Running, +to: Bool) -> Running:
  Tick.pick(Bool.xor(enabled(function(r)), to), Tick.switched(r, to), r)

# From now on, once each `seconds`: the next run is `seconds` from now.
def with_interval(+r: Running, +seconds: F32) -> Running:
  Running{+f, s, _, n, h, d, a} = r
  Running{every(f, seconds), s, F32.max(seconds, 0.0), n, h, d, a}

def Tick.added(has: Bool, +a: List<&2, Id.Id>, +other: Id.Id) -> List<&2, Id.Id>:
  match has:
    case True{}:
      a
    case False{}:
      other <> a

# It runs after the tick functions of `other`.
def waiting(+r: Running, +other: Id.Id) -> Running:
  Running{f, s, w, n, h, d, +a} = r
  Running{f, s, w, n, h, d, Tick.added(Id.contains(a, other), a, other)}

# ---------- The functions of one attachment, by name ----------

def Tick.is(+r: Running, +n: String) -> Bool:
  String.eq(name(function(r)), n)

def set_enabled(rs: List<&2, Running>, +n: String, +to: Bool) -> List<&2, Running>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Tick.pick(Tick.is(h, n), with_enabled(h, to), h) <> set_enabled(t, n, to)

def set_interval(rs: List<&2, Running>, +n: String, +seconds: F32) -> List<&2, Running>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Tick.pick(Tick.is(h, n), with_interval(h, seconds), h) <> set_interval(t, n, seconds)

def set_after(rs: List<&2, Running>, +n: String, +other: Id.Id) -> List<&2, Running>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Tick.pick(Tick.is(h, n), waiting(h, other), h) <> set_after(t, n, other)

# ---------- What a script declares, running ----------

def Tick.first(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

# The place of a name in a list of names, counted from `i`; the count of them when it is not there.
def Tick.place(ns: List<&2, String>, +n: String, +i: U32) -> U32:
  match ns:
    case Nil{}:
      i
    case Con{h, t}:
      Tick.first(String.eq(h, n), i, Tick.place(t, n, (i + 1 : U32)))

def numbered(fs: List<&2, Function>, +names: List<&2, String>) -> List<&2, Running>:
  match fs:
    case Nil{}:
      []
    case Con{+h, t}:
      running(h, Tick.place(names, name(h), 0)) <> numbered(t, names)
