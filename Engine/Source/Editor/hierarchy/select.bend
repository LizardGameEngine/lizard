# Selection in the Hierarchy. The workspace's active object still drives the Inspector and gizmo.
# Additional objects and the range anchor use generation-bearing scene ids.
#
# Limits now:
# - Delete acts on the whole selection. Object editing tools act on one object at a time.
# - Ranges use visible rows. An anchor hidden by a fold falls back to the visible active object
#   or the endpoint clicked.

import Base
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/id.bend as Id
import ../workspace/state.bend as W
import ./tree.bend as T

def visible(rows: List<&2, T.Row>, +id: Id.Id) -> Bool:
  match rows:
    case Nil{}:
      False{}
    case Con{T.Row{T.Entry{h, _}, _, _, _, _}, rest}:
      (Id.same(S.id(h), id) || visible(rest, id))

def Sel.span(rows: List<&2, T.Row>, +a: Id.Id, +b: Id.Id, +inside: Bool) -> List<&2, Id.Id>:
  match rows:
    case Nil{}:
      []
    case Con{T.Row{T.Entry{h, _}, _, _, _, _}, rest}:
      +id = S.id(h)
      +first = Id.same(a, id)
      +last = Id.same(b, id)
      +include = (inside || first || last)
      done = ((inside && (first || last)) || (first && last))
      next = Bool.pick(Unit -> List<&2, Id.Id>, done, _ => [], _ => Sel.span(rest, a, b, include))
      +tail = next(Unit{})
      Bool.pick(List<&2, Id.Id>, include, id <> tail, tail)

def Sel.range(+st: W.St, +i: U32, +id: Id.Id) -> W.St:
  +rows = T.rows(st)
  +a = W.anchor(st)
  +active = W.active_id(st)
  +fallback = Bool.pick(Id.Id, visible(rows, active), active, id)
  +start = Bool.pick(Id.Id, visible(rows, a), a, fallback)
  +ids = Sel.span(rows, start, id, False{})
  W.with_selection(W.chosen(st, i), W.Selection{Id.without(ids, id), start})

def Sel.deselected(xs: List<&2, Id.Id>, +st: W.St, +s: S.Scene) -> W.St:
  match xs:
    case Nil{}:
      W.chosen(st, U32.from_nat(S.count(s)))
    case Con{+i, rest}:
      W.with_selection(W.chosen(st, S.index_of(s, i)), W.Selection{rest, i})

def Sel.toggle(active: Bool, other: Bool, +st: W.St, +i: U32, +id: Id.Id) -> W.St:
  match active other:
    case True{} _:
      Sel.deselected(W.other_selected(st), st, W.scene(st))
    case False{} True{}:
      W.with_selection(st, W.Selection{Id.without(W.other_selected(st), id), W.active_id(st)})
    case False{} False{}:
      W.with_selection(W.chosen(st, i), W.Selection{W.selected_ids(st), id})

def picked(valid: Bool, range: Bool, toggle: Bool, +st: W.St, +i: U32) -> W.St:
  match valid range toggle:
    case False{} _ _:
      st
    case True{} True{} _:
      Sel.range(st, i, S.id(S.at(W.scene(st), i)))
    case True{} False{} True{}:
      +id = S.id(S.at(W.scene(st), i))
      Sel.toggle(Id.same(W.active_id(st), id), Id.contains(W.other_selected(st), id), st, i, id)
    case True{} False{} False{}:
      W.chosen(st, i)

def pick(+st: W.St, +i: U32, +toggle: Bool, +range: Bool) -> W.St:
  picked(U32.is_lt(i, U32.from_nat(S.count(W.scene(st)))), range, toggle, st, i)
