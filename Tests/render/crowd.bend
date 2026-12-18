# The characters of a frame (Engine/Source/Runtime/Renderer/frame/crowd.bend): which take a pose, and what the numbers they
# leave in the frame's block show, against the pose of the moment itself.
#
# Limits now:
# - 40 mannequins in five rows that walk in place, on flat ground and on a hill; not one that turns,
#   starts or stops, and no quick clip.
# - What the GPU does with the numbers (it mixes the two matrices of a bone) is done again here: the
#   shader itself is seen by Engine/Source/Programs/shot.ts.

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Components/component.bend as Comp
import ../../Engine/Source/Runtime/Core/place.bend as Pl
import ../../Engine/Source/Runtime/Engine/Scene/camera.bend as Cam
import ../../Engine/Source/Runtime/Engine/Scene/hierarchy.bend as H
import ../../Engine/Source/Runtime/Animation/skeleton.bend as Sk
import ../../Engine/Source/Runtime/Animation/pose.bend as P
import ../../Engine/Source/Runtime/Animation/feet.bend as Feet
import ../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../../Engine/Source/Runtime/Animation/lod.bend as Lod
import ../../Engine/Source/Runtime/Renderer/render.bend as R
import ../../Engine/Source/Runtime/Renderer/assets.bend as As
import ../../Engine/Source/Runtime/Renderer/gpu/gpu.bend as G
import ../../Engine/Source/Runtime/Renderer/frame/sync.bend as Sy
import ../../Engine/Source/Runtime/Renderer/frame/crowd.bend as Crowd
import ../../Engine/Source/Runtime/Landscape/ground.bend as Gr
import ../../Engine/Source/Runtime/Landscape/height.bend as Hi
import ../../Engine/Source/Runtime/Engine/Components/landscape.bend as Ls
import ../../Engine/Content/Mannequin/scene.bend as Man

type Check is Data:
  Check{name: String, ok: Bool}

# ---------- The scene ----------

# On the hill of Tests/anim/lean.bend that rises 9 degrees, or on the World's flat ground.
def middle(+hill: Bool) -> V.Vector:
  Bool.pick(V.Vector, hill, V.Vector{48.0, 0.0, (0.0 - 18.0 : F32)}, V.Vector{0.0, 0.0, 0.0})

def land() -> Ls.Landscape:
  Ls.Landscape{256.0, 20.0, 96.0, False{}}

def ground(+hill: Bool) -> Hi.Ground:
  Bool.pick(Hi.Ground, hill, Hi.Ground.Hills{Hi.area(Pl.origin(), land())}, Hi.Ground.Flat{})

def person(+f: Fig.Figure, +i: U32, +hill: Bool) -> S.Actor:
  +c = middle(hill)
  +x = (V.x(c) + (U32.to_f32((i % 8 : U32)) - 3.5) * 1.2 : F32)
  +z = (V.z(c) - U32.to_f32((i / 8 : U32)) * 1.5 : F32)
  S.actor("M", Tr.at(V.Vector{x, Hi.at(ground(hill), Pl.at(V.Vector{x, 0.0, z})), z}), S.Rigged{Fig.set_param(f, "time", (U32.to_f32(i) * 0.13 : F32))})

def people(n: Nat, +f: Fig.Figure, +i: U32, +hill: Bool) -> List<&2, S.Actor>:
  match n:
    case 0n:
      Nil{}
    case 1n++m:
      person(f, i, hill) <> people(m, f, (i + 1 : U32), hill)

def hills(+hill: Bool) -> List<&2, S.Actor>:
  Bool.pick(List<&2, S.Actor>, hill, [S.with_components(S.actor("T", Tr.identity(), S.Hidden{}), [Comp.Component.Landscape{land()}])], Nil{})

def scene(+n: U32, +speed: F32, +hill: Bool) -> S.Scene:
  S.scene(List.append(&2, S.Actor, people(U32.to_nat(n), Fig.set_param(Man.figure(), "speed", speed), 0, hill), hills(hill)))

def skin() -> As.Skin:
  As.skin(Man.skin(), "skin.bin", 171, 48, 0, 12, 24, 32, 40, 195552, 15924, [As.part(0, 11724, "body.png"), As.part(11724, 4200, "")])

def started(r: R.State & List<&2, G.Cmd>) -> R.State:
  (st, _) = r
  st

def state(+s: S.Scene) -> R.State:
  started(R.start(As.assets([skin()], Nil{}, Nil{}), s))

