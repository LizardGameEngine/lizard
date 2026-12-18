# Numerical tests of Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend: what is called on a script, and in what
# order, over whole frames. The scripts are this file's, not a project's: call and declared below
# stand for a project's registry, and most scripts keep a log of the calls they got, one letter
# each:
#
#   c on_create   a awake   e on_enable   s start   f fixed_update   d on_disable   x on_destroy
#   u update (PrePhysics)   p during (DuringPhysics)   q post (PostPhysics)   l late_update (PostUpdateWork)
#
# Limits now:
# - A frame here is 1/60 s with the fixed steps asked for; Play's own frame, with its clock and the
#   camera, is tested in Tests/play/.
# - Checked on small scenes, at a few values.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Engine/Scene/hierarchy.bend as H
import ../../Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend as Sched
import ../../Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend as Life
import ../../Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend as Tick
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Engine/Source/Runtime/Scripting/message.bend as Msg
import ../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../Engine/Source/Runtime/Scripting/world.bend as Wd
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Engine/Source/Runtime/Play/tick.bend as Clock
import ../../Engine/Content/Mannequin/scene.bend as Mannequin

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

# ---------- The scripts ----------

# A call, as a number: 0 on_create, 1 awake, 2 on_enable, 3 start, 4 on_disable, 5 on_destroy,
# 6 fixed_update, and 10 + slot for a tick function.
def Test.code(c: Life.Call) -> U32:
  match c:
    case Life.Create{}:
      0
    case Life.Awake{}:
      1
    case Life.Enable{}:
      2
    case Life.Start{}:
      3
    case Life.Disable{}:
      4
    case Life.Destroy{why}:
      5
    case Life.Fixed{dt}:
      6
    case Life.Frame{slot, dt}:
      (10 + slot : U32)

def Test.letter(k: U32) -> String:
  match k:
    case 0:
      "c"
    case 1:
      "a"
    case 2:
      "e"
    case 3:
      "s"
    case 4:
      "d"
    case 5:
      "x"
    case 6:
      "f"
    case 10:
      "u"
    case 11:
      "p"
    case 12:
      "q"
    case _:
      "l"

def Test.logged(+v: Val.Value, +k: U32) -> Val.Value:
  Val.Value.Text{Val.text(v) ++ Test.letter(k)}

def Test.off_if(c: Bool, +script: Script.Script) -> Script.Script:
  match c:
    case True{}:
      Script.set_enabled(script, False{})
    case False{}:
      script

def Test.egg() -> S.Actor:
  S.with_scripts(S.actor("Egg", Tr.identity(), S.Hidden{}), [At.of("Log", Val.Value.Text{""})])

def Test.spawn_if(c: Bool, +g: GameObject.GameObject, +t: S.Actor) -> GameObject.GameObject:
  match c:
    case True{}:
      GameObject.spawn(g, t)
    case False{}:
      g

def Test.destroy_if(c: Bool, +g: GameObject.GameObject) -> GameObject.GameObject:
  match c:
    case True{}:
      GameObject.destroy(g)
    case False{}:
      g

def Test.move_if(c: Bool, +g: GameObject.GameObject) -> GameObject.GameObject:
  match c:
    case True{}:
      GameObject.moved(g, V.Vector{1.0, 0.0, 0.0})
    case False{}:
      g

def Test.say_if(c: Bool, +g: GameObject.GameObject) -> GameObject.GameObject:
  match c:
    case True{}:
      GameObject.post(g, Msg.To.Tagged{"ear"}, Val.Value.Flag{True{}})
    case False{}:
      g

def Test.after_if(c: Bool, +script: Script.Script, +other: Id.Id) -> Script.Script:
  match c:
    case True{}:
      Script.tick_after(script, "update", other)
    case False{}:
      script

def Test.pick(c: Bool, +a: Val.Value, +b: Val.Value) -> Val.Value:
  match c:
    case True{}:
      a
    case False{}:
      b

# Where the actor named Mark is, on x, as this script's World has it.
def Test.mark_x(+g: GameObject.GameObject) -> F32:
  V.x(Wd.position_of(GameObject.world(g), Wd.first_named(GameObject.world(g), "Mark"), V.Vector{9.0, 0.0, 0.0}))

