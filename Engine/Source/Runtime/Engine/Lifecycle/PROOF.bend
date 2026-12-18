# The proofs of Engine/Source/Runtime/Engine/Lifecycle/LAWS.bend.

import Base
import ./LAWS.bend as Laws
import ./tick_function.bend as Tick

def Laws.the_groups_are_in_the_order_of_a_frame():
  {==}

def Laws.off_is_never_due(f, slot, dt, reach, per):
  match f:
    case Tick.Function{n, g, i, e, h, r}:
      {==}

def Laws.out_of_range_is_never_due(r, dt, per):
  match r:
    case Tick.Running{Tick.Function{n, g, i, e, h, m}, s, w, t, k, d, a}:
      match e:
        case True{}:
          {==}
        case False{}:
          {==}

def Laws.it_runs_once_in_a_frame(r):
  match r:
    case Tick.Running{f, s, w, t, k, d, a}:
      {==}

def Laws.a_run_takes_the_time(r):
  match r:
    case Tick.Running{f, s, w, t, k, d, a}:
      {==}

def Laws.a_switch_keeps_the_function(r, to):
  match r:
    case Tick.Running{Tick.Function{n, g, i, e, h, m}, s, w, t, k, d, a}:
      {==}

def Laws.a_new_function_waits_for_nobody(f, slot):
  {==}
