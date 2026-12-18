# Script writes to a referenced entity. The runner applies commands after all scripts read the tick.
#
# Limits now:
# - When several scripts write the same field in a tick, the last command in scene order wins.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ../Engine/Scene/id.bend as Id
import ../Core/place.bend as Pl
import ../Engine/Scene/scene.bend as S
import ../Engine/Scene/hierarchy.bend as H
import ../Engine/Scene/spatial.bend as Sp

type Write is Data:
  Write.Position{value: Pl.Place}
  Write.LocalPosition{value: V.Vector}
  Write.Rotation{value: Q.Quat}
  Write.LocalRotation{value: Q.Quat}
  Write.LocalScale{value: V.Vector}
  Write.Parent{value: Id.Id}

type Command is Data:
  Command{target: Id.Id, write: Write}

def Cmd.scale(ok: Bool, +t: S.Actor, +v: V.Vector) -> S.Actor:
  match ok:
    case True{}:
      S.with_place(t, Tr.with_scale(S.place(t), v))
    case False{}:
      t

def change(w: Write, +s: S.Scene, +t: S.Actor) -> S.Actor:
  match w:
    case Write.Position{p}:
      H.with_position(s, t, p)
    case Write.LocalPosition{p}:
      S.with_place(t, Tr.with_position(S.place(t), p))
    case Write.Rotation{r}:
      H.with_rotation(s, t, r)
    case Write.LocalRotation{r}:
      S.with_place(t, Tr.with_rotation(S.place(t), Q.normalize(r)))
    case Write.LocalScale{+v}:
      Cmd.scale(Sp.positive_scale(v), t, v)
    case Write.Parent{_}:
      t

def Cmd.write(+s: S.Scene, +w: Write, t: Maybe<&2, S.Actor>) -> S.Scene:
  match t:
    case None{}:
      s
    case Some{+actor}:
      S.put(s, S.index_of(s, S.id(actor)), change(w, s, actor))

def Cmd.apply_write(w: Write, +s: S.Scene, +target: Id.Id) -> S.Scene:
  match w:
    case Write.Parent{p}:
      H.reparent(s, target, p)
    case other:
      Cmd.write(s, other, S.find(s, target))

def apply(+s: S.Scene, c: Command) -> S.Scene:
  Command{target, w} = c
  Cmd.apply_write(w, s, target)

def apply_all(xs: List<&2, Command>, +s: S.Scene) -> S.Scene:
  match xs:
    case Nil{}:
      s
    case Con{h, t}:
      apply_all(t, apply(s, h))
