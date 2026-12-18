# Authority: who walks the characters in Play, how often, and where the others are drawn.
#
# A machine that keeps up walks every character in every tick, as before: nothing is late and
# nothing is drawn in the past. Only when a frame's work takes longer than a tick does it ease off,
# and only on the characters far from the player's. Unreal's Animation Budget Allocator works the
# same way: it measures the game thread on the machine it runs on (a.Budget.BudgetMs, 1.0 ms) and,
# over that budget, updates the least significant meshes less often, interpolating between updates
# (dev.epicgames.com, "Animation Budget Allocator"). Unity's Netcode for Entities ranks what it sends
# by importance over distance (GhostImportance), and Unreal's Iris keeps everything within its inner
# sphere, 1000 cm, at full priority (dev.epicgames.com, "Iris prioritization"). No engine read here
# has a mode that turns on at a number of characters (Engine/Docs/references/authority.md).
#
# Eased off, the far ones walk once in every per() ticks, each walk as long as per() ticks: at most
# most(), 3, which is 20 a second, Quake III's server rate (sv_fps, code/server/sv_init.c). They are
# drawn between where the last such tick found them and where it left them, as a Quake III client
# draws entities between two snapshots (CG_InterpolateEntityPosition, code/cgame/cg_ents.c), so they
# are seen a little in the past and never guessed.
#
#   mine        the first character of the scene, the one the camera follows (Engine/Source/Runtime/Play/play.bend):
#               it walks in every tick.
#   near        a character closer to mine than near(), 10 m: it walks in every tick too.
#   far         every other character: in every tick when the machine keeps up, once in per() when
#               it does not.
#
#   none()              the server before Play: per() 1, nothing kept
#   took(v, spent, dt)  a frame took `spent` seconds of work: a frame longer than a tick raises per()
#                       by one, up to most(); a whole second of frames that kept up lowers it by one
#   drive(s, i, v)      the walking of one tick
#   ticked(v, s)        the server after a tick that began with the scene s
#   cleared(v)          the server after the scene was changed by hand: nothing glides to it
#   shown(s, v)         the scene drawn: the far ones between where they were and where they are
#
# Who is far, and per() itself, change only at the start of a walk of the far ones, when they are
# drawn where they are: so nothing drawn jumps when either changes.
#
# Limits now:
# - There is no network: the server is this same loop, on this machine, and every character reads the
#   same keys (Engine/Source/Runtime/Animation/locomotion.bend). Online, the server's rate and its delay will hold for
#   everyone, as in every engine read: a Quake III client draws others up to one snapshot behind.
# - Only walking eases off. What else a tick does (rules, systems, scripts, the figures' clocks) runs
#   in every tick for every actor.
# - The machine is judged by the work of the frame before (Engine/Source/Runtime/Platform/Web/run.js measures it): a frame
#   that was slow for another reason (a tab coming back, the garbage collector) eases walking off for
#   a second.
# - A character moved by a script, while eased off, glides to where it was put: scripts cannot say
#   "teleport" yet (Unreal's TeleportTo, Unity's NetworkTransform.Teleport). A change by hand does not
#   glide (cleared).
# - Mine is believed: nothing checks its moves, as a server must against cheating.
# - Eased off, mine meets a far one up to one walk of it ahead of where it is drawn, and a far one's
#   walk is three ticks long: it starts 2 cm farther in a second than in ticks of its own
#   (Tests/play/authority.bend).

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Engine/Scene/scene.bend as S
import ../Engine/Scene/id.bend as Id
import ../Core/place.bend as Pl
import ../Engine/Scene/spatial.bend as Sp
import ../Engine/Scene/hierarchy.bend as H
import ../Animation/locomotion.bend as Loco
import ./tick.bend as Tick

# 60 / 20: Quake III's server rate (sv_fps) in the game's ticks (Engine/Source/Runtime/Play/tick.bend).
def most() -> U32: 3

# Meters: Iris's inner sphere, 1000 cm, inside which everything has full priority.
def near() -> F32: 10.0

# Seconds of frames that kept up before per() comes down by one: the ticks of one second
# (Engine/Source/Runtime/Play/tick.bend).
def calm() -> F32: 1.0

# An actor, where it was in the World, and whether it was far.
type Was is Data:
  Was{id: Id.Id, pose: Sp.Pose, far: Bool}

#   per     the far ones' walk, in ticks, now
#   want    the walk the machine asks for: per becomes it at the start of the next walk
#   since   ticks since the far ones' last walk
#   quiet   seconds of frames that kept up, since want last changed
#   past    every actor, as the far ones' last walk found it; Nil when per is 1
type Server is Data:
  Server{per: U32, want: U32, since: U32, quiet: F32, past: List<&2, Was>}