def Test.heard(+g: GameObject.GameObject, +v: Val.Value) -> Val.Value:
  Val.Value.Int{(Val.int(v) + U32.from_nat(List.length(&2, Msg.Mail, GameObject.received(g))) : U32)}

def Test.run(i: U32, +k: U32, +g: GameObject.GameObject, +script: Script.Script, +v: Val.Value) -> GameObject.GameObject & Script.Script & Val.Value:
  match i:
    case 0:
      (g, script, Test.logged(v, k))
    case 1:
      (g, Test.off_if(U32.is_eq(k, 10), script), Test.logged(v, k))
    case 2:
      (Test.spawn_if(U32.is_eq(k, 5), Test.spawn_if(U32.is_eq(k, 4), Test.destroy_if(U32.is_eq(k, 10), g), S.actor("Smoke", Tr.identity(), S.Hidden{})), S.actor("Ash", Tr.identity(), S.Hidden{})), script, Test.logged(v, k))
    case 3:
      (Test.spawn_if(U32.is_eq(k, 3), g, Test.egg()), script, Test.logged(v, k))
    case 4:
      (g, script, Test.logged(v, k))
    case 5:
      (Test.move_if(U32.is_eq(k, 10), g), script, v)
    case 6:
      (Test.move_if(U32.is_eq(k, 10), g), script, v)
    case 7:
      (g, script, Test.pick(U32.is_eq(k, 10), Val.Value.Num{Test.mark_x(g)}, v))
    case 8:
      (g, Test.after_if(U32.is_eq(k, 1), script, Wd.first_named(GameObject.world(g), "Mark")), Test.pick(U32.is_eq(k, 10), Val.Value.Num{Test.mark_x(g)}, v))
    case 9:
      (Test.say_if(U32.is_eq(k, 10), g), script, v)
    case 10:
      (g, script, Test.pick(U32.is_eq(k, 10), Test.heard(g, v), v))
    case 11:
      (g, script, Test.pick((U32.is_eq(k, 10) && GameObject.clicked(g)), Val.Value.Text{Val.text(v) ++ "k"}, v))
    case 12:
      (g, Test.after_if(U32.is_eq(k, 1), script, GameObject.id(g)), Test.logged(v, k))
    case _:
      (g, script, v)

def Test.names() -> List<&2, String>:
  ["Log", "Quit", "Bomb", "Hen", "Slow", "Move", "MoveHigh", "Watch", "WatchAfter", "Say", "Ear", "Click", "Circle"]

def Test.or_far(c: Bool, +n: U32) -> U32:
  match c:
    case True{}:
      n
    case False{}:
      1000

def Test.index_in(ns: List<&2, String>, +name: String, +n: U32) -> U32:
  match ns:
    case Nil{}:
      n
    case Con{+h, t}:
      U32.min(Test.index_in(t, name, (n + 1 : U32)), Test.or_far(String.eq(h, name), n))

# What a project's registry gives the scheduler: one call of a script, by its name.
def call(+name: String, +c: Life.Call, +game_object: GameObject.GameObject, +script: Script.Script, +v: Val.Value) -> GameObject.GameObject & Script.Script & Val.Value:
  Test.run(Test.index_in(Test.names(), name, 0), Test.code(c), game_object, script, v)

def Test.declared(i: U32) -> Life.Declared:
  match i:
    case 0:
      Life.Declared{[Tick.running(Tick.pre_physics("update"), 0), Tick.running(Tick.during_physics("during"), 1), Tick.running(Tick.post_physics("post"), 2), Tick.running(Tick.post_update_work("late_update"), 3)], True{}}
    case 4:
      Life.Declared{[Tick.running(Tick.every(Tick.pre_physics("update"), 0.5), 0)], False{}}
    case 6:
      Life.Declared{[Tick.running(Tick.high_priority(Tick.pre_physics("update")), 0)], False{}}
    case _:
      Life.Declared{[Tick.running(Tick.pre_physics("update"), 0)], False{}}

# ...and what a script declares.
def declared(+name: String) -> Life.Declared:
  Test.declared(Test.index_in(Test.names(), name, 0))

