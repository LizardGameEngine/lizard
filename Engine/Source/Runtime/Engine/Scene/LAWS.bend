# The laws of Engine/Source/Runtime/scene (the scene and the World's places). `bend Engine/Source/Runtime/Engine/Scene/PROOF.bend` must print ALL PROOFS CHECK.

import Base
import ./save.bend as Save
import ./scene.bend as S
import ../../Core/transform.bend as Tr
import ../../../../../Projects/water/scenes/Water.bend as Content
import ../../Core/place.bend as Pl
import ./id.bend as Id
import ../Components/component.bend as Comp
import ../../Core/vector.bend as V
import ../../Physics/shape.bend as Sh
import ../Components/collider.bend as Col

# ---------- Scene ----------

# LAW: every actor drawn in the starting scene has a complete material.
law scene_materials_are_complete:
  {S.complete(Content.start()) == True{} : Bool}

# LAW: a hidden actor needs no material, so it never makes a scene incomplete.
law hidden_actor_is_complete:
  {S.complete(S.scene([S.actor("empty", Tr.identity(), S.Hidden{})])) == True{} : Bool}

# ---------- Places (the open World's coordinates) ----------

# LAW: the origin is in the center cell, on X and on Z.
law origin_is_the_center_cell_x:
  {Pl.cell_x(Pl.origin()) == Pl.center() : U32}

law origin_is_the_center_cell_z:
  {Pl.cell_z(Pl.origin()) == Pl.center() : U32}

# LAW: stepping cells forward and the same number back comes home, even across the center.
law cells_forward_and_back_come_home:
  {Pl.step(Pl.step(Pl.center(), 5, True{}), 5, False{}) == Pl.center() : U32}

law cells_back_and_forward_come_home:
  {Pl.step(Pl.step(Pl.center(), 7, False{}), 7, True{}) == Pl.center() : U32}

# ---------- Saving (Engine/Source/Runtime/Engine/Scene/save.bend) ----------

# LAW: with nothing saved, a project opens as its code makes it.
law nothing_saved_changes_nothing:
  for s: S.Scene
  {Save.apply(s, []) == s : S.Scene}

# LAW: a scene's saved file lives beside the scene, in its project's scenes/.
law a_save_goes_beside_its_scene:
  {Save.file("water", "Water") == "Projects/water/scenes/saved/Water.bend" : String}

# ---------- Ids (Engine/Source/Runtime/Engine/Scene/id.bend) ----------

def two() -> S.Scene:
  S.scene([S.actor("a", Tr.identity(), S.Hidden{}), S.actor("b", Tr.identity(), S.Hidden{})])

def found(m: Maybe<&2, S.Actor>) -> Bool:
  match m:
    case Some{_}:
      True{}
    case None{}:
      False{}

# LAW: a scene gives its actors their ids in the order of the list.
law a_scene_numbers_its_actors:
  {Id.same(S.id(S.at(two(), 1)), Id.Id{1, 0}) == True{} : Bool}

# LAW: an actor is found by its id.
law an_actor_is_found_by_its_id:
  {found(S.find(two(), Id.Id{1, 0})) == True{} : Bool}

# LAW: an actor removed is not found by its id any more (a reference to it reads as nothing).
law an_actor_removed_is_not_found:
  {found(S.find(S.remove(two(), Id.Id{0, 0}), Id.Id{0, 0})) == False{} : Bool}

# LAW: an actor added after one was removed takes its index with a new generation...
law a_freed_index_comes_back_newer:
  {Id.same(S.id(S.at(S.add(S.remove(two(), Id.Id{0, 0}), S.actor("c", Tr.identity(), S.Hidden{})), 1)), Id.Id{0, 1}) == True{} : Bool}

# LAW: ...so the old id never names the new actor.
law an_old_id_never_names_a_new_actor:
  {found(S.find(S.add(S.remove(two(), Id.Id{0, 0}), S.actor("c", Tr.identity(), S.Hidden{})), Id.Id{0, 0})) == False{} : Bool}

# LAW: removing an id that is not alive changes nothing.
law removing_twice_is_removing_once:
  {S.count(S.remove(S.remove(two(), Id.Id{0, 0}), Id.Id{0, 0})) == 1n : Nat}

# LAW: actors that change place keep their ids.
law moving_keeps_ids:
  {Id.same(S.id(S.at(S.advance(two(), 1.0, False{}), 1)), Id.Id{1, 0}) == True{} : Bool}

# LAW: an actor's tags are found.
law an_actor_has_its_tags:
  {S.has_tag(S.with_tags(S.actor("a", Tr.identity(), S.Hidden{}), ["enemy", "boss"]), "boss") == True{} : Bool}

# LAW: an actor starts with no components (Engine/Source/Runtime/Engine/Components/component.bend).
law an_actor_starts_with_no_components:
  {S.components(S.actor("a", Tr.identity(), S.Hidden{})) == [] : List<&2, Comp.Component>}

def ball(+radius: F32) -> Comp.Component:
  Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.0, 0.0}, Sh.Shape.Sphere{radius}}}

# LAW: an actor has one component of each kind: a second collider takes the place of the first.
law a_second_collider_replaces_the_first:
  {Comp.put(Comp.put([], ball(0.5)), ball(1.0)) == [ball(1.0)] : List<&2, Comp.Component>}

# LAW: a collider taken off leaves none.
law a_collider_taken_off_is_gone:
  {Comp.without(Comp.put([], ball(0.5)), "Collider") == [] : List<&2, Comp.Component>}

# LAW: a component switched off is still of its kind, and switched again it is as it was.
law a_component_off_keeps_its_kind:
  {Comp.has(Comp.switched([ball(0.5)], "Collider"), "Collider") == True{} : Bool}

law a_component_switched_twice_is_the_same:
  {Comp.switched(Comp.switched([ball(0.5)], "Collider"), "Collider") == [ball(0.5)] : List<&2, Comp.Component>}

# LAW: a component that is off and is changed stays off.
law a_component_changed_stays_off:
  {Comp.put(Comp.switched([ball(0.5)], "Collider"), ball(1.0)) == [Comp.Component.Off{ball(1.0)}] : List<&2, Comp.Component>}

# LAW: an actor that changes its components keeps its id.
law components_keep_the_id:
  {Id.same(S.id(S.with_components(S.at(two(), 1), [ball(0.5)])), Id.Id{1, 0}) == True{} : Bool}
