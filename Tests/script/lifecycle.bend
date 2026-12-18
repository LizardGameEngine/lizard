# Tests of the lifecycle of a project's script, through the project's registry
# (Projects/arena/project_generated.bend, written by Engine/Source/Programs/project/registry.js): the functions the
# engine calls on Projects/arena/scripts/Lifecycle.bend, which logs each call as a letter, and in
# what order; the tick functions Projects/arena/scripts/Ticks.bend declares in its ticks(); and what the
# editor asks after a field was edited (on_validate, Engine/Source/Runtime/Scripting/attach.bend's validated). The scheduler itself is tested in Tests/lifecycle/scheduler.bend, with scripts of that
# file; here the code under test is what the registry writes for a real script.
#
# A frame here is one tick long (Engine/Source/Runtime/Play/game.bend's frame_with), as Play's Step, but where a
# test says "in Play": then it is Play's own frame (Engine/Source/Runtime/Play/play.bend's frame_with), of the
# length given.
#
# Limits now:
# - Two scripts, each alone on small scenes of this file.

import Base
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Runtime/Animation/locomotion.bend as Loco
import ../../Engine/Source/Runtime/Play/game.bend as Game
import ../../Engine/Source/Runtime/Play/play.bend as Play
import ../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Projects/arena/project_generated.bend as Arena

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

# `n` frames with nothing pressed and nothing clicked.
def frames(n: Nat, +s: S.Scene) -> S.Scene:
  match n:
    case 0n:
      s
    case 1n+k:
      frames(k, Game.frame_with(~Arena.start, ~Arena.update, ~Arena.call, ~Arena.declared, s, Loco.still(), [], []))

# One actor with the script, its fields as the script's initial() gives them.
def probe() -> S.Scene:
  S.scene([S.with_scripts(S.actor("Probe", Tr.identity(), S.Hidden{}), [At.of("Lifecycle", Arena.defaults("Lifecycle"))])])

# The same, with one of the script's switches on.
def with(+field: String) -> S.Scene:
  S.scene([S.with_scripts(S.actor("Probe", Tr.identity(), S.Hidden{}), [At.of("Lifecycle", Val.with_field(Arena.defaults("Lifecycle"), field, Val.Value.Flag{True{}}))])])

# One actor with the script Ticks, and one of its switches on ("" for none).
def ticking(+field: String) -> S.Scene:
  S.scene([S.with_scripts(S.actor("Probe", Tr.identity(), S.Hidden{}), [At.of("Ticks", Val.with_field(Arena.defaults("Ticks"), field, Val.Value.Flag{True{}}))])])

def Test.named(as: List<&2, S.Actor>, +n: String) -> Bool:
  match as:
    case Nil{}:
      False{}
    case Con{h, t}:
      (String.eq(S.name(h), n) || Test.named(t, n))

# Is an actor with this name in the scene?
def has(+s: S.Scene, +n: String) -> Bool:
  Test.named(S.actors(s), n)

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

# How many times a letter is in a log.
def count(+log: String, +c: Char) -> U32:
  Test.count_in(String.to_list(log), c)

# The script Lifecycle attached, with its level set.
def leveled(+level: F32) -> At.Attached:
  At.of("Lifecycle", Val.with_field(Arena.defaults("Lifecycle"), "level", Val.Value.Num{level}))

# The scene with its first actor turned on or off, as the hierarchy's checkbox does.
def switched(+s: S.Scene, +to: Bool) -> S.Scene:
  S.put(s, 0, S.with_enabled(S.at(s, 0), to))

def Test.first(as: List<&2, At.Attached>) -> Val.Value:
  match as:
    case Nil{}:
      Val.Value.Rec{[], []}
    case Con{+h, _}:
      At.fields(h)

def Test.level(as: List<&2, At.Attached>) -> F32:
  Val.num(Val.at(Test.first(as), "level"))

# What the script of the actor at place i logged.
def log(+s: S.Scene, +i: U32) -> String:
  Val.text(Val.at(Test.first(S.scripts(S.at(s, i))), "log"))

# One frame of Play, `dt` seconds long, from pressing Play on a scene: the frame, then the camera
# and what comes after it, as the editor's loop calls them.
def played(+s: S.Scene, +dt: F32) -> S.Scene:
  Play.shown(Play.looked_with(~Arena.call, ~Arena.declared, Play.frame_with(~Arena.start, ~Arena.update, ~Arena.call, ~Arena.declared, Play.start(Play.edit(s)), dt, False{}), Cam.start(), dt, False{}))

# The same, before the camera moved.
def simulated(+s: S.Scene, +dt: F32) -> S.Scene:
  Play.shown(Play.frame_with(~Arena.start, ~Arena.update, ~Arena.call, ~Arena.declared, Play.start(Play.edit(s)), dt, False{}))

