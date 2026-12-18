# The proofs of Engine/Source/Runtime/Animation/LAWS.bend.

import Base
import ./LAWS.bend as Laws
import ../Engine/Scene/scene.bend as S
import ./locomotion.bend as Loco
import ./figure.bend as Fig


def Laws.arm_is_valid():
  {==}

def Laws.arm_has_its_roles():
  {==}

def Laws.arm_hand_has_a_slot():
  {==}

def Laws.child_before_parent_is_invalid(t):
  {==}

def Laws.two_roots_are_invalid(t):
  {==}

def Laws.deform_under_twist_is_invalid(t):
  {==}

def Laws.support_under_twist_is_valid(t):
  {==}

def Laws.reduce_motion_freezes_figures(f, dt):
  {==}

def Laws.a_stopped_figure_does_not_play(f, dt, reduce):
  match f:
    case Fig.Figure{s, k, ps, i, w, h, r, v, cs, n, o, tr, lg, ln, fg, tl}:
      {==}

# A scene's actors, advanced with reduce_motion on, are the same actors:
# by induction on the list, looking at each actor's look.
def frozen_actors(xs: List<&2, S.Actor>, dt: F32) -> {xs == S.advance_go(xs, dt, True{}) : List<&2, S.Actor>}:
  match xs:
    case Nil{}:
      {==}
    case h <> t:
      match h:
        case S.Actor{i, n, p, l, g, a, b, sp, ps}:
          match l:
            case S.Hidden{}:
              %frozen_actors(t, dt) : {S.Actor{i, n, p, S.Hidden{}, g, a, b, sp, ps} <> t == S.Actor{i, n, p, S.Hidden{}, g, a, b, sp, ps} <> _ : List<&2, S.Actor>}
              {==}
            case S.Shown{sh, m}:
              %frozen_actors(t, dt) : {S.Actor{i, n, p, S.Shown{sh, m}, g, a, b, sp, ps} <> t == S.Actor{i, n, p, S.Shown{sh, m}, g, a, b, sp, ps} <> _ : List<&2, S.Actor>}
              {==}
            case S.Rigged{f}:
              %frozen_actors(t, dt) : {S.Actor{i, n, p, S.Rigged{f}, g, a, b, sp, ps} <> t == S.Actor{i, n, p, S.Rigged{f}, g, a, b, sp, ps} <> _ : List<&2, S.Actor>}
              {==}

def Laws.reduce_motion_freezes_scenes(s, dt):
  match s:
    case S.Scene{xs, k, os}:
      %frozen_actors(xs, dt) : {S.Scene{_, k, os} == S.Scene{xs, k, os} : S.Scene}
      {==}

def Laws.weights_that_sum_to_the_whole_hold():
  {==}

def Laws.weights_one_short_fail():
  {==}

def Laws.vertex_without_weight_fails():
  {==}

def Laws.same_bone_twice_fails():
  {==}

def Laws.joint_past_the_end_fails():
  {==}

def Laws.empty_slots_are_ignored():
  {==}

def Laws.arm_helpers_are_covered():
  {==}

def Laws.missing_helper_rule_is_caught():
  {==}

def Laws.rule_on_deform_bone_is_caught():
  {==}

def Laws.walking_never_moves_a_shown_actor(n, p, sh, m, i, dt):
  {==}

def Laws.walking_never_moves_a_hidden_actor(n, p, i, dt):
  {==}
