# Play mode: editing a scene and playing it are two different actors.
#
#   Edit     the scene is edited; nothing walks. With motion allowed, characters breathe (their
#            clock runs, as before); with reduce motion on, nothing moves by itself.
#   Playing  a copy of the edited scene runs, one fixed tick at a time (Engine/Source/Runtime/Play/tick.bend,
#            Engine/Source/Runtime/Play/game.bend), read from the keys through actions (Engine/Source/Runtime/Input/).
#   Paused   the copy stands still. Step runs exactly one tick.
#
# Stop drops the copy and gives back the scene as it was edited: what happened in Play, and any
# change made to the scene while playing, is gone. This is Unity's default ("Any changes you make
# in the Editor during Play Mode reset when you exit Play Mode") and Unreal's (changes in Play
# "are not saved by default"). A scene is a Bend value, so the copy is the value itself and
# giving it back is exact: the laws say so. Play, Pause and Step are Unity's toolbar buttons.
# References: Engine/Docs/references/play-save-undo.md.
#
# The session is what Engine/Source/Runtime/Platform/Web/ and the editor hold; they ask it what to draw (shown) and
# hand it the keys and the frames.
#
# A project's scripts are passed to frame_with, looked_with and step_with as templates (PROJECT.bend
# does it for each project): the session holds data only, and a script is code.
#
# A frame of Play, for the scripts attached to actors (Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend):
#
#   frame_with    the frame opens (the new scripts wake and start, PrePhysics runs), then the fixed
#                 ticks the clock asks for (none, one or several: Engine/Source/Runtime/Play/game.bend), then
#                 DuringPhysics and PostPhysics
#   looked_with   the camera moves, then PostUpdateWork runs and the frame ends (what was destroyed
#                 leaves, what was spawned comes in, the messages are delivered)
#
# A script's update is given the frame's length, never more than the ticks one frame may run
# (Engine/Source/Runtime/Play/tick.bend's most). Step runs one whole frame, one tick long.
#
# The session also holds what the camera sees from behind the character (Engine/Source/Runtime/Play/follow.bend): looked()
# moves it on once a frame, camera() says what is drawn.
#
# Limits now:
# - The camera follows the first character of the scene, and that one is the player's: when the
#   machine falls behind, the far others walk less often and are drawn between two of their walks
#   (Engine/Source/Runtime/Play/authority.bend).
# - Play runs in the same page as the editor, not in a process of its own (Godot runs the game
#   apart so a crash does not take the editor with it).
# - The contexts are the character's (Engine/Source/Runtime/Animation/locomotion.bend's context()): a project cannot
#   bring its own yet.
# - There is no "keep the changes made in Play" (Unreal's Keep Simulation Changes).
# - A click is heard only while playing, not while paused.
# - Stop drops the running scene without telling its scripts (no on_disable, no on_destroy).
# - A page that never calls looked_with runs no PostUpdateWork: the frame's end is then run when
#   the next frame opens.

import Base
import ../Engine/Scene/scene.bend as S
import ../Input/keyboard.bend as Kb
import ../Input/actions.bend as Act
import ../Animation/locomotion.bend as Loco
import ./tick.bend as Tick
import ./game.bend as Game
import ../Engine/Lifecycle/scheduler.bend as Sched
import ../Engine/Lifecycle/lifecycle.bend as Life
import ../Scripting/game_object.bend as GameObject
import ../Scripting/script.bend as Sc
import ../Scripting/value.bend as Val
import ../Scripting/rule.bend as R
import ../Scripting/problem.bend as Pb
import ../Input/pointer.bend as Ptr
import ../Engine/Scene/pick.bend as Pick
import ../Core/vector.bend as V
import ../Core/transform.bend as Tr
import ../Engine/Scene/camera.bend as Cam
import ./follow.bend as Fo
import ./authority.bend as Auth

type Mode is Data:
  Mode.Edit{}
  Mode.Playing{}
  Mode.Paused{}

