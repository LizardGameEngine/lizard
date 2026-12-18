# A script attached to an actor: which script (its file's name in the project's scripts/) and this
# attachment's own fields, as a Value (Engine/Source/Runtime/Scripting/value.bend). The same script on two actors is
# two attachments, each with its fields: Unity's MonoBehaviour instances, Stride's ScriptComponent
# ([AllowMultipleComponents], one object each).
#
# Where a script runs (server, client or both) is the script's, not the attachment's: its runs()
# (Engine/Source/Runtime/Scripting/script.bend).
#
# An attachment also carries its life (Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend): what Play already
# called on it, and its tick functions. of(script, fields) makes one nothing was called on, which
# is what a scene holds while it is edited.
#
# validated(before, after) is what follows an edit of an actor's attachments in the editor: each
# field the edit changed goes through its script's on_validate (Unity's OnValidate, Unreal's
# PostEditChangeProperty).
#
# Limits now:
# - An attachment names its script by the file's name: a script renamed in the project is not
#   followed, and its attachments name a script that is gone.
# - Nothing here checks that the fields are the ones the script's State declares: the project's
#   registry reads them by name (Engine/Source/Programs/script/shape.js), and a field that is missing reads as
#   zero, false or an empty text (Engine/Source/Runtime/Scripting/value.bend).

import Base
import ./value.bend as Val
import ../Engine/Lifecycle/lifecycle.bend as Life

type Attached is Data:
  Attached{script: String, fields: Val.Value, life: Life.Status}

# A script attached with these fields; nothing was called on it yet.
def of(+script: String, +fields: Val.Value) -> Attached:
  Attached{script, fields, Life.fresh()}

def script(+a: Attached) -> String:
  Attached{s, _, _} = a
  s

def fields(+a: Attached) -> Val.Value:
  Attached{_, f, _} = a
  f

def life(+a: Attached) -> Life.Status:
  Attached{_, _, l} = a
  l

def with_fields(+a: Attached, +f: Val.Value) -> Attached:
  Attached{s, _, l} = a
  Attached{s, f, l}

def with_life(+a: Attached, +l: Life.Status) -> Attached:
  Attached{s, f, _} = a
  Attached{s, f, l}

# A script a project offers (the Inspector's Add Component > Script): its name, the fields a new
# attachment gets (its initial()), and where it runs, in words (Engine/Source/Runtime/Scripting/script.bend's runs_name).
type Offer is Data:
  Offer{name: String, defaults: Val.Value, runs: String}

def kind_name(+k: Offer) -> String:
  Offer{n, _, _} = k
  n

def kind_defaults(+k: Offer) -> Val.Value:
  Offer{_, d, _} = k
  d

def kind_runs(+k: Offer) -> String:
  Offer{_, _, r} = k
  r

# A missing catalog entry has no execution lane.
def offered(+k: Offer) -> Bool:
  Bool.not(String.is_empty(kind_runs(k)))

# ---------- An actor's attachments, by their place in its list ----------

def At.pick(c: Bool, +a: Attached, +b: Attached) -> Attached:
  match c:
    case True{}:
      a
    case False{}:
      b

def At.pick_list(c: Bool, +a: List<&2, Attached>, +b: List<&2, Attached>) -> List<&2, Attached>:
  match c:
    case True{}:
      a
    case False{}:
      b

# Attachment k (the first is 0); past the end, an attachment of no script.
def nth(as: List<&2, Attached>, +k: U32) -> Attached:
  match as:
    case Nil{}:
      of("", Val.Value.Rec{[], []})
    case Con{+h, t}:
      At.pick(U32.is_eq(k, 0), h, nth(t, (k - 1 : U32)))

# The list with attachment k replaced; past the end, nothing changes.
def put(as: List<&2, Attached>, +k: U32, +x: Attached) -> List<&2, Attached>:
  match as:
    case Nil{}:
      []
    case Con{+h, +t}:
      At.pick_list(U32.is_eq(k, 0), x <> t, h <> put(t, (k - 1 : U32), x))

# The list without attachment k.
def drop(as: List<&2, Attached>, +k: U32) -> List<&2, Attached>:
  match as:
    case Nil{}:
      []
    case Con{+h, +t}:
      At.pick_list(U32.is_eq(k, 0), t, h <> drop(t, (k - 1 : U32)))

def At.pick_kind(c: Bool, +a: Offer, +b: Offer) -> Offer:
  match c:
    case True{}:
      a
    case False{}:
      b

# The kind with this name among a project's (a kind of no script when there is none).
def kind_of(ks: List<&2, Offer>, +name: String) -> Offer:
  match ks:
    case Nil{}:
      Offer{name, Val.Value.Rec{[], []}, ""}
    case Con{+h, t}:
      At.pick_kind(String.eq(kind_name(h), name), h, kind_of(t, name))

# ---------- After an edit (on_validate) ----------

def At.validate_fields(~validate: @+name: String -> @+v: Val.Value -> @+field: String -> Val.Value, +name: String, fields: List<&2, String>, +v: Val.Value) -> Val.Value:
  match fields:
    case Nil{}:
      v
    case Con{+h, t}:
      At.validate_fields(~validate, name, t, validate(name, v, h))

def At.validate_one(~validate: @+name: String -> @+v: Val.Value -> @+field: String -> Val.Value, same_script: Bool, +before: Attached, +after: Attached) -> Attached:
  match same_script:
    case True{}:
      with_fields(after, At.validate_fields(~validate, script(after), Val.changed(fields(before), fields(after)), fields(after)))
    case False{}:
      after

# An actor's attachments after an edit, validated: every field the edit changed is given, with the
# attachment's fields, to `validate` (a project's registry's validated: the script's on_validate),
# and the fields it gives back are the attachment's. `before` is what they were before the edit; an
# attachment that is not of the same script as the one at its place before is left as it is.
def validated(~validate: @+name: String -> @+v: Val.Value -> @+field: String -> Val.Value, before: List<&2, Attached>, after: List<&2, Attached>) -> List<&2, Attached>:
  match before after:
    case Con{+b, bt} Con{+a, at}:
      At.validate_one(~validate, String.eq(script(b), script(a)), b, a) <> validated(~validate, bt, at)
    case _ +rest:
      rest

# Did the edit change a field of an attachment that was there before it?
def edited(before: List<&2, Attached>, after: List<&2, Attached>) -> Bool:
  match before after:
    case Con{+b, bt} Con{+a, at}:
      ((String.eq(script(b), script(a)) && Bool.not(List.is_empty(&2, String, Val.changed(fields(b), fields(a))))) || edited(bt, at))
    case _ _:
      False{}
