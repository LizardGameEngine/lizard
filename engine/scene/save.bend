# Saving a scene: what was edited, written back as Bend.
#
# A scene is code (projects/<name>/scenes/<Scene>.bend). Saving does not rewrite that code: it
# writes what differs from it, as Godot's .tscn stores only "properties [not] equal to the
# default value" and a Unity prefab instance stores its overrides. The difference is a list of
# places: for each thing whose place (Transform) was changed, its name and its place now. The
# file is projects/<name>/scenes/saved/<Scene>.bend, beside the scene's code (a folder of its
# own: a Bend import path takes plain names, so "<Scene>.saved.bend" cannot be imported); the project's
# registry (tools/project/registry.js) applies it to the scene when the scene opens, so what was
# saved is what opens.
#
# Things made in the editor (projects/prefabs.bend) are saved whole, by kind, name and place
# (made), and things of the code that were deleted by name (removed), as a Unity prefab instance
# keeps its added and removed objects beside its overrides.
#
# Bend writes the file's text (text) and says where it goes (file); the editor's dev server only
# writes it to disk (tools/dev.ts), because a browser page cannot write a file in every browser
# (showSaveFilePicker is Chromium only, per MDN). References: docs/references/play-save-undo.md.
#
# The scene's rules (engine/script/rule.bend) are saved beside the places, whole, as Godot keeps a
# scene's [connection] lines in its .tscn and Unity a UnityEvent's persistent calls in the scene:
# once the editor has saved rules (has_rules), they are the project's rules, in place of the ones
# its code writes.
#
# A thing's tags are saved when they differ from the code's (tagged). The scripts attached to
# things (engine/script/attach.bend) are saved whole, as the rules are (attached): each with the
# name of its thing, its script, and its fields; a field that refers to a thing is written as that
# thing's name, since ids are given again when the scene opens (engine/scene/id.bend). Opening the
# scene puts every attachment's fields over its script's defaults and turns names back into ids
# (settled).
#
# A thing's parts (engine/scene/part.bend) are saved as its tags are: when they differ from the
# code's (parted), and whole, so a part taken off a thing of the code stays off.
#
# Limits now:
# - Places, object names, hierarchy, rules, tags, parts and attached scripts are saved. Material values, shader
#   choices and clips added to characters still need save support.
# - Rules and attached scripts are saved whole, not as a difference from the code's: after the
#   editor saved them, one changed in the project's code is not seen.
# - Places, tags, parts and scripts are found by name (the first match). Hierarchy rows use the
#   restored storage index guarded by the object's name.
# - Saving needs `bun run dev`: a built copy (dist/) has no server to write the file.

import Base
import ../core/vec.bend as V
import ../core/quat.bend as Q
import ../core/transform.bend as Tr
import ./scene.bend as S
import ./id.bend as Id
import ./place.bend as Pl
import ./part.bend as Part
import ../physics/shape.bend as Sh
import ../terrain/land.bend as Ld
import ../script/rule.bend as R
import ../script/attach.bend as At
import ../script/value.bend as Val

type Placed is Data:
  Placed{name: String, place: Tr.Transform}

# ---------- Applying what was saved ----------

def Save.pick_place(c: Bool, +a: Tr.Transform, +b: Tr.Transform) -> Tr.Transform:
  match c:
    case True{}:
      a
    case False{}:
      b


def Save.apply_place(find: Bool, +t: S.Thing, +p: Tr.Transform) -> S.Thing:
  match find:
    case True{}:
      S.with_place(t, p)
    case False{}:
      t

def Save.place_of(ps: List<&2, Placed>, +t: S.Thing) -> S.Thing:
  match ps:
    case Nil{}:
      t
    case Con{Placed{n, p}, rest}:
      Save.apply_place(String.eq(n, S.name(t)), Save.place_of(rest, t), p)

def Save.things(xs: List<&2, S.Thing>, +ps: List<&2, Placed>) -> List<&2, S.Thing>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      Save.place_of(ps, h) <> Save.things(t, ps)

# The scene with every saved place put back.
def apply(+s: S.Scene, +ps: List<&2, Placed>) -> S.Scene:
  S.with_things(s, Save.things(S.things(s), ps))

# ---------- What changed ----------

def Save.same3(+a: V.V3, +b: V.V3) -> Bool:
  (F32.is_eq(V.x(a), V.x(b)) && F32.is_eq(V.y(a), V.y(b)) && F32.is_eq(V.z(a), V.z(b)))

def Save.sameq(+a: Q.Q, +b: Q.Q) -> Bool:
  Q.Q{ax, ay, az, aw} = a
  Q.Q{bx, by, bz, bw} = b
  (F32.is_eq(ax, bx) && F32.is_eq(ay, by) && F32.is_eq(az, bz) && F32.is_eq(aw, bw))