# The scene's rules (Engine/Source/Runtime/Scripting/rule.bend); what happened since the last tick for them to
# answer (pending: a click, or Play starting); the clicks since the last frame ended, for the
# scripts attached to actors (clicks); and the frame the scheduler has open (frame).
type Script is Data:
  Script{rules: List<&2, R.Rule>, pending: List<&2, R.Happening>, clicks: List<&2, R.Happening>, frame: Sched.Frame}

def Play.started(+sc: Script) -> Script:
  Script{rs, _, _, _} = sc
  Script{rs, [R.Happening.Started{}], [], Sched.none()}

# Stop: nothing is pending, and no frame is open.
def Play.stopped(+sc: Script) -> Script:
  Script{rs, _, _, _} = sc
  Script{rs, [], [], Sched.none()}

def Play.cleared(+sc: Script) -> Script:
  Script{rs, _, cl, f} = sc
  Script{rs, [], cl, f}

def Play.rules_of(+sc: Script) -> List<&2, R.Rule>:
  Script{rs, _, _, _} = sc
  rs

def Play.pending_of(+sc: Script) -> List<&2, R.Happening>:
  Script{_, hs, _, _} = sc
  hs

def Play.clicks_of(+sc: Script) -> List<&2, R.Happening>:
  Script{_, _, cl, _} = sc
  cl

def Play.frame_of(+sc: Script) -> Sched.Frame:
  Script{_, _, _, f} = sc
  f

# The frame the scheduler left open, kept for the frame's end.
def Play.framed(+sc: Script, +f: Sched.Frame) -> Script:
  Script{rs, hs, cl, _} = sc
  Script{rs, hs, cl, f}

# The frame ended: its clicks were seen, and no frame is open.
def Play.ended(+sc: Script) -> Script:
  Script{rs, hs, _, f} = sc
  Script{rs, hs, [], Sched.next(f)}

def Play.later(hs: List<&2, R.Happening>, +h: R.Happening) -> List<&2, R.Happening>:
  match hs:
    case Nil{}:
      [h]
    case Con{x, t}:
      x <> Play.later(t, h)

def Play.happened(+sc: Script, +h: R.Happening) -> Script:
  Script{rs, hs, cl, f} = sc
  Script{rs, Play.later(hs, h), Play.later(cl, h), f}

type Session is Data:
  Session{mode: Mode, edited: S.Scene, running: S.Scene, keys: Kb.Keyboard, clock: Tick.Clock, contexts: List<&2, Act.Context>, script: Script, sight: Fo.Sight, server: Auth.Server}

# A scene, being edited.
def edit(+s: S.Scene) -> Session:
  Session{Mode.Edit{}, s, s, Kb.empty(), Tick.zero(), [Loco.context()], Script{[], [], [], Sched.none()}, Fo.start(), Auth.none()}

def mode(+x: Session) -> Mode:
  Session{m, _, _, _, _, _, _, _, _} = x
  m

def edited(+x: Session) -> S.Scene:
  Session{_, e, _, _, _, _, _, _, _} = x
  e

# What is drawn: the copy in Play, the edited scene in Edit (they are the same then).
def shown(+x: Session) -> S.Scene:
  Session{_, _, r, _, _, _, _, _, v} = x
  Auth.shown(r, v)

def keys(+x: Session) -> Kb.Keyboard:
  Session{_, _, _, k, _, _, _, _, _} = x
  k

def contexts(+x: Session) -> List<&2, Act.Context>:
  Session{_, _, _, _, _, cs, _, _, _} = x
  cs

def Play.is_edit(m: Mode) -> Bool:
  match m:
    case Mode.Edit{}:
      True{}
    case _:
      False{}

def Play.is_playing(m: Mode) -> Bool:
  match m:
    case Mode.Playing{}:
      True{}
    case _:
      False{}

