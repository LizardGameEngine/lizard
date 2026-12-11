# Duplicate selected branches alongside their roots. Allocate every id before fixing parents and
# script references, including references between branches. As in Godot, an already selected
# ancestor brings its entire branch. Copies reuse immutable mesh, material and rig data.
#
# Limits now:
# - Duplication is available in Edit.
# - Handwritten name lookups inside a script still mean whatever name its code requests.
# - Saves use the scene's existing component support (engine/scene/save.bend).

import Base
import ../../engine/scene/scene.bend as S
import ../../engine/scene/id.bend as Id
import ../../engine/script/attach.bend as At
import ../../engine/script/value.bend as Val
import ../../engine/script/rule.bend as R
import ../../projects/prefabs.bend as Pre
import ../workspace/state.bend as W
import ./make.bend as Mk
import ./rename.bend as Rn
import ./tree.bend as Tree

type Copy is Data:
  Copy{source: S.Thing, id: Id.Id, name: String, root: Id.Id}

type Plan is Data:
  Plan{copies: List<&2, Copy>, ids: Id.Ids}

def Dup.take_names(xs: List<&2, S.Thing>, +taken: Map<&2, Bool>) -> Map<&2, Bool>:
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

def Dup.plan(xs: List<&2, Tree.BranchItem>, +taken: Map<&2, Bool>, +ids: Id.Ids, +count: Nat) -> Plan:
  match xs:
    case Nil{}:
      Plan{[], ids}
    case Con{Tree.BranchItem{+h, root}, t}:
      +old = S.name(h)
      # Each attempt has a different suffix, so one more attempt than the number of names suffices.
      +name = Dup.free((count + 1n : Nat), True{}, taken, Dup.stem(String.reverse(old), old), 1n, "")
      +rest = Dup.plan(t, Map.set(&2, Bool, taken, name, True{}), Id.given(ids), (count + 1n : Nat))
      Dup.prepend(rest, Copy{h, Id.next(ids), name, root})

def Dup.id_map(xs: List<&2, Copy>, +ids: Map<&2, Id.Id>) -> Map<&2, Id.Id>:
  match xs:
    case Nil{}:
      ids
    case Con{Copy{t, id, _, _}, rest}:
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

def Dup.things(xs: List<&2, Copy>, +ids: Map<&2, Id.Id>) -> List<&2, S.Thing>:
  match xs:
    case Nil{}:
      []
    case Con{Copy{+t, id, name, _}, rest}:
      +sp : S.Spatial = S.Spatial{Dup.remap(S.parent(t), ids), S.root_position(t), S.enabled(t)}
      +copy = S.with_spatial(S.with_name(S.with_id(t, id), name), S.place(t), sp)
      S.with_inbox(S.with_scripts(copy, Dup.scripts(S.scripts(t), ids)), []) <> Dup.things(rest, ids)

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
    case Con{Copy{source, id, _, root}, t}:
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

def Dup.root_of(xs: List<&2, Copy>, +target: Id.Id) -> Id.Id:
  match xs:
    case Nil{}:
      target
    case Con{Copy{source, _, _, root}, t}:
      Bool.pick(Id.Id, Id.same(S.id(source), target), root, Dup.root_of(t, target))

# Copy the recipe, so copies of copies can open even after their immediate original is deleted.
def Dup.source(ms: List<&2, Pre.Made>, found: Maybe<&2, Pre.Made>, +base: S.Scene, +t: S.Thing, +name: String) -> Pre.Made:
  match ms found:
    case _ Some{h}:
      Pre.with_place(Pre.with_name(h, name), S.place(t))
    case Nil{} None{}:
      +i = S.index_of(base, S.id(t))
      Pre.Copied{name, i, S.name(S.at(base, i)), S.place(t)}
    case Con{+h, rest} None{}:
      +hit = Bool.pick(Maybe<&2, Pre.Made>, String.eq(Pre.name_of(h), S.name(t)), Some{h}, None{})
      Dup.source(rest, hit, base, t, name)

def Dup.made(xs: List<&2, Copy>, +base: S.Scene, +ms: List<&2, Pre.Made>) -> List<&2, Pre.Made>:
  match xs:
    case Nil{}:
      []
    case Con{Copy{t, _, name, _}, rest}:
      Dup.source(ms, None{}, base, t, name) <> Dup.made(rest, base, ms)

def Dup.rules_for(rs: List<&2, R.Rule>, +old: String, +name: String, +after: List<&2, R.Rule>) -> List<&2, R.Rule>:
  match rs:
    case Nil{}:
      after
    case Con{+h, t}:
      +rest = Dup.rules_for(t, old, name, after)
      Mk.keep_rule(Bool.not(String.eq(R.thing(h), old)), R.Rule{name, R.when(h), R.does(h)}, rest)

def Dup.rules(xs: List<&2, Copy>, +rs: List<&2, R.Rule>) -> List<&2, R.Rule>:
  match xs:
    case Nil{}:
      []
    case Con{Copy{t, _, name, _}, rest}:
      Dup.rules_for(rs, S.name(t), name, Dup.rules(rest, rs))

def Dup.with_rules(rs: List<&2, R.Rule>, +st: W.St) -> W.St:
  match rs:
    case Nil{}:
      st
    case Con{h, t}:
      W.with_rules(st, List.append(&2, R.Rule, W.rules(st), h <> t))

def Dup.commit(p: Placement, +xs: List<&2, Copy>, +ids: Id.Ids, +st: W.St, +s: S.Scene, +target: Id.Id) -> W.St:
  Placement{roots, children, after} = p
  +map = Dup.id_map(xs, Map.new(&2, Id.Id))
  +active = Dup.remap(Dup.root_of(xs, target), map)
  +c = W.cut(st)
  +mc = List.append(&2, Pre.Made, W.made(c), Dup.made(xs, W.authored(c), W.made(c)))
  +things = List.append(&2, S.Thing, S.things(s), Dup.things(xs, map))
  +scene : S.Scene = S.Scene{things, ids, Dup.placed(S.order(s), after, children)}
  +next = W.with_cut(W.with_scene(st, scene), W.rebuilt(c, mc, W.removed(c)))
  +chosen = W.chosen(Dup.with_rules(Dup.rules(xs, W.rules(st)), next), S.index_of(scene, active))
  +selected = W.with_selection(chosen, W.Selection{Id.without(roots, active), active})
  W.with_dirty(W.with_hierarchy_menu(W.reveal(selected, active), W.HierarchyMenu.Closed{}), True{})

def Dup.finish(p: Plan, +st: W.St, +s: S.Scene, +target: Id.Id) -> W.St:
  Plan{+xs, ids} = p
  Dup.commit(Dup.placement(xs), xs, ids, st, s, target)

def Dup.branches(xs: List<&2, Tree.BranchItem>, +st: W.St, +s: S.Scene, +target: Id.Id) -> W.St:
  match xs:
    case Nil{}:
      st
    case Con{h, t}:
      +names = Dup.take_names(S.things(s), Map.new(&2, Bool))
      Dup.finish(Dup.plan(h <> t, names, S.ids(s), S.count(s)), st, s, target)

def duplicate(allowed: Bool, +st: W.St, +id: Id.Id) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      +s = W.scene(st)
      Dup.branches(Tree.branches(s, Tree.targeted(st, id)), st, s, id)

def allowed(+st: W.St) -> Bool:
  (Mk.is_editing(st) && Bool.not(W.renaming(W.rename(st))))
