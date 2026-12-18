# Numerical tests of Engine/Source/Runtime/Engine/Scene/save.bend: comparing places and writing numbers are float
# math, which the law checker does not compute.
#
# Limits now:
# - The written text is checked as text here; that Bend reads it back is checked by hand (a
#   saved file compiles and opens at the saved place) and by `bun run check` on every saved file.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Projects/animation/scenes/Animation.bend as Anim
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Source/Runtime/Physics/shape.bend as Sh
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Projects/arena/project_generated.bend as Arena
import ../../Engine/Source/Runtime/Engine/Components/collider.bend as Col

type Check is Data:
  Check{name: String, ok: Bool}

def moved() -> S.Scene:
  S.put(Anim.start(), 0, S.actor("Mannequin", Tr.at(V.Vector{1.5, 0.0, 0.0}), S.look(S.at(Anim.start(), 0))))

def count(xs: List<&2, Save.Placed>) -> U32:
  U32.from_nat(List.length(&2, Save.Placed, xs))

def unavailable_defaults(+script: String) -> Maybe<&2, Val.Value>:
  None{}

def missing_script_scene() -> S.Scene:
  Save.settled(~unavailable_defaults, Save.attach(Anim.start(), True{},
    [Save.Attachment{"Mannequin", "DeletedScript", Val.Value.Rec{["speed"], [Val.Value.Num{2.0}]}}]))

# The scene with a capsule on the mannequin, and its components as they are written.
def solid() -> S.Scene:
  S.put(Anim.start(), 0, S.with_components(S.at(Anim.start(), 0), [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.9, 0.0}, Sh.Shape.Capsule{0.25, 1.8}}}]))

def components_at(+s: S.Scene) -> String:
  Save.components_text(S.components(S.at(s, 0)))

def hilly() -> S.Scene:
  S.put(Anim.start(), 0, S.with_components(S.at(Anim.start(), 0), [Comp.Component.Landscape{Ls.Landscape{300.0, 7.5, 64.0, False{}}}]))

