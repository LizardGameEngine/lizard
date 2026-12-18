# The scheduler: what the engine calls on the scripts attached to actors, and in what order, in
# one frame of Play. It is the engine's side of the lifecycle (Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend)
# and of the tick functions (Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend): Unreal's
# FTickTaskManager, and the part of UWorld::Tick that walks the tick groups.
#
# A frame, in the order Play runs it (Engine/Source/Runtime/Play/play.bend):
#
#   opened(s, hs, dt, per, f)       the scripts not yet woken: on_create, awake, and on_enable for the
#                                   ones that are on; then, with every one woken, start; then every
#                                   tick function is planned for this frame, and PrePhysics runs
#   stepped(s, hs, dt, f)           one fixed step: every fixed_update
#   simulated(before, s, hs, f)     the fixed steps are done: DuringPhysics, whose scripts read the
#                                   World as it was before them (`before`), then PostPhysics
#   late(s, hs, f)                  the camera moved: PostUpdateWork
#   closed(s, hs, f)                the end of the frame: what was destroyed is told (on_disable,
#                                   on_destroy) and leaves, what was spawned comes in, and the
#                                   messages sent in the frame are delivered, to be read in the next
#   none(), is_open(f)              no frame; and whether one began and has not ended
#   count(f), next(f)               which frame it is, and what the frame after it starts from
#   halved(n)                       no frame, where Bend runs on several cores: every pass is halved
#                                   n times, and its halves are worked on at once
#   no_call, no_declared            what stands for a registry where there is no project
#
# `f` is the Frame: what the passes of a frame leave for its end. `hs` is what happened since the
# last frame (a click). Which code a script's name runs is the project's: its registry's call and
# declared, passed in as templates (~call, ~declared), as a project's systems are passed to
# Engine/Source/Runtime/Play/game.bend.
#
# An actor's scripts run in the order they were attached; each is given the game object the one
# before it left. Every actor of a pass reads the same World (the scene as the pass began), and what
# a script wrote to other actors is applied when the pass ends: so the actors of a pass do not wait
# for each other, and a pass can be a divide and conquer over them, its two halves called at once
# (Bend's parallel call, `a b = f(x) f(y)`), as many times as the frame's halvings say. What the
# halves give is joined in the scene's order, so a halved pass gives what an unhalved one does.
#
# After every call the switch is settled: a script turned on (its own switch and its actor's are
# both on) that was not told so gets on_enable, one turned off gets on_disable. A script that is off
# runs no tick function and no fixed_update.
#
# Inside a group, high priority functions run first. A function that waits for actors (tick_after)
# runs in a later round of its group, when none of them has a function of the group still to run;
# functions that wait for each other, or for themselves, all run in the last round.
#
# A function held back by the frame's budget (`per` above 1), with an interval, or out of its range
# is not due: the plan says so (Tick.planned), once a frame. The budget is spread: of every `per`
# frames each actor has its turn in one (its place in the scene, counted on from the frame's number,
# count(f)), so a part of the held-back functions runs in each frame. next(f) is the frame after.
#
# References: Engine/Docs/references/lifecycle.md.
#
# Limits now:
# - A pass is halved only when the frames start from halved(n). Play starts from none(): Bend's
#   JavaScript target, the one a browser has, "runs on one core" (bendlang/bend's README), and there
#   a halved pass only costs: 1000 actors with one script, 60 frames, took 400 ms with the actors
#   one after the other and 556 ms halved down to one actor (Engine/Source/Programs/bench/scripts.bend, 2026-12-18).
#   No platform of the engine gives halvings yet.
# - A function waits only for functions of its own group: one that waits for an actor whose
#   functions run in a later group does not move to that group, as Unreal's does.
# - Only on_destroy's reason Destroyed is given: Stop, another scene and closing the page drop the
#   running scene without telling its scripts.
# - A switch turned inside on_enable or on_disable is settled at the script's next call, not at once.
# - The range of a tick function is measured from the first character of the scene (the player's,
#   as Engine/Source/Runtime/Play/authority.bend has it); with no character, every function is in range.
# - on_collision_enter, on_trigger_enter and on_trigger_exit are not called: the physics does not
#   report contacts yet.

import Base
import ../Scene/scene.bend as S
import ../Scene/id.bend as Id
import ../Scene/hierarchy.bend as H
import ../Scene/spatial.bend as Sp
import ../../Core/vector.bend as V
import ../../Core/place.bend as Pl
import ../../Scripting/attach.bend as At
import ../../Scripting/value.bend as Val
import ../../Scripting/message.bend as Msg
import ../../Scripting/game_object.bend as GameObject
import ../../Scripting/script.bend as Sc
import ../../Scripting/world.bend as Wd
import ../../Scripting/rule.bend as R
import ../../Scripting/transform_command.bend as Tx
import ./lifecycle.bend as Life
import ./tick_function.bend as Tick

# What a pass asks of each script.
#   Wake     the ones not woken: on_create, awake, on_enable
#   Begin    the ones not started: start; and every switch is settled
#   Ticks    the due tick functions of a group: only the high priority ones (high), whether or not
#            they wait (force), and the actors that still have a function of the group to run
#   Step     fixed_update, with the fixed step's length
#   End      the scripts of the actors that leave (ids): on_disable, on_destroy with the reason
type Work is Data:
  Wake{}
  Begin{}
  Ticks{group: Tick.Group, high: Bool, force: Bool, waiting: List<&2, Id.Id>}
  Step{dt: F32}
  End{why: Life.Reason, ids: List<&2, Id.Id>}

