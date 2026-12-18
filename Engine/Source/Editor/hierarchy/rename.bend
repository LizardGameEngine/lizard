# Inline object renaming. The id stays the same, including when the object was authored.
#
# Limits now:
# - One object can be renamed at a time in Edit. Scene names and assets have their own workflows.
# - New names must be unique in the scene because existing rules and saved references use names.
# - Lookups in handwritten scripts use the new object name.

import Base
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/id.bend as Id
import ../../Runtime/Scripting/rule.bend as R
import ../../../../Projects/prefabs.bend as Pre
import ../workspace/state.bend as W
import ../workspace/pieces.bend as P
import ./make.bend as Mk

# Unreal's ActorEditorUtils requires a label below NAME_SIZE (1024, including NUL).
# Its FString length on Windows counts one UTF-16 code unit for BMP characters, two above.
def limit() -> Nat:
  1023n

def Rename.char_units(+c: Char) -> Nat:
  Bool.pick(Nat, U32.is_gt(Char.to_u32(c), 65535), 2n, 1n)

def Rename.units(s: String) -> Nat:
  match s:
    case SNil{}:
      0n
    case SCon{h, t}:
      (Rename.char_units(h) + Rename.units(t) : Nat)

def Rename.prefix_char(fits: Bool, h: Char, t: String) -> String:
  match fits:
    case True{}:
      SCon{h, t}
    case False{}:
      ""

# Keep whole characters when reserving room for a generated suffix.
def prefix(s: String, room: Nat) -> String:
  match s room:
    case SNil{} _:
      ""
    case _ 0n:
      ""
    case SCon{+h, t} 1n++rest:
      +units = Rename.char_units(h)
      Rename.prefix_char(Nat.is_ge((1n + rest : Nat), units), h, prefix(t, (rest - (units - 1n : Nat) : Nat)))

# The input is single-line. Unity's Transform.Find treats '/' as a hierarchy path separator.
def Rename.invalid(s: String) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{h, t}:
      +cp = Char.to_u32(h)
      (U32.is_eq(cp, 47) || U32.is_lt(cp, 32) || (U32.is_ge(cp, 127) && U32.is_le(cp, 159))
        || U32.is_eq(cp, 8232) || U32.is_eq(cp, 8233) || Rename.invalid(t))

def problem(+name: String, +taken: Bool) -> String:
  +prefix = String.take(name, (limit() + 1n : Nat))
  P.pick_text(String.is_empty(name), "Enter an object name.",
    P.pick_text(Nat.is_gt(Rename.units(prefix), limit()), "The name must fit in " ++ Nat.show(limit()) ++ " UTF-16 code units.",
      P.pick_text(String.eq(String.to_lower(prefix), "none"), "None is a reserved name.",
        P.pick_text(Rename.invalid(prefix), "Use a single line without / or control characters.",
          P.pick_text(taken, "Another object already uses this name.", "")))))

def Rename.start(found: Maybe<&2, S.Actor>, +st: W.St) -> W.St:
  match found:
    case None{}:
      st
    case Some{+t}:
      +id = S.id(t)
      +selected = W.reveal(W.chosen(st, S.index_of(W.scene(st), id)), id)
      W.with_rename(W.with_hierarchy_menu(selected, W.HierarchyMenu.Closed{}), W.Rename.Draft{id, S.name(t), ""})

def Rename.begin_in(editing: Bool, +st: W.St, +id: Id.Id) -> W.St:
  match editing:
    case True{}:
      Rename.start(S.find(W.scene(st), id), st)
    case False{}:
      st

def begin(+st: W.St, +id: Id.Id) -> W.St:
  Rename.begin_in(Mk.is_editing(st), st, id)

def cancel(+st: W.St) -> W.St:
  W.with_rename(st, W.Rename.Closed{})

def typed(draft: W.Rename, +st: W.St, +text: String) -> W.St:
  match draft:
    case W.Rename.Closed{}:
      st
    case W.Rename.Draft{id, _, _}:
      W.with_rename(st, W.Rename.Draft{id, text, ""})

def Rename.prefabs(xs: List<&2, Pre.Made>, +old: String, +name: String) -> List<&2, Pre.Made>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      +n = Pre.name_of(h)
      Pre.with_name(h, P.pick_text(String.eq(n, old), name, n)) <> Rename.prefabs(t, old, name)

def Rename.rule(hit: Bool, shared: Bool, +r: R.Rule, +name: String, +rest: List<&2, R.Rule>) -> List<&2, R.Rule>:
  match hit shared:
    case True{} True{}:
      r <> R.Rule{name, R.when(r), R.does(r)} <> rest
    case True{} False{}:
      R.Rule{name, R.when(r), R.does(r)} <> rest
    case False{} _:
      r <> rest

def Rename.rules(rs: List<&2, R.Rule>, +old: String, +name: String, +shared: Bool) -> List<&2, R.Rule>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Rename.rule(String.eq(R.actor(h), old), shared, h, name, Rename.rules(t, old, name, shared))

def Rename.update_rules(has: Bool, +st: W.St, +old: String, +name: String) -> W.St:
  match has:
    case False{}:
      st
    case True{}:
      W.with_rules(st, Rename.rules(W.rules(st), old, name, Mk.has(Mk.names(W.scene(st)), old)))

def Rename.applied(+st: W.St, +t: S.Actor, +name: String) -> W.St:
  +s = W.scene(st)
  +c = W.cut(st)
  +old = S.name(t)
  +i = S.index_of(s, S.id(t))
  +next = W.with_scene(st, S.put(s, i, S.with_name(t, name)))
  +made = W.with_cut(next, W.with_made(c, Rename.prefabs(W.made(c), old, name)))
  W.with_dirty(cancel(Rename.update_rules(Mk.names_rule(W.rules(st), old), made, old, name)), True{})

def Rename.finish(unchanged: Bool, valid: Bool, +st: W.St, +t: S.Actor, +text: String, +name: String, +error: String) -> W.St:
  match unchanged valid:
    case True{} _:
      cancel(st)
    case False{} True{}:
      Rename.applied(st, t, name)
    case False{} False{}:
      W.with_rename(st, W.Rename.Draft{S.id(t), text, error})

def Rename.submit(found: Maybe<&2, S.Actor>, +st: W.St, +text: String) -> W.St:
  match found:
    case None{}:
      cancel(st)
    case Some{+t}:
      +name = String.trim(text)
      +error = problem(name, Mk.has(Mk.names(W.scene(st)), name))
      Rename.finish(String.eq(S.name(t), name), String.is_empty(error), st, t, text, name, error)

def commit(draft: W.Rename, +st: W.St) -> W.St:
  match draft:
    case W.Rename.Closed{}:
      st
    case W.Rename.Draft{id, text, _}:
      Rename.submit(S.find(W.scene(st), id), st, text)

def key(escape: Bool, enter: Bool, +st: W.St) -> W.St:
  match escape enter:
    case True{} _:
      cancel(st)
    case False{} True{}:
      commit(W.rename(st), st)
    case False{} False{}:
      st
