# Duplicate a branch as a sibling of its root. Allocate every id before fixing a parent or a script
# reference, as Godot's Node::duplicate_from_editor does for its connections. Values in the new
# objects can be edited independently. Immutable mesh, material and rig data can be reused.
#
# Limits now:
# - The Hierarchy duplicates one selected branch at a time, in Edit.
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
  Copy{source: S.Thing, id: Id.Id, name: String}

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

def Dup.plan(xs: List<&2, S.Thing>, +taken: Map<&2, Bool>, +ids: Id.Ids, +count: Nat) -> Plan:
  match xs:
    case Nil{}:
      Plan{[], ids}
    case Con{+h, t}:
      +old = S.name(h)
      # Each attempt has a different suffix, so one more attempt than the number of names suffices.
      +name = Dup.free((count + 1n : Nat), True{}, taken, Dup.stem(String.reverse(old), old), 1n, "")
      +rest = Dup.plan(t, Map.set(&2, Bool, taken, name, True{}), Id.given(ids), (count + 1n : Nat))
      Dup.prepend(rest, Copy{h, Id.next(ids), name})

def Dup.id_map(xs: List<&2, Copy>, +ids: Map<&2, Id.Id>) -> Map<&2, Id.Id>:
  match xs:
    case Nil{}:
      ids
    case Con{Copy{t, id, _}, rest}:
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
    case Con{Copy{+t, id, name}, rest}:
      +sp : S.Spatial = S.Spatial{Dup.remap(S.parent(t), ids), S.root_position(t), S.enabled(t)}
      +copy = S.with_spatial(S.with_name(S.with_id(t, id), name), S.place(t), sp)
      S.with_inbox(S.with_scripts(copy, Dup.scripts(S.scripts(t), ids)), []) <> Dup.things(rest, ids)

def Dup.order(xs: List<&2, Copy>) -> List<&2, Id.Id>:
  match xs:
    case Nil{}:
      []
    case Con{Copy{_, id, _}, t}:
      id <> Dup.order(t)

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
    case Con{Copy{t, _, name}, rest}:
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
    case Con{Copy{t, _, name}, rest}:
      Dup.rules_for(rs, S.name(t), name, Dup.rules(rest, rs))

def Dup.with_rules(rs: List<&2, R.Rule>, +st: W.St) -> W.St:
  match rs:
    case Nil{}:
      st
    case Con{h, t}:
      W.with_rules(st, List.append(&2, R.Rule, W.rules(st), h <> t))

def Dup.finish(p: Plan, +st: W.St, +s: S.Scene, +root: Id.Id) -> W.St:
  Plan{+xs, ids} = p
  +map = Dup.id_map(xs, Map.new(&2, Id.Id))
  +selected = Dup.remap(root, map)
  +c = W.cut(st)
  +mc = List.append(&2, Pre.Made, W.made(c), Dup.made(xs, W.authored(c), W.made(c)))
  +things = List.append(&2, S.Thing, S.things(s), Dup.things(xs, map))
  +order = List.append(&2, Id.Id, S.order(s), Dup.order(xs))
  +scene = Tree.reordered(S.Scene{things, ids, order}, selected, root, W.DropPosition.After{})
  +next = W.with_cut(W.with_scene(st, scene), W.rebuilt(c, mc, W.removed(c)))
  +chosen = W.reveal(W.chosen(Dup.with_rules(Dup.rules(xs, W.rules(st)), next), U32.from_nat(S.count(s))), selected)
  W.with_dirty(W.with_hierarchy_menu(chosen, W.HierarchyMenu.Closed{}), True{})

def Dup.branch(found: Maybe<&2, S.Thing>, +st: W.St) -> W.St:
  match found:
    case None{}:
      st
    case Some{+root}:
      +s = W.scene(st)
      +names = Dup.take_names(S.things(s), Map.new(&2, Bool))
      Dup.finish(Dup.plan(Tree.branch(s, root), names, S.ids(s), S.count(s)), st, s, S.id(root))

def duplicate(allowed: Bool, +st: W.St, +id: Id.Id) -> W.St:
  match allowed:
    case False{}:
      st
    case True{}:
      Dup.branch(S.find(W.scene(st), id), st)

def allowed(+st: W.St) -> Bool:
  (Mk.is_editing(st) && Bool.not(W.renaming(W.rename(st))))
