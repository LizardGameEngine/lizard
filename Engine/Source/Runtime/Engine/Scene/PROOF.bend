# The proofs of Engine/Source/Runtime/Engine/Scene/LAWS.bend.

import Base
import ./LAWS.bend as Laws
import ./scene.bend as S
import ./save.bend as Save


def Laws.scene_materials_are_complete():
  {==}

def Laws.hidden_actor_is_complete():
  {==}

def Laws.origin_is_the_center_cell_x():
  {==}

def Laws.origin_is_the_center_cell_z():
  {==}

def Laws.cells_forward_and_back_come_home():
  {==}

def Laws.cells_back_and_forward_come_home():
  {==}

# Applying nothing leaves every actor as it was: by induction on the actors.
def unsaved(xs: List<&2, S.Actor>) -> {xs == Save.Save.actors(xs, []) : List<&2, S.Actor>}:
  match xs:
    case Nil{}:
      {==}
    case h <> t:
      match h:
        case S.Actor{i, n, p, l, g, a, b, sp, ps}:
          %unsaved(t) : {S.Actor{i, n, p, l, g, a, b, sp, ps} <> t == S.Actor{i, n, p, l, g, a, b, sp, ps} <> _ : List<&2, S.Actor>}
          {==}

def Laws.nothing_saved_changes_nothing(s):
  match s:
    case S.Scene{xs, k, os}:
      %unsaved(xs) : {S.Scene{_, k, os} == S.Scene{xs, k, os} : S.Scene}
      {==}

def Laws.a_save_goes_beside_its_scene():
  {==}

def Laws.a_scene_numbers_its_actors():
  {==}

def Laws.an_actor_is_found_by_its_id():
  {==}

def Laws.an_actor_removed_is_not_found():
  {==}

def Laws.a_freed_index_comes_back_newer():
  {==}

def Laws.an_old_id_never_names_a_new_actor():
  {==}

def Laws.removing_twice_is_removing_once():
  {==}

def Laws.moving_keeps_ids():
  {==}

def Laws.an_actor_has_its_tags():
  {==}

def Laws.an_actor_starts_with_no_components():
  {==}

def Laws.a_second_collider_replaces_the_first():
  {==}

def Laws.a_collider_taken_off_is_gone():
  {==}

def Laws.a_component_off_keeps_its_kind():
  {==}

def Laws.a_component_switched_twice_is_the_same():
  {==}

def Laws.a_component_changed_stays_off():
  {==}

def Laws.components_keep_the_id():
  {==}