def checks() -> List<&2, Check>:
  [Check{"a whole number is written with a point: 1.0", String.eq(Save.number(1.0), "1.0")},
   Check{"a negative number is written as Bend reads it: (0.0 - 2.5 : F32)", String.eq(Save.number((0.0 - 2.5 : F32)), "(0.0 - 2.5 : F32)")},
   Check{"a scene as its code makes it has nothing to save", U32.is_eq(count(Save.changed(Anim.start(), Anim.start())), 0)},
   Check{"a moved actor is one place to save", U32.is_eq(count(Save.changed(Anim.start(), moved())), 1)},
   Check{"what was saved, put back, is the moved scene", Save.same_place(S.place(S.at(Save.apply(Anim.start(), Save.changed(Anim.start(), moved())), 0)), S.place(S.at(moved(), 0)))},
   Check{"the text names the actor and its place", String.contains(Save.text("animation", "Animation", Save.changed(Anim.start(), moved()), "", [], False{}, [], [], []), "Save.Placed{\"Mannequin\", Tr.Transform{V.Vector{1.5, 0.0, 0.0}")},
   Check{"a rule is written as Bend reads it", String.eq(Save.rule(R.Rule{"Box", R.Trigger.Clicked{}, R.Response.Turn{(0.0 - 0.5 : F32)}}), "R.Rule{\"Box\", R.Trigger.Clicked{}, R.Response.Turn{(0.0 - 0.5 : F32)}}")},
   Check{"a move is written with its vector", String.eq(Save.rule(R.Rule{"Box", R.Trigger.Started{}, R.Response.Move{V.Vector{0.0, 1.0, 0.0}}}), "R.Rule{\"Box\", R.Trigger.Started{}, R.Response.Move{V.Vector{0.0, 1.0, 0.0}}}")},
   Check{"the editor's own rules are saved with has_rules True", String.contains(Save.text("animation", "Animation", [], "", [], True{}, Anim.rules(), [], []), "def has_rules() -> Bool: True{}")},
   Check{"the saved rules are the file's rules", String.contains(Save.text("animation", "Animation", [], "", [], True{}, Anim.rules(), [], []), "  [R.Rule{\"Mannequin\", R.Trigger.Clicked{}, R.Response.Turn{1.5707964}}]")},
   Check{"the actors of the code deleted are written by name", String.contains(Save.text("animation", "Animation", [], "", ["Box", "Lamp"], False{}, [], [], []), "def removed() -> List<&2, String>:\n  [\"Box\", \"Lamp\"]")},
   Check{"a deleted actor is gone when the scene opens", Nat.is_eq(S.count(Save.without(Anim.start(), ["Mannequin"])), 0n)},
   Check{"rules the editor did not save are the code's", Nat.is_eq(List.length(&2, R.Rule, Save.rules(False{}, [], Anim.rules())), 1n)},
   Check{"tags that differ from the code are saved by name", String.contains(Save.text("animation", "Animation", [], "", [], False{}, [], Save.tags_changed(Anim.start(), S.put(Anim.start(), 0, S.with_tags(S.at(Anim.start(), 0), ["hero"]))), []), "Save.Tagged{\"Mannequin\", [\"hero\"]}")},
   Check{"saved tags are put back when the scene opens", S.has_tag(S.at(Save.tag(Anim.start(), [Save.Tagged{"Mannequin", ["hero"]}]), 0), "hero")},
   Check{"an attached script is saved with its actor, its script and its fields", String.contains(Save.text("arena", "Arena", [], "", [], False{}, [], [], Save.attachments(Arena.opened("Arena"))), "Save.Attachment{\"Walker B\", \"Walker\", Val.Value.Rec{[\"speed\", \"pings\"], [Val.Value.Num{2.0}, Val.Value.Int{0}]}}")},
   Check{"a reference is saved as the name of its actor", String.contains(Save.text("arena", "Arena", [], "", [], False{}, [], [], Save.attachments(Arena.opened("Arena"))), "Val.Value.Named{\"Target\"}")},
   Check{"a missing script keeps its attachment fields on a subsequent scene save",
     String.contains(Save.text("animation", "Animation", [], "", [], False{}, [], [], Save.attachments(missing_script_scene())),
       "Save.Attachment{\"Mannequin\", \"DeletedScript\", Val.Value.Rec{[\"speed\"], [Val.Value.Num{2.0}]}}")},
   Check{"saved attachments replace the code's when the editor saved its own", Nat.is_eq(List.length(&2, At.Attached, S.scripts(S.at(Save.attach(Arena.code("Arena"), True{}, []), 1))), 0n)},
   Check{"a scene with the code's components writes no parted(), so it opens with the code's", String.is_empty(Save.parted_text(Save.components_changed(solid(), solid())))},
   Check{"a collider the code does not have is saved by name, as Bend reads it",
     String.contains(Save.parted_text(Save.components_changed(Anim.start(), solid())),
       "def parted() -> List<&2, Save.Parted>:\n  [Save.Parted{\"Mannequin\", [Comp.Component.Collider{Col.Collider{V.Vector{0.0, 0.9, 0.0}, Sh.Shape.Capsule{0.25, 1.8}}}]}]")},
   Check{"saved components are put back when the scene opens",
     String.eq(components_at(Save.components(Anim.start(), Save.components_changed(Anim.start(), solid()))), components_at(solid()))},
   Check{"a collider of the code taken off in the editor stays off",
     String.is_empty(components_at(Save.components(solid(), Save.components_changed(solid(), Anim.start()))))},
   Check{"a Landscape is saved with its numbers, and the file can read them",
     (String.contains(Save.parted_text(Save.components_changed(Anim.start(), hilly())), "Comp.Component.Landscape{Ls.Landscape{300.0, 7.5, 64.0, False{}}}") &&
      String.contains(Save.text("animation", "Animation", [], "", [], False{}, [], [], []), "Engine/Source/Runtime/Engine/Components/landscape.bend as Ls"))},
   Check{"a saved Landscape is put back when the scene opens", String.eq(components_at(Save.components(Anim.start(), Save.components_changed(Anim.start(), hilly()))), components_at(hilly()))}]