def Play.is_paused(m: Mode) -> Bool:
  match m:
    case Mode.Paused{}:
      True{}
    case _:
      False{}

def is_editing(+x: Session) -> Bool:
  Play.is_edit(mode(x))

def is_playing(+x: Session) -> Bool:
  Play.is_playing(mode(x))

def is_paused(+x: Session) -> Bool:
  Play.is_paused(mode(x))

# ---------- The buttons ----------

# Play: a copy of the edited scene starts, with no key held and the clock at zero.
def start(+x: Session) -> Session:
  Session{_, e, _, _, _, cs, sc, _, _} = x
  Session{Mode.Playing{}, e, e, Kb.empty(), Tick.zero(), cs, Play.started(sc), Fo.start(), Auth.none()}

# Stop: the copy is dropped; the edited scene is back.
def stop(+x: Session) -> Session:
  Session{_, e, _, _, _, cs, sc, _, _} = x
  Session{Mode.Edit{}, e, e, Kb.empty(), Tick.zero(), cs, Play.stopped(sc), Fo.start(), Auth.none()}

def Play.paused(m: Mode) -> Mode:
  match m:
    case Mode.Playing{}:
      Mode.Paused{}
    case Mode.Paused{}:
      Mode.Playing{}
    case Mode.Edit{}:
      Mode.Edit{}

# Pause, or go on: only while playing.
def pause(+x: Session) -> Session:
  Session{m, e, r, k, c, cs, sc, si, v} = x
  Session{Play.paused(m), e, r, k, Tick.zero(), cs, sc, si, v}

def Play.from_edit(+want: U32, +x: Session) -> Session:
  match want:
    case 0:
      x
    case _:
      start(x)

def Play.from_playing(+want: U32, +x: Session) -> Session:
  match want:
    case 0:
      stop(x)
    case 1:
      x
    case _:
      pause(x)

def Play.from_paused(+want: U32, +x: Session) -> Session:
  match want:
    case 0:
      stop(x)
    case 1:
      pause(x)
    case _:
      x

# The session in the mode the editor's toolbar shows (Engine/Source/Editor/workspace/state.bend's Run):
# 0 editing, 1 playing, 2 paused. Asking for the mode it is already in changes nothing.
def Play.toward(m: Mode, +want: U32, +x: Session) -> Session:
  match m:
    case Mode.Edit{}:
      Play.from_edit(want, x)
    case Mode.Playing{}:
      Play.from_playing(want, x)
    case Mode.Paused{}:
      Play.from_paused(want, x)

def to_mode(+x: Session, +want: U32) -> Session:
  Play.toward(mode(x), want, x)

def Play.allowed(broken: Bool, +want: U32) -> U32:
  match broken:
    case True{}:
      0
    case False{}:
      want

# to_mode, for a project whose scripts may not compile (Engine/Source/Runtime/Scripting/problem.bend): while one
# does not, the session stays in Edit, as Unity does not enter Play mode with a compiler error.
def to_mode_checked(+x: Session, +want: U32, ps: List<&2, Pb.Problem>) -> Session:
  to_mode(x, Play.allowed(Pb.any(ps), want))

# ---------- Ticks ----------

type Run is Data:
  Run{scene: S.Scene, keys: Kb.Keyboard, server: Auth.Server, frame: Sched.Frame}

def Play.ticked(r: S.Scene & Sched.Frame, +k: Kb.Keyboard, +v: Auth.Server) -> Run:
  (s, f) = r
  Run{s, k, v, f}

