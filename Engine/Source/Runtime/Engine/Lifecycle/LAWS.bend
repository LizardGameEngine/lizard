# The laws of Engine/Source/Runtime/Engine/Lifecycle (a script's stages, and tick functions; their clocks are
# float math, tested in Tests/lifecycle/). `bend Engine/Source/Runtime/Engine/Lifecycle/PROOF.bend` must print ALL PROOFS CHECK.

import Base
import ./tick_function.bend as Tick
import ../Scene/id.bend as Id
import ./lifecycle.bend as Life
import ../../Scripting/script.bend as Script
import ../Scene/scene.bend as S
import ../../Core/transform.bend as Tr
import ./scheduler.bend as Sched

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
  for turn: Bool
  {Tick.due(Tick.planned(Tick.running(Tick.off(f), slot), dt, reach, per, turn)) == False{} : Bool}

# LAW: a function whose actor is out of its range is never due.
law out_of_range_is_never_due:
  for r: Tick.Running
  for dt: F32
  for per: U32
  for turn: Bool
  {Tick.due(Tick.planned(r, dt, False{}, per, turn)) == False{} : Bool}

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

# LAW: a function turned to what it already is does not change.
law a_switch_to_the_same_changes_nothing:
  for r: Tick.Running
  {Tick.with_enabled(r, Tick.enabled(Tick.function(r))) == r : Tick.Running}

# LAW: a function that waits for nobody is ready at once: a new one waits for nobody.
law a_new_function_waits_for_nobody:
  for f: Tick.Function
  for slot: U32
  {Tick.after(Tick.running(f, slot)) == [] : List<&2, Id.Id>}

# ---------- A script's stages ----------

# LAW: a new attachment has had nothing called on it.
law a_new_attachment_is_made:
  {Life.is_made(Life.fresh()) == True{} : Bool}

# LAW: a script that has not started does not tick, on or off.
law nothing_ticks_before_start:
  for to: Bool
  {Life.ticking(Life.with_active(Life.fresh(), to)) == False{} : Bool}

# LAW: waking gives a script what it declares, and leaves its switch as it was.
law waking_keeps_the_switch:
  for x: Life.Status
  for d: Life.Declared
  {Life.enabled(Life.woken(x, d)) == Life.enabled(x) : Bool}

# LAW: a script whose actor is off is not on, whatever its own switch says.
law an_actor_off_turns_its_scripts_off:
  for x: Life.Status
  {Life.wants(x, False{}) == False{} : Bool}

# ---------- What a script changes of itself ----------

# LAW: a script is on or off as it was last told.
law a_script_is_as_it_was_told:
  for x: Script.Script
  for to: Bool
  {Script.enabled(Script.set_enabled(x, to)) == to : Bool}

# LAW: turning a script on or off leaves its tick functions as they are.
law a_script_off_keeps_its_ticks:
  for x: Script.Script
  for to: Bool
  {Script.ticks(Script.set_enabled(x, to)) == Script.ticks(x) : List<&2, Tick.Running>}

# LAW: turning one tick function on or off does not turn the script.
law a_tick_off_leaves_the_script_on:
  for x: Script.Script
  for name: String
  for to: Bool
  {Script.enabled(Script.set_tick_enabled(x, name, to)) == Script.enabled(x) : Bool}

# ---------- The scheduler ----------

def plain() -> S.Scene:
  S.scene([S.actor("a", Tr.identity(), S.Hidden{}), S.actor("b", Tr.identity(), S.Hidden{})])

# LAW: a scene with no script is what it was after a frame opens, and no frame is open.
law a_scene_with_no_script_opens_no_frame:
  for dt: F32
  for per: U32
  {Sched.is_open(Sched.frame_of(Sched.opened(~Sched.no_call, ~Sched.no_declared, plain(), [], dt, per, Sched.none()))) == False{} : Bool}

# LAW: ...and its actors do not change.
law actors_with_no_script_do_not_change:
  for dt: F32
  for per: U32
  {Sched.scene_of(Sched.opened(~Sched.no_call, ~Sched.no_declared, plain(), [], dt, per, Sched.none())) == plain() : S.Scene}

# LAW: the end of a frame that is not open changes nothing.
law no_frame_has_no_end:
  {Sched.closed(~Sched.no_call, ~Sched.no_declared, plain(), [], Sched.none()) == plain() : S.Scene}
