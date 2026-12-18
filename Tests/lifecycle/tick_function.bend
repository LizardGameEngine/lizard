# Numerical tests of Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend: when a tick function is due, and the
# dt it is given. Each test plans frames of 1/60 s (Engine/Source/Runtime/Play/tick.bend's step) and runs the function
# in every frame it is due, as the scheduler does.
#
# Limits now:
# - Checked at one frame length and a few intervals, not for every one.

import Base
import ../../Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend as Tick
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Play/tick.bend as Clock

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

# What a function did over some frames: how many times it ran, and the dt it was given in all.
type Log is Data:
  Log{runs: U32, time: F32, last: Tick.Running}

def runs(+l: Log) -> U32:
  Log{n, _, _} = l
  n

def time(+l: Log) -> F32:
  Log{_, t, _} = l
  t

def last(+l: Log) -> Tick.Running:
  Log{_, _, r} = l
  r

def Test.count(due: Bool, +n: U32, +t: F32, +r: Tick.Running) -> Log:
  match due:
    case True{}:
      Log{(n + 1 : U32), (t + Tick.dt_of(r) : F32), Tick.ran(r)}
    case False{}:
      Log{n, t, r}

def Test.frame(+l: Log, +reach: Bool, +per: U32) -> Log:
  +r = Tick.planned(last(l), Clock.step(), reach, per, False{})
  Test.count(Tick.due(r), runs(l), time(l), r)

# n frames of 1/60 s.
def frames(n: Nat, +l: Log, +reach: Bool, +per: U32) -> Log:
  match n:
    case 0n:
      l
    case 1n+k:
      frames(k, Test.frame(l, reach, per), reach, per)

def from(+f: Tick.Function) -> Log:
  Log{0, 0.0, Tick.running(f, 0)}

def plain() -> Tick.Function:
  Tick.pre_physics("update")

def half() -> Tick.Function:
  Tick.every(Tick.pre_physics("scan"), 0.5)

def again(+l: Log, +to: Bool) -> Log:
  Log{0, 0.0, Tick.with_enabled(last(l), to)}

# Two functions of one attachment, the one called `n` turned off: what each did in k frames.
type Two is Data:
  Two{a: Log, b: Log}

def Test.after(rs: List<&2, Tick.Running>, +k: Nat) -> List<&2, Log>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      frames(k, Log{0, 0.0, h}, True{}, 1) <> Test.after(t, k)

def Test.one(c: Bool, +n: U32) -> U32:
  match c:
    case True{}:
      n
    case False{}:
      0

def Test.sum(ls: List<&2, Log>, +want: Bool) -> U32:
  match ls:
    case Nil{}:
      0
    case Con{+h, t}:
      (Test.one(Bool.not(Bool.xor(Tick.enabled(Tick.function(last(h))), want)), runs(h)) + Test.sum(t, want) : U32)

# The runs, in k frames, of the functions left on (True) or turned off (False).
def Test.two(k: Nat, +p: Two, +n: String, +want: Bool) -> U32:
  Two{a, b} = p
  Test.sum(Test.after(Tick.set_enabled([last(a), last(b)], n, False{}), k), want)

# The slot of the i-th of some running functions (99 when there is none).
def slot_at(rs: List<&2, Tick.Running>, i: U32) -> U32:
  match rs:
    case Nil{}:
      99
    case Con{h, t}:
      match i:
        case 0:
          Tick.slot(h)
        case _:
          slot_at(t, (i - 1 : U32))