def view(+hill: Bool, +far: F32) -> Cam.Cam:
  +c = middle(hill)
  Cam.Cam{V.Vector{V.x(c), (Hi.at(ground(hill), Pl.at(c)) + 0.8 : F32), V.z(c)}, 0.7853982, 0.4636476, far}

def ready(+st: R.State, +s: S.Scene, +cam: Cam.Cam) -> R.State:
  R.ready(st, s, cam, 1440.0, 900.0)

# ---------- Who does what ----------

def stand(a: Crowd.Act) -> U32:
  match a:
    case Crowd.Act.Stand{_, _, _}:
      1
    case _:
      0

def take(a: Crowd.Act) -> U32:
  match a:
    case Crowd.Act.Take{_, _, _, _, _}:
      1
    case _:
      0

def hold(a: Crowd.Act) -> U32:
  match a:
    case Crowd.Act.Hold{_, _, _}:
      1
    case _:
      0

def count(~f: Crowd.Act -> U32, xs: List<&2, Crowd.Act>) -> U32:
  match xs:
    case Nil{}:
      0
    case h <> t:
      (f(h) + count(~f, t) : U32)

def acts(+st: R.State) -> List<&2, Crowd.Act>:
  Crowd.acts(R.crowd(st))

# After n more frames, `dt` seconds apart.
def later(n: Nat, +st: R.State, +s: S.Scene, +cam: Cam.Cam, +dt: F32) -> R.State:
  match n:
    case 0n:
      st
    case 1n++m:
      +next = S.advance(s, dt, False{})
      later(m, ready(st, next, cam), next, cam, dt)

# The most poses ahead taken in one of n frames, or all of them together.
def taken(n: Nat, +st: R.State, +s: S.Scene, +cam: Cam.Cam, +dt: F32, +most: U32, +all: U32, +sum: Bool) -> U32:
  match n:
    case 0n:
      Bool.pick(U32, sum, all, most)
    case 1n++m:
      +next = S.advance(s, dt, False{})
      +now = ready(st, next, cam)
      +k = count(~take, acts(now))
      taken(m, now, next, cam, dt, U32.max(most, k), (all + k : U32), sum)

def after(n: Nat, +many: U32, +far: F32) -> R.State:
  +s = scene(many, 1.3, False{})
  +cam = view(False{}, far)
  later(n, ready(state(s), s, cam), s, cam, 0.0166667)

def moved(n: Nat, +s: S.Scene) -> S.Scene:
  match n:
    case 0n:
      s
    case 1n++m:
      moved(m, S.advance(s, 0.0166667, False{}))

def faster_look(l: S.Look, +by: F32) -> S.Look:
  match l:
    case S.Rigged{+f}:
      S.Rigged{Fig.set_param(f, "speed", (Fig.param(f, "speed") + by : F32))}
    case other:
      other

def faster(xs: List<&2, S.Actor>, +by: F32) -> List<&2, S.Actor>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      S.with_look(h, faster_look(S.look(h), by)) <> faster(t, by)

# The same scene drawn again: no time went by.
def again(+change: F32) -> U32:
  +s = scene(40, 1.3, False{})
  +cam = view(False{}, 14.0)
  +st = later(30n, ready(state(s), s, cam), s, cam, 0.0166667)
  +now = moved(30n, s)
  count(~take, acts(ready(st, S.with_actors(now, faster(S.actors(now), change)), cam)))

# ---------- What is shown ----------

def point(+m: List<&2, F32>, +p: V.Vector) -> V.Vector:
  match m:
    case a0 <> a1 <> a2 <> _ <> b0 <> b1 <> b2 <> _ <> c0 <> c1 <> c2 <> _ <> d0 <> d1 <> d2 <> _:
      V.Vector{(a0 * V.x(p) + b0 * V.y(p) + c0 * V.z(p) + d0 : F32), (a1 * V.x(p) + b1 * V.y(p) + c1 * V.z(p) + d1 : F32), (a2 * V.x(p) + b2 * V.y(p) + c2 * V.z(p) + d2 : F32)}
    case _:
      p

# The numbers of the block from `at` on, n of them: the last first, so they end in order.
def got(r: Array<F32> & F32, +done: List<&2, F32>) -> Array<F32> & List<&2, F32>:
  (buf, x) = r
  (buf, x <> done)

def next(r: Array<F32> & List<&2, F32>, +at: U32) -> Array<F32> & List<&2, F32>:
  (buf, done) = r
  got(Array.get(F32, buf, at), done)

