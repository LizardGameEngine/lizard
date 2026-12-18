# Making and deleting actors in the scene, from the Hierarchy (Unity's GameObject > Create Empty,
# 3D Object, and Delete; Godot's Add Node and Delete Node). What is made comes from
# Projects/prefabs.bend; Save writes the actors made and the actors of the code deleted
# (Engine/Source/Runtime/Engine/Scene/save.bend), so the scene opens as it was left.
#
#   made(st, k)   an actor of kind k (Pre.kinds()'s place k) at the World's origin, with a name no
#                 other actor has ("Plane", then "Plane 2"), selected
#   made_under    the same creation at a parent's local origin
#   offered(st,k) is kind k in the menu? A Landscape is not while the scene has one: a World has one
#                 ground (Engine/Source/Runtime/Landscape/ground.bend)
#   deleted(st)   the selected branches, gone, with the rules that name their actors
#
# Neither works in Play: what changes in Play is the running copy, which Stop drops.
#
# Limits now:
# - Deleting an actor of the code deletes every actor with its name: actors are found by name.

import Base
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/id.bend as Id
import ../../Runtime/Engine/Scene/save.bend as Save
import ../../Runtime/Engine/Components/component.bend as Comp
import ../../Runtime/Landscape/ground.bend as Gr
import ../../Runtime/Core/transform.bend as Tr
import ../../Runtime/Scripting/rule.bend as R
import ../../../../Projects/prefabs.bend as Pre
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ./tree.bend as Tree

def names_go(xs: List<&2, S.Actor>) -> List<&2, String>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      S.name(h) <> names_go(t)

def names(+s: S.Scene) -> List<&2, String>:
  names_go(S.actors(s))