# `n` ticks: each reads the actions, as seen along `ahead` (where the camera looked in the last
# frame), and what was pressed is seen by the first tick only.
# What happened is answered by the first tick only, as what was pressed is; the frame's clicks
# (`cl`) reach the scripts in every tick.
# The project's systems and scripts run in each tick (Engine/Source/Runtime/Play/game.bend's tick_at): they are
# passed down as templates. When the machine fell behind, far characters walk less often
# (Engine/Source/Runtime/Play/authority.bend).
def Play.ticks(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, n: Nat, +r: Run, +ahead: V.Vector, +cs: List<&2, Act.Context>, +rs: List<&2, R.Rule>, +hs: List<&2, R.Happening>, +cl: List<&2, R.Happening>) -> Run:
  match n:
    case 0n:
      r
    case 1n+p:
      Run{+s, +k, +v, f} = r
      Play.ticks(~start, ~update, ~call, ~declared, p, Play.ticked(Game.tick_at(~start, ~update, ~call, ~declared, s, Loco.read(k, cs, ahead), rs, hs, cl, v, f), Kb.ticked(k), Auth.ticked(v, s)), ahead, cs, rs, [], cl)

# After the ticks of a frame: what happened was answered by the first tick, if one ran; a frame
# that ran no tick keeps it for the next.
def Play.answered(ran: Bool, +sc: Script) -> Script:
  match ran:
    case True{}:
      Play.cleared(sc)
    case False{}:
      sc

def Play.run_of(+r: Run, +x: Session, +c: Tick.Clock, +ran: Bool) -> Session:
  Run{s, k, v, f} = r
  Session{m, e, _, _, _, cs, sc, si, _} = x
  Session{m, e, s, k, c, cs, Play.framed(Play.answered(ran, sc), f), si, v}

# The frame's fixed steps are done: DuringPhysics, whose scripts read the scene as it was `before`
# them, and PostPhysics.
def Play.simulated(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +before: S.Scene, +r: Run, +cl: List<&2, R.Happening>) -> Run:
  Run{s, k, v, f} = r
  Play.ticked(Sched.simulated(~call, ~declared, before, s, cl, f), k, v)

# A frame from where the scheduler opened it (`o`): its `n` ticks, then the groups after them.
def Play.physics(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, n: Nat, o: S.Scene & Sched.Frame, +k: Kb.Keyboard, +v: Auth.Server, +ahead: V.Vector, +cs: List<&2, Act.Context>, +sc: Script) -> Run:
  (+s, f) = o
  Play.simulated(~call, ~declared, s, Play.ticks(~start, ~update, ~call, ~declared, n, Run{s, k, v, f}, ahead, cs, Play.rules_of(sc), Play.pending_of(sc), Play.clicks_of(sc)), Play.clicks_of(sc))

def Play.ended_scene(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, r: S.Scene & Sched.Frame, +cl: List<&2, R.Happening>) -> S.Scene:
  (+s, f) = r
  Sched.closed(~call, ~declared, s, cl, f)

# PostUpdateWork, and the end of the frame.
def Play.finished(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +s: S.Scene, +cl: List<&2, R.Happening>, f: Sched.Frame) -> S.Scene:
  Play.ended_scene(~call, ~declared, Sched.late(~call, ~declared, s, cl, f), cl)

def Play.whole(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +r: Run, +cl: List<&2, R.Happening>) -> Run:
  Run{s, k, v, f} = r
  Run{Play.finished(~call, ~declared, s, cl, f), k, v, Sched.none()}

# The length of a frame as the scripts are given it: never more than the ticks one frame may run.
def Play.frame_dt(+dt: F32) -> F32:
  F32.min(dt, (U32.to_f32(Tick.most()) * Tick.step() : F32))

# Step: exactly one frame, one tick long, while paused. The camera stands, so the frame ends here.
def Play.stepped(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, paused: Bool, +x: Session) -> Session:
  match paused:
    case True{}:
      Session{m, e, r, k, c, cs, sc, si, v} = x
      Play.run_of(Play.whole(~call, ~declared, Play.physics(~start, ~update, ~call, ~declared, 1n, Sched.opened(~call, ~declared, r, Play.clicks_of(sc), Tick.step(), 1, Play.frame_of(sc)), k, v, Fo.ahead(si), cs, sc), Play.clicks_of(sc)), x, c, True{})
    case False{}:
      x

