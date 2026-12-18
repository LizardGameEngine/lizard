# The Hierarchy presents scene objects in sibling order, following parent ids.
#
# Limits now:
# - One object moves at a time. Moving preserves its world transform when the new parent can
#   represent it with a local TRS.

import Base
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/hierarchy.bend as H
import ../../Runtime/Engine/Scene/id.bend as Id
import ../workspace/state.bend as W

type Entry is Data:
  Entry{actor: S.Actor, index: U32}

type Row is Data:
  Row{entry: Entry, depth: U32, position: U32, size: U32, branch: Bool}

type BranchItem is Data:
  BranchItem{actor: S.Actor, root: Id.Id}

def Tree.index(xs: List<&2, S.Actor>, +i: U32, +by_id: Map<&2, Maybe<&2, Entry>>) -> Map<&2, Maybe<&2, Entry>>:
  match xs:
    case Nil{}:
      by_id
    case Con{+h, t}:
      Tree.index(t, (i + 1 : U32), Map.set(&2, Maybe<&2, Entry>, by_id, Id.key(S.id(h)), Some{Entry{h, i}}))

def children(+by_parent: Map<&2, List<&2, Entry>>, +parent: Id.Id) -> List<&2, Entry>:
  Pair.snd(Map<&2, List<&2, Entry>>, List<&2, Entry>, Map.get(List<&2, Entry>, [], by_parent, Id.key(parent)))

def Tree.add_entry(entry: Maybe<&2, Entry>, +by_parent: Map<&2, List<&2, Entry>>) -> Map<&2, List<&2, Entry>>:
  match entry:
    case None{}:
      by_parent
    case Some{Entry{+t, +i}}:
      +p = S.parent(t)
      Map.set(&2, List<&2, Entry>, by_parent, Id.key(p), Entry{t, i} <> children(by_parent, p))

def Tree.group(ids: List<&2, Id.Id>, +by_id: Map<&2, Maybe<&2, Entry>>, +by_parent: Map<&2, List<&2, Entry>>) -> Map<&2, List<&2, Entry>>:
  match ids:
    case Nil{}:
      by_parent
    case Con{+h, t}:
      +entry = Pair.snd(Map<&2, Maybe<&2, Entry>>, Maybe<&2, Entry>, Map.get(Maybe<&2, Entry>, None{}, by_id, Id.key(h)))
      Tree.group(t, by_id, Tree.add_entry(entry, by_parent))

def Tree.count(+xs: List<&2, Entry>) -> U32:
  U32.from_nat(List.length(&2, Entry, xs))

def Tree.unfolded(folded: Bool, +xs: List<&2, Entry>) -> List<&2, Entry>:
  match folded:
    case True{}:
      []
    case False{}:
      xs

def Tree.walk(fuel: Nat, xs: List<&2, Entry>, +by_parent: Map<&2, List<&2, Entry>>, +st: W.St, +depth: U32, +pos: U32, +size: U32, +after: List<&2, Row>) -> List<&2, Row>:
  match fuel xs:
    case 0n _:
      after
    case 1n++rest Nil{}:
      after
    case 1n++rest Con{Entry{+h, +i}, t}:
      +kids = children(by_parent, S.id(h))
      +n = Tree.count(kids)
      +siblings = Tree.walk(rest, t, by_parent, st, depth, (pos + 1 : U32), size, after)
      +visible = Tree.unfolded(W.folded(st, S.id(h)), kids)
      Row{Entry{h, i}, depth, pos, size, U32.is_gt(n, 0)} <>
        Tree.walk(rest, visible, by_parent, st, (depth + 1 : U32), 1, n, siblings)

def Tree.groups(+s: S.Scene) -> Map<&2, List<&2, Entry>>:
  +by_id = Tree.index(S.actors(s), 0, Map.new(&2, Maybe<&2, Entry>))
  Tree.group(List.reverse(&2, Id.Id, S.order(s)), by_id, Map.new(&2, List<&2, Entry>))

def rows(+st: W.St) -> List<&2, Row>:
  +s = W.scene(st)
  +groups = Tree.groups(s)
  +roots = children(groups, Id.none())
  Tree.walk(S.count(s), roots, groups, st, 0, 1, Tree.count(roots), [])

def contains(+set: Map<&2, Bool>, +id: Id.Id) -> Bool:
  Pair.snd(Map<&2, Bool>, Bool, Map.get(Bool, False{}, set, Id.key(id)))

def add_ids(ids: List<&2, Id.Id>, +set: Map<&2, Bool>) -> Map<&2, Bool>:
  match ids:
    case Nil{}:
      set
    case Con{h, t}:
      add_ids(t, Map.set(&2, Bool, set, Id.key(h), True{}))

def Tree.collect(fuel: Nat, xs: List<&2, Entry>, +groups: Map<&2, List<&2, Entry>>, +targets: Map<&2, Bool>, +root: Id.Id, +after: List<&2, BranchItem>) -> List<&2, BranchItem>:
  match fuel xs:
    case 1n++rest Con{Entry{+h, _}, t}:
      +id = S.id(h)
      +owner = Bool.pick(Id.Id, (Id.is_none(root) && contains(targets, id)), id, root)
      +siblings = Tree.collect(rest, t, groups, targets, root, after)
      +below = Tree.collect(rest, children(groups, id), groups, targets, owner, siblings)
      Bool.pick(List<&2, BranchItem>, Id.is_none(owner), below, BranchItem{h, owner} <> below)
    case _ _:
      after

