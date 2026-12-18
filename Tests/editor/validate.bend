# Tests of on_validate in the editor (Engine/Source/Editor/inspector/validate.bend): an event that edits a field of
# a script attached to the actor selected gives the field to the script's on_validate. The project
# is the Arena, and the script its Lifecycle (Projects/arena/scripts/Lifecycle.bend), which keeps its
# `level` from 0 to 10.
#
# Limits now:
# - The events are the Inspector's own (a number typed in a field, a switch pressed); the page's
#   call of validated after each event (Engine/Source/Editor/app.js) is not run here.

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../PROJECT.bend as Project
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Editor/inspector/validate.bend as Validate

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

def state_of(u: Web.Update<W.St, W.Ev>) -> W.St:
  match u:
    case Web.update{next, _}:
      next

def arena() -> Project.Project:
  Project.preview("arena")

# A scene of one actor that carries the script, opened in the editor with it selected.
def opened() -> W.St:
  +probe = S.with_scripts(S.actor("Probe", Tr.identity(), S.Hidden{}), [At.of("Lifecycle", Project.defaults(arena(), "Lifecycle"))])
  state_of(Work.start(S.scene([probe, S.actor("Other", Tr.identity(), S.Hidden{})]), False{}, A.none(), ["scenes/Test.bend"], [], False{}, "Test", "test", "Test", [], [], [], []))

# The state after an event, as the page makes it: the event, then on_validate.
def after(+ev: W.Ev, +st: W.St) -> W.St:
  state_of(Validate.validated(arena(), Work.on_event(ev, st), st))

def Test.first(as: List<&2, At.Attached>) -> Val.Value:
  match as:
    case Nil{}:
      Val.Value.Rec{[], []}
    case Con{+h, _}:
      At.fields(h)

def level(+st: W.St) -> F32:
  Val.num(Val.at(Test.first(S.scripts(S.at(W.scene(st), 0))), "level"))

def checks() -> List<&2, Check>:
  [Check{"the script's level opens as its initial() gives it", close(level(opened()), 1.0)},
   Check{"a level typed in range stays as typed", close(level(after(W.x_num{0, "level", "7"}, opened())), 7.0)},
   Check{"a level typed out of range is what on_validate makes of it", close(level(after(W.x_num{0, "level", "25"}, opened())), 10.0)},
   Check{"without on_validate the event alone leaves it as typed", close(level(state_of(Work.on_event(W.x_num{0, "level", "25"}, opened()))), 25.0)},
   Check{"an event that edits no field changes no field", close(level(after(W.x_flag{0, "quits", False{}}, opened())), 1.0)}]
