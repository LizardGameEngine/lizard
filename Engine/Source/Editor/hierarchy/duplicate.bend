# Duplicate selected branches alongside their roots, or insert a clipboard snapshot. Allocate
# every id before fixing parents and script references, including references between branches.
# As in Godot, an already selected ancestor brings its entire branch. Copies reuse immutable
# mesh, material and rig data.
#
# Limits now:
# - Copy, Paste and Duplicate are available in Edit. The clipboard belongs to the open scene
#   in this editor page.
# - Paste uses the same world-pose and TRS fallback as reparenting (Engine/Source/Runtime/Engine/Scene/hierarchy.bend).
# - Handwritten name lookups inside a script still mean whatever name its code requests.
# - Saves use the scene's existing component support (Engine/Source/Runtime/Engine/Scene/save.bend).

import Base
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/id.bend as Id
import ../../Runtime/Engine/Scene/hierarchy.bend as H
import ../../Runtime/Engine/Scene/spatial.bend as Sp
import ../../Runtime/Scripting/attach.bend as At
import ../../Runtime/Scripting/value.bend as Val
import ../../Runtime/Scripting/rule.bend as R
import ../../../../Projects/prefabs.bend as Pre
import ../workspace/state.bend as W
import ./make.bend as Mk
import ./rename.bend as Rn
import ./tree.bend as Tree

type Copy is Data:
  Copy{source: W.ClipItem, id: Id.Id, name: String}

type Plan is Data:
  Plan{copies: List<&2, Copy>, ids: Id.Ids}

type Destination is Data:
  Destination.Duplicate{}
  Destination.Paste{anchor: Id.Id, parent: Id.Id, pose: Maybe<&2, Sp.Pose>}

def Dup.take_names(xs: List<&2, S.Actor>, +taken: Map<&2, Bool>) -> Map<&2, Bool>:
  match xs:
    case Nil{}:
      taken
    case Con{h, t}:
      Dup.take_names(t, Map.set(&2, Bool, taken, S.name(h), True{}))

# In Unity's parenthesized naming scheme, duplicating "Box (1)" continues the numbering of "Box".
def Dup.stem_digits(s: String, valid: Bool, +found: Bool, +name: String) -> String:
  match s valid:
    case SCon{'(', SCon{' ', +t}} True{}:
      Bool.pick(String, (found && Bool.not(String.is_empty(t))), String.reverse(t), name)
    case SCon{h, t} True{}:
      Dup.stem_digits(t, Char.is_digit(h), True{}, name)
    case _ _:
      name

def Dup.stem(s: String, +name: String) -> String:
  match s:
    case SCon{')', t}:
      Dup.stem_digits(t, True{}, False{}, name)
    case _:
      name

def Dup.free(fuel: Nat, used: Bool, +taken: Map<&2, Bool>, +base: String, +n: Nat, +candidate: String) -> String:
  match fuel used:
    case 1n+rest True{}:
      +suffix = " (" ++ Nat.show(n) ++ ")"
      +next = Rn.prefix(base, (Rn.limit() - String.length(suffix) : Nat)) ++ suffix
      +occupied = Pair.snd(Map<&2, Bool>, Bool, Map.get(Bool, False{}, taken, next))
      Dup.free(rest, occupied, taken, base, (n + 1n : Nat), next)
    case _ _:
      candidate

def Dup.prepend(p: Plan, +copy: Copy) -> Plan:
  Plan{xs, ids} = p
  Plan{copy <> xs, ids}

def Dup.item_name(item: W.ClipItem) -> String:
  W.ClipItem{t, _, _, _, _} = item
  S.name(t)

def Dup.choose_name(occupied: Bool, +old: String, +taken: Map<&2, Bool>, +count: Nat) -> String:
  match occupied:
    case False{}:
      old
    case True{}:
      # Each attempt has a different suffix, so one more attempt than the number of names suffices.
      Dup.free((count + 1n : Nat), True{}, taken, Dup.stem(String.reverse(old), old), 1n, "")

def Dup.plan(xs: List<&2, W.ClipItem>, +taken: Map<&2, Bool>, +ids: Id.Ids, +count: Nat) -> Plan:
  match xs:
    case Nil{}:
      Plan{[], ids}
    case Con{+h, t}:
      +old = Dup.item_name(h)
      +occupied = Pair.snd(Map<&2, Bool>, Bool, Map.get(Bool, False{}, taken, old))
      +name = Dup.choose_name(occupied, old, taken, count)
      +rest = Dup.plan(t, Map.set(&2, Bool, taken, name, True{}), Id.given(ids), (count + 1n : Nat))
      Dup.prepend(rest, Copy{h, Id.next(ids), name})