# Sibling order, including folded descendants. An ancestor in the selection owns the whole branch.
def branches(+s: S.Scene, +targets: List<&2, Id.Id>) -> List<&2, BranchItem>:
  +groups = Tree.groups(s)
  Tree.collect(S.count(s), children(groups, Id.none()), groups, add_ids(targets, Map.new(&2, Bool)), Id.none(), [])

def Tree.mark(xs: List<&2, BranchItem>, +set: Map<&2, Bool>) -> Map<&2, Bool>:
  match xs:
    case Nil{}:
      set
    case Con{BranchItem{h, _}, t}:
      Tree.mark(t, Map.set(&2, Bool, set, Id.key(S.id(h)), True{}))

def marked(+s: S.Scene, +targets: List<&2, Id.Id>) -> Map<&2, Bool>:
  Tree.mark(branches(s, targets), Map.new(&2, Bool))

# A menu on a selected row acts on the selection. An outside row is its own target.
def targeted(+st: W.St, +id: Id.Id) -> List<&2, Id.Id>:
  +selected = W.selected_ids(st)
  Bool.pick(List<&2, Id.Id>, Id.contains(selected, id), selected, [id])

def without(ids: List<&2, Id.Id>, +gone: Map<&2, Bool>) -> List<&2, Id.Id>:
  match ids:
    case Nil{}:
      []
    case Con{+h, t}:
      +rest = without(t, gone)
      Bool.pick(List<&2, Id.Id>, contains(gone, h), rest, h <> rest)

def payload(+i: Id.Id) -> String:
  "hierarchy:" ++ Id.key(i)

def is_move(+data: String) -> Bool:
  String.starts_with(data, "hierarchy:")

def Tree.source(ids: List<&2, Id.Id>, +data: String) -> Id.Id:
  match ids:
    case Nil{}:
      Id.none()
    case Con{+h, t}:
      Bool.pick(Id.Id, String.eq(payload(h), data), h, Tree.source(t, data))

def Tree.insert(hit: Bool, before: Bool, +h: Id.Id, +t: List<&2, Id.Id>, +rest: List<&2, Id.Id>, +mover: Id.Id) -> List<&2, Id.Id>:
  match hit before:
    case True{} True{}:
      mover <> h <> t
    case True{} False{}:
      h <> mover <> t
    case False{} _:
      h <> rest

def Tree.paste(xs: List<&2, Id.Id>, +mover: Id.Id, +anchor: Id.Id, +before: Bool) -> List<&2, Id.Id>:
  match xs:
    case Nil{}:
      [mover]
    case Con{+h, +t}:
      Tree.insert(Id.same(h, anchor), before, h, t, Tree.paste(t, mover, anchor, before), mover)

def Tree.arrange(pos: W.DropPosition, +others: List<&2, Id.Id>, +mover: Id.Id, +anchor: Id.Id) -> List<&2, Id.Id>:
  match pos:
    case W.DropPosition.Before{}:
      Tree.paste(others, mover, anchor, True{})
    case W.DropPosition.After{}:
      Tree.paste(others, mover, anchor, False{})
    case W.DropPosition.Child{}:
      List.append(&2, Id.Id, others, [mover])

def Tree.reordered(+s: S.Scene, +mover: Id.Id, +anchor: Id.Id, +pos: W.DropPosition) -> S.Scene:
  S.with_order(s, Tree.arrange(pos, Id.without(S.order(s), mover), mover, anchor))

def Tree.parent(+s: S.Scene, +anchor: Id.Id, pos: W.DropPosition) -> Id.Id:
  match pos:
    case W.DropPosition.Child{}:
      anchor
    case _:
      S.parent(S.at(s, S.index_of(s, anchor)))

def Tree.commit(ok: Bool, +st: W.St, +s: S.Scene, +i: U32, +mover: Id.Id, +anchor: Id.Id, +pos: W.DropPosition) -> W.St:
  match ok:
    case False{}:
      st
    case True{}:
      W.with_dirty(W.reveal(W.chosen(W.with_scene(st, Tree.reordered(s, mover, anchor, pos)), i), mover), True{})

def Tree.move(valid: Bool, +st: W.St, +mover: Id.Id, +parent: Id.Id, +anchor: Id.Id, +pos: W.DropPosition) -> W.St:
  match valid:
    case False{}:
      st
    case True{}:
      +s = W.scene(st)
      +i = S.index_of(s, mover)
      +next = H.reparent(s, mover, parent)
      Tree.commit(Id.same(S.parent(S.at(next, i)), parent), st, next, i, mover, anchor, pos)

def moved(+st: W.St, +anchor: Id.Id, +pos: W.DropPosition, +data: String) -> W.St:
  +s = W.scene(st)
  +from = Tree.source(S.order(s), data)
  +parent = Tree.parent(s, anchor, pos)
  +valid = (U32.is_eq(W.play_mode(st), 0) && Bool.not(Id.is_none(from)) && (Id.is_none(anchor) || Id.alive(S.ids(s), anchor))
    && Bool.not(Id.same(from, anchor)) && Bool.not(S.includes_ancestor(s, from, parent)))
  Tree.move(valid, st, from, parent, anchor, pos)