# Step, with a project's scripts (PROJECT.bend's step passes them).
def step_with(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +x: Session) -> Session:
  Play.stepped(~start, ~update, ~call, ~declared, is_paused(x), x)

def Play.no_start(+s: S.Scene) -> S.Scene:
  s

def Play.no_update(+s: S.Scene, +dt: F32) -> S.Scene:
  s

# Step, with no scripts.
def step(+x: Session) -> Session:
  step_with(~Play.no_start, ~Play.no_update, ~Sched.no_call, ~Sched.no_declared, x)

# The editor's clock while editing (what the editor did before Play existed): characters'
# clocks run only when motion is allowed, or when someone pressed Play on a clip.
def Play.edit_frame(+s: S.Scene, +dt: F32, +reduce: Bool) -> S.Scene:
  S.play(S.advance(s, dt, reduce), dt, reduce)

# A frame may be drawn before the first tick runs (a fast screen has more frames than ticks), so a
# character the scene left inside a hill is put on it before the ticks. The frame is left open:
# looked_with runs its end.
def Play.playing_frame(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +x: Session, +dt: F32) -> Session:
  Session{m, e, r, k, c, cs, sc, si, v} = x
  +now = Tick.advance(c, dt)
  +n = Tick.steps(now)
  Play.run_of(Play.physics(~start, ~update, ~call, ~declared, U32.to_nat(n), Sched.opened(~call, ~declared, Loco.landed(r), Play.clicks_of(sc), Play.frame_dt(dt), Auth.per(v), Play.frame_of(sc)), k, v, Fo.ahead(si), cs, sc), x, Tick.spent(now, n), U32.is_gt(n, 0))

def Play.edit_of(+x: Session, +dt: F32, +reduce: Bool) -> Session:
  Session{m, e, _, k, c, cs, sc, si, v} = x
  +s = Play.edit_frame(e, dt, reduce)
  Session{m, s, s, k, c, cs, sc, si, v}

# One browser frame of `dt` seconds.
def Play.frame_in(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, m: Mode, +x: Session, +dt: F32, +reduce: Bool) -> Session:
  match m:
    case Mode.Edit{}:
      Play.edit_of(x, dt, reduce)
    case Mode.Playing{}:
      Play.playing_frame(~start, ~update, ~call, ~declared, x, dt)
    case Mode.Paused{}:
      x

# One browser frame, with a project's scripts (PROJECT.bend's frame passes them).
def frame_with(~start: @+s: S.Scene -> S.Scene, ~update: @+s: S.Scene -> @+dt: F32 -> S.Scene, ~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +x: Session, +dt: F32, +reduce: Bool) -> Session:
  Play.frame_in(~start, ~update, ~call, ~declared, mode(x), x, dt, reduce)

# One browser frame, with no scripts.
def frame(+x: Session, +dt: F32, +reduce: Bool) -> Session:
  frame_with(~Play.no_start, ~Play.no_update, ~Sched.no_call, ~Sched.no_declared, x, dt, reduce)

# Does a frame change what is drawn? Then the page draws every frame.
def Play.runs_in(m: Mode, +x: Session, +reduce: Bool) -> Bool:
  match m:
    case Mode.Edit{}:
      (S.animated(edited(x)) && (Bool.not(reduce) || S.playing(edited(x))))
    case Mode.Playing{}:
      True{}
    case Mode.Paused{}:
      False{}

def runs(+x: Session, +reduce: Bool) -> Bool:
  Play.runs_in(mode(x), x, reduce)

# ---------- What comes in ----------

def Play.with_keys(+x: Session, +k: Kb.Keyboard) -> Session:
  Session{m, e, r, _, c, cs, sc, si, v} = x
  Session{m, e, r, k, c, cs, sc, si, v}