def Dup.id_map(xs: List<&2, Copy>, +ids: Map<&2, Id.Id>) -> Map<&2, Id.Id>:
  match xs:
    case Nil{}:
      ids
    case Con{Copy{W.ClipItem{t, _, _, _, _}, id, _}, rest}:
      Dup.id_map(rest, Map.set(&2, Id.Id, ids, Id.key(S.id(t)), id))

def Dup.remap(+id: Id.Id, +ids: Map<&2, Id.Id>) -> Id.Id:
  Pair.snd(Map<&2, Id.Id>, Id.Id, Map.get(Id.Id, id, ids, Id.key(id)))

def Dup.ref(v: Val.Value, +ids: Map<&2, Id.Id>) -> Val.Value:
  match v:
    case Val.Value.Ref{id}:
      Val.Value.Ref{Dup.remap(id, ids)}
    case _:
      v

def Dup.values(xs: List<&2, Val.Value>, +ids: Map<&2, Id.Id>) -> List<&2, Val.Value>:
  match xs:
    case Nil{}:
      []
    case Con{h, t}:
      Dup.ref(h, ids) <> Dup.values(t, ids)

def Dup.value(v: Val.Value, +ids: Map<&2, Id.Id>) -> Val.Value:
  match v:
    case Val.Value.Ref{id}:
      Val.Value.Ref{Dup.remap(id, ids)}
    case Val.Value.Rec{names, values}:
      Val.Value.Rec{names, Dup.values(values, ids)}
    case _:
      Dup.ref(v, ids)

def Dup.scripts(xs: List<&2, At.Attached>, +ids: Map<&2, Id.Id>) -> List<&2, At.Attached>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      At.with_fields(h, Dup.value(At.fields(h), ids)) <> Dup.scripts(t, ids)

def Dup.relocate_root(root_to_root: Bool, +t: S.Actor, +pose: Sp.Pose, +i: Id.Id, +parent: Maybe<&2, Sp.Pose>) -> S.Actor:
  match root_to_root:
    case True{}:
      t
    case False{}:
      H.at_pose(t, pose, i, parent)

# A pasted branch uses the destination's parent even if that parent is also in the clipboard.
def Dup.relocate(dest: Destination, pose: Maybe<&2, Sp.Pose>, +t: S.Actor) -> S.Actor:
  match dest pose:
    case Destination.Paste{_, +i, parent} Some{world}:
      Dup.relocate_root((Id.is_none(i) && Id.is_none(S.parent(t))), t, world, i, parent)
    case _ _:
      t

def Dup.actors(xs: List<&2, Copy>, +ids: Map<&2, Id.Id>, +dest: Destination) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      []
    case Con{Copy{W.ClipItem{+t, _, _, _, pose}, id, name}, rest}:
      +sp : S.Spatial = S.Spatial{Dup.remap(S.parent(t), ids), S.root_position(t), S.enabled(t)}
      +copy = S.with_spatial(S.with_name(S.with_id(t, id), name), S.place(t), sp)
      Dup.relocate(dest, pose, S.with_inbox(S.with_scripts(copy, Dup.scripts(S.scripts(t), ids)), [])) <>
        Dup.actors(rest, ids, dest)

type Placement is Data:
  Placement{roots: List<&2, Id.Id>, children: List<&2, Id.Id>, after: Map<&2, Id.Id>}

def Dup.place_one(root: Bool, +original: Id.Id, +copy: Id.Id, p: Placement) -> Placement:
  match root p:
    case True{} Placement{roots, children, after}:
      Placement{copy <> roots, children, Map.set(&2, Id.Id, after, Id.key(original), copy)}
    case False{} Placement{roots, children, after}:
      Placement{roots, copy <> children, after}

def Dup.placement(xs: List<&2, Copy>) -> Placement:
  match xs:
    case Nil{}:
      Placement{[], [], Map.new(&2, Id.Id)}
    case Con{Copy{W.ClipItem{source, root, _, _, _}, id, _}, t}:
      +original = S.id(source)
      Dup.place_one(Id.same(original, root), original, id, Dup.placement(t))

