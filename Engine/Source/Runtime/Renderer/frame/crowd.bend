# The characters of a scene in a frame: which of them take a new pose, and their numbers in the frame
# block. How often each takes one is Engine/Source/Runtime/Animation/lod.bend's.
#
# A character has room for two poses on the GPU (frame/sync.bend's its_bones). In a frame it does one
# of these:
#
#   Hide    it is not in the picture: nothing is worked out
#   Stand   the pose of this moment, where it stands: the biggest characters, as if there were no
#           levels. Its matrices are the World's, so the numbers of the place are those of no move
#   Take    the pose of a moment ahead, in the place of the older one, measured from its own feet
#   Hold    no pose: the GPU mixes the two it has
#
# What it shows between two poses is their mix by its own clock (its figure's time): `from` is the
# moment of the older pose and `to` that of the newer. The newer is worked out ahead, so nothing is
# shown late; and when the moment `to` comes the mix is that pose and nothing else, so the next can
# take the place of the older without a jump. Where it stands is written in every frame.
#
# The clock is the figure's, not the machine's, so what is shown is a function of the scene: with the
# time stopped (reduce motion, a pause) nothing moves, and no pose is worked out unless what it depends
# on changed (its speed, its grip, its place on the ground).
#
#   none()                       no character has a pose: a new scene, or an edited one
#   turned(c, rigs, ...)         the characters after a frame is asked for
#   acts(c)                      what each does, in the order of the plan's rigs
#   put(a, ...)                  its numbers: 32 for each bone (two poses of 16), and what it
#                                takes besides (frame/sync.bend's own)
#
# Limits now:
# - A pose ahead guesses that the character goes on as it is: the same speed, on the ground under it
#   now. One that stops or turns shows it up to one wait late (0.2 s for the farthest).
# - One that goes back to the start of a clip, or shows another, takes the pose of the moment at once.
# - Between two poses a bone goes in a straight line, so a limb that turns gets a little shorter.

import Base
import ./sync.bend as Sy
import ../../Core/vector.bend as V
import ../../Core/quat.bend as Q
import ../../Core/transform.bend as Tr
import ../../Animation/figure.bend as Fig
import ../../Animation/feet.bend as Feet
import ../../Animation/clip.bend as C
import ../../Animation/lod.bend as Lod
import ../../Engine/Scene/scene.bend as S
import ../../Engine/Scene/camera.bend as Cam
import ../../Engine/Scene/hierarchy.bend as H
import ../../Core/place.bend as Pl
import ../../Engine/Scene/spatial.bend as Sp
import ../../Landscape/height.bend as Hi
import ./block.bend as B

type Act is Data:
  Act.Hide{}
  Act.Stand{figure: Fig.Figure, floor: Feet.Floor, m: V.Matrix}
  Act.Take{figure: Fig.Figure, floor: Feet.Floor, m: V.Matrix, slot: U32, mix: F32}
  Act.Hold{m: V.Matrix, slot: U32, mix: F32}

# The two poses a character has: the newer is in `slot` (0 or 1). `now` is its time in the last frame;
# speed, grip and at are what the pose was made with.
type Held is Data:
  Held{slot: U32, from: F32, to: F32, now: F32, level: U32, speed: F32, grip: F32, at: Sp.Pose}

# A character: which of its clips was looked at and whether it is quick, its poses, and what it does.
type Member is Data:
  Member{shown: U32, quick: Bool, held: Maybe<&2, Held>, act: Act}

type Crowd is Data:
  Crowd{members: List<&2, Member>}

def none() -> Crowd:
  Crowd{Nil{}}

def Crowd.acts_go(ms: List<&2, Member>) -> List<&2, Act>:
  match ms:
    case Nil{}:
      Nil{}
    case Con{Member{_, _, _, a}, t}:
      a <> Crowd.acts_go(t)

def acts(c: Crowd) -> List<&2, Act>:
  Crowd{ms} = c
  Crowd.acts_go(ms)

# No clip has this number: a character nothing is known of.
def Crowd.new() -> Member:
  Member{4294967295, False{}, None{}, Act.Hide{}}

# ---------- What is in the picture ----------

# A character as a frame finds it: its figure, where it is, its matrix if it is in the picture, and how
# big it is there.
type Sight is Data:
  Sight{figure: Fig.Figure, at: Sp.Pose, m: Maybe<&2, V.Matrix>, size: F32, was: Member}