def gather(n: Nat, +at: U32, r: Array<F32> & List<&2, F32>) -> Array<F32> & List<&2, F32>:
  match n:
    case 0n:
      r
    case 1n++m:
      gather(m, at, next(r, (at + U32.from_nat(m) : U32)))

def nth(xs: List<&2, F32>, +k: U32) -> F32:
  match xs:
    case Nil{}:
      0.0
    case h <> t:
      match k:
        case 0:
          h
        case _:
          nth(t, (k - 1 : U32))

# A bone of the picture: where its two matrices put it, mixed, and then where the character stands.
type Bone is Data:
  Bone{palette: U32, at: U32, rest: V.Vector, exact: V.Vector}

def off(r: Array<F32> & List<&2, F32>, +own: List<&2, F32>, +a: V.Vector, +b: Bone) -> Array<F32> & F32:
  (buf, +m) = r
  Bone{_, _, p, e} = b
  (buf, V.dist(point(own, V.add(point(m, p), V.scale(V.sub(a, point(m, p)), nth(own, (Sy.pose_at() + 2 : U32))))), e))

def older(r: Array<F32> & List<&2, F32>, +own: List<&2, F32>, +b: Bone) -> Array<F32> & F32:
  (buf, m) = r
  Bone{+palette, +at, +p, _} = b
  off(gather(16n, (palette + (F32.to_u32(nth(own, (Sy.pose_at() + 1 : U32))) + at) * 16 : U32), (buf, Nil{})), own, point(m, p), b)

def newer(r: Array<F32> & List<&2, F32>, +b: Bone) -> Array<F32> & F32:
  (buf, +own) = r
  Bone{+palette, +at, _, _} = b
  older(gather(16n, (palette + (F32.to_u32(nth(own, Sy.pose_at())) + at) * 16 : U32), (buf, Nil{})), own, b)

def worse(r: Array<F32> & F32, +most: F32) -> Array<F32> & F32:
  (buf, x) = r
  (buf, F32.max(most, x))

def m4_of(m: Maybe<&2, V.Matrix>) -> V.Matrix:
  match m:
    case Some{x}:
      x
    case None{}:
      P.ident4()

def rig_at(rs: List<&2, Sy.Rig>, +k: U32, +or: Sy.Rig) -> Sy.Rig:
  match rs:
    case Nil{}:
      or
    case +h <> t:
      match k:
        case 0:
          h
        case _:
          rig_at(t, (k - 1 : U32), or)

def one(r: Array<F32> & F32, +own: U32, +b: Bone) -> Array<F32> & F32:
  (buf, +most) = r
  worse(newer(gather(21n, own, (buf, Nil{})), b), most)

# Every bone of the skin, from the heads of the rest pose and of the pose of the moment.
def bones(rest: List<&2, V.Matrix>, now: List<&2, V.Matrix>, +palette: U32, +own: U32, +at: U32, r: Array<F32> & F32) -> Array<F32> & F32:
  match rest:
    case Nil{}:
      r
    case h <> t:
      match now:
        case Nil{}:
          r
        case e <> et:
          bones(t, et, palette, own, (at + 1 : U32), one(r, own, Bone{palette, at, P.head(h), P.head(e)}))

def rest_of() -> List<&2, V.Matrix>:
  +s = Fig.skeleton(Man.figure())
  P.model(s, P.rest(s))

def person_off(rs: List<&2, Sy.Rig>, +s: S.Scene, +who: U32, +origin: Pl.Place, r: Array<F32> & F32) -> Array<F32> & F32:
  match rs:
    case Nil{}:
      r
    case +h <> t:
      +x = rig_at(h <> t, who, h)
      +actor = S.at(s, Sy.rig_actor(x))
      +f = S.figure(S.look(actor))
      bones(rest_of(), P.world_matrix(Fig.skeleton(f), Fig.pose_on(f, Feet.floor(Gr.of(s), H.world(s, actor))), m4_of(H.drawn(s, actor, origin))), Sy.rig_palette(x), Sy.rig_own(x), 0, r)

def joined(r: Array<F32> & F32, vis: Array<U32>) -> (Array<F32> & Array<U32>) & F32:
  (buf, x) = r
  ((buf, vis), x)

def looked(r: Array<F32> & Array<U32>, +st: R.State, +s: S.Scene, +cam: Cam.Cam, +who: U32, +most: F32) -> (Array<F32> & Array<U32>) & F32:
  (buf, vis) = r
  joined(person_off(Sy.rigs(R.plan(st)), s, who, Cam.render_origin(cam), (buf, most)), vis)