# What the passes of a frame leave for its end: the messages sent, the actors spawned, the ids of
# the ones destroyed. `open`: a frame began and its end was not run yet.
type Frame is Data:
  Frame{open: Bool, mail: List<&2, Msg.Mail>, spawned: List<&2, S.Actor>, destroyed: List<&2, Id.Id>, count: U32, halvings: Nat}

# No frame is open.
def none() -> Frame:
  Frame{False{}, [], [], [], 0, 0n}

# No frame, on a machine where Bend runs on several cores: every pass of the frames that follow is
# halved `halvings` times, its halves worked on at once.
def halved(+halvings: Nat) -> Frame:
  Frame{False{}, [], [], [], 0, halvings}

# Which frame it is, counted from 0 since Play began.
def count(+f: Frame) -> U32:
  Frame{_, _, _, _, n, _} = f
  n

def halvings(+f: Frame) -> Nat:
  Frame{_, _, _, _, _, h} = f
  h

# What is kept for the frame after this one: its number, and the halvings.
def next(+f: Frame) -> Frame:
  Frame{False{}, [], [], [], (count(f) + 1 : U32), halvings(f)}

def Sched.begins(+f: Frame) -> Frame:
  Frame{True{}, [], [], [], count(f), halvings(f)}

def Sched.rests(+f: Frame) -> Frame:
  Frame{False{}, [], [], [], count(f), halvings(f)}

# No scripts: a script's name runs nothing and declares nothing (a page with no project, and the
# tests of what is not a script).
def no_call(+name: String, +c: Life.Call, +game_object: GameObject.GameObject, +script: Sc.Script, +v: Val.Value) -> GameObject.GameObject & Sc.Script & Val.Value:
  (game_object, script, v)

def no_declared(+name: String) -> Life.Declared:
  Life.Declared{[], False{}}

# What one pass did: besides a Frame's, the writes to other actors, and whether a tick function ran.
type Effects is Data:
  Effects{mail: List<&2, Msg.Mail>, writes: List<&2, Tx.Command>, spawned: List<&2, S.Actor>, destroyed: List<&2, Id.Id>, ran: Bool}

# The scene a pass's scripts read as the World: the scene as the pass begins, or one of before.
type See is Data:
  Now{}
  Then{scene: S.Scene}

# A question about the due functions of a group: is there any, a high priority one, one that waits?
type Ask is Data:
  Any{}
  High{}
  Waits{}

def Sched.nothing() -> Effects:
  Effects{[], [], [], [], False{}}

def Sched.both(a: Effects, b: Effects) -> Effects:
  Effects{m1, w1, s1, d1, r1} = a
  Effects{m2, w2, s2, d2, r2} = b
  Effects{List.append(&2, Msg.Mail, m1, m2), List.append(&2, Tx.Command, w1, w2), List.append(&2, S.Actor, s1, s2), List.append(&2, Id.Id, d1, d2), (r1 || r2)}

def Sched.more(f: Frame, m: List<&2, Msg.Mail>, s: List<&2, S.Actor>, d: List<&2, Id.Id>) -> Frame:
  Frame{o, m0, s0, d0, n, h} = f
  Frame{o, List.append(&2, Msg.Mail, m0, m), List.append(&2, S.Actor, s0, s), List.append(&2, Id.Id, d0, d), n, h}

def Sched.same(+a: Bool, +b: Bool) -> Bool:
  Bool.not(Bool.xor(a, b))

def Sched.id_if(c: Bool, +i: Id.Id, rest: List<&2, Id.Id>) -> List<&2, Id.Id>:
  match c:
    case True{}:
      i <> rest
    case False{}:
      rest

def Sched.world(see: See, +s: S.Scene) -> Wd.World:
  match see:
    case Now{}:
      Wd.of(s)
    case Then{old}:
      Wd.of(old)

# ---------- A click ----------

def Sched.is_click_on(+h: R.Happening, +n: U32) -> Bool:
  match h:
    case R.Happening.Clicked{i}:
      U32.is_eq(i, n)
    case R.Happening.Started{}:
      False{}

# Was the actor at place `n` of the scene clicked?
def Sched.clicked_in(hs: List<&2, R.Happening>, +n: U32) -> Bool:
  match hs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Sched.is_click_on(h, n) || Sched.clicked_in(t, n))

# ---------- One call ----------

# After a call: the attachment keeps the fields it gave back, and its life what it did to itself.
def Sched.kept(r: GameObject.GameObject & Sc.Script & Val.Value, +a: At.Attached) -> GameObject.GameObject & At.Attached:
  (g, +sc, v) = r
  (g, At.with_life(At.with_fields(a, v), Life.with_ticks(Life.with_enabled(At.life(a), Sc.enabled(sc)), Sc.ticks(sc))))