def none() -> Server:
  Server{1, 1, 0, 0.0, Nil{}}

def per(+v: Server) -> U32:
  Server{p, _, _, _, _} = v
  p

def want(+v: Server) -> U32:
  Server{_, w, _, _, _} = v
  w

# ---------- The machine ----------

def Auth.raised(+w: U32) -> U32:
  U32.min((w + 1 : U32), most())

def Auth.lowered(+w: U32) -> U32:
  U32.max((w - 1 : U32), 1)

def Auth.calmer(enough: Bool, +p: U32, +w: U32, +n: U32, +q: F32, past: List<&2, Was>) -> Server:
  match enough:
    case True{}:
      Server{p, Auth.lowered(w), n, 0.0, past}
    case False{}:
      Server{p, w, n, q, past}

def Auth.judged(late: Bool, +v: Server, +dt: F32) -> Server:
  match late:
    case True{}:
      Server{+p, +w, +n, _, past} = v
      Server{p, Auth.raised(w), n, 0.0, past}
    case False{}:
      Server{+p, +w, +n, +q, past} = v
      +sure = (q + dt : F32)
      Auth.calmer((F32.is_ge(sure, calm()) && U32.is_gt(w, 1)), p, w, n, sure, past)

# A frame of `dt` seconds took `spent` seconds of work.
def took(+v: Server, +spent: F32, +dt: F32) -> Server:
  Auth.judged(F32.is_gt(spent, Tick.step()), v, dt)

# ---------- Who is far ----------

def Auth.length(+d: V.Vector) -> F32:
  F32.sqrt(V.dot(d, d))

def Auth.far_if(rigged: Bool, +s: S.Scene, +h: S.Actor, +at: Pl.Place) -> Bool:
  match rigged:
    case True{}:
      F32.is_gt(Auth.length(Pl.delta(at, Sp.position(H.world(s, h)))), near())
    case False{}:
      False{}

def Auth.mine_at(take: Bool, +s: S.Scene, +h: S.Actor, +at: Pl.Place) -> Pl.Place:
  match take:
    case True{}:
      Sp.position(H.world(s, h))
    case False{}:
      at

# `seen`: mine came before this actor, at `at`. Actors before the first character are not characters;
# the first one is mine.
def Auth.marks(xs: List<&2, S.Actor>, +s: S.Scene, +at: Pl.Place, +seen: Bool) -> List<&2, Bool>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      +r = S.is_rigged(h)
      Auth.far_if((r && seen), s, h, at) <> Auth.marks(t, s, Auth.mine_at((r && Bool.not(seen)), s, h, at), (seen || r))

# For each actor of the scene: is it a character far from mine?
def fars(+s: S.Scene) -> List<&2, Bool>:
  Auth.marks(S.actors(s), s, Pl.origin(), False{})

def Auth.flags(ws: List<&2, Was>) -> List<&2, Bool>:
  match ws:
    case Nil{}:
      Nil{}
    case Con{Was{_, _, f}, t}:
      f <> Auth.flags(t)

def Auth.nots(bs: List<&2, Bool>) -> List<&2, Bool>:
  match bs:
    case Nil{}:
      Nil{}
    case Con{b, t}:
      Bool.not(b) <> Auth.nots(t)

# ---------- A tick ----------

# The far ones' walk starts in this tick: per() becomes what the machine asked for.
def Auth.starts(+v: Server) -> Bool:
  Server{_, _, n, _, _} = v
  U32.is_eq(n, 0)

def Auth.per_now(starts: Bool, +v: Server) -> U32:
  match starts:
    case True{}:
      want(v)
    case False{}:
      per(v)

def Auth.far_now(starts: Bool, +s: S.Scene, +v: Server) -> List<&2, Bool>:
  match starts:
    case True{}:
      fars(s)
    case False{}:
      Server{_, _, _, _, past} = v
      Auth.flags(past)

def Auth.far_walk(go: Bool, +s: S.Scene, +i: Loco.Input, +p: U32, fs: List<&2, Bool>) -> S.Scene:
  match go:
    case True{}:
      Loco.drive_some(s, i, (U32.to_f32(p) * Tick.step() : F32), fs)
    case False{}:
      s

# Eased off: mine and the near ones walk, then, at the start of a walk, the far ones.
def Auth.eased(+s: S.Scene, +i: Loco.Input, +p: U32, +starts: Bool, +fs: List<&2, Bool>) -> S.Scene:
  Auth.far_walk(starts, Loco.drive_some(s, i, Tick.step(), Auth.nots(fs)), i, p, fs)