def same_place(+a: Tr.Transform, +b: Tr.Transform) -> Bool:
  (Save.same3(Tr.position(a), Tr.position(b)) && Save.sameq(Tr.rotation(a), Tr.rotation(b)) && Save.same3(Tr.scale(a), Tr.scale(b)))

def Save.keep(c: Bool, +p: Placed, rest: List<&2, Placed>) -> List<&2, Placed>:
  match c:
    case True{}:
      p <> rest
    case False{}:
      rest

def Save.base_place(xs: List<&2, S.Thing>, +name: String, +none: Tr.Transform) -> Tr.Transform:
  match xs:
    case Nil{}:
      none
    case Con{+h, t}:
      Save.pick_place(String.eq(S.name(h), name), S.place(h), Save.base_place(t, name, none))

def Save.in_base(xs: List<&2, S.Thing>, +name: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (String.eq(S.name(h), name) || Save.in_base(t, name))

# The places of `now` that differ from the project's own scene `base`.

def Save.changed_go(now: List<&2, S.Thing>, +base: List<&2, S.Thing>) -> List<&2, Placed>:
  match now:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      Save.keep(Bool.not(same_place(S.place(h), Save.base_place(base, S.name(h), S.place(h)))) || Bool.not(Save.in_base(base, S.name(h))),
        Placed{S.name(h), S.place(h)}, Save.changed_go(t, base))

def changed(+base: S.Scene, +now: S.Scene) -> List<&2, Placed>:
  Save.changed_go(S.things(now), S.things(base))

# ---------- Tags ----------

# A thing's tags, saved when they differ from the code's (or the thing is not in the code).
type Tagged is Data:
  Tagged{name: String, tags: List<&2, String>}

def Save.pick_tags(c: Bool, +a: List<&2, String>, +b: List<&2, String>) -> List<&2, String>:
  match c:
    case True{}:
      a
    case False{}:
      b

def Save.tags_of(gs: List<&2, Tagged>, +name: String, +now: List<&2, String>) -> List<&2, String>:
  match gs:
    case Nil{}:
      now
    case Con{Tagged{n, g}, +t}:
      Save.pick_tags(String.eq(n, name), g, Save.tags_of(t, name, now))

def Save.tag_things(xs: List<&2, S.Thing>, +gs: List<&2, Tagged>) -> List<&2, S.Thing>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      S.with_tags(h, Save.tags_of(gs, S.name(h), S.tags(h))) <> Save.tag_things(t, gs)

# The scene with every saved thing's tags put back.
def tag(+s: S.Scene, +gs: List<&2, Tagged>) -> S.Scene:
  S.with_things(s, Save.tag_things(S.things(s), gs))

def Save.same_tags(xs: List<&2, String>, ys: List<&2, String>) -> Bool:
  match xs ys:
    case Nil{} Nil{}:
      True{}
    case Con{+a, at} Con{+b, bt}:
      (String.eq(a, b) && Save.same_tags(at, bt))
    case _ _:
      False{}

def Save.base_tags(xs: List<&2, S.Thing>, +name: String) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Save.pick_tags(String.eq(S.name(h), name), S.tags(h), Save.base_tags(t, name))

def Save.keep_tags(c: Bool, +g: Tagged, rest: List<&2, Tagged>) -> List<&2, Tagged>:
  match c:
    case True{}:
      g <> rest
    case False{}:
      rest

def Save.tags_changed_go(now: List<&2, S.Thing>, +base: List<&2, S.Thing>) -> List<&2, Tagged>:
  match now:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      Save.keep_tags(Bool.not(Save.same_tags(S.tags(h), Save.base_tags(base, S.name(h)))),
        Tagged{S.name(h), S.tags(h)}, Save.tags_changed_go(t, base))

# The tags of `now` that differ from the project's own scene `base`.
def tags_changed(+base: S.Scene, +now: S.Scene) -> List<&2, Tagged>:
  Save.tags_changed_go(S.things(now), S.things(base))

# ---------- Attached scripts ----------

# A script attached to the thing with this name, as a saved scene (or a scene's code) writes it:
# its fields with references as names (Val.Value.Named).
type Attachment is Data:
  Attachment{thing: String, script: String, fields: Val.Value}

def Save.pick_u(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

# The place of the first thing with this name (n + the list's length when there is none).
def Save.named_index(xs: List<&2, S.Thing>, +name: String, +n: U32) -> U32:
  match xs:
    case Nil{}:
      n
    case Con{+h, t}:
      Save.pick_u(String.eq(S.name(h), name), n, Save.named_index(t, name, (n + 1 : U32)))

def Save.attach_one(+s: S.Scene, +a: Attachment) -> S.Scene:
  Attachment{n, k, f} = a
  +i = Save.named_index(S.things(s), n, 0)
  S.put(s, i, S.with_scripts(S.at(s, i), List.append(&2, At.Attached, S.scripts(S.at(s, i)), [At.Attached{k, f}])))

def Save.attach_all(as: List<&2, Attachment>, +s: S.Scene) -> S.Scene:
  match as:
    case Nil{}:
      s
    case Con{+h, t}:
      Save.attach_all(t, Save.attach_one(s, h))

def Save.stripped(xs: List<&2, S.Thing>) -> List<&2, S.Thing>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      S.with_scripts(h, []) <> Save.stripped(t)

def Save.strip_if(own: Bool, +s: S.Scene) -> S.Scene:
  match own:
    case True{}:
      S.with_things(s, Save.stripped(S.things(s)))
    case False{}:
      s

# The scene with the attachments saved: when the editor saved its own (own), they replace the
# code's; each goes to the first thing with its thing's name (none, when there is no such thing).
def attach(+s: S.Scene, +own: Bool, +as: List<&2, Attachment>) -> S.Scene:
  Save.attach_all(as, Save.strip_if(own, s))

def Save.pick_id(c: Bool, +a: Id.Id, +b: Id.Id) -> Id.Id:
  match c:
    case True{}:
      a
    case False{}:
      b

def Save.id_named(xs: List<&2, S.Thing>, +name: String) -> Id.Id:
  match xs:
    case Nil{}:
      Id.none()
    case Con{+h, t}:
      Save.pick_id(String.eq(S.name(h), name), S.id(h), Save.id_named(t, name))

def Save.resolved_one(+v: Val.Value, +xs: List<&2, S.Thing>) -> Val.Value:
  match v:
    case Val.Value.Named{n}:
      Val.Value.Ref{Save.id_named(xs, n)}
    case _:
      v

def Save.resolved_list(vs: List<&2, Val.Value>, +xs: List<&2, S.Thing>) -> List<&2, Val.Value>:
  match vs:
    case Nil{}:
      []
    case Con{+h, t}:
      Save.resolved_one(h, xs) <> Save.resolved_list(t, xs)

# A script's fields with every reference by name turned into the id of the first thing so named.
def resolved(+v: Val.Value, +xs: List<&2, S.Thing>) -> Val.Value:
  match v:
    case Val.Value.Rec{ns, vs}:
      Val.Value.Rec{ns, Save.resolved_list(vs, xs)}
    case _:
      v

def Save.with_defaults(defaults: Maybe<&2, Val.Value>, +saved: Val.Value) -> Val.Value:
  match defaults:
    case Some{v}:
      Val.merged(v, saved)
    case None{}:
      saved

def Save.settle_attached(~defaults: @+name: String -> Maybe<&2, Val.Value>, as: List<&2, At.Attached>, +xs: List<&2, S.Thing>) -> List<&2, At.Attached>:
  match as:
    case Nil{}:
      []
    case Con{+h, t}:
      At.Attached{At.script(h), resolved(Save.with_defaults(defaults(At.script(h)), At.fields(h)), xs)} <> Save.settle_attached(~defaults, t, xs)

def Save.settle_things(~defaults: @+name: String -> Maybe<&2, Val.Value>, ts: List<&2, S.Thing>, +xs: List<&2, S.Thing>) -> List<&2, S.Thing>:
  match ts:
    case Nil{}:
      []
    case Con{+h, t}:
      S.with_scripts(h, Save.settle_attached(~defaults, S.scripts(h), xs)) <> Save.settle_things(~defaults, t, xs)

# The scene as it opens: every attachment's fields are its script's defaults (a project's
# registry's defaults) with its own values put in, and its references by name are ids.
# Keep the saved values when the script is absent, so a later scene save preserves them.
def settled(~defaults: @+name: String -> Maybe<&2, Val.Value>, +s: S.Scene) -> S.Scene:
  S.with_things(s, Save.settle_things(~defaults, S.things(s), S.things(s)))

def Save.name_in(m: Maybe<&2, S.Thing>) -> String:
  match m:
    case Some{t}:
      S.name(t)
    case None{}:
      ""

def Save.named_one(+v: Val.Value, +s: S.Scene) -> Val.Value:
  match v:
    case Val.Value.Ref{i}:
      Val.Value.Named{Save.name_in(S.find(s, i))}
    case _:
      v

def Save.named_list(vs: List<&2, Val.Value>, +s: S.Scene) -> List<&2, Val.Value>:
  match vs:
    case Nil{}:
      []
    case Con{+h, t}:
      Save.named_one(h, s) <> Save.named_list(t, s)

# A script's fields as a saved scene writes them: every reference as its thing's name.
def unresolved(+v: Val.Value, +s: S.Scene) -> Val.Value:
  match v:
    case Val.Value.Rec{ns, vs}:
      Val.Value.Rec{ns, Save.named_list(vs, s)}
    case _:
      v

def Save.attachments_of(+n: String, as: List<&2, At.Attached>, +s: S.Scene) -> List<&2, Attachment>:
  match as:
    case Nil{}:
      []
    case Con{+h, t}:
      Attachment{n, At.script(h), unresolved(At.fields(h), s)} <> Save.attachments_of(n, t, s)

def Save.attachments_go(xs: List<&2, S.Thing>, +s: S.Scene) -> List<&2, Attachment>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      List.append(&2, Attachment, Save.attachments_of(S.name(h), S.scripts(h), s), Save.attachments_go(t, s))

# Every script attached to a thing of the scene, as the saved file writes it.
def attachments(+s: S.Scene) -> List<&2, Attachment>:
  Save.attachments_go(S.things(s), s)

# ---------- Writing it as Bend ----------

# A number as Bend reads it back: always with a point, and a negative one as (0.0 - x : F32),
# since Bend has no negative literals and F32.show writes 1e20 as digits only.
def Save.text_if(c: Bool, +a: String, +b: String) -> String:
  match c:
    case True{}:
      a
    case False{}:
      b


def Save.dotted(+t: String) -> String:
  Save.text_if((String.contains(t, ".") || String.contains(t, "e")), t, (t ++ ".0"))

def number(+x: F32) -> String:
  Save.text_if(F32.is_lt(x, 0.0),
    "(0.0 - " ++ Save.dotted(F32.show((0.0 - x : F32))) ++ " : F32)",
    Save.dotted(F32.show(x)))

def Save.v3(+v: V.V3) -> String:
  "V.V3{" ++ number(V.x(v)) ++ ", " ++ number(V.y(v)) ++ ", " ++ number(V.z(v)) ++ "}"

def Save.q(+q: Q.Q) -> String:
  Q.Q{x, y, z, w} = q
  "Q.Q{" ++ number(x) ++ ", " ++ number(y) ++ ", " ++ number(z) ++ ", " ++ number(w) ++ "}"

def Save.place(+t: Tr.Transform) -> String:
  "Tr.Transform{" ++ Save.v3(Tr.position(t)) ++ ", " ++ Save.q(Tr.rotation(t)) ++ ", " ++ Save.v3(Tr.scale(t)) ++ "}"

def Save.sep(+t: List<&2, Placed>) -> String:
  match t:
    case Nil{}:
      ""
    case Con{_, _}:
      ",\n"

# The text of projects/<folder>/saved.bend.

def Save.lines(ps: List<&2, Placed>) -> String:
  match ps:
    case Nil{}:
      ""
    case Con{Placed{n, p}, +t}:
      String.concat(["   Save.Placed{", String.quote(n), ", ", Save.place(p), "}", Save.sep(t), Save.lines(t)])

def Save.names(xs: List<&2, String>) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+h, Nil{}}:
      String.quote(h)
    case Con{+h, +t}:
      String.quote(h) ++ ", " ++ Save.names(t)

# Editor-only choices for the scene, including tags no object currently uses.
def tag_options_text(+tags: List<&2, String>) -> String:
  Save.text_if(List.is_empty(&2, String, tags), "", "\ndef tag_options() -> List<&2, String>:\n  [" ++ Save.names(tags) ++ "]\n")

def Save.bool(b: Bool) -> String:
  match b:
    case True{}:
      "True{}"
    case False{}:
      "False{}"

# A field's value as Bend (a record's own field is never a record: engine/script/value.bend).
def Save.flat_value(+v: Val.Value) -> String:
  match v:
    case Val.Value.Num{n}:
      "Val.Value.Num{" ++ number(n) ++ "}"
    case Val.Value.Int{n}:
      "Val.Value.Int{" ++ U32.show(n) ++ "}"
    case Val.Value.Flag{b}:
      "Val.Value.Flag{" ++ Save.bool(b) ++ "}"
    case Val.Value.Text{t}:
      "Val.Value.Text{" ++ String.quote(t) ++ "}"
    case Val.Value.Vec{x}:
      "Val.Value.Vec{" ++ Save.v3(x) ++ "}"
    case Val.Value.Ref{_}:
      "Val.Value.Named{\"\"}"
    case Val.Value.Named{n}:
      "Val.Value.Named{" ++ String.quote(n) ++ "}"
    case Val.Value.Rec{_, _}:
      "Val.Value.Rec{[], []}"

def Save.flat_values(vs: List<&2, Val.Value>) -> String:
  match vs:
    case Nil{}:
      ""
    case Con{+h, Nil{}}:
      Save.flat_value(h)
    case Con{+h, +t}:
      Save.flat_value(h) ++ ", " ++ Save.flat_values(t)

# A script's fields as Bend: Val.Value.Rec{["speed"], [Val.Value.Num{1.0}]}.
def value_text(+v: Val.Value) -> String:
  match v:
    case Val.Value.Rec{ns, vs}:
      "Val.Value.Rec{[" ++ Save.names(ns) ++ "], [" ++ Save.flat_values(vs) ++ "]}"
    case _:
      Save.flat_value(v)

def Save.attachment_lines(as: List<&2, Attachment>) -> String:
  match as:
    case Nil{}:
      ""
    case Con{Attachment{n, k, f}, +t}:
      String.concat(["   Save.Attachment{", String.quote(n), ", ", String.quote(k), ", ", value_text(f), "}", Save.text_if(List.is_empty(&2, Attachment, t), "", ",\n"), Save.attachment_lines(t)])

def Save.when(+w: R.Trigger) -> String:
  match w:
    case R.Trigger.Clicked{}:
      "R.Trigger.Clicked{}"
    case R.Trigger.Started{}:
      "R.Trigger.Started{}"

def Save.does(+d: R.Response) -> String:
  match d:
    case R.Response.Move{v}:
      "R.Response.Move{" ++ Save.v3(v) ++ "}"
    case R.Response.Turn{a}:
      "R.Response.Turn{" ++ number(a) ++ "}"
    case R.Response.Play{c}:
      "R.Response.Play{" ++ U32.show(c) ++ "}"

# One rule as Bend: R.Rule{"Box", R.Trigger.Clicked{}, R.Response.Turn{0.5}}.
def rule(+r: R.Rule) -> String:
  "R.Rule{" ++ String.quote(R.thing(r)) ++ ", " ++ Save.when(R.when(r)) ++ ", " ++ Save.does(R.does(r)) ++ "}"

def Save.rule_sep(+t: List<&2, R.Rule>) -> String:
  match t:
    case Nil{}:
      ""
    case Con{_, _}:
      ",\n"

def Save.rule_lines(rs: List<&2, R.Rule>) -> String:
  match rs:
    case Nil{}:
      ""
    case Con{+h, +t}:
      String.concat(["   ", rule(h), Save.rule_sep(t), Save.rule_lines(t)])

def Save.tag_lines(gs: List<&2, Tagged>) -> String:
  match gs:
    case Nil{}:
      ""
    case Con{Tagged{n, g}, +t}:
      String.concat(["   Save.Tagged{", String.quote(n), ", [", Save.names(g), "]}", Save.text_if(List.is_empty(&2, Tagged, t), "", ",\n"), Save.tag_lines(t)])

# The text of a scene's saved file: the places that differ from the code, the things made in the
# editor (projects/prefabs.bend's lines, already written), the things of the code deleted, the
# rules when the editor holds its own (own: the editor's rules replace the code's), the tags that
# differ from the code's, and every script attached to a thing (as).
def text(+folder: String, +scene: String, +ps: List<&2, Placed>, +made: String, +removed: List<&2, String>, +own: Bool, +rs: List<&2, R.Rule>, +gs: List<&2, Tagged>, +as: List<&2, Attachment>) -> String:
  String.concat([
    "# Saved by the editor for the scene \"", scene, "\" of the project \"", folder, "\"\n",
    "# (engine/scene/save.bend). Do not edit by hand: Save in the editor writes it again. places()\n",
    "# are the places that differ from ", scene, ".bend's, made() the things made in the editor,\n",
    "# removed() the things of the code deleted, when has_rules() is True, rules() are the\n",
    "# scene's rules in place of the code's, tagged() the tags that differ from the code's, and\n",
    "# attached() every script attached to a thing, with its fields.\n\n",
    "import Base\n",
    "import ../../../../engine/core/vec.bend as V\n",
    "import ../../../../engine/core/quat.bend as Q\n",
    "import ../../../../engine/core/transform.bend as Tr\n",
    "import ../../../../engine/physics/shape.bend as Sh\n",
    "import ../../../../engine/render/primitives.bend as Prim\n",
    "import ../../../../engine/scene/part.bend as Part\n",
    "import ../../../../engine/scene/place.bend as Pl\n",
    "import ../../../../engine/scene/save.bend as Save\n",
    "import ../../../../engine/script/rule.bend as R\n",
    "import ../../../../engine/script/value.bend as Val\n",
    "import ../../../../engine/terrain/land.bend as Ld\n",
    "import ../../../prefabs.bend as Pre\n\n",
    "def places() -> List<&2, Save.Placed>:\n",
    "  [", String.drop(Save.lines(ps), 3n), "]\n\n",
    "def made() -> List<&2, Pre.Made>:\n",
    "  [", String.drop(made, 3n), "]\n\n",
    "def removed() -> List<&2, String>:\n",
    "  [", Save.names(removed), "]\n\n",
    "def has_rules() -> Bool: ", Save.bool(own), "\n\n",
    "def rules() -> List<&2, R.Rule>:\n",
    "  [", String.drop(Save.rule_lines(rs), 3n), "]\n\n",
    "def tagged() -> List<&2, Save.Tagged>:\n",
    "  [", String.drop(Save.tag_lines(gs), 3n), "]\n\n",
    "def attached() -> List<&2, Save.Attachment>:\n",
    "  [", String.drop(Save.attachment_lines(as), 3n), "]\n"])

# The rules a project opens with: the saved ones when the editor saved its own, the code's otherwise.
def rules(own: Bool, saved: List<&2, R.Rule>, code: List<&2, R.Rule>) -> List<&2, R.Rule>:
  match own:
    case True{}:
      saved
    case False{}:
      code

# Where a scene's saved file goes, from the repository's root.
def file(+folder: String, +scene: String) -> String:
  "projects/" ++ folder ++ "/scenes/saved/" ++ scene ++ ".bend"

# A transform as Bend reads it back (projects/prefabs.bend writes the things made with it).
def place_text(+t: Tr.Transform) -> String:
  Save.place(t)

# ---------- Parts ----------

# The parts of the thing with this name, saved when they differ from the code's.
type Parted is Data:
  Parted{name: String, parts: List<&2, Part.Part>}

def Save.pick_parts(c: Bool, +a: List<&2, Part.Part>, +b: List<&2, Part.Part>) -> List<&2, Part.Part>:
  match c:
    case True{}:
      a
    case False{}:
      b

def Save.parts_of(gs: List<&2, Parted>, +name: String, +now: List<&2, Part.Part>) -> List<&2, Part.Part>:
  match gs:
    case Nil{}:
      now
    case Con{Parted{n, ps}, +t}:
      Save.pick_parts(String.eq(n, name), ps, Save.parts_of(t, name, now))

def Save.part_things(xs: List<&2, S.Thing>, +gs: List<&2, Parted>) -> List<&2, S.Thing>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      S.with_parts(h, Save.parts_of(gs, S.name(h), S.parts(h))) <> Save.part_things(t, gs)

# The scene with every saved thing's parts put back.
def part(+s: S.Scene, +gs: List<&2, Parted>) -> S.Scene:
  S.with_things(s, Save.part_things(S.things(s), gs))

def Save.shape(+x: Sh.Shape) -> String:
  match x:
    case Sh.Shape.Box{v}:
      "Sh.Shape.Box{" ++ Save.v3(v) ++ "}"
    case Sh.Shape.Sphere{radius}:
      "Sh.Shape.Sphere{" ++ number(radius) ++ "}"
    case Sh.Shape.Capsule{radius, height}:
      "Sh.Shape.Capsule{" ++ number(radius) ++ ", " ++ number(height) ++ "}"

def Save.flag(on: Bool) -> String:
  match on:
    case True{}:
      "True{}"
    case False{}:
      "False{}"

def Save.land(+l: Ld.Land) -> String:
  "Ld.Land{" ++ number(Ld.size(l)) ++ ", " ++ number(Ld.height(l)) ++ ", " ++ number(Ld.hill(l)) ++ ", " ++ Save.flag(Ld.is_endless(l)) ++ "}"

# One part as Bend: Part.Part.Collider{V.V3{0.0, 0.0, 0.0}, Sh.Shape.Sphere{0.5}}.
def Save.part_text(+p: Part.Part) -> String:
  match p:
    case Part.Part.Collider{center, shape}:
      "Part.Part.Collider{" ++ Save.v3(center) ++ ", " ++ Save.shape(shape) ++ "}"
    case Part.Part.Terrain{l}:
      "Part.Part.Terrain{" ++ Save.land(l) ++ "}"
    case Part.Part.Motion{pace, fall}:
      "Part.Part.Motion{" ++ number(pace) ++ ", " ++ number(fall) ++ "}"
    case Part.Part.Off{q}:
      "Part.Part.Off{" ++ Save.part_text(q) ++ "}"

def parts_text(ps: List<&2, Part.Part>) -> String:
  match ps:
    case Nil{}:
      ""
    case Con{+h, Nil{}}:
      Save.part_text(h)
    case Con{+h, +t}:
      Save.part_text(h) ++ ", " ++ parts_text(t)

def Save.base_parts(xs: List<&2, S.Thing>, +name: String) -> List<&2, Part.Part>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Save.pick_parts(String.eq(S.name(h), name), S.parts(h), Save.base_parts(t, name))

def Save.keep_parts(c: Bool, +g: Parted, rest: List<&2, Parted>) -> List<&2, Parted>:
  match c:
    case True{}:
      g <> rest
    case False{}:
      rest

# Two lists of parts are the same when they are written the same way.
def Save.parts_changed_go(now: List<&2, S.Thing>, +base: List<&2, S.Thing>) -> List<&2, Parted>:
  match now:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      Save.keep_parts(Bool.not(String.eq(parts_text(S.parts(h)), parts_text(Save.base_parts(base, S.name(h))))),
        Parted{S.name(h), S.parts(h)}, Save.parts_changed_go(t, base))

# The parts of `now` that differ from the project's own scene `base`.
def parts_changed(+base: S.Scene, +now: S.Scene) -> List<&2, Parted>:
  Save.parts_changed_go(S.things(now), S.things(base))

def Save.parted_lines(gs: List<&2, Parted>) -> String:
  match gs:
    case Nil{}:
      ""
    case Con{Parted{n, ps}, t}:
      ",\n   Save.Parted{" ++ String.quote(n) ++ ", [" ++ parts_text(ps) ++ "]}" ++ Save.parted_lines(t)

# Written only when there is something to write: a file without parted() keeps the code's parts.
def parted_text(gs: List<&2, Parted>) -> String:
  match gs:
    case Nil{}:
      ""
    case Con{+h, +t}:
      "\ndef parted() -> List<&2, Save.Parted>:\n  [" ++ String.drop(Save.parted_lines(h <> t), 5n) ++ "]\n"

# ---------- Renaming ----------

# An authored object keeps the id it had before any edits. The source name guards against
# applying an override to a different object if the scene code changes its id assignments.
type Renamed is Data:
  Renamed{index: U32, generation: U32, source: String, name: String}

def Save.rename_diff(original: Maybe<&2, S.Thing>, +t: S.Thing, +rest: List<&2, Renamed>) -> List<&2, Renamed>:
  match original:
    case None{}:
      rest
    case Some{+source}:
      +id = S.id(t)
      +from = S.name(source)
      +to = S.name(t)
      Bool.pick(List<&2, Renamed>, String.eq(from, to), rest, Renamed{Id.index(id), Id.generation(id), from, to} <> rest)

def Save.names_changed(xs: List<&2, S.Thing>, +base: S.Scene) -> List<&2, Renamed>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Save.rename_diff(S.find(base, S.id(h)), h, Save.names_changed(t, base))

def names_changed(+base: S.Scene, +now: S.Scene) -> List<&2, Renamed>:
  Save.names_changed(S.things(now), base)

def Save.renamed_thing(found: Maybe<&2, S.Thing>, +s: S.Scene, +i: Id.Id, +source: String, +name: String) -> S.Scene:
  match found:
    case None{}:
      s
    case Some{+t}:
      Bool.pick(S.Scene, String.eq(S.name(t), source), S.put(s, S.index_of(s, i), S.with_name(t, name)), s)

def renamed(rows: List<&2, Renamed>, +s: S.Scene) -> S.Scene:
  match rows:
    case Nil{}:
      s
    case Con{Renamed{index, generation, source, name}, t}:
      +i : Id.Id = Id.Id{index, generation}
      renamed(t, Save.renamed_thing(S.find(s, i), s, i, source, name))

def Save.renamed_lines(rows: List<&2, Renamed>) -> String:
  match rows:
    case Nil{}:
      ""
    case Con{Renamed{i, g, source, name}, t}:
      ",\n   Save.Renamed{" ++ U32.show(i) ++ ", " ++ U32.show(g) ++ ", " ++ String.quote(source) ++ ", " ++ String.quote(name) ++ "}" ++ Save.renamed_lines(t)

def renamed_text(rows: List<&2, Renamed>) -> String:
  match rows:
    case Nil{}:
      ""
    case Con{+h, +t}:
      "\ndef renamed() -> List<&2, Save.Renamed>:\n  [" ++ String.drop(Save.renamed_lines(h <> t), 5n) ++ "]\n"

# ---------- Hierarchy ----------

# Indices here are in the restored scene's order. The names guard old saves
# against applying a hierarchy row to a different object after a scene edit.
type SpatialRow is Data:
  SpatialRow{index: U32, name: String, parent: U32, parent_name: String, point: Pl.Place, enabled: Bool}

def Save.parent_at(+s: S.Scene, +i: U32, +n: String) -> Id.Id:
  +t = S.at(s, i)
  Save.pick_id((U32.is_lt(i, U32.from_nat(S.count(s))) && String.eq(n, S.name(t))), S.id(t), Id.none())

def Save.restore_if(ok: Bool, +s: S.Scene, +i: U32, +t: S.Thing) -> S.Scene:
  match ok:
    case True{}:
      S.put(s, i, t)
    case False{}:
      s

def Save.restore_row(+s: S.Scene, r: SpatialRow) -> S.Scene:
  SpatialRow{+i, +n, +p, +pn, +point, +enabled} = r
  +t = S.at(s, i)
  +parent = Save.parent_at(s, p, pn)
  +ok = (U32.is_lt(i, U32.from_nat(S.count(s))) && String.eq(n, S.name(t)) && Bool.not(S.includes_ancestor(s, S.id(t), parent)))
  Save.restore_if(ok, s, i, S.with_spatial(t, S.place(t), S.Spatial{parent, Pl.settle(point), enabled}))

def Save.restore_rows(rows: List<&2, SpatialRow>, +s: S.Scene) -> S.Scene:
  match rows:
    case Nil{}:
      s
    case Con{h, t}:
      Save.restore_rows(t, Save.restore_row(s, h))

# Row indices address the storage list. Row sequence is the display order.
def Save.unlisted(+i: Id.Id, +seen: Map<&2, Bool>) -> Bool:
  Bool.not(Pair.snd(Map<&2, Bool>, Bool, Map.get(Bool, False{}, seen, Id.key(i))))

def Save.remaining(ids: List<&2, Id.Id>, +seen: Map<&2, Bool>) -> List<&2, Id.Id>:
  match ids:
    case Nil{}:
      []
    case Con{+h, t}:
      +rest = Save.remaining(t, seen)
      Bool.pick(List<&2, Id.Id>, Save.unlisted(h, seen), h <> rest, rest)

def Save.restore_order(rows: List<&2, SpatialRow>, +s: S.Scene, +seen: Map<&2, Bool>, +rev: List<&2, Id.Id>) -> List<&2, Id.Id>:
  match rows:
    case Nil{}:
      List.append(&2, Id.Id, List.reverse(&2, Id.Id, rev), Save.remaining(S.order(s), seen))
    case Con{SpatialRow{i, n, _, _, _, _}, t}:
      +id = Save.parent_at(s, i, n)
      +keep = (Bool.not(Id.is_none(id)) && Save.unlisted(id, seen))
      +marked = Bool.pick(Map<&2, Bool>, keep, Map.set(&2, Bool, seen, Id.key(id), True{}), seen)
      Save.restore_order(t, s, marked, Bool.pick(List<&2, Id.Id>, keep, id <> rev, rev))

def restore_spatial(rows: List<&2, SpatialRow>, +s: S.Scene) -> S.Scene:
  match rows:
    case Nil{}:
      s
    case Con{+h, +t}:
      +all : List<&2, SpatialRow> = h <> t
      S.with_order(Save.restore_rows(all, s), Save.restore_order(all, s, Map.new(&2, Bool), []))

def Save.parent_name(t: Maybe<&2, S.Thing>) -> String:
  match t:
    case None{}:
      ""
    case Some{a}:
      S.name(a)

def Save.point(+p: Pl.Place) -> String:
  "Pl.Place{" ++ U32.show(Pl.cell_x(p)) ++ ", " ++ U32.show(Pl.cell_z(p)) ++ ", " ++ Save.v3(Pl.local(p)) ++ "}"

def Save.spatial_line(t: Maybe<&2, S.Thing>, +s: S.Scene, +i: Id.Id) -> String:
  match t:
    case None{}:
      ""
    case Some{+h}:
      +p = S.parent(h)
      ",\n   Save.SpatialRow{" ++ U32.show(S.index_of(s, i)) ++ ", " ++ String.quote(S.name(h)) ++ ", " ++ U32.show(S.index_of(s, p)) ++ ", " ++ String.quote(Save.parent_name(S.find(s, p))) ++ ", " ++ Save.point(S.root_position(h)) ++ ", " ++ Save.bool(S.enabled(h)) ++ "}"

def Save.spatial_lines(xs: List<&2, Id.Id>, +s: S.Scene) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+h, t}:
      Save.spatial_line(S.find(s, h), s, h) ++ Save.spatial_lines(t, s)

def spatial_text(+s: S.Scene) -> String:
  "\ndef spatial() -> List<&2, Save.SpatialRow>:\n  [" ++ String.drop(Save.spatial_lines(S.order(s), s), 5n) ++ "]\n"

# ---------- Deleting ----------

def Save.has(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (String.eq(h, x) || Save.has(t, x))

def Save.drop_if(gone: Bool, +s: S.Scene, +i: Id.Id) -> S.Scene:
  match gone:
    case True{}:
      S.remove(s, i)
    case False{}:
      s

def Save.without_go(xs: List<&2, S.Thing>, +s: S.Scene, +names: List<&2, String>) -> S.Scene:
  match xs:
    case Nil{}:
      s
    case Con{+h, t}:
      Save.without_go(t, Save.drop_if(Save.has(names, S.name(h)), s, S.id(h)), names)

# The scene without the things deleted by name; their ids go back to the scene's book.
def without(+s: S.Scene, +names: List<&2, String>) -> S.Scene:
  Save.without_go(S.things(s), s, names)