def checks() -> List<&2, Check>:
  +second = frames(60n, from(plain()), True{}, 1)
  +halves = frames(80n, from(half()), True{}, 1)
  +eased = frames(60n, from(plain()), True{}, 3)
  [Check{"a function with no interval runs in every frame", U32.is_eq(runs(second), 60)},
   Check{"...and is given each frame's dt (one second in sixty frames)", close(time(second), 1.0)},
   Check{"a function with an interval runs in its first frame", U32.is_eq(runs(frames(1n, from(half()), True{}, 1)), 1)},
   Check{"...and not again before the interval passed", U32.is_eq(runs(frames(20n, from(half()), True{}, 1)), 1)},
   Check{"every 0.5 s: three runs in eighty frames (at 0 s, 0.5 s and 1 s)", U32.is_eq(runs(halves), 3)},
   Check{"an interval run is given the time since the last one (no second is lost)", close((time(halves) + Tick.dt_of(Tick.planned(last(halves), 0.0, True{}, 1, False{})) : F32), (80.0 * Clock.step() : F32))},
   Check{"a function that starts off never runs", U32.is_eq(runs(frames(60n, from(Tick.off(plain())), True{}, 1)), 0)},
   Check{"turned on, it runs in the next frame", U32.is_eq(runs(frames(1n, again(frames(30n, from(Tick.off(plain())), True{}, 1), True{}), True{}, 1)), 1)},
   Check{"...with one frame's dt, not the time it was off", close(time(frames(1n, again(frames(30n, from(Tick.off(plain())), True{}, 1), True{}), True{}, 1)), Clock.step())},
   Check{"turned on while it is on, it does not start again: it is still due", Tick.due(Tick.with_enabled(Tick.planned(Tick.running(plain(), 0), Clock.step(), True{}, 1, False{}), True{}))},
   Check{"turned off, it stops", U32.is_eq(runs(frames(30n, again(second, False{}), True{}, 1)), 0)},
   Check{"out of its range it does not run", U32.is_eq(runs(frames(60n, from(plain()), False{}, 1)), 0)},
   Check{"back in its range it runs at once, with one frame's dt", close(time(frames(1n, frames(30n, from(plain()), False{}, 1), True{}, 1)), Clock.step())},
   Check{"held back to once in 3 frames: twenty runs in sixty frames", U32.is_eq(runs(eased), 20)},
   Check{"...each given the three frames", close(time(eased), 1.0)},
   Check{"a high priority function is never held back", U32.is_eq(runs(frames(60n, from(Tick.high_priority(plain())), True{}, 3)), 60)},
   Check{"a new interval counts from now", U32.is_eq(runs(frames(20n, Log{0, 0.0, Tick.with_interval(last(second), 0.5)}, True{}, 1)), 0)},
   Check{"...and then runs once each interval", U32.is_eq(runs(frames(70n, Log{0, 0.0, Tick.with_interval(last(second), 0.5)}, True{}, 1)), 2)},
   Check{"waiting for the same actor twice is waiting once", Nat.is_eq(List.length(&2, Id.Id, Tick.after(Tick.waiting(Tick.waiting(Tick.running(plain(), 0), Id.Id{3, 0}), Id.Id{3, 0}))), 1n)},
   Check{"numbered: a function's slot is the place of its name", (U32.is_eq(slot_at(Tick.numbered([Tick.post_physics("b"), Tick.pre_physics("a")], ["a", "b"]), 0), 1) && U32.is_eq(slot_at(Tick.numbered([Tick.post_physics("b"), Tick.pre_physics("a")], ["a", "b"]), 1), 0))},
   Check{"...and a name that is not there gets the slot after the last", U32.is_eq(slot_at(Tick.numbered([Tick.pre_physics("c")], ["a", "b"]), 0), 2)},
   Check{"update() is of PrePhysics and late_update() of PostUpdateWork", (Tick.same_group(Tick.group(Tick.update()), Tick.PrePhysics{}) && Tick.same_group(Tick.group(Tick.late_update()), Tick.PostUpdateWork{}))},
   Check{"set_enabled changes the function with that name, and no other", (U32.is_eq(Test.two(2n, Two{from(plain()), from(half())}, "update", False{}), 0)
     && U32.is_eq(Test.two(2n, Two{from(plain()), from(half())}, "update", True{}), 1))}]