def Crowd.sight_if(sees: Bool, +f: Fig.Figure, +at: Sp.Pose, +m: V.Matrix, +far: F32, +was: Member) -> Sight:
  match sees:
    case True{}:
      Sight{f, at, Some{m}, Lod.size((Fig.reach(f, m) / 2.0 : F32), far), was}
    case False{}:
      Sight{f, at, None{}, 0.0, was}

# Out of the picture (the ball that holds it is not seen) it is not posed and not drawn.
def Crowd.sight(m: Maybe<&2, V.Matrix>, +f: Fig.Figure, +at: Sp.Pose, +eye: V.Vector, +sides: List<&2, V.Vector>, +was: Member) -> Sight:
  match m:
    case None{}:
      Sight{f, at, None{}, 0.0, was}
    case Some{+mx}:
      +mid = V.sub(Fig.middle(f, mx), eye)
      Crowd.sight_if(Cam.sees(sides, mid, Fig.reach(f, mx)), f, at, mx, F32.sqrt(V.dot(mid, mid)), was)

def Crowd.known(+m: Member, +f: Fig.Figure) -> Member:
  Member{_, _, _, a} = m
  Member{Fig.shown(f), Lod.quick(Fig.playing(f)), None{}, a}

# Another clip shows: the poses it has are of the one before. Is this one quick?
def Crowd.look(same: Bool, +m: Member, +f: Fig.Figure) -> Member:
  match same:
    case True{}:
      m
    case False{}:
      Crowd.known(m, f)

def Crowd.shown(+m: Member) -> U32:
  Member{n, _, _, _} = m
  n

def Crowd.sight_of(+r: Sy.Rig, +s: S.Scene, +origin: Pl.Place, +eye: V.Vector, +sides: List<&2, V.Vector>, +was: Member) -> Sight:
  +actor = S.at(s, Sy.rig_actor(r))
  +f = S.figure(S.look(actor))
  Crowd.sight(H.drawn(s, actor, origin), f, H.world(s, actor), eye, sides, Crowd.look(U32.is_eq(Crowd.shown(was), Fig.shown(f)), was, f))

def Crowd.sights(rs: List<&2, Sy.Rig>, ms: List<&2, Member>, +s: S.Scene, +origin: Pl.Place, +eye: V.Vector, +sides: List<&2, V.Vector>) -> List<&2, Sight>:
  match rs:
    case Nil{}:
      Nil{}
    case h <> t:
      match ms:
        case Nil{}:
          Crowd.sight_of(h, s, origin, eye, sides, Crowd.new()) <> Crowd.sights(t, Nil{}, s, origin, eye, sides)
        case m <> mt:
          Crowd.sight_of(h, s, origin, eye, sides, m) <> Crowd.sights(t, mt, s, origin, eye, sides)

def Crowd.stands(a: Act) -> Bool:
  match a:
    case Act.Stand{_, _, _}:
      True{}
    case _:
      False{}

def Crowd.stood(+m: Member) -> Bool:
  Member{_, _, _, a} = m
  Crowd.stands(a)

# How big each counts, among those in the picture.
def Crowd.ranked(xs: List<&2, Sight>, best: Lod.Biggest) -> Lod.Biggest:
  match xs:
    case Nil{}:
      best
    case Con{Sight{_, _, None{}, _, _}, t}:
      Crowd.ranked(t, best)
    case Con{Sight{_, _, Some{_}, size, was}, t}:
      Crowd.ranked(t, Lod.rank(best, Lod.weight(size, Crowd.stood(was))))

# ---------- What each does ----------

# How far from the older pose to the newer a moment is.
def mixed(+from: F32, +to: F32, +t: F32) -> F32:
  Bool.pick(F32, F32.is_gt(to, from), F32.clamp(((t - from) / F32.max((to - from : F32), 0.000001) : F32), 0.0, 1.0), 1.0)

def Crowd.time(+f: Fig.Figure) -> F32:
  Fig.param(f, "time")

# The figure at moment `to`, its pose written in `slot`.
def Crowd.take(+i: Sight, +m: V.Matrix, +floor: Feet.Floor, +h: Held) -> Member:
  Sight{+f, _, _, _, was} = i
  Member{n, q, _, _} = was
  Held{+slot, +from, +to, +now, _, _, _, _} = h
  Member{n, q, Some{h}, Act.Take{Fig.set_param(f, "time", to), floor, m, slot, mixed(from, to, now)}}