# A key, by the browser's KeyboardEvent.code: heard only while playing or paused, never while
# editing (the editor's own shortcuts are Bend-UI's, Engine/Source/Editor/keys.bend).
def Play.key_in(editing: Bool, +x: Session, +code: String, +down: Bool) -> Session:
  match editing:
    case True{}:
      x
    case False{}:
      Play.with_keys(x, Kb.feed_web(keys(x), code, down))

def key(+x: Session, +code: String, +down: Bool) -> Session:
  Play.key_in(is_editing(x), x, code, down)

# The page lost (False) or got back (True) the focus: losing it lets go of every key.
def focus(+x: Session, +on: Bool) -> Session:
  Play.with_keys(x, Kb.feed(keys(x), Kb.focus(on)))

# The last frame, `dt` seconds long, took `spent` seconds of work (Engine/Source/Runtime/Platform/Web/run.js measures it):
# whether far characters walk less often (Engine/Source/Runtime/Play/authority.bend).
def took(+x: Session, +spent: F32, +dt: F32) -> Session:
  Session{m, e, r, k, c, cs, sc, si, v} = x
  Session{m, e, r, k, c, cs, sc, si, Auth.took(v, spent, dt)}

def Play.with_scene_in(editing: Bool, +m: Mode, +e: S.Scene, +s: S.Scene, +k: Kb.Keyboard, +c: Tick.Clock, +cs: List<&2, Act.Context>, +sc: Script, +si: Fo.Sight, +v: Auth.Server) -> Session:
  match editing:
    case True{}:
      Session{m, s, s, k, c, cs, sc, si, v}
    case False{}:
      Session{m, e, s, k, c, cs, sc, si, v}

# The scene was changed by hand (the Details, the Shaders screen). While editing, that is the
# edited scene; while playing, only the copy changes, and Stop forgets it.
def with_scene(+x: Session, +s: S.Scene) -> Session:
  Session{m, e, _, k, c, cs, sc, si, v} = x
  Play.with_scene_in(is_editing(x), m, e, s, k, c, cs, sc, si, Auth.cleared(v))

# ---------- Rules and clicks ----------

def rules(+x: Session) -> List<&2, R.Rule>:
  Session{_, _, _, _, _, _, sc, _, _} = x
  Play.rules_of(sc)

# The scene's rules (a project's, Engine/Source/Runtime/Scripting/rule.bend).
def with_rules(+x: Session, +rs: List<&2, R.Rule>) -> Session:
  Session{m, e, r, k, c, cs, sc, si, v} = x
  Session{m, e, r, k, c, cs, Script{rs, Play.pending_of(sc), Play.clicks_of(sc), Play.frame_of(sc)}, si, v}

def Play.add(+x: Session, +h: R.Happening) -> Session:
  Session{m, e, r, k, c, cs, sc, si, v} = x
  Session{m, e, r, k, c, cs, Play.happened(sc, h), si, v}

def Play.clicked_on(+hit: Pick.Hit, +x: Session) -> Session:
  match hit:
    case Pick.Hit.At{i, _}:
      Play.add(x, R.Happening.Clicked{i})
    case Pick.Hit.Nothing{}:
      x

def Play.click_in(answer: Bool, +x: Session, +cam: Cam.Cam, +px: F32, +py: F32, +w: F32, +h: F32) -> Session:
  match answer:
    case True{}:
      Play.clicked_on(Pick.at(shown(x), cam, px, py, w, h), x)
    case False{}:
      x

# The main button pressed at (x0, y0) and let go at (px, py) on a canvas w × h, seen by `cam`.
# While playing, a click (Engine/Source/Runtime/Input/pointer.bend) on an actor is a Clicked for the next tick's
# rules; a drag, a click on nothing, or any click while editing or paused, is not.
def click(+x: Session, +cam: Cam.Cam, +x0: F32, +y0: F32, +px: F32, +py: F32, +w: F32, +h: F32) -> Session:
  Play.click_in((is_playing(x) && Ptr.is_click(x0, y0, px, py)), x, cam, px, py, w, h)

