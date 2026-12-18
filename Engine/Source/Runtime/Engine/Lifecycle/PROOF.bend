# The proofs of Engine/Source/Runtime/Engine/Lifecycle/LAWS.bend.

import Base
import ./LAWS.bend as Laws
import ./tick_function.bend as Tick
import ./lifecycle.bend as Life
import ../../Scripting/script.bend as Script
import ../Scene/scene.bend as S
import ./scheduler.bend as Sched

def Laws.the_groups_are_in_the_order_of_a_frame():
  {==}

def Laws.off_is_never_due(f, slot, dt, reach, per, turn):
  match f:
    case Tick.Function{n, g, i, e, h, r}:
      {==}

def Laws.out_of_range_is_never_due(r, dt, per, turn):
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
      match e:
        case True{}:
          match to:
            case True{}:
              {==}
            case False{}:
              {==}
        case False{}:
          match to:
            case True{}:
              {==}
            case False{}:
              {==}

def Laws.a_switch_to_the_same_changes_nothing(r):
  match r:
    case Tick.Running{Tick.Function{n, g, i, e, h, m}, s, w, t, k, d, a}:
      match e:
        case True{}:
          {==}
        case False{}:
          {==}

def Laws.a_new_function_waits_for_nobody(f, slot):
  {==}

def Laws.a_new_attachment_is_made():
  {==}

def Laws.nothing_ticks_before_start(to):
  {==}

def Laws.waking_keeps_the_switch(x, d):
  match x:
    case Life.Status{s, e, a, f, t}:
      match d:
        case Life.Declared{ts, fx}:
          {==}

def Laws.an_actor_off_turns_its_scripts_off(x):
  match x:
    case Life.Status{s, e, a, f, t}:
      match e:
        case True{}:
          {==}
        case False{}:
          {==}

def Laws.a_script_is_as_it_was_told(x, to):
  match x:
    case Script.Script{e, t}:
      {==}

def Laws.a_script_off_keeps_its_ticks(x, to):
  match x:
    case Script.Script{e, t}:
      {==}

def Laws.a_tick_off_leaves_the_script_on(x, name, to):
  match x:
    case Script.Script{e, t}:
      {==}

def Laws.a_scene_with_no_script_opens_no_frame(dt, per):
  {==}

def Laws.actors_with_no_script_do_not_change(dt, per):
  {==}

def Laws.no_frame_has_no_end():
  {==}