def frame(r: (Array<F32> & Array<U32>) & F32, +st: R.State, +s: S.Scene, +cam: Cam.Cam, +who: U32) -> (Array<F32> & Array<U32>) & F32:
  (bufs, +most) = r
  (buf, vis) = bufs
  looked(R.frame(st, s, cam, 1440.0, 900.0, buf, vis), st, s, cam, who, most)

# The most any bone of character `who` is shown away from where it is, in n frames. Seen from this camera
# the nearest is 7 and the farthest 32.
def worst(n: Nat, +st: R.State, +s: S.Scene, +cam: Cam.Cam, +who: U32, r: (Array<F32> & Array<U32>) & F32) -> F32:
  match n:
    case 0n:
      (_, x) = r
      x
    case 1n++m:
      +now = ready(st, s, cam)
      worst(m, now, S.advance(s, 0.0166667, False{}), cam, who, frame(r, now, s, cam, who))

def shown_off(+hill: Bool, +far: F32, +who: U32) -> F32:
  +s = scene(40, 1.3, hill)
  worst(90n, state(s), s, view(hill, far), who, ((Array.new(F32, 19n, 0.0), Array.new(U32, 12n, 0)), 0.0))

def checks() -> List<&2, Check>:
  +block = R.block_size(state(scene(40, 1.3, True{})))
  +near = after(60n, 40, 6.0)
  +few = after(30n, Lod.full(), 40.0)
  +s = scene(40, 1.3, False{})
  +cam = view(False{}, 40.0)
  +farther = view(False{}, 70.0)
  +gone : Cam.Cam = Cam.Cam{V.Vector{(0.0 - 400.0 : F32), 0.0, (0.0 - 400.0 : F32)}, 0.7853982, 0.4636476, 14.0}
  [Check{"as many characters as there is room for: each has the pose of the moment, however far", U32.is_eq(count(~stand, acts(few)), Lod.full())},
   Check{"more than that, near: the biggest have it, and each of the others holds or takes one", (U32.is_eq(count(~stand, acts(near)), Lod.full()) && U32.is_eq((count(~take, acts(near)) + count(~hold, acts(near)) : U32), 20))},
   Check{"in a crowd farther than 10 m, none has it", U32.is_eq(count(~stand, acts(after(60n, 40, 14.0))), 0)},
   Check{"the first frame poses them all", U32.is_eq(count(~take, acts(ready(state(s), s, cam))), 40)},
   Check{"then, far away, no frame of 60 a second takes more than a fifth of them", U32.is_le(taken(120n, later(2n, ready(state(s), s, cam), s, cam, 0.0166667), moved(2n, s), cam, 0.0166667, 0, 0, False{}), 8)},
   Check{"and each takes about 10 in a second", U32.is_le(taken(60n, later(2n, ready(state(s), s, cam), s, cam, 0.0166667), moved(2n, s), cam, 0.0166667, 0, 0, True{}), 420)},
   Check{"past 60 m, about 5", U32.is_le(taken(60n, later(2n, ready(state(s), s, farther), s, farther, 0.0166667), moved(2n, s), farther, 0.0166667, 0, 0, True{}), 210)},
   Check{"one out of the picture does nothing", U32.is_eq((count(~take, acts(ready(state(s), s, gone))) + count(~stand, acts(ready(state(s), s, gone))) : U32), 0)},
   Check{"with the time stopped no pose is taken", U32.is_eq(again(0.0), 0)},
   Check{"but one that changes is seen at once", U32.is_eq(again((0.0 - 0.5 : F32)), 40)},
   Check{"the block of these tests holds the scene's numbers", U32.is_le(block, 524288)},
   Check{"one of the biggest, near, is shown as it is", F32.is_lt(shown_off(False{}, 6.0, 7), 0.0001)},
   Check{"20 poses a second: no bone is shown more than 2 cm away", F32.is_lt(shown_off(False{}, 8.0, 32), 0.02)},
   Check{"15: no more than 5 cm", F32.is_lt(shown_off(False{}, 14.0, 32), 0.05)},
   Check{"10: no more than 7 cm", F32.is_lt(shown_off(False{}, 40.0, 32), 0.07)},
   Check{"5: no more than 15 cm", F32.is_lt(shown_off(False{}, 70.0, 32), 0.15)},
   Check{"and no more on a hill, with the feet on the slope", F32.is_lt(shown_off(True{}, 14.0, 32), 0.05)},
   Check{"nor on a hill far away", (F32.is_lt(shown_off(True{}, 40.0, 32), 0.07) && F32.is_lt(shown_off(True{}, 70.0, 32), 0.15))}]
