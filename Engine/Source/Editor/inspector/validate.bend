# After an event of the editor changed a field of a script attached to the actor selected, the
# script's on_validate is called with its fields and the field's name, and what it gives back are
# the fields (Unity's OnValidate, Unreal's PostEditChangeProperty). It runs in the editor only: Play
# never calls it.
#
#   validated(p, up, before)   what an event gave (Engine/Source/Editor/workspace/view.bend's on_event), the fields it
#                              edited validated; `before` is the state the event was given
#   state_validated(p, st, before)   the same, of the state alone
#
# The rule is Engine/Source/Runtime/Scripting/attach.bend's validated; which code a script's name runs is the project's
# (PROJECT.bend's validated).
#
# Limits now:
# - Only the actor selected is looked at, and only when the event left the same actor selected: an
#   edit of several actors at once validates the selected one.
# - on_validate is given a field's name once for each event that changed it: a number dragged is
#   validated at every step of the drag.
# - A new attachment is not validated: its fields are the script's initial().
# - The selected actor's attachments are compared, field by field, after every event of the editor.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ../../../../PROJECT.bend as Project
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Engine/Scene/id.bend as Id
import ../workspace/state.bend as W
import ./scripts.bend as Xs

def Validate.applied(edited: Bool, +p: Project.Project, +st: W.St, +before: W.St) -> W.St:
  match edited:
    case True{}:
      Xs.with_attached(st, Project.validated(p, Xs.attached(before), Xs.attached(st)))
    case False{}:
      st

def Validate.same_actor(+st: W.St, +before: W.St) -> Bool:
  Id.same(S.id(Xs.actor_of(st)), S.id(Xs.actor_of(before)))

def state_validated(+p: Project.Project, +st: W.St, +before: W.St) -> W.St:
  Validate.applied((Validate.same_actor(st, before) && Project.edited(Xs.attached(before), Xs.attached(st))), p, st, before)

def validated(+p: Project.Project, up: Web.Update<W.St, W.Ev>, +before: W.St) -> Web.Update<W.St, W.Ev>:
  match up:
    case Web.update{+st, cmd}:
      Web.update{state_validated(p, st, before), cmd}