def Auth.drive_by(all: Bool, +s: S.Scene, +i: Loco.Input, +v: Server, +starts: Bool, +p: U32) -> S.Scene:
  match all:
    case True{}:
      Loco.drive(s, i, Tick.step())
    case False{}:
      Auth.eased(s, i, p, starts, Auth.far_now(starts, s, v))

# With per() 1 this is the walking of every character in every tick, the same as before.
def drive(+s: S.Scene, +i: Loco.Input, +v: Server) -> S.Scene:
  +starts = Auth.starts(v)
  +p = Auth.per_now(starts, v)
  Auth.drive_by(U32.is_eq(p, 1), s, i, v, starts, p)

def Auth.poses(fs: List<&2, Bool>, xs: List<&2, S.Actor>, +s: S.Scene) -> List<&2, Was>:
  match fs:
    case Nil{}:
      Nil{}
    case Con{f, ft}:
      match xs:
        case Nil{}:
          Nil{}
        case +h <> t:
          Was{S.id(h), H.world(s, h), f} <> Auth.poses(ft, t, s)

def Auth.kept(eased: Bool, +s: S.Scene) -> List<&2, Was>:
  match eased:
    case True{}:
      Auth.poses(fars(s), S.actors(s), s)
    case False{}:
      Nil{}

def Auth.ticked_by(starts: Bool, +v: Server, +s: S.Scene) -> Server:
  match starts:
    case True{}:
      Server{_, +w, _, +q, _} = v
      Server{w, w, (1 % w : U32), q, Auth.kept(U32.is_gt(w, 1), s)}
    case False{}:
      Server{+p, +w, +n, +q, past} = v
      Server{p, w, ((n + 1 : U32) % p : U32), q, past}

# After a tick that began with the scene s.
def ticked(+v: Server, +s: S.Scene) -> Server:
  Auth.ticked_by(Auth.starts(v), v, s)

# The scene was changed by hand: what was kept is forgotten, so nothing glides to the change, as
# Unity's NetworkTransform.Teleport empties its interpolators. The far ones' walk starts again.
def cleared(+v: Server) -> Server:
  Server{+p, +w, _, +q, _} = v
  Server{p, w, 0, q, Nil{}}

# ---------- What is drawn ----------

# How far from where they were to where they are the far ones are drawn: a third, two thirds, then
# all of the way, at the start of their next walk.
def part(+v: Server) -> F32:
  Server{+p, _, +n, _, _} = v
  match n:
    case 0:
      1.0
    case _:
      (U32.to_f32(n) / U32.to_f32(p) : F32)

def Auth.mixed(+s: S.Scene, +t: S.Actor, +was: Sp.Pose, +f: F32) -> S.Actor:
  +now = H.world(s, t)
  +from = Sp.position(was)
  +at = Pl.move(from, V.scale(Pl.delta(from, Sp.position(now)), f))
  H.with_rotation(s, H.with_position(s, t, at), Q.nlerp(Sp.rotation(was), Sp.rotation(now), f))

def Auth.between(go: Bool, +s: S.Scene, +t: S.Actor, +was: Sp.Pose, +f: F32) -> S.Actor:
  match go:
    case True{}:
      Auth.mixed(s, t, was, f)
    case False{}:
      t

def Auth.shown_go(ws: List<&2, Was>, xs: List<&2, S.Actor>, +s: S.Scene, +f: F32) -> List<&2, S.Actor>:
  match ws:
    case Nil{}:
      xs
    case Con{Was{+i, +p, +far}, wt}:
      match xs:
        case Nil{}:
          Nil{}
        case +h <> t:
          Auth.between((far && Id.same(i, S.id(h))), s, h, p, f) <> Auth.shown_go(wt, t, s, f)

def Auth.shown_if(mid: Bool, +s: S.Scene, ws: List<&2, Was>, +f: F32) -> S.Scene:
  match mid:
    case True{}:
      S.with_actors(s, Auth.shown_go(ws, S.actors(s), s, f))
    case False{}:
      s

# With nothing kept (out of Play, and while the machine keeps up) the scene is drawn as it is, with no
# number to compare, so that Play's laws hold as they are written (Engine/Source/Runtime/Play/LAWS.bend).
def Auth.shown_of(ws: List<&2, Was>, +s: S.Scene, +v: Server) -> S.Scene:
  match ws:
    case Nil{}:
      s
    case Con{h, t}:
      +f = part(v)
      Auth.shown_if(F32.is_lt(f, 1.0), s, Con{h, t}, f)

def shown(+s: S.Scene, +v: Server) -> S.Scene:
  Server{_, _, _, _, ws} = v
  Auth.shown_of(ws, s, v)