# One call of one attachment: the game object goes through it.
def Sched.called(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, c: Life.Call, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  Sched.kept(call(At.script(a), c, g, Sc.of(Life.enabled(At.life(a)), Life.ticks(At.life(a))), At.fields(a)), a)

# ---------- The switch ----------

def Sched.told(+a: At.Attached, +to: Bool) -> At.Attached:
  At.with_life(a, Life.with_active(At.life(a), to))

def Sched.turn_on(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, was: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match was:
    case True{}:
      (g, a)
    case False{}:
      Sched.called(~call, Life.Enable{}, Sched.told(a, True{}), g)

def Sched.turn_off(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, was: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match was:
    case True{}:
      Sched.called(~call, Life.Disable{}, Sched.told(a, False{}), g)
    case False{}:
      (g, a)

def Sched.turn(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, want: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match want:
    case True{}:
      Sched.turn_on(~call, Life.active(At.life(a)), a, g)
    case False{}:
      Sched.turn_off(~call, Life.active(At.life(a)), a, g)

# A script that has not woken is told nothing.
def Sched.settle(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, made: Bool, +on: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match made:
    case True{}:
      (g, a)
    case False{}:
      Sched.turn(~call, Life.wants(At.life(a), on), a, g)

# The switch as it is (the script's own, and its actor's: `on`) against what the script was last
# told: on_enable or on_disable when they differ.
def Sched.settled(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, +on: Bool, r: GameObject.GameObject & At.Attached) -> GameObject.GameObject & At.Attached:
  (g, +a) = r
  Sched.settle(~call, Life.is_made(At.life(a)), on, a, g)

def Sched.with_did(r: GameObject.GameObject & At.Attached, +did: Bool) -> GameObject.GameObject & At.Attached & Bool:
  (g, a) = r
  (g, a, did)

# ---------- Waking and starting ----------

# One more call, after another.
def Sched.again(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, c: Life.Call, r: GameObject.GameObject & At.Attached) -> GameObject.GameObject & At.Attached:
  (g, a) = r
  Sched.called(~call, c, a, g)

# Woken: it has the tick functions its script declares.
def Sched.declare(~declared: @+name: String -> Life.Declared, r: GameObject.GameObject & At.Attached) -> GameObject.GameObject & At.Attached:
  (g, +a) = r
  (g, At.with_life(a, Life.woken(At.life(a), declared(At.script(a)))))

def Sched.started(r: GameObject.GameObject & At.Attached) -> GameObject.GameObject & At.Attached:
  (g, +a) = r
  (g, At.with_life(a, Life.started(At.life(a))))

# on_create, with only its fields; then it has what it declares, and awake; then on_enable if it is on.
def Sched.wake(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, made: Bool, +on: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match made:
    case True{}:
      Sched.settled(~call, on, Sched.again(~call, Life.Awake{}, Sched.declare(~declared, Sched.called(~call, Life.Create{}, a, g))))
    case False{}:
      (g, a)

def Sched.begin(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, woken: Bool, +on: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match woken:
    case True{}:
      Sched.settled(~call, on, Sched.started(Sched.called(~call, Life.Start{}, a, g)))
    case False{}:
      Sched.settled(~call, on, (g, a))

# ---------- The tick functions of one script ----------

def Sched.waits(after: List<&2, Id.Id>, +waiting: List<&2, Id.Id>) -> Bool:
  match after:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Id.contains(waiting, h) || Sched.waits(t, waiting))

def Sched.asked(q: Ask, +r: Tick.Running) -> Bool:
  match q:
    case Any{}:
      True{}
    case High{}:
      Tick.high(Tick.function(r))
    case Waits{}:
      Bool.not(List.is_empty(&2, Id.Id, Tick.after(r)))

def Sched.in_ticks(rs: List<&2, Tick.Running>, +g: Tick.Group, +q: Ask) -> Bool:
  match rs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      ((Tick.due(h) && Tick.same_group(Tick.group(Tick.function(h)), g) && Sched.asked(q, h)) || Sched.in_ticks(t, g, q))

def Sched.slot_if(c: Bool, +n: U32, rest: List<&2, U32>) -> List<&2, U32>:
  match c:
    case True{}:
      n <> rest
    case False{}:
      rest

# The functions to run in this pass: due, of the group, of the priority asked, and waiting for none.
def Sched.slots(rs: List<&2, Tick.Running>, +g: Tick.Group, +high: Bool, +force: Bool, +waiting: List<&2, Id.Id>) -> List<&2, U32>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Sched.slot_if((Tick.due(h) && Tick.same_group(Tick.group(Tick.function(h)), g) && (Bool.not(high) || Tick.high(Tick.function(h))) && (force || Bool.not(Sched.waits(Tick.after(h), waiting)))), Tick.slot(h), Sched.slots(t, g, high, force, waiting))

def Sched.or_else(c: Bool, +a: Tick.Running, b: Maybe<&2, Tick.Running>) -> Maybe<&2, Tick.Running>:
  match c:
    case True{}:
      Some{a}
    case False{}:
      b

def Sched.at(rs: List<&2, Tick.Running>, +slot: U32) -> Maybe<&2, Tick.Running>:
  match rs:
    case Nil{}:
      None{}
    case Con{+h, t}:
      Sched.or_else(U32.is_eq(Tick.slot(h), slot), h, Sched.at(t, slot))

def Sched.ran_if(c: Bool, +r: Tick.Running) -> Tick.Running:
  match c:
    case True{}:
      Tick.ran(r)
    case False{}:
      r

def Sched.ran(rs: List<&2, Tick.Running>, +slot: U32) -> List<&2, Tick.Running>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Sched.ran_if(U32.is_eq(Tick.slot(h), slot), h) <> Sched.ran(t, slot)

# The function ran: it is not due any more, and counts its time from now.
def Sched.marked(r: GameObject.GameObject & At.Attached, +slot: U32) -> GameObject.GameObject & At.Attached & Bool:
  (g, +a) = r
  (g, At.with_life(a, Life.with_ticks(At.life(a), Sched.ran(Life.ticks(At.life(a)), slot))), True{})

def Sched.tick_if(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, go: Bool, +r: Tick.Running, +a: At.Attached, g: GameObject.GameObject, +did: Bool) -> GameObject.GameObject & At.Attached & Bool:
  match go:
    case True{}:
      Sched.marked(Sched.called(~call, Life.Frame{Tick.slot(r), Tick.dt_of(r)}, a, g), Tick.slot(r))
    case False{}:
      (g, a, did)

def Sched.tick_of(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, m: Maybe<&2, Tick.Running>, +a: At.Attached, g: GameObject.GameObject, +did: Bool) -> GameObject.GameObject & At.Attached & Bool:
  match m:
    case None{}:
      (g, a, did)
    case Some{+r}:
      Sched.tick_if(~call, (Tick.due(r) && Life.ticking(At.life(a))), r, a, g, did)

# One tick function, if it is still due when its turn comes: an earlier one of the same script may
# have turned it, or the script, off.
def Sched.tick(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, +slot: U32, r: GameObject.GameObject & At.Attached & Bool) -> GameObject.GameObject & At.Attached & Bool:
  (g, +a, did) = r
  Sched.tick_of(~call, Sched.at(Life.ticks(At.life(a)), slot), a, g, did)

def Sched.ticks(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, slots: List<&2, U32>, r: GameObject.GameObject & At.Attached & Bool) -> GameObject.GameObject & At.Attached & Bool:
  match slots:
    case Nil{}:
      r
    case Con{+h, t}:
      Sched.ticks(~call, t, Sched.tick(~call, h, r))

def Sched.after_ticks(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, +on: Bool, r: GameObject.GameObject & At.Attached & Bool) -> GameObject.GameObject & At.Attached & Bool:
  (g, a, did) = r
  Sched.with_did(Sched.settled(~call, on, (g, a)), did)

# ---------- The fixed step, and the end ----------

def Sched.fixed(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, go: Bool, +dt: F32, +on: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match go:
    case True{}:
      Sched.settled(~call, on, Sched.called(~call, Life.Fixed{dt}, a, g))
    case False{}:
      (g, a)

# A script that never woke is told nothing; another is told it is off, if it was on, then its end.
def Sched.end(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, woke: Bool, +why: Life.Reason, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached:
  match woke:
    case True{}:
      Sched.again(~call, Life.Destroy{why}, Sched.turn_off(~call, Life.active(At.life(a)), a, g))
    case False{}:
      (g, a)

# ---------- One script, one actor ----------

def Sched.one(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, k: Work, +on: Bool, +a: At.Attached, g: GameObject.GameObject) -> GameObject.GameObject & At.Attached & Bool:
  match k:
    case Wake{}:
      Sched.with_did(Sched.wake(~call, ~declared, Life.is_made(At.life(a)), on, a, g), False{})
    case Begin{}:
      Sched.with_did(Sched.begin(~call, Life.is_woken(At.life(a)), on, a, g), False{})
    case Ticks{+group, +high, +force, +waiting}:
      Sched.after_ticks(~call, on, Sched.ticks(~call, Sched.slots(Life.ticks(At.life(a)), group, high, force, waiting), (g, a, False{})))
    case Step{+dt}:
      Sched.with_did(Sched.fixed(~call, (Life.ticking(At.life(a)) && Life.fixed(At.life(a))), dt, on, a, g), False{})
    case End{+why, ids}:
      Sched.with_did(Sched.end(~call, Bool.not(Life.is_made(At.life(a))), why, a, g), False{})

def Sched.push(r: GameObject.GameObject & At.Attached & Bool, done: List<&2, At.Attached>, +ran: Bool) -> GameObject.GameObject & List<&2, At.Attached> & Bool:
  (g, a, did) = r
  (g, List.append(&2, At.Attached, done, [a]), (ran || did))

# The next script of the actor: it gets the game object the one before it left.
def Sched.next(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +k: Work, +on: Bool, +h: At.Attached, acc: GameObject.GameObject & List<&2, At.Attached> & Bool) -> GameObject.GameObject & List<&2, At.Attached> & Bool:
  (g, done, ran) = acc
  Sched.push(Sched.one(~call, ~declared, k, on, h, g), done, ran)

def Sched.attached(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, as: List<&2, At.Attached>, +k: Work, +on: Bool, acc: GameObject.GameObject & List<&2, At.Attached> & Bool) -> GameObject.GameObject & List<&2, At.Attached> & Bool:
  match as:
    case Nil{}:
      acc
    case Con{+h, t}:
      Sched.attached(~call, ~declared, t, k, on, Sched.next(~call, ~declared, k, on, h, acc))

# Has this script something to do in this pass?
def Sched.wants(k: Work, +l: Life.Status, +on: Bool, +i: Id.Id) -> Bool:
  match k:
    case Wake{}:
      Life.is_made(l)
    case Begin{}:
      (Bool.not(Life.is_started(l)) || Bool.not(Sched.same(Life.wants(l, on), Life.active(l))))
    case Ticks{+group, high, force, waiting}:
      (Life.ticking(l) && Sched.in_ticks(Life.ticks(l), group, Any{}))
    case Step{dt}:
      (Life.ticking(l) && Life.fixed(l))
    case End{why, ids}:
      Id.contains(ids, i)

def Sched.visits(as: List<&2, At.Attached>, +k: Work, +on: Bool, +i: Id.Id) -> Bool:
  match as:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Sched.wants(k, At.life(h), on, i) || Sched.visits(t, k, on, i))

def Sched.gone(c: Bool, +i: Id.Id) -> List<&2, Id.Id>:
  match c:
    case True{}:
      [i]
    case False{}:
      []

# The actor after its scripts: the place and tags they left, and what they asked of the scene.
def Sched.finish(+t: S.Actor, r: GameObject.GameObject & List<&2, At.Attached> & Bool) -> S.Actor & Effects:
  (+g, as, ran) = r
  (S.with_scripts(GameObject.apply(t, g), as), Effects{GameObject.sent(g), GameObject.commands(g), GameObject.spawned(g), Sched.gone(GameObject.destroyed(g), GameObject.id(g)), ran})

def Sched.actor(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, visit: Bool, +k: Work, +w: Wd.World, +clicked: Bool, +on: Bool, +t: S.Actor) -> S.Actor & Effects:
  match visit:
    case True{}:
      Sched.finish(t, Sched.attached(~call, ~declared, S.scripts(t), k, on, (GameObject.of(t, w, clicked), [], False{})))
    case False{}:
      (t, Sched.nothing())

# An actor with no script is not looked at.
def Sched.scripted(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, some: Bool, +k: Work, +s: S.Scene, +w: Wd.World, +clicked: Bool, +t: S.Actor) -> S.Actor & Effects:
  match some:
    case True{}:
      +on = H.enabled(s, t)
      Sched.actor(~call, ~declared, Sched.visits(S.scripts(t), k, on, S.id(t)), k, w, clicked, on, t)
    case False{}:
      (t, Sched.nothing())

def Sched.join(a: List<&2, S.Actor> & Effects, b: List<&2, S.Actor> & Effects) -> List<&2, S.Actor> & Effects:
  (xs, e1) = a
  (ys, e2) = b
  (List.append(&2, S.Actor, xs, ys), Sched.both(e1, e2))

def Sched.alone(r: S.Actor & Effects) -> List<&2, S.Actor> & Effects:
  (x, e) = r
  ([x], e)

# The first `k` of a list, and the ones after them.
def Sched.first_of(xs: List<&2, S.Actor>, k: U32) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      []
    case Con{h, t}:
      match k:
        case 0:
          []
        case _:
          h <> Sched.first_of(t, (k - 1 : U32))

def Sched.after(xs: List<&2, S.Actor>, k: U32) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      []
    case Con{h, t}:
      match k:
        case 0:
          h <> t
        case _:
          Sched.after(t, (k - 1 : U32))

# Some actors one after the other, the first of them at place `n` of the scene.
def Sched.line(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, xs: List<&2, S.Actor>, +k: Work, +s: S.Scene, +w: Wd.World, +hs: List<&2, R.Happening>, +n: U32) -> List<&2, S.Actor> & Effects:
  match xs:
    case Nil{}:
      ([], Sched.nothing())
    case Con{+h, t}:
      Sched.join(Sched.alone(Sched.scripted(~call, ~declared, Bool.not(List.is_empty(&2, At.Attached, S.scripts(h))), k, s, w, Sched.clicked_in(hs, n), h)), Sched.line(~call, ~declared, t, k, s, w, hs, (n + 1 : U32)))

# The `count` actors of `xs`, the first of them at place `n` of the scene: the two halves are worked
# on at once (Bend's parallel call), each from the same scene and the same World, and what they
# give is joined in the scene's order. No actor of a pass sees what another did in it, so nothing
# here waits for anything. `levels` is how many times the list is still to be halved (the frame's
# halvings); `small` says there is one actor or none, which is not halved. With no level left, the
# actors are visited one after the other.
def Sched.actors(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, levels: Nat, small: Bool, +xs: List<&2, S.Actor>, +count: U32, +k: Work, +s: S.Scene, +w: Wd.World, +hs: List<&2, R.Happening>, +n: U32) -> List<&2, S.Actor> & Effects:
  match levels:
    case 0n:
      Sched.line(~call, ~declared, xs, k, s, w, hs, n)
    case 1n+(+p):
      match small:
        case True{}:
          Sched.line(~call, ~declared, xs, k, s, w, hs, n)
        case False{}:
          +half = (count / 2 : U32)
          +rest = (count - half : U32)
          a b = Sched.actors(~call, ~declared, p, U32.is_le(half, 1), Sched.first_of(xs, half), half, k, s, w, hs, n) Sched.actors(~call, ~declared, p, U32.is_le(rest, 1), Sched.after(xs, half), rest, k, s, w, hs, (n + half : U32))
          Sched.join(a, b)

# ---------- One pass ----------

# Every actor does the work asked. Did a tick function run?
def Sched.applied(+s: S.Scene, xs: List<&2, S.Actor>, e: Effects, f: Frame) -> S.Scene & Frame & Bool:
  Effects{mail, writes, spawned, destroyed, ran} = e
  (Tx.apply_all(writes, S.with_actors(s, xs)), Sched.more(f, mail, spawned, destroyed), ran)

def Sched.passed(+s: S.Scene, r: List<&2, S.Actor> & Effects, f: Frame) -> S.Scene & Frame & Bool:
  (xs, e) = r
  Sched.applied(s, xs, e, f)

def Sched.pass(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, see: See, +hs: List<&2, R.Happening>, +k: Work, +f: Frame) -> S.Scene & Frame & Bool:
  Sched.passed(s, Sched.actors(~call, ~declared, halvings(f), U32.is_le(U32.from_nat(S.count(s)), 1), S.actors(s), U32.from_nat(S.count(s)), k, s, Sched.world(see, s), hs, 0), f)

def Sched.drop(r: S.Scene & Frame & Bool) -> S.Scene & Frame:
  (s, f, ran) = r
  (s, f)

# A pass only when a script has that work to do: the World is not indexed for nothing.
def Sched.pass_if(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, some: Bool, +s: S.Scene, see: See, +hs: List<&2, R.Happening>, +k: Work, f: Frame) -> S.Scene & Frame:
  match some:
    case True{}:
      Sched.drop(Sched.pass(~call, ~declared, s, see, hs, k, f))
    case False{}:
      (s, f)

def Sched.needs_one(some: Bool, +k: Work, +s: S.Scene, +t: S.Actor) -> Bool:
  match some:
    case True{}:
      Sched.visits(S.scripts(t), k, H.enabled(s, t), S.id(t))
    case False{}:
      False{}

# Has any script of the scene this work to do?
def Sched.needs(xs: List<&2, S.Actor>, +k: Work, +s: S.Scene) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Sched.needs_one(Bool.not(List.is_empty(&2, At.Attached, S.scripts(h))), k, s, h) || Sched.needs(t, k, s))

def Sched.any(xs: List<&2, S.Actor>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Bool.not(List.is_empty(&2, At.Attached, S.scripts(h))) || Sched.any(t))

# ---------- The plan ----------

def Sched.ranged(rs: List<&2, Tick.Running>) -> Bool:
  match rs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (F32.is_gt(Tick.range(Tick.function(h)), 0.0) || Sched.ranged(t))

def Sched.any_ranged(as: List<&2, At.Attached>) -> Bool:
  match as:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Sched.ranged(Life.ticks(At.life(h))) || Sched.any_ranged(t))

def Sched.from(eye: Maybe<&2, Pl.Place>, +at: Pl.Place) -> F32:
  match eye:
    case Some{e}:
      +d = Pl.delta(e, at)
      F32.sqrt(V.dot(d, d))
    case None{}:
      0.0

# How far the actor is from the player's character, in meters; measured only for an actor with a
# function that has a range.
def Sched.far(needed: Bool, +s: S.Scene, +t: S.Actor, +eye: Maybe<&2, Pl.Place>) -> F32:
  match needed:
    case True{}:
      Sched.from(eye, Sp.position(H.world(s, t)))
    case False{}:
      0.0

def Sched.near(limited: Bool, +r: Tick.Running, +far: F32) -> Bool:
  match limited:
    case True{}:
      F32.is_le(far, Tick.range(Tick.function(r)))
    case False{}:
      True{}

def Sched.plan_ticks(rs: List<&2, Tick.Running>, +dt: F32, +goes: Bool, +far: F32, +per: U32, +turn: Bool) -> List<&2, Tick.Running>:
  match rs:
    case Nil{}:
      []
    case Con{+h, t}:
      Tick.planned(h, dt, (goes && Sched.near(F32.is_gt(Tick.range(Tick.function(h)), 0.0), h, far)), per, turn) <> Sched.plan_ticks(t, dt, goes, far, per, turn)

def Sched.plan_attached(as: List<&2, At.Attached>, +dt: F32, +far: F32, +per: U32, +turn: Bool) -> List<&2, At.Attached>:
  match as:
    case Nil{}:
      []
    case Con{+h, t}:
      At.with_life(h, Life.with_ticks(At.life(h), Sched.plan_ticks(Life.ticks(At.life(h)), dt, Life.ticking(At.life(h)), far, per, turn))) <> Sched.plan_attached(t, dt, far, per, turn)

# Is it the turn of the actor at place `n` (counted on from the frame's number)? Of the frames of a
# budget of one run in `per`, each actor has one: so the held-back functions of a scene are spread
# over them, a part in each frame, and do not all run in the same one.
def Sched.own_turn(+n: U32, +per: U32) -> Bool:
  U32.is_eq((n % U32.max(per, 1) : U32), 0)

def Sched.plan_actor(some: Bool, +s: S.Scene, +t: S.Actor, +eye: Maybe<&2, Pl.Place>, +dt: F32, +per: U32, +n: U32) -> S.Actor:
  match some:
    case True{}:
      S.with_scripts(t, Sched.plan_attached(S.scripts(t), dt, Sched.far(Sched.any_ranged(S.scripts(t)), s, t, eye), per, Sched.own_turn(n, per)))
    case False{}:
      t

def Sched.plan_actors(xs: List<&2, S.Actor>, +s: S.Scene, +eye: Maybe<&2, Pl.Place>, +dt: F32, +per: U32, +n: U32) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Sched.plan_actor(Bool.not(List.is_empty(&2, At.Attached, S.scripts(h))), s, h, eye, dt, per, n) <> Sched.plan_actors(t, s, eye, dt, per, (n + 1 : U32))

def Sched.eye_if(rigged: Bool, +s: S.Scene, +h: S.Actor, rest: Maybe<&2, Pl.Place>) -> Maybe<&2, Pl.Place>:
  match rigged:
    case True{}:
      Some{Sp.position(H.world(s, h))}
    case False{}:
      rest

# Where the player's character is: the first character of the scene.
def Sched.eye(xs: List<&2, S.Actor>, +s: S.Scene) -> Maybe<&2, Pl.Place>:
  match xs:
    case Nil{}:
      None{}
    case Con{+h, t}:
      Sched.eye_if(S.is_rigged(h), s, h, Sched.eye(t, s))

# Every tick function, planned for frame `n`, of `dt` seconds: which are due.
def Sched.planned(+s: S.Scene, +dt: F32, +per: U32, +n: U32) -> S.Scene:
  S.with_actors(s, Sched.plan_actors(S.actors(s), s, Sched.eye(S.actors(s), s), dt, per, n))

# ---------- One group ----------

def Sched.in_attached(as: List<&2, At.Attached>, +g: Tick.Group, +q: Ask) -> Bool:
  match as:
    case Nil{}:
      False{}
    case Con{+h, t}:
      ((Life.ticking(At.life(h)) && Sched.in_ticks(Life.ticks(At.life(h)), g, q)) || Sched.in_attached(t, g, q))

# Has the scene a due function of this group, of the kind asked?
def Sched.in_actors(xs: List<&2, S.Actor>, +g: Tick.Group, +q: Ask) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Sched.in_attached(S.scripts(h), g, q) || Sched.in_actors(t, g, q))

# The actors that still have a function of the group to run.
def Sched.waiting(xs: List<&2, S.Actor>, +g: Tick.Group) -> List<&2, Id.Id>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Sched.id_if(Sched.in_attached(S.scripts(h), g, Any{}), S.id(h), Sched.waiting(t, g))

# Every due function of the group, in one pass, waiting or not.
def Sched.all(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, some: Bool, +s: S.Scene, see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, f: Frame) -> S.Scene & Frame:
  Sched.pass_if(~call, ~declared, some, s, see, hs, Ticks{g, False{}, True{}, []}, f)

def Sched.ask(high: Bool) -> Ask:
  match high:
    case True{}:
      High{}
    case False{}:
      Any{}

# After a round: the next one comes if a function ran and one of this kind is left.
def Sched.checked(r: S.Scene & Frame & Bool, +g: Tick.Group, +high: Bool) -> S.Scene & Frame & Bool:
  (+s, f, ran) = r
  (s, f, (ran && Sched.in_actors(S.actors(s), g, Sched.ask(high))))

def Sched.round_if(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, go: Bool, +s: S.Scene, f: Frame, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, +high: Bool) -> S.Scene & Frame & Bool:
  match go:
    case True{}:
      Sched.checked(Sched.pass(~call, ~declared, s, see, hs, Ticks{g, high, False{}, Sched.waiting(S.actors(s), g)}, f), g, high)
    case False{}:
      (s, f, False{})

# One round of a group: the functions that wait for no actor still to run.
def Sched.round(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Frame & Bool, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, +high: Bool) -> S.Scene & Frame & Bool:
  (+s, f, go) = r
  Sched.round_if(~call, ~declared, go, s, f, see, hs, g, high)

# At most `n` rounds: a chain of actors waiting for each other is no longer than the scene.
def Sched.rounds(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, n: Nat, r: S.Scene & Frame & Bool, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, +high: Bool) -> S.Scene & Frame & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      Sched.rounds(~call, ~declared, p, Sched.round(~call, ~declared, r, see, hs, g, high), see, hs, g, high)

# The rounds of the high priority functions (high), or of all of them.
def Sched.phase(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Frame & Bool, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, +high: Bool, n: Nat) -> S.Scene & Frame & Bool:
  (+s, f, _) = r
  Sched.rounds(~call, ~declared, n, (s, f, Sched.in_actors(S.actors(s), g, Sched.ask(high))), see, hs, g, high)

# What the rounds left waits for itself or in a circle: it runs now.
def Sched.rest(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Frame & Bool, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group) -> S.Scene & Frame:
  (+s, f, _) = r
  Sched.all(~call, ~declared, Sched.in_actors(S.actors(s), g, Any{}), s, see, hs, g, f)

# A group with an order to keep: the high priority functions, then the others, each in rounds.
def Sched.ordered(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, f: Frame, +n: Nat) -> S.Scene & Frame:
  Sched.rest(~call, ~declared, Sched.phase(~call, ~declared, Sched.phase(~call, ~declared, (s, f, True{}), see, hs, g, True{}, n), see, hs, g, False{}, n), see, hs, g)

def Sched.group(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, order: Bool, +s: S.Scene, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, f: Frame) -> S.Scene & Frame:
  match order:
    case True{}:
      Sched.ordered(~call, ~declared, s, see, hs, g, f, 1n+S.count(s))
    case False{}:
      Sched.all(~call, ~declared, Sched.in_actors(S.actors(s), g, Any{}), s, see, hs, g, f)

# The due tick functions of one group. With no priority and nobody waiting, it is one pass.
def Sched.grouped(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +see: See, +hs: List<&2, R.Happening>, +g: Tick.Group, f: Frame) -> S.Scene & Frame:
  Sched.group(~call, ~declared, (Sched.in_actors(S.actors(s), g, High{}) || Sched.in_actors(S.actors(s), g, Waits{})), s, see, hs, g, f)

# ---------- The end of a frame ----------

# Did a frame begin, with its end still to run?
def is_open(+f: Frame) -> Bool:
  Frame{o, _, _, _, _, _} = f
  o

def Sched.destroyed(+f: Frame) -> List<&2, Id.Id>:
  Frame{_, _, _, d, _, _} = f
  d

def Sched.under(ids: List<&2, Id.Id>, +s: S.Scene, +i: Id.Id) -> Bool:
  match ids:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (S.includes_ancestor(s, h, i) || Sched.under(t, s, i))

def Sched.doomed(xs: List<&2, S.Actor>, +s: S.Scene, +ids: List<&2, Id.Id>) -> List<&2, Id.Id>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      Sched.id_if(Sched.under(ids, s, S.id(h)), S.id(h), Sched.doomed(t, s, ids))

# The actors that leave: the destroyed ones and every actor under them.
def Sched.leaving(ids: List<&2, Id.Id>, +s: S.Scene) -> List<&2, Id.Id>:
  match ids:
    case Nil{}:
      []
    case Con{+h, t}:
      Sched.doomed(S.actors(s), s, h <> t)

def Sched.removed(ids: List<&2, Id.Id>, s: S.Scene) -> S.Scene:
  match ids:
    case Nil{}:
      s
    case Con{+h, t}:
      Sched.removed(t, S.remove(s, h))

def Sched.added(xs: List<&2, S.Actor>, s: S.Scene) -> S.Scene:
  match xs:
    case Nil{}:
      s
    case Con{+h, t}:
      Sched.added(t, S.add(s, h))

def Sched.inboxes(xs: List<&2, S.Actor>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (Bool.not(List.is_empty(&2, Msg.Mail, S.inbox(h))) || Sched.inboxes(t))

# Every actor's inbox: the messages of this frame sent to it.
def Sched.deliver(xs: List<&2, S.Actor>, +ms: List<&2, Msg.Mail>) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      S.with_inbox(h, Msg.inbox(ms, S.id(h), S.tags(h))) <> Sched.deliver(t, ms)

def Sched.delivered(go: Bool, +s: S.Scene, +ms: List<&2, Msg.Mail>) -> S.Scene:
  match go:
    case True{}:
      S.with_actors(s, Sched.deliver(S.actors(s), ms))
    case False{}:
      s

def Sched.settled_scene(s: S.Scene, f: Frame, +destroyed: List<&2, Id.Id>) -> S.Scene:
  Frame{_, +mail, spawned, _, _, _} = f
  +now = Sched.added(spawned, Sched.removed(destroyed, s))
  Sched.delivered((Bool.not(List.is_empty(&2, Msg.Mail, mail)) || Sched.inboxes(S.actors(now))), now, mail)

def Sched.ended(r: S.Scene & Frame, +destroyed: List<&2, Id.Id>) -> S.Scene:
  (s, f) = r
  Sched.settled_scene(s, f, destroyed)

def Sched.leave(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +leaving: List<&2, Id.Id>, +s: S.Scene, +hs: List<&2, R.Happening>, f: Frame) -> S.Scene & Frame:
  Sched.pass_if(~call, ~declared, Bool.not(List.is_empty(&2, Id.Id, leaving)), s, Now{}, hs, End{Life.Destroyed{}, leaving}, f)

def Sched.close(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, open: Bool, +s: S.Scene, +hs: List<&2, R.Happening>, +f: Frame) -> S.Scene:
  match open:
    case True{}:
      Sched.ended(Sched.leave(~call, ~declared, Sched.leaving(Sched.destroyed(f), s), s, hs, f), Sched.destroyed(f))
    case False{}:
      s


# ---------- A frame ----------

# The end of the frame: what was destroyed is told and leaves, what was spawned comes in, the
# messages sent are delivered. After it no frame is open (none()). A frame that is not open has no
# end to run.
def closed(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +hs: List<&2, R.Happening>, +f: Frame) -> S.Scene:
  Sched.close(~call, ~declared, is_open(f), s, hs, f)

# Every script has woken: start, for the ones that have not started; and every switch is settled.
def Sched.begun(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Frame, +hs: List<&2, R.Happening>) -> S.Scene & Frame:
  (+s, f) = r
  Sched.pass_if(~call, ~declared, Sched.needs(S.actors(s), Begin{}, s), s, Now{}, hs, Begin{}, f)

# The frame's plan, then its first group.
def Sched.first(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Frame, +hs: List<&2, R.Happening>, +dt: F32, +per: U32) -> S.Scene & Frame:
  (s, +f) = r
  Sched.grouped(~call, ~declared, Sched.planned(s, dt, per, count(f)), Now{}, hs, Tick.PrePhysics{}, f)

def Sched.open(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, some: Bool, +s: S.Scene, +hs: List<&2, R.Happening>, +dt: F32, +per: U32, +f: Frame) -> S.Scene & Frame:
  match some:
    case True{}:
      Sched.first(~call, ~declared, Sched.begun(~call, ~declared, Sched.pass_if(~call, ~declared, Sched.needs(S.actors(s), Wake{}, s), s, Now{}, hs, Wake{}, Sched.begins(f)), hs), hs, dt, per)
    case False{}:
      (s, Sched.rests(f))

# The start of a frame of `dt` seconds. `f` is what the last frame left: its end is run first, if
# it was not. `per`: in how many frames a held-back function runs once (1: the machine keeps up).
# A scene with no script opens no frame.
def opened(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +hs: List<&2, R.Happening>, +dt: F32, +per: U32, +f: Frame) -> S.Scene & Frame:
  +s0 = closed(~call, ~declared, s, hs, f)
  Sched.open(~call, ~declared, Sched.any(S.actors(s0)), s0, hs, dt, per, f)

# The scene, and the frame, of what a frame's start (or a later part) gives.
def scene_of(r: S.Scene & Frame) -> S.Scene:
  (s, f) = r
  s

def frame_of(r: S.Scene & Frame) -> Frame:
  (s, f) = r
  f

# One fixed step of `dt` seconds: every fixed_update.
def stepped(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +hs: List<&2, R.Happening>, +dt: F32, f: Frame) -> S.Scene & Frame:
  Sched.pass_if(~call, ~declared, Sched.needs(S.actors(s), Step{dt}, s), s, Now{}, hs, Step{dt}, f)

# The frame's fixed steps are done. `before` is the scene as it was before them.
def Sched.post(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Frame, +hs: List<&2, R.Happening>) -> S.Scene & Frame:
  (s, f) = r
  Sched.grouped(~call, ~declared, s, Now{}, hs, Tick.PostPhysics{}, f)

def simulated(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +before: S.Scene, +s: S.Scene, +hs: List<&2, R.Happening>, f: Frame) -> S.Scene & Frame:
  Sched.post(~call, ~declared, Sched.grouped(~call, ~declared, s, Then{before}, hs, Tick.DuringPhysics{}, f), hs)

# The camera moved.
def late(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +hs: List<&2, R.Happening>, f: Frame) -> S.Scene & Frame:
  Sched.grouped(~call, ~declared, s, Now{}, hs, Tick.PostUpdateWork{}, f)