# ---------- Frames ----------

def Test.step(r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene & Sched.Frame:
  (+s, f) = r
  Sched.stepped(~call, ~declared, s, hs, Clock.step(), f)

def Test.steps(n: Nat, r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene & Sched.Frame:
  match n:
    case 0n:
      r
    case 1n+p:
      Test.steps(p, Test.step(r, hs), hs)

def Test.simulated(+before: S.Scene, r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene & Sched.Frame:
  (+s, f) = r
  Sched.simulated(~call, ~declared, before, s, hs, f)

def Test.physics(r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>, n: Nat) -> S.Scene & Sched.Frame:
  (+s, f) = r
  Test.simulated(s, Test.steps(n, (s, f), hs), hs)

def Test.late(r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene & Sched.Frame:
  (+s, f) = r
  Sched.late(~call, ~declared, s, hs, f)

def Test.closed(r: S.Scene & Sched.Frame, +hs: List<&2, R.Happening>) -> S.Scene:
  (+s, f) = r
  Sched.closed(~call, ~declared, s, hs, f)

# One whole frame of 1/60 s, with `n` fixed steps; `f` is what the frame before left (its number).
def frame_after(+s: S.Scene, +hs: List<&2, R.Happening>, +per: U32, n: Nat, +f: Sched.Frame) -> S.Scene:
  Test.closed(Test.late(Test.physics(Sched.opened(~call, ~declared, s, hs, Clock.step(), per, f), hs, n), hs), hs)

# The first frame of Play.
def frame(+s: S.Scene, +hs: List<&2, R.Happening>, +per: U32, n: Nat) -> S.Scene:
  frame_after(s, hs, per, n, Sched.none())

def Test.frames(k: Nat, +s: S.Scene, +per: U32, +f: Sched.Frame) -> S.Scene:
  match k:
    case 0n:
      s
    case 1n+p:
      Test.frames(p, frame_after(s, [], per, 1n, f), per, Sched.next(f))

# `k` frames from the first, with one fixed step each and nothing clicked.
def frames(k: Nat, +s: S.Scene, +per: U32) -> S.Scene:
  Test.frames(k, s, per, Sched.none())

# ---------- Scenes ----------

def with(+name: String, +script: String, +v: Val.Value) -> S.Actor:
  S.with_scripts(S.actor(name, Tr.identity(), S.Hidden{}), [At.of(script, v)])

def logging(+script: String) -> S.Actor:
  with("A", script, Val.Value.Text{""})

def one(+script: String) -> S.Scene:
  S.scene([logging(script)])

def Test.first(as: List<&2, At.Attached>) -> Val.Value:
  match as:
    case Nil{}:
      Val.Value.Text{"none"}
    case Con{+h, _}:
      At.fields(h)

# The fields of actor i's script.
def fields(+s: S.Scene, +i: U32) -> Val.Value:
  Test.first(S.scripts(S.at(s, i)))

def log(+s: S.Scene, +i: U32) -> String:
  Val.text(fields(s, i))

def Test.one_if(c: Bool) -> U32:
  match c:
    case True{}:
      1
    case False{}:
      0

def Test.count_in(cs: List<&2, Char>, +c: Char) -> U32:
  match cs:
    case Nil{}:
      0
    case Con{+h, t}:
      (Test.one_if(Char.is_eq(h, c)) + Test.count_in(t, c) : U32)

def Test.has(xs: List<&2, S.Actor>, +name: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (String.eq(S.name(h), name) || Test.has(t, name))

def has(+s: S.Scene, +name: String) -> Bool:
  Test.has(S.actors(s), name)

def off(+s: S.Scene, +to: Bool) -> S.Scene:
  S.with_actors(s, [S.with_enabled(S.at(s, 0), to)])

# A watcher first, then the actor named Mark that moves one meter in each update.
def pair(+watcher: String, +mover: String) -> S.Scene:
  S.scene([with("Watcher", watcher, Val.Value.Num{5.0}), with("Mark", mover, Val.Value.Num{0.0})])

def child_of_bomb() -> S.Scene:
  +s = S.scene([logging("Bomb"), with("Child", "Log", Val.Value.Text{""}), with("Other", "Log", Val.Value.Text{""})])
  H.reparent(s, S.id(S.at(s, 1)), S.id(S.at(s, 0)))

def talk() -> S.Scene:
  S.scene([with("Speaker", "Say", Val.Value.Int{0}), S.with_tags(with("Listener", "Ear", Val.Value.Int{0}), ["ear"])])

def far_scene() -> S.Scene:
  S.scene([S.actor("Hero", Tr.identity(), S.Rigged{Mannequin.figure()}), logging("Log")])

# Bombs, loggers, a speaker and a listener: scripts that destroy, spawn, write and send.
def crowd() -> S.Scene:
  S.scene([logging("Bomb"), with("B", "Log", Val.Value.Text{""}), with("Speaker", "Say", Val.Value.Int{0}), S.with_tags(with("Listener", "Ear", Val.Value.Int{0}), ["ear"]), with("Hen", "Hen", Val.Value.Text{""}), with("C", "Log", Val.Value.Text{""}), with("Watcher", "Watch", Val.Value.Num{5.0}), with("Mark", "Move", Val.Value.Num{0.0}), logging("Bomb")])

# The same frames, every pass halved `levels` times.
def halved_frames(k: Nat, +s: S.Scene, +per: U32, +levels: Nat) -> S.Scene:
  Test.frames(k, s, per, Sched.halved(levels))

# Have two lists of actors the same names, in the same order, each with the same first fields?
def Test.alike(as: List<&2, S.Actor>, bs: List<&2, S.Actor>) -> Bool:
  match as bs:
    case Nil{} Nil{}:
      True{}
    case Con{+a, at} Con{+b, bt}:
      (String.eq(S.name(a), S.name(b)) && Val.same(Test.first(S.scripts(a)), Test.first(S.scripts(b))) && Test.alike(at, bt))
    case _ _:
      False{}

def alike(+a: S.Scene, +b: S.Scene) -> Bool:
  Test.alike(S.actors(a), S.actors(b))

# Two actors that log their calls, and how many updates the one at place i logged.
def loggers() -> S.Scene:
  S.scene([logging("Log"), with("B", "Log", Val.Value.Text{""})])

def updates(+s: S.Scene, +i: U32) -> U32:
  Test.count_in(String.to_list(log(s, i)), 'u')

def checks() -> List<&2, Check>:
  +first = frame(one("Log"), [], 1, 1n)
  +asleep = frames(2n, off(one("Log"), False{}), 1)
  +quit = frames(3n, one("Quit"), 1)
  +bombed = frames(1n, child_of_bomb(), 1)
  +hen = frames(1n, one("Hen"), 1)
  +talked = frames(1n, talk(), 1)
  [Check{"a frame calls a script in order: created, woken, enabled, started, then its groups around the fixed step", String.eq(log(first, 0), "caesufpql")},
   Check{"the next frame only ticks", String.eq(log(frames(1n, first, 1), 0), "caesufpqlufpql")},
   Check{"a frame with no fixed step runs no fixed_update", String.eq(log(frame(one("Log"), [], 1, 0n), 0), "caesupql")},
   Check{"a frame with three fixed steps runs it three times", String.eq(log(frame(one("Log"), [], 1, 3n), 0), "caesufffpql")},
   Check{"a script on an actor that is off wakes and starts, and is not enabled and does not tick", String.eq(log(asleep, 0), "cas")},
   Check{"...and when the actor is turned on it is enabled, then ticks", String.eq(log(frames(1n, off(asleep, True{}), 1), 0), "caseufpql")},
   Check{"...and when the actor is turned off it is disabled, and stops", String.eq(log(frames(2n, off(first, False{}), 1), 0), "caesufpqld")},
   Check{"a script that turns itself off is disabled at once, and no tick follows", String.eq(log(quit, 0), "caesud")},
   Check{"a destroyed game object is told (on_disable, on_destroy) and leaves at the end of the frame", (Bool.not(has(bombed, "A")) && has(bombed, "Smoke") && has(bombed, "Ash"))},
   Check{"...with the actors under it, and no other", (Bool.not(has(bombed, "Child")) && has(bombed, "Other"))},
   Check{"...and the other ones go on", String.eq(log(bombed, 0), "caesufpql")},
   Check{"a spawned actor is in the scene at the end of the frame, with nothing called on it", (has(hen, "Egg") && String.eq(log(hen, 1), ""))},
   Check{"...and its script wakes and starts in the next frame", String.eq(log(frames(1n, hen, 1), 1), "caesufpql")},
   Check{"every 0.5 s: two updates in sixty frames", U32.is_eq(Test.count_in(String.to_list(log(frames(60n, one("Slow"), 1), 0)), 'u'), 2)},
   Check{"held back to once in 2 frames: thirty updates in sixty frames", U32.is_eq(Test.count_in(String.to_list(log(frames(60n, one("Log"), 2), 0)), 'u'), 30)},
   Check{"the budget is spread: of two actors held back to once in 2 frames, one updates in the first frame", (U32.is_eq(updates(frames(1n, loggers(), 2), 0), 1) && U32.is_eq(updates(frames(1n, loggers(), 2), 1), 0))},
   Check{"...the other in the second", (U32.is_eq(updates(frames(2n, loggers(), 2), 0), 1) && U32.is_eq(updates(frames(2n, loggers(), 2), 1), 1))},
   Check{"...and each thirty times in sixty frames", (U32.is_eq(updates(frames(60n, loggers(), 2), 0), 30) && U32.is_eq(updates(frames(60n, loggers(), 2), 1), 30))},
   Check{"with the machine keeping up, both update in every frame", (U32.is_eq(updates(frames(60n, loggers(), 1), 0), 60) && U32.is_eq(updates(frames(60n, loggers(), 1), 1), 60))},
   Check{"a halved pass gives what an unhalved one does: nine actors that destroy, spawn, write and send, 12 frames", alike(halved_frames(12n, crowd(), 1, 8n), frames(12n, crowd(), 1))},
   Check{"...halved once, too", alike(halved_frames(12n, crowd(), 1, 1n), frames(12n, crowd(), 1))},
   Check{"...and with the budget held back", alike(halved_frames(12n, crowd(), 3, 8n), frames(12n, crowd(), 3))},
   Check{"...and those frames did something: the bombs are gone and what they left is there", (Bool.not(has(frames(12n, crowd(), 1), "A")) && has(frames(12n, crowd(), 1), "Smoke") && has(frames(12n, crowd(), 1), "Egg"))},
   Check{"...and the fixed steps are not held back", U32.is_eq(Test.count_in(String.to_list(log(frames(60n, one("Log"), 2), 0)), 'f'), 60)},
   Check{"scripts of one pass read the same World: the watcher does not see the move of this frame", close(Val.num(fields(frames(1n, pair("Watch", "Move"), 1), 0)), 0.0)},
   Check{"...a watcher that ticks after the mover sees it", close(Val.num(fields(frames(1n, pair("WatchAfter", "Move"), 1), 0)), 1.0)},
   Check{"...and a high priority mover runs before the watcher", close(Val.num(fields(frames(1n, pair("Watch", "MoveHigh"), 1), 0)), 1.0)},
   Check{"a function that waits for its own actor still runs", String.eq(log(frames(1n, one("Circle"), 1), 0), "caesu")},
   Check{"a message is not read in the frame it is sent", U32.is_eq(Val.int(fields(talked, 1)), 0)},
   Check{"...it is read in the next", U32.is_eq(Val.int(fields(frames(1n, talked, 1), 1)), 1)},
   Check{"...and once: two frames later two were read", U32.is_eq(Val.int(fields(frames(2n, talked, 1), 1)), 2)},
   Check{"a click reaches the script of the actor clicked", String.eq(log(frame(one("Click"), [R.Happening.Clicked{0}], 1, 1n), 0), "k")},
   Check{"...and no other", String.eq(log(frame(one("Click"), [R.Happening.Clicked{3}], 1, 1n), 0), "")},
   Check{"a scene with a character and no ranges ticks as any other", String.eq(log(frames(1n, far_scene(), 1), 1), "caesufpql")}]