def has(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (String.eq(h, x) || has(t, x))

# The first of base, base 2, base 3 ... that no actor has (at most 999 tries).
def free_go(fuel: Nat, +taken: List<&2, String>, +base: String, +n: U32) -> String:
  match fuel:
    case 0n:
      base ++ " " ++ U32.show(n)
    case 1n+p:
      P.pick_text(has(taken, base ++ " " ++ U32.show(n)), free_go(p, taken, base, (n + 1 : U32)), base ++ " " ++ U32.show(n))

def free(+taken: List<&2, String>, +base: String) -> String:
  P.pick_text(has(taken, base), free_go(999n, taken, base, 2), base)

def pick_kind(c: Bool, +a: Pre.Prefab, +b: Pre.Prefab) -> Pre.Prefab:
  match c:
    case True{}:
      a
    case False{}:
      b

def kind_at(ks: List<&2, Pre.Prefab>, +n: U32) -> Pre.Prefab:
  match ks:
    case Nil{}:
      Pre.Prefab.Empty{}
    case +h <> t:
      pick_kind(U32.is_eq(n, 0), h, kind_at(t, (n - 1 : U32)))

def is_editing(+st: W.St) -> Bool:
  U32.is_eq(W.play_mode(st), 0)

def offered(+st: W.St, +k: Pre.Prefab) -> Bool:
  Bool.not((Pre.is_ground(k) && Gr.has(W.scene(st))))

def make_one_under(+st: W.St, +m: Pre.Made, +ps: List<&2, Comp.Component>, +parent: Id.Id) -> W.St:
  +c = W.cut(st)
  +s = W.scene(st)
  +i = S.next_id(s)
  +t = S.with_components(Pre.actor(m, W.authored(c)), ps)
  +p = S.with_spatial(t, S.place(t), S.Spatial{parent, S.root_position(t), S.enabled(t)})
  +next = W.with_cut(W.with_scene(st, S.add(s, p)), W.rebuilt(c, List.append(&2, Pre.Made, W.made(c), [m]), W.removed(c)))
  W.with_dirty(W.reveal(W.chosen(next, U32.from_nat(S.count(s))), i), True{})

def Mk.make_kind(may: Bool, +st: W.St, +k: Pre.Prefab, +parent: Id.Id) -> W.St:
  match may:
    case True{}:
      make_one_under(st, Pre.Made{free(names(W.scene(st)), Pre.kind_name(k)), Pre.saved(k), Tr.identity()}, Pre.components(k), parent)
    case False{}:
      st

def Mk.made_if(valid: Bool, +st: W.St, +n: U32, +parent: Id.Id) -> W.St:
  match valid:
    case True{}:
      +k = kind_at(Pre.kinds(), n)
      Mk.make_kind(offered(st, k), st, k, parent)
    case False{}:
      st

def made_under(+st: W.St, +n: U32, +parent: Id.Id) -> W.St:
  Mk.made_if((is_editing(st) && (Id.is_none(parent) || Id.alive(S.ids(W.scene(st)), parent))), st, n, parent)

def made(+st: W.St, +n: U32) -> W.St:
  made_under(st, n, Id.none())

# ---------- Deleting ----------

def keep_made(gone: Bool, +h: Pre.Made, rest: List<&2, Pre.Made>) -> List<&2, Pre.Made>:
  match gone:
    case True{}:
      rest
    case False{}:
      h <> rest

def without_made(ms: List<&2, Pre.Made>, +name: String) -> List<&2, Pre.Made>:
  match ms:
    case Nil{}:
      Nil{}
    case +h <> t:
      keep_made(String.eq(Pre.name_of(h), name), h, without_made(t, name))

def made_has(ms: List<&2, Pre.Made>, +name: String) -> Bool:
  match ms:
    case Nil{}:
      False{}
    case +h <> t:
      (String.eq(Pre.name_of(h), name) || made_has(t, name))

def keep_rule(gone: Bool, +h: R.Rule, rest: List<&2, R.Rule>) -> List<&2, R.Rule>:
  match gone:
    case True{}:
      rest
    case False{}:
      h <> rest

def rules_without(rs: List<&2, R.Rule>, +name: String) -> List<&2, R.Rule>:
  match rs:
    case Nil{}:
      Nil{}
    case +h <> t:
      keep_rule(String.eq(R.actor(h), name), h, rules_without(t, name))

def names_rule(rs: List<&2, R.Rule>, +name: String) -> Bool:
  match rs:
    case Nil{}:
      False{}
    case +h <> t:
      (String.eq(R.actor(h), name) || names_rule(t, name))

# An actor made in the editor leaves the made list; an actor of the code is written as removed.
def Mk.source_name(source: Maybe<&2, S.Actor>, +fallback: String) -> String:
  match source:
    case None{}:
      fallback
    case Some{t}:
      S.name(t)

def cut_after(+c: W.Cut, +t: S.Actor) -> W.Cut:
  +name = S.name(t)
  +source = Mk.source_name(S.find(W.authored(c), S.id(t)), name)
  P.pick_cut(made_has(W.made(c), name), W.with_made(c, without_made(W.made(c), name)),
    W.with_removed(c, List.append(&2, String, W.removed(c), [source])))

# The rules that name an actor go with it (they are its components); the rest stay as they are.
def ruled_after(+st: W.St, +name: String) -> W.St:
  P.pick_st(names_rule(W.rules(st), name), W.with_rules(st, rules_without(W.rules(st), name)), st)

type Remaining is Data:
  Remaining{reversed: List<&2, S.Actor>, ids: Id.Ids, workspace: W.St}

def Mk.cut_one(gone: Bool, +t: S.Actor, res: Remaining) -> Remaining:
  match gone res:
    case True{} Remaining{rev, ids, +st}:
      Remaining{rev, Id.taken(ids, S.id(t)), W.with_cut(ruled_after(st, S.name(t)), cut_after(W.cut(st), t))}
    case False{} Remaining{rev, ids, st}:
      Remaining{t <> rev, ids, st}

def Mk.cut_tree(xs: List<&2, S.Actor>, +gone: Map<&2, Bool>, +res: Remaining) -> Remaining:
  match xs:
    case Nil{}:
      res
    case Con{+h, t}:
      Mk.cut_tree(t, gone, Mk.cut_one(Tree.contains(gone, S.id(h)), h, res))

def Mk.finish(res: Remaining, +order: List<&2, Id.Id>) -> W.St:
  Remaining{rev, ids, +st} = res
  +scene : S.Scene = S.Scene{List.reverse(&2, S.Actor, rev), ids, order}
  +c = W.cut(st)
  +next = W.with_cut(W.with_scene(st, scene), W.rebuilt(c, W.made(c), W.removed(c)))
  +cleared = W.chosen(next, U32.from_nat(S.count(scene)))
  W.with_dirty(W.with_hierarchy_menu(cleared, W.HierarchyMenu.Closed{}), True{})

def Mk.delete(editing: Bool, xs: List<&2, Id.Id>, +st: W.St) -> W.St:
  match editing xs:
    case True{} Con{h, t}:
      +s = W.scene(st)
      +gone = Tree.marked(s, h <> t)
      Mk.finish(Mk.cut_tree(S.actors(s), gone, Remaining{[], S.ids(s), st}), Tree.without(S.order(s), gone))
    case _ _:
      st

def deleted(+st: W.St) -> W.St:
  Mk.delete((is_editing(st) && Bool.not(W.renaming(W.rename(st)))), W.selected_ids(st), st)

def deleted_at(+st: W.St, +id: Id.Id) -> W.St:
  +valid = (is_editing(st) && Bool.not(W.renaming(W.rename(st))) && Id.alive(S.ids(W.scene(st)), id))
  Mk.delete(valid, Tree.targeted(st, id), st)

# ---------- Saving ----------

def place_of(xs: List<&2, S.Actor>, +name: String, +now: Tr.Transform) -> Tr.Transform:
  match xs:
    case Nil{}:
      now
    case +h <> t:
      P.pick_place(String.eq(S.name(h), name), S.place(h), place_of(t, name, now))

# The actors made, each at the place it has now in the scene.
def made_now(ms: List<&2, Pre.Made>, +s: S.Scene) -> List<&2, Pre.Made>:
  match ms:
    case Nil{}:
      Nil{}
    case +h <> t:
      Pre.with_place(h, place_of(S.actors(s), Pre.name_of(h), Pre.place_of(h))) <> made_now(t, s)

# The text of the scene's saved file: the places that differ from the code (base), the actors made,
# the actors deleted, and the rules when they are the editor's own.
def save_text(+st: W.St, +base: S.Scene, +now: S.Scene) -> String:
  +c = W.cut(st)
  +names = Save.names_changed(base, now)
  +named = Save.renamed(names, Save.without(base, W.removed(c)))
  Save.text(W.project_folder(W.files(st)), W.scene_name(c), Save.changed(named, now), Pre.lines(made_now(W.made(c), now)), W.removed(c), W.own_rules(st), W.rules(st), Save.tags_changed(named, now), Save.attachments(now)) ++
    Save.renamed_text(names) ++ Save.parted_text(Save.components_changed(named, now)) ++ Save.spatial_text(now) ++ Save.tag_options_text(W.custom_tags(st))

# Where the scene's saved file goes.
def save_path(+st: W.St) -> String:
  Save.file(W.project_folder(W.files(st)), W.scene_name(W.cut(st)))
