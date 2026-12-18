# The laws of Engine/Source/Runtime/Engine/Lifecycle (tick functions; their clocks are float math, tested in
# Tests/lifecycle/). `bend Engine/Source/Runtime/Engine/Lifecycle/PROOF.bend` must print ALL PROOFS CHECK.

import Base
import ./tick_function.bend as Tick
import ../Scene/id.bend as Id

# ---------- Tick functions ----------

# LAW: a frame runs its groups in this order: before the fixed steps, while they run, after them,
# and after the camera.
law the_groups_are_in_the_order_of_a_frame:
  {[Tick.order(Tick.PrePhysics{}), Tick.order(Tick.DuringPhysics{}), Tick.order(Tick.PostPhysics{}), Tick.order(Tick.PostUpdateWork{})] == [0, 1, 2, 3] : List<&2, U32>}

# LAW: a function that is off is never due, whatever the frame.
law off_is_never_due:
  for f: Tick.Function
  for slot: U32
  for dt: F32
  for reach: Bool
  for per: U32
  {Tick.due(Tick.planned(Tick.running(Tick.off(f), slot), dt, reach, per)) == False{} : Bool}

# LAW: a function whose actor is out of its range is never due.
law out_of_range_is_never_due:
  for r: Tick.Running
  for dt: F32
  for per: U32
  {Tick.due(Tick.planned(r, dt, False{}, per)) == False{} : Bool}

# LAW: a function that ran is not due again in the same frame.
law it_runs_once_in_a_frame:
  for r: Tick.Running
  {Tick.due(Tick.ran(r)) == False{} : Bool}

# LAW: a function that ran has no time behind it: the next run is given only what passes after.
law a_run_takes_the_time:
  for r: Tick.Running
  {Tick.dt_of(Tick.ran(r)) == 0.0 : F32}

# LAW: turning a function off or on changes nothing else about what it calls.
law a_switch_keeps_the_function:
  for r: Tick.Running
  for to: Bool
  {Tick.slot(Tick.with_enabled(r, to)) == Tick.slot(r) : U32}

# LAW: a function that waits for nobody is ready at once: a new one waits for nobody.
law a_new_function_waits_for_nobody:
  for f: Tick.Function
  for slot: U32
  {Tick.after(Tick.running(f, slot)) == [] : List<&2, Id.Id>}