# The pose of this moment, whatever it has.
def Crowd.fresh(+i: Sight, +m: V.Matrix, +floor: Feet.Floor, +level: U32) -> Member:
  Sight{+f, at, _, _, _} = i
  +t = Crowd.time(f)
  Crowd.take(i, m, floor, Held{0, t, t, t, level, Fig.param(f, "speed"), Fig.param(f, "grip"), at})

# The moment after `to` that gets a pose. After a pose of the moment itself (from is to) it is a part of
# a wait from now, so characters that began together do not go on together. It is never before now: a
# slow machine goes on from where it is.
def Crowd.ahead(+from: F32, +to: F32, +now: F32, +wait: F32, +part: F32) -> F32:
  Bool.pick(F32, F32.is_lt(from, to), F32.max((to + wait : F32), now), (now + wait * part : F32))

def Crowd.next(+i: Sight, +m: V.Matrix, +floor: Feet.Floor, +level: U32, +h: Held, +part: F32) -> Member:
  Sight{+f, at, _, _, _} = i
  Held{slot, from, +to, _, _, _, _, _} = h
  +t = Crowd.time(f)
  Crowd.take(i, m, floor, Held{(1 - slot : U32), to, Crowd.ahead(from, to, t, (Lod.wait(level) * Fig.pace(f) : F32), part), t, level, Fig.param(f, "speed"), Fig.param(f, "grip"), at})

def Crowd.hold(+i: Sight, +m: V.Matrix, +level: U32, +h: Held) -> Member:
  Sight{+f, at, _, _, was} = i
  Member{n, q, _, _} = was
  Held{+slot, +from, +to, _, _, v, g, _} = h
  +t = Crowd.time(f)
  Member{n, q, Some{Held{slot, from, to, t, level, v, g, at}}, Act.Hold{m, slot, mixed(from, to, t)}}

def Crowd.same_place(+a: Sp.Pose, +b: Sp.Pose) -> Bool:
  +d = Pl.delta(Sp.position(a), Sp.position(b))
  (F32.is_lt(V.dot(d, d), 0.00000001) && F32.is_gt(F32.abs(Q.dot(Sp.rotation(a), Sp.rotation(b))), 0.9999999))

# Its time did not move since the last frame: does a pose of it still hold?
def Crowd.unchanged(+i: Sight, +h: Held) -> Bool:
  Sight{+f, at, _, _, _} = i
  Held{_, _, _, _, _, +v, +g, was} = h
  (F32.is_eq(v, Fig.param(f, "speed")) && F32.is_eq(g, Fig.param(f, "grip")) && Crowd.same_place(was, at))

# With its time stopped `h` stays as it is, so many small moves are seen as the large one they make.
def Crowd.still(same: Bool, +i: Sight, +m: V.Matrix, +floor: Feet.Floor, +level: U32, +h: Held) -> Member:
  match same:
    case True{}:
      Sight{_, _, _, _, was} = i
      Member{n, q, _, _} = was
      Held{slot, +from, +to, +t, _, _, _, _} = h
      Member{n, q, Some{h}, Act.Hold{m, slot, mixed(from, to, t)}}
    case False{}:
      Crowd.fresh(i, m, floor, level)

def Crowd.going(back: Bool, past: Bool, +i: Sight, +m: V.Matrix, +floor: Feet.Floor, +level: U32, +h: Held, +part: F32) -> Member:
  match back past:
    case True{} _:
      Crowd.fresh(i, m, floor, level)
    case False{} True{}:
      Crowd.next(i, m, floor, level, h, part)
    case False{} False{}:
      Crowd.hold(i, m, level, h)

def Crowd.moving(stopped: Bool, +i: Sight, +m: V.Matrix, +floor: Feet.Floor, +level: U32, +h: Held, +part: F32, +t: F32) -> Member:
  match stopped:
    case True{}:
      Crowd.still(Crowd.unchanged(i, h), i, m, floor, level, h)
    case False{}:
      Held{_, +from, +to, _, _, _, _, _} = h
      Crowd.going(F32.is_lt(t, from), F32.is_gt(t, to), i, m, floor, level, h, part)

def Crowd.far(h: Maybe<&2, Held>, +i: Sight, +m: V.Matrix, +floor: Feet.Floor, +level: U32, +part: F32, +t: F32) -> Member:
  match h:
    case None{}:
      Crowd.fresh(i, m, floor, level)
    case Some{+x}:
      Held{_, _, _, now, _, _, _, _} = x
      Crowd.moving(F32.is_eq(now, t), i, m, floor, level, x, part, t)