def Dup.placed(ids: List<&2, Id.Id>, +after: Map<&2, Id.Id>, +children: List<&2, Id.Id>) -> List<&2, Id.Id>:
  match ids:
    case Nil{}:
      children
    case Con{+h, t}:
      +copy = Dup.remap(h, after)
      +rest = Dup.placed(t, after, children)
      h <> Bool.pick(List<&2, Id.Id>, Id.same(h, copy), rest, copy <> rest)

def Dup.root_of(xs: List<&2, W.ClipItem>, +target: Id.Id) -> Id.Id:
  match xs:
    case Nil{}:
      target
    case Con{W.ClipItem{source, root, _, _, _}, t}:
      Bool.pick(Id.Id, Id.same(S.id(source), target), root, Dup.root_of(t, target))

# Copy the recipe, so copies of copies can open even after their immediate original is deleted.
def Dup.source(ms: List<&2, Pre.Made>, found: Maybe<&2, Pre.Made>, +base: S.Scene, +t: S.Actor) -> Pre.Made:
  match ms found:
    case _ Some{h}:
      h
    case Nil{} None{}:
      +i = S.index_of(base, S.id(t))
      Pre.Copied{S.name(t), i, S.name(S.at(base, i)), S.place(t)}
    case Con{+h, rest} None{}:
      +hit = Bool.pick(Maybe<&2, Pre.Made>, String.eq(Pre.name_of(h), S.name(t)), Some{h}, None{})
      Dup.source(rest, hit, base, t)

def Dup.made(xs: List<&2, Copy>, actors: List<&2, S.Actor>) -> List<&2, Pre.Made>:
  match xs actors:
    case Con{Copy{W.ClipItem{_, _, recipe, _, _}, _, name}, rest} Con{t, ts}:
      Pre.with_place(Pre.with_name(recipe, name), S.place(t)) <> Dup.made(rest, ts)
    case _ _:
      []

def Dup.rules_for(rs: List<&2, R.Rule>, +name: String) -> List<&2, R.Rule>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Mk.keep_rule(Bool.not(String.eq(R.actor(h), name)), h, Dup.rules_for(t, name))

def Dup.renamed_rules(rs: List<&2, R.Rule>, +name: String, +after: List<&2, R.Rule>) -> List<&2, R.Rule>:
  match rs:
    case Nil{}:
      after
    case Con{+h, t}:
      R.Rule{name, R.when(h), R.does(h)} <> Dup.renamed_rules(t, name, after)

def Dup.rules(xs: List<&2, Copy>) -> List<&2, R.Rule>:
  match xs:
    case Nil{}:
      []
    case Con{Copy{W.ClipItem{_, _, _, rs, _}, _, name}, rest}:
      Dup.renamed_rules(rs, name, Dup.rules(rest))

def Dup.with_rules(rs: List<&2, R.Rule>, +st: W.St) -> W.St:
  match rs:
    case Nil{}:
      st
    case Con{h, t}:
      W.with_rules(st, List.append(&2, R.Rule, W.rules(st), h <> t))

def Dup.insert_after(order: List<&2, Id.Id>, +anchor: Id.Id, +roots: List<&2, Id.Id>) -> List<&2, Id.Id>:
  match order:
    case Nil{}:
      roots
    case Con{+h, +t}:
      next = Bool.pick(Unit -> List<&2, Id.Id>, Id.same(h, anchor),
        _ => List.append(&2, Id.Id, roots, t), _ => Dup.insert_after(t, anchor, roots))
      h <> next(Unit{})

def Dup.order(dest: Destination, p: Placement, +order: List<&2, Id.Id>) -> List<&2, Id.Id>:
  match dest p:
    case Destination.Duplicate{} Placement{_, children, after}:
      Dup.placed(order, after, children)
    case Destination.Paste{anchor, _, _} Placement{roots, children, _}:
      List.append(&2, Id.Id, Dup.insert_after(order, anchor, roots), children)

