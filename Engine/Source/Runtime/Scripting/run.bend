# One tick of the scripts attached to actors (Engine/Source/Runtime/Scripting/attach.bend, Engine/Source/Runtime/Scripting/game_object.bend).
#
# For every actor: its GameObject is made from the actor, the World as the scene was at the start of this
# step (Engine/Source/Runtime/Scripting/world.bend), the messages it received, and whether it was clicked; each of its
# scripts runs in turn, with its own fields, and gets the GameObject the one before it left (an actor's
# scripts run in the order they were attached); the actor takes the place and tags its last script
# left, and every attachment keeps its new fields. Then the messages sent in this step are
# delivered: each actor's inbox is what was sent to it, for its scripts' next update.
#
# Which code runs for a script's name is the project's (its generated registry's run, passed here
# as a template), as a project's systems are passed to Engine/Source/Runtime/Play/game.bend.
#
# Every actor reads the same World. Writes to other actors are applied after all scripts run.
#
# Limits now:
# - The actors are visited one after the other; Bend's parallel lets could run them at once.
# - An actor with no script is visited too (its GameObject is made and dropped).

import Base
import ../Engine/Scene/scene.bend as S
import ../Engine/Scene/id.bend as Id
import ../Engine/Scene/hierarchy.bend as H
import ./attach.bend as At
import ./value.bend as Val
import ./message.bend as Msg
import ./game_object.bend as GameObject
import ./world.bend as Wd
import ./rule.bend as R
import ./transform_command.bend as Tx

type Effects is Data:
  Effects{mail: List<&2, Msg.Mail>, writes: List<&2, Tx.Command>}

def Run.is_click_on(+h: R.Happening, +n: U32) -> Bool:
  match h:
    case R.Happening.Clicked{i}:
      U32.is_eq(i, n)
    case R.Happening.Started{}:
      False{}

def Run.clicked_in(hs: List<&2, R.Happening>, +n: U32) -> Bool:
  match hs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Run.is_click_on(h, n) || Run.clicked_in(t, n))

# One attachment ran: its fields are the ones it gave back, and the GameObject goes on to the next script.
def Run.push(r: GameObject.GameObject & Val.Value, +a: At.Attached, +done: List<&2, At.Attached>) -> GameObject.GameObject & List<&2, At.Attached>:
  (m, v) = r
  (m, List.append(&2, At.Attached, done, [At.with_fields(a, v)]))

def Run.one(~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, +a: At.Attached, acc: GameObject.GameObject & List<&2, At.Attached>, +first: Bool, +dt: F32) -> GameObject.GameObject & List<&2, At.Attached>:
  (m, done) = acc
  Run.push(run(At.script(a), first, m, At.fields(a), dt), a, done)

def Run.attached(~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, as: List<&2, At.Attached>, acc: GameObject.GameObject & List<&2, At.Attached>, +first: Bool, +dt: F32) -> GameObject.GameObject & List<&2, At.Attached>:
  match as:
    case Nil{}:
      acc
    case Con{+h, t}:
      Run.attached(~run, t, Run.one(~run, h, acc, first, dt), first, dt)

# The actor after its scripts, and the messages they sent.
def Run.finish(+t: S.Actor, r: GameObject.GameObject & List<&2, At.Attached>) -> S.Actor & Effects:
  (+m, as) = r
  (S.with_scripts(GameObject.apply(t, m), as), Effects{GameObject.sent(m), GameObject.commands(m)})

def Run.actor(~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, active: Bool, +w: Wd.World, +hs: List<&2, R.Happening>, +n: U32, +first: Bool, +dt: F32, +t: S.Actor) -> S.Actor & Effects:
  match active:
    case True{}:
      Run.finish(t, Run.attached(~run, S.scripts(t), (GameObject.of(t, w, Run.clicked_in(hs, n)), []), first, dt))
    case False{}:
      (t, Effects{[], []})

def Run.combine(a: Effects, b: Effects) -> Effects:
  Effects{mail, writes} = a
  Effects{more_mail, more_writes} = b
  Effects{List.append(&2, Msg.Mail, mail, more_mail), List.append(&2, Tx.Command, writes, more_writes)}

def Run.join(a: S.Actor & Effects, b: List<&2, S.Actor> & Effects) -> List<&2, S.Actor> & Effects:
  (x, e1) = a
  (xs, e2) = b
  (x <> xs, Run.combine(e1, e2))

def Run.actors(~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, xs: List<&2, S.Actor>, +w: Wd.World, +hs: List<&2, R.Happening>, +n: U32, +first: Bool, +dt: F32) -> List<&2, S.Actor> & Effects:
  match xs:
    case Nil{}:
      ([], Effects{[], []})
    case Con{+h, t}:
      +active = (H.enabled(Wd.scene(w), h) && Bool.not(List.is_empty(&2, At.Attached, S.scripts(h))))
      Run.join(Run.actor(~run, active, w, hs, n, first, dt, h), Run.actors(~run, t, w, hs, (n + 1 : U32), first, dt))

# Every actor's inbox: the messages of this step sent to it.
def Run.deliver(xs: List<&2, S.Actor>, +ms: List<&2, Msg.Mail>) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      S.with_inbox(h, Msg.inbox(ms, S.id(h), S.tags(h))) <> Run.deliver(t, ms)

def Run.applied(+s: S.Scene, xs: List<&2, S.Actor>, e: Effects) -> S.Scene:
  Effects{ms, writes} = e
  Tx.apply_all(writes, S.with_actors(s, Run.deliver(xs, ms)))

def Run.after(+s: S.Scene, r: List<&2, S.Actor> & Effects) -> S.Scene:
  (xs, e) = r
  Run.applied(s, xs, e)

def Run.any(xs: List<&2, S.Actor>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Bool.not(List.is_empty(&2, At.Attached, S.scripts(h))) || Bool.not(List.is_empty(&2, Msg.Mail, S.inbox(h))) || Run.any(t))

def Run.step_if(~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, some: Bool, +s: S.Scene, +hs: List<&2, R.Happening>, +first: Bool, +dt: F32) -> S.Scene:
  match some:
    case True{}:
      Run.after(s, Run.actors(~run, S.actors(s), Wd.of(s), hs, 0, first, dt))
    case False{}:
      s

# One step of every attached script: `first` on the tick Play starts (each script's start, then its
# update), hs what happened since the last tick (a click), dt the tick's length. A scene where no
# actor has a script or a message waiting is left as it is, without indexing its World.
def step(~run: @+name: String -> @+first: Bool -> @+game_object: GameObject.GameObject -> @+v: Val.Value -> @+dt: F32 -> GameObject.GameObject & Val.Value, +s: S.Scene, +hs: List<&2, R.Happening>, +first: Bool, +dt: F32) -> S.Scene:
  Run.step_if(~run, Run.any(S.actors(s)), s, hs, first, dt)

# No scripts: a script's name runs nothing (a page with no project, and the tests).
def none(+name: String, +first: Bool, +game_object: GameObject.GameObject, +v: Val.Value, +dt: F32) -> GameObject.GameObject & Val.Value:
  (game_object, v)