def Crowd.posed(stands: Bool, +i: Sight, +m: V.Matrix, +floor: Feet.Floor, +level: U32, +part: F32) -> Member:
  match stands:
    case True{}:
      Sight{f, _, _, _, was} = i
      Member{n, q, _, _} = was
      Member{n, q, None{}, Act.Stand{f, floor, m}}
    case False{}:
      Sight{+f, _, _, _, was} = i
      Member{_, _, h, _} = was
      Crowd.far(h, i, m, floor, level, part, Crowd.time(f))

def Crowd.level_of(h: Maybe<&2, Held>, +stood: Bool) -> U32:
  match h:
    case None{}:
      Bool.pick(U32, stood, 0, Lod.coarsest())
    case Some{Held{_, _, _, _, l, _, _, _}}:
      l

def Crowd.member(m: Maybe<&2, V.Matrix>, +i: Sight, +r: Sy.Rig, +g: Hi.Ground, +bar: F32, +k: U32) -> Member:
  match m:
    case None{}:
      Sight{_, _, _, _, was} = i
      Member{n, q, _, _} = was
      Member{n, q, None{}, Act.Hide{}}
    case Some{+mx}:
      Sight{_, at, _, +size, +was} = i
      Member{_, +q, h, +a} = was
      +stood = Crowd.stands(a)
      +level = Lod.next_level(Crowd.level_of(h, stood), size, q)
      # Bones shown over the skin are lines made from the pose of the moment: so is the skin then.
      Crowd.posed((F32.is_ge(Lod.weight(size, stood), bar) || U32.is_eq(level, 0) || Sy.rig_shown(r)), i, mx, Feet.floor(g, at), level, Lod.stagger(k))

def Crowd.members(rs: List<&2, Sy.Rig>, xs: List<&2, Sight>, +g: Hi.Ground, +bar: F32, +k: U32) -> List<&2, Member>:
  match rs:
    case Nil{}:
      Nil{}
    case r <> rt:
      match xs:
        case Nil{}:
          Nil{}
        case +i <> xt:
          Sight{_, _, m, _, _} = i
          Crowd.member(m, i, r, g, bar, k) <> Crowd.members(rt, xt, g, bar, (k + 1 : U32))

# The characters in a frame seen from `eye`, which looks inside `sides` (Engine/Source/Runtime/Engine/Scene/camera.bend), both
# from the render origin.
def turned(c: Crowd, +rs: List<&2, Sy.Rig>, +s: S.Scene, +g: Hi.Ground, +origin: Pl.Place, +eye: V.Vector, +sides: List<&2, V.Vector>) -> Crowd:
  Crowd{ms} = c
  +xs = Crowd.sights(rs, ms, s, origin, eye, sides)
  Crowd{Crowd.members(rs, xs, g, Lod.bar(Crowd.ranked(xs, Lod.none())), 0)}

# ---------- The numbers ----------

def Crowd.own(+m: V.Matrix, +slot: U32, +mix: F32, +fresh: U32, +bones: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  +row = U32.to_f32((slot * bones : U32))
  B.put([row, U32.to_f32(((1 - slot : U32) * bones : U32)), mix, row, U32.to_f32(fresh)], (at + Sy.pose_at() : U32),
    B.put_once(V.flat(m), at, buf))

def Crowd.none_new(+at: U32, buf: Array<F32>) -> Array<F32>:
  B.one(0.0, (at + Sy.rows_at() + 1 : U32), buf)

# The numbers of a skin of `bones` bones, its poses from `palette` on and the rest from `at` on.
def put(a: Act, +bones: U32, +palette: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  match a:
    case Act.Hide{}:
      Crowd.none_new(at, buf)
    case Act.Stand{f, on, m}:
      Crowd.own(Tr.to_m4(Tr.identity()), 0, 1.0, bones, bones, at, Fig.put_palette(f, on, m, bones, palette, buf))
    case Act.Take{f, on, m, +slot, mix}:
      Crowd.own(m, slot, mix, bones, bones, at, Fig.put_far(f, on, bones, (palette + slot * bones * 16 : U32), buf))
    case Act.Hold{m, slot, mix}:
      Crowd.own(m, slot, mix, 0, bones, at, buf)

# The lines of its bones (at most n numbers of them), when they are shown.
def put_lines(a: Act, +n: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  match a:
    case Act.Stand{f, on, m}:
      B.put_some(U32.to_nat(n), Fig.lines_on(f, on, m), at, buf)
    case _:
      buf

def drawn(a: Act) -> Bool:
  match a:
    case Act.Hide{}:
      False{}
    case _:
      True{}