def Dup.commit(p: Placement, +xs: List<&2, Copy>, +ids: Id.Ids, +st: W.St, +s: S.Scene, +root: Id.Id, +dest: Destination) -> W.St:
  Placement{+roots, children, after} = p
  +map = Dup.id_map(xs, Map.new(&2, Id.Id))
  +active = Dup.remap(root, map)
  +c = W.cut(st)
  +copies = Dup.actors(xs, map, dest)
  +mc = List.append(&2, Pre.Made, W.made(c), Dup.made(xs, copies))
  +actors = List.append(&2, S.Actor, S.actors(s), copies)
  +scene : S.Scene = S.Scene{actors, ids, Dup.order(dest, Placement{roots, children, after}, S.order(s))}
  +next = W.with_cut(W.with_scene(st, scene), W.rebuilt(c, mc, W.removed(c)))
  +chosen = W.chosen(Dup.with_rules(Dup.rules(xs), next), S.index_of(scene, active))
  +selected = W.with_selection(chosen, W.Selection{Id.without(roots, active), active})
  W.with_dirty(W.with_hierarchy_menu(W.reveal(selected, active), W.HierarchyMenu.Closed{}), True{})

def Dup.finish(p: Plan, +st: W.St, +s: S.Scene, +root: Id.Id, +dest: Destination) -> W.St:
  Plan{+xs, ids} = p
  Dup.commit(Dup.placement(xs), xs, ids, st, s, root, dest)

def Dup.branches(xs: List<&2, W.ClipItem>, +st: W.St, +s: S.Scene, +target: Id.Id, +dest: Destination) -> W.St:
  match xs:
    case Nil{}:
      st
    case Con{+h, +t}:
      +names = Dup.take_names(S.actors(s), Map.new(&2, Bool))
      Dup.finish(Dup.plan(h <> t, names, S.ids(s), S.count(s)), st, s, Dup.root_of(h <> t, target), dest)

def Dup.capture_pose(root: Bool, +s: S.Scene, +t: S.Actor) -> Maybe<&2, Sp.Pose>:
  match root:
    case True{}:
      Some{H.world(s, t)}
    case False{}:
      None{}

def Dup.capture(xs: List<&2, Tree.BranchItem>, +st: W.St, +pose: Bool) -> List<&2, W.ClipItem>:
  match xs:
    case Nil{}:
      []
    case Con{Tree.BranchItem{+h, +root}, t}:
      +c = W.cut(st)
      +recipe = Dup.source(W.made(c), None{}, W.authored(c), h)
      +rules = Dup.rules_for(W.rules(st), S.name(h))
      +world = Dup.capture_pose((pose && Id.same(S.id(h), root)), W.scene(st), h)
      W.ClipItem{h, root, recipe, rules, world} <> Dup.capture(t, st, pose)

def duplicate(allowed: Bool, +st: W.St, +id: Id.Id) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      +s = W.scene(st)
      Dup.branches(Dup.capture(Tree.branches(s, Tree.targeted(st, id)), st, False{}), st, s, id, Destination.Duplicate{})

def Dup.remember(xs: List<&2, W.ClipItem>, +st: W.St, +id: Id.Id) -> W.St:
  match xs:
    case Nil{}:
      st
    case Con{h, t}:
      W.with_hierarchy_menu(W.with_cut(st, W.with_clipboard(W.cut(st), W.Clipboard{h <> t, id})), W.HierarchyMenu.Closed{})

def copied(allowed: Bool, +st: W.St, +id: Id.Id) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      Dup.remember(Dup.capture(Tree.branches(W.scene(st), Tree.targeted(st, id)), st, True{}), st, id)

def Dup.parent_pose(found: Maybe<&2, S.Actor>, +s: S.Scene) -> Maybe<&2, Sp.Pose>:
  match found:
    case None{}:
      None{}
    case Some{t}:
      Some{H.world(s, t)}

def Dup.destination(anchor: Maybe<&2, S.Actor>, +s: S.Scene) -> Destination:
  match anchor:
    case None{}:
      Destination.Paste{Id.none(), Id.none(), None{}}
    case Some{+t}:
      +parent = S.parent(t)
      +pose = Dup.parent_pose(S.find(s, parent), s)
      Destination.Paste{S.id(t), parent, pose}

def Dup.paste_clip(clip: W.Clipboard, +st: W.St, +s: S.Scene, +anchor: Id.Id) -> W.St:
  W.Clipboard{xs, active} = clip
  Dup.branches(xs, st, s, active, Dup.destination(S.find(s, anchor), s))

def pasted(allowed: Bool, +st: W.St, +anchor: Id.Id) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      Dup.paste_clip(W.clipboard(W.cut(st)), st, W.scene(st), anchor)

def allowed(+st: W.St) -> Bool:
  (Mk.is_editing(st) && Bool.not(W.renaming(W.rename(st))))
