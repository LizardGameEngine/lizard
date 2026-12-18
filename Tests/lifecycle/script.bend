# Numerical tests of Engine/Source/Runtime/Scripting/script.bend: what a script changes of itself, on a script
# with two tick functions, planned and run frame by frame as the scheduler does.
#
# Limits now:
# - Checked on two functions, at one frame length.

import Base
import ../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend as Tick
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Play/tick.bend as Clock

type Check is Data:
  Check{name: String, ok: Bool}

# A script with update and scan, both in every frame.
def two() -> Script.Script:
  Script.of(True{}, [Tick.running(Tick.pre_physics("update"), 0), Tick.running(Tick.pre_physics("scan"), 1)])

def Test.planned(rs: List<&2, Tick.Running>) -> List<&2, Tick.Running>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Tick.planned(h, Clock.step(), True{}, 1, False{}) <> Test.planned(t)

def Test.ran(rs: List<&2, Tick.Running>) -> List<&2, Tick.Running>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Tick.ran(h) <> Test.ran(t)

def Test.count(due: Bool) -> U32:
  match due:
    case True{}:
      1
    case False{}:
      0

# How many times the function in `slot` is due in `n` frames.
def Test.due(rs: List<&2, Tick.Running>, +slot: U32) -> U32:
  match rs:
    case Nil{}:
      0
    case Con{+h, t}:
      (Test.count((U32.is_eq(Tick.slot(h), slot) && Tick.due(h))) + Test.due(t, slot) : U32)

def Test.runs(n: Nat, +rs: List<&2, Tick.Running>, +slot: U32) -> U32:
  match n:
    case 0n:
      0
    case 1n+k:
      +now = Test.planned(rs)
      (Test.due(now, slot) + Test.runs(k, Test.ran(now), slot) : U32)

def runs(n: Nat, +script: Script.Script, +slot: U32) -> U32:
  Test.runs(n, Script.ticks(script), slot)

def Test.length(mine: Bool, a: List<&2, Id.Id>) -> Nat:
  match mine:
    case True{}:
      List.length(&2, Id.Id, a)
    case False{}:
      0n

def Test.waits(rs: List<&2, Tick.Running>, +slot: U32) -> Nat:
  match rs:
    case Nil{}:
      0n
    case Con{+h, t}:
      Nat.add(Test.length(U32.is_eq(Tick.slot(h), slot), Tick.after(h)), Test.waits(t, slot))

def checks() -> List<&2, Check>:
  +off = Script.set_tick_enabled(two(), "scan", False{})
  +slow = Script.set_tick_interval(two(), "scan", 0.5)
  +after = Script.tick_after(two(), "scan", Id.Id{3, 0})
  [Check{"both functions run in every frame", (U32.is_eq(runs(60n, two(), 0), 60) && U32.is_eq(runs(60n, two(), 1), 60))},
   Check{"a tick function turned off stops", U32.is_eq(runs(60n, off, 1), 0)},
   Check{"...and the other one goes on", U32.is_eq(runs(60n, off, 0), 60)},
   Check{"...and the script is still on", Script.enabled(off)},
   Check{"turned on again, it runs in the next frame", U32.is_eq(runs(1n, Script.set_tick_enabled(off, "scan", True{}), 1), 1)},
   Check{"a new interval counts from now: no run in twenty frames", U32.is_eq(runs(20n, slow, 1), 0)},
   Check{"...then once each interval: two runs in seventy frames", U32.is_eq(runs(70n, slow, 1), 2)},
   Check{"...and the other one runs in every frame", U32.is_eq(runs(70n, slow, 0), 70)},
   Check{"tick_after makes that function wait for the actor", Nat.is_eq(Test.waits(Script.ticks(after), 1), 1n)},
   Check{"...and no other", Nat.is_eq(Test.waits(Script.ticks(after), 0), 0n)},
   Check{"a name that is no function of the script changes nothing", (U32.is_eq(runs(60n, Script.set_tick_enabled(two(), "nothing", False{}), 0), 60) && U32.is_eq(runs(60n, Script.set_tick_enabled(two(), "nothing", False{}), 1), 60))},
   Check{"a script turned off keeps its functions as they are", (Bool.not(Script.enabled(Script.set_enabled(two(), False{}))) && U32.is_eq(runs(60n, Script.set_enabled(two(), False{}), 0), 60))}]