# ---------- The camera ----------

def Play.first_if(c: Bool, +h: S.Actor, rest: Maybe<&2, S.Actor>) -> Maybe<&2, S.Actor>:
  match c:
    case True{}:
      Some{h}
    case False{}:
      rest

# The first character of the scene: the one the camera follows.
def Play.first(xs: List<&2, S.Actor>) -> Maybe<&2, S.Actor>:
  match xs:
    case Nil{}:
      None{}
    case Con{+h, t}:
      Play.first_if(S.is_rigged(h), h, Play.first(t))

def Play.sight(+x: Session) -> Fo.Sight:
  Session{_, _, _, _, _, _, _, si, _} = x
  si

def Play.with_sight(+x: Session, +si: Fo.Sight) -> Session:
  Session{m, e, r, k, c, cs, sc, _, v} = x
  Session{m, e, r, k, c, cs, sc, si, v}

def Play.camera_at(m: Maybe<&2, S.Actor>, +si: Fo.Sight, +cam: Cam.Cam) -> Cam.Cam:
  match m:
    case Some{t}:
      Fo.camera(si, Tr.position(S.place(t)), cam)
    case None{}:
      cam

def Play.camera_in(editing: Bool, +x: Session, +cam: Cam.Cam) -> Cam.Cam:
  match editing:
    case True{}:
      cam
    case False{}:
      Play.camera_at(Play.first(S.actors(shown(x))), Play.sight(x), cam)

# The camera this frame: in Edit the person's, as they left it; in Play it follows the first
# character (Engine/Source/Runtime/Play/follow.bend).
def camera(+x: Session, +cam: Cam.Cam) -> Cam.Cam:
  Play.camera_in(is_editing(x), x, cam)

def Play.looked_at(m: Maybe<&2, S.Actor>, +x: Session, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Session:
  match m:
    case Some{+t}:
      Play.with_sight(x, Fo.looked(Play.sight(x), shown(x), t, cam, is_playing(x), dt, reduce))
    case None{}:
      x

def Play.looked_in(editing: Bool, +x: Session, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Session:
  match editing:
    case True{}:
      x
    case False{}:
      Play.looked_at(Play.first(S.actors(shown(x))), x, cam, dt, reduce)

# The follow after a browser frame of `dt` seconds, `cam` being the camera as the person left it.
# Called once a frame, after the scene moved and before it is drawn.
def looked(+x: Session, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Session:
  Play.looked_in(is_editing(x), x, cam, dt, reduce)

def Play.frame_in_session(+x: Session) -> Sched.Frame:
  Session{_, _, _, _, _, _, sc, _, _} = x
  Play.frame_of(sc)

def Play.closing(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, open: Bool, +x: Session) -> Session:
  match open:
    case True{}:
      Session{m, e, r, k, c, cs, sc, si, v} = x
      Session{m, e, Play.finished(~call, ~declared, r, Play.clicks_of(sc), Play.frame_of(sc)), k, c, cs, Play.ended(sc), si, v}
    case False{}:
      x

# looked, with a project's scripts (PROJECT.bend's looked passes them): after the camera moved,
# PostUpdateWork runs and the frame ends. With no frame open (editing, paused), it is looked.
def looked_with(~call: @+name: String -> @+c: Life.Call -> @+game_object: GameObject.GameObject -> @+script: Sc.Script -> @+v: Val.Value -> GameObject.GameObject & Sc.Script & Val.Value, ~declared: @+name: String -> Life.Declared, +x: Session, +cam: Cam.Cam, +dt: F32, +reduce: Bool) -> Session:
  +seen = looked(x, cam, dt, reduce)
  Play.closing(~call, ~declared, Sched.is_open(Play.frame_in_session(seen)), seen)

# Is the camera moving with the scene standing still (paused)? Then it is drawn again.
def camera_moves(+x: Session) -> Bool:
  Fo.moving(Play.sight(x))