def checks() -> List<&2, Check>:
  [Check{"before a frame, nothing was called", String.eq(log(probe(), 0), "")},
   Check{"the first frame: on_create, awake, on_enable, start, update, the fixed step, then late_update", String.eq(log(frames(1n, probe()), 0), "caesufl")},
   Check{"the frames after: update, the fixed step and late_update", String.eq(log(frames(3n, probe()), 0), "caesufluflufl")},
   Check{"on an actor that is off, the script wakes and starts, and is not enabled and does not update", String.eq(log(frames(3n, switched(probe(), False{})), 0), "cas")},
   Check{"...and when the actor is turned on, it is enabled and updates", String.eq(log(frames(2n, switched(frames(3n, switched(probe(), False{})), True{})), 0), "caseuflufl")},
   Check{"when the actor is turned off, the script is disabled and stops", String.eq(log(frames(2n, switched(frames(2n, probe()), False{})), 0), "caesuflufld")},
   Check{"a script that turns itself off is disabled at once, and runs no more", String.eq(log(frames(3n, with("quits")), 0), "caesud")},
   Check{"in Play, a frame three ticks long: one update, three fixed steps, one late_update", String.eq(log(played(probe(), 0.05), 0), "caesufffl")},
   Check{"in Play, a frame shorter than a tick: update and late_update, and no fixed step", String.eq(log(played(probe(), 0.008), 0), "caesul")},
   Check{"in Play, late_update waits for the camera: before it moved, none", String.eq(log(simulated(probe(), 0.05), 0), "caesufff")},
   Check{"in Play, a game object destroyed in a frame is there until the frame ends", (String.eq(log(simulated(with("dies"), 0.05), 0), "caesufff") && Bool.not(has(simulated(with("dies"), 0.05), "Ash")))},
   Check{"...and gone after it", (Bool.not(has(played(with("dies"), 0.05), "Probe")) && has(played(with("dies"), 0.05), "Ash"))},
   Check{"at the end of the frame it is told (on_destroy, with the reason Destroyed) and leaves", (Bool.not(has(frames(1n, with("dies")), "Probe")) && has(frames(1n, with("dies")), "Ash"))},
   Check{"a game object that is not destroyed gets no on_destroy", (has(frames(3n, probe()), "Probe") && Bool.not(has(frames(3n, probe()), "Ash")))},
   Check{"a spawned actor is in the scene at the end of the frame, with nothing called on it", (has(frames(1n, with("breeds")), "Chick") && String.eq(log(frames(1n, with("breeds")), 1), ""))},
   Check{"...and its scripts wake and start in the next frame, their fields as initial() gives them", String.eq(log(frames(2n, with("breeds")), 1), "caesufl")},
   Check{"...so it spawns nothing itself", Nat.is_eq(List.length(&2, S.Actor, S.actors(frames(4n, with("breeds")))), 2n)},
   Check{"on_validate is given the fields after an edit, and what it gives back are the fields", close(Val.num(Val.at(Arena.validated("Lifecycle", At.fields(leveled(25.0)), "level"), "level")), 10.0)},
   Check{"a script with no on_validate keeps its fields as they were edited", Val.flag(Val.at(Arena.validated("Ticks", Val.with_field(Arena.defaults("Ticks"), "arms", Val.Value.Flag{True{}}), "arms"), "arms"))},
   Check{"an edit names the fields it changed", (Nat.is_eq(List.length(&2, String, Val.changed(At.fields(leveled(1.0)), At.fields(leveled(25.0)))), 1n) && List.is_empty(&2, String, Val.changed(At.fields(leveled(1.0)), At.fields(leveled(1.0)))))},
   Check{"an attachment whose field was edited is validated", close(Test.level(At.validated(~Arena.validated, [leveled(1.0)], [leveled(25.0)])), 10.0)},
   Check{"one that was not edited is not: it keeps what it has", close(Test.level(At.validated(~Arena.validated, [leveled(25.0)], [leveled(25.0)])), 25.0)},
   Check{"edited says whether an edit changed a field", (At.edited([leveled(1.0)], [leveled(25.0)]) && Bool.not(At.edited([leveled(1.0)], [leveled(1.0)])))},
   Check{"Play never calls on_validate: a level out of range stays", close(Test.level(S.scripts(S.at(frames(2n, S.scene([S.with_scripts(S.actor("Probe", Tr.identity(), S.Hidden{}), [leveled(25.0)])])), 0))), 25.0)},
   Check{"ticks(): each function runs in its group, in the frame's order", String.eq(log(frames(1n, ticking("")), 0), "pdow")},
   Check{"...and the one with an interval does not run in the next frame", String.eq(log(frames(2n, ticking("")), 0), "pdowpdo")},
   Check{"a function every 0.24 s runs 4 times in 50 frames of 1/60 s", U32.is_eq(count(log(frames(50n, ticking("")), 0), 'w'), 4)},
   Check{"...while the ones with no interval run 50 times", U32.is_eq(count(log(frames(50n, ticking("")), 0), 'o'), 50)},
   Check{"a function declared off does not run", U32.is_eq(count(log(frames(50n, ticking("")), 0), 'a'), 0)},
   Check{"turned on by the script, it runs from the next frame", String.eq(log(frames(2n, ticking("arms")), 0), "pdowpado")},
   Check{"an interval set by the script counts from then: in 50 frames, the run already due and 3 more", U32.is_eq(count(log(frames(50n, ticking("slows")), 0), 'o'), 4)}]
