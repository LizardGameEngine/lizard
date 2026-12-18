# Scene: everything that exists in the World, as one value. What is in it are actors, as in Unreal
# (AActor): an actor has its own fields and a list of components (Engine/Source/Runtime/Engine/Components/).
#
# The engine's object model is data-oriented, the ECS way (see the study
# "Objetos no mundo"): an actor is only data, its components are data too, and
# what actors do will be pure functions that take the scene and give back
# the next one. Nothing in an actor points at another actor, and nothing is
# changed in place, which is how Bend works and what lets it run independent
# actors in parallel.
#
# An actor has:
# - an id (Engine/Source/Runtime/Engine/Scene/id.bend): which actor it is, given by the scene's book of ids, never the
#   id of another actor, even after it is gone (a script keeps one to refer to it);
# - a name, shown in the editor (the Scene panel);
# - a place (Engine/Source/Runtime/Core/transform.bend): where it is, how it is turned, its size;
# - a look: Shown with a shape (a mesh) and a material, Rigged for a
#   character (a figure: skeleton, skin, animation parameters), or Hidden
#   for an actor that is not drawn;
# - its tags: words a script finds actors by (Unity's tags, Godot's groups);
# - its scripts (Engine/Source/Runtime/Scripting/attach.bend): each attached script with its own fields, as Unity's
#   MonoBehaviours on a GameObject;
# - its inbox: the messages sent to it in the last tick, for its scripts' next update
#   (Engine/Source/Runtime/Scripting/message.bend);
# - its components (Engine/Source/Runtime/Engine/Components/component.bend): the components only some actors have, such as a Collider.
#
# A project writes an actor with actor(name, place, look) and a scene with scene(actors): scene()
# gives every actor its id, in the order of the list. Actors added later take theirs from the book
# (add); an actor removed gives its id back (remove).
#
# This file is engine code: the types every scene uses. A real scene, with
# its actors, is content and lives in a project (Projects/*/scene.bend).
#
# Limits now:
# - The scene is a plain list of actors. That is enough for a few actors;
#   with many, storing each component in its own column (full ECS) is an
#   internal change that leaves this file's meaning the same.
# - The only behaviors are a character's: advance() moves every figure's
#   animation time, and Engine/Source/Runtime/Animation/locomotion.bend's drive() walks them. Other
#   actors never move by themselves.
# - An actor's local transform and root position are resolved through its ancestors by hierarchy.bend.
# - Two actors may share a name. The editor tells them apart by their place in the list, and a
#   saved scene by their name (Engine/Source/Runtime/Engine/Scene/save.bend): the first of two with one name.

import Base
import ../../Renderer/mesh.bend as M
import ../../Renderer/material.bend as Mat
import ../../Core/transform.bend as Tr
import ../../Core/vector.bend as V
import ../../Renderer/shader/node.bend as N
import ../../Animation/figure.bend as Fig
import ../../Animation/skeleton.bend as Sk
import ./id.bend as Id
import ../Components/component.bend as Comp
import ../../Core/place.bend as Pl
import ../../Scripting/attach.bend as At
import ../../Scripting/message.bend as Msg

type Look is Data:
  Hidden{}
  Shown{shape: M.Mesh, material: Mat.Material}
  Rigged{figure: Fig.Figure}

type Spatial is Data:
  Spatial{parent: Id.Id, point: Pl.Place, enabled: Bool}

type Actor is Data:
  Actor{id: Id.Id, name: String, place: Tr.Transform, look: Look, tags: List<&2, String>, scripts: List<&2, At.Attached>, inbox: List<&2, Msg.Mail>, spatial: Spatial, components: List<&2, Comp.Component>}

type Scene is Data:
  Scene{actors: List<&2, Actor>, ids: Id.Ids, order: List<&2, Id.Id>}

def actors(+s: Scene) -> List<&2, Actor>:
  Scene{xs, _, _} = s
  xs

def ids(+s: Scene) -> Id.Ids:
  Scene{_, k, _} = s
  k

# Hierarchy order can change without changing runtime indices or script iteration.
def order(+s: Scene) -> List<&2, Id.Id>:
  Scene{_, _, os} = s
  os

def with_order(+s: Scene, +os: List<&2, Id.Id>) -> Scene:
  Scene{xs, k, _} = s
  Scene{xs, k, os}

# The same scene with other actors (the same book of ids): for a step that changes actors but
# makes none and removes none.
def with_actors(+s: Scene, xs: List<&2, Actor>) -> Scene:
  Scene{_, k, os} = s
  Scene{xs, k, os}

# An actor as a project writes it: no id yet (scene() and add() give it one), no tags, no scripts,
# nothing received, no components.
def actor(+n: String, +p: Tr.Transform, +l: Look) -> Actor:
  Actor{Id.none(), n, p, l, [], [], [], Spatial{Id.none(), Pl.at(Tr.position(p)), True{}}, []}

def id(+t: Actor) -> Id.Id:
  Actor{i, _, _, _, _, _, _, sp, ps} = t
  i

def name(+t: Actor) -> String:
  Actor{_, n, _, _, _, _, _, sp, ps} = t
  n

def place(+t: Actor) -> Tr.Transform:
  Actor{_, _, p, _, _, _, _, sp, ps} = t
  p

def look(+t: Actor) -> Look:
  Actor{_, _, _, l, _, _, _, sp, ps} = t
  l

def tags(+t: Actor) -> List<&2, String>:
  Actor{_, _, _, _, g, _, _, sp, ps} = t
  g

def with_id(+t: Actor, +i: Id.Id) -> Actor:
  Actor{_, n, p, l, g, a, b, sp, ps} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

def with_name(+t: Actor, +n: String) -> Actor:
  Actor{i, _, p, l, g, a, b, sp, ps} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

def spatial(+t: Actor) -> Spatial:
  Actor{_, _, _, _, _, _, _, sp, ps} = t
  sp

def S.parent(sp: Spatial) -> Id.Id:
  Spatial{i, _, _} = sp
  i

def parent(+t: Actor) -> Id.Id:
  S.parent(spatial(t))

def S.point(sp: Spatial) -> Pl.Place:
  Spatial{_, p, _} = sp
  p

def root_position(+t: Actor) -> Pl.Place:
  S.point(spatial(t))

def S.enabled(sp: Spatial) -> Bool:
  Spatial{_, _, e} = sp
  e

def enabled(+t: Actor) -> Bool:
  S.enabled(spatial(t))

def with_spatial(+t: Actor, +p: Tr.Transform, +sp: Spatial) -> Actor:
  Actor{i, n, _, l, g, a, b, _, ps} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

def with_enabled(+t: Actor, +e: Bool) -> Actor:
  with_spatial(t, place(t), Spatial{parent(t), root_position(t), e})

def with_root_position(+t: Actor, +p: Pl.Place) -> Actor:
  with_spatial(t, Tr.with_position(place(t), Pl.delta(Pl.origin(), p)), Spatial{Id.none(), p, enabled(t)})

def with_place(+t: Actor, +p: Tr.Transform) -> Actor:
  +offset = V.sub(Tr.position(p), Tr.position(place(t)))
  with_spatial(t, p, Spatial{parent(t), Pl.move(root_position(t), offset), enabled(t)})

def with_look(+t: Actor, +l: Look) -> Actor:
  Actor{i, n, p, _, g, a, b, sp, ps} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

def with_tags(+t: Actor, +g: List<&2, String>) -> Actor:
  Actor{i, n, p, l, _, a, b, sp, ps} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

# The scripts attached to the actor (Engine/Source/Runtime/Scripting/attach.bend), each with its own fields.
def scripts(+t: Actor) -> List<&2, At.Attached>:
  Actor{_, _, _, _, _, a, _, sp, ps} = t
  a

def with_scripts(+t: Actor, +a: List<&2, At.Attached>) -> Actor:
  Actor{i, n, p, l, g, _, b, sp, ps} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

# The messages the actor received for its scripts' next update (Engine/Source/Runtime/Scripting/message.bend).
def inbox(+t: Actor) -> List<&2, Msg.Mail>:
  Actor{_, _, _, _, _, _, b, sp, ps} = t
  b

def with_inbox(+t: Actor, +b: List<&2, Msg.Mail>) -> Actor:
  Actor{i, n, p, l, g, a, _, sp, ps} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

def S.has_tag_in(gs: List<&2, String>, +tag: String) -> Bool:
  match gs:
    case Nil{}:
      False{}
    case Con{+h, t}:
      (String.eq(h, tag) || S.has_tag_in(t, tag))

def has_tag(+t: Actor, +tag: String) -> Bool:
  S.has_tag_in(tags(t), tag)

# The components the actor has and others do not (Engine/Source/Runtime/Engine/Components/component.bend).
def components(+t: Actor) -> List<&2, Comp.Component>:
  Actor{_, _, _, _, _, _, _, _, ps} = t
  ps

def with_components(+t: Actor, +ps: List<&2, Comp.Component>) -> Actor:
  Actor{i, n, p, l, g, a, b, sp, _} = t
  Actor{i, n, p, l, g, a, b, sp, ps}

# ---------- Ids ----------

# Every actor of the list with an id: index n, n+1, ... (generation 0).
def S.numbered(xs: List<&2, Actor>, +n: U32) -> List<&2, Actor>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      with_id(h, Id.Id{n, 0}) <> S.numbered(t, (n + 1 : U32))

def S.order_of(xs: List<&2, Actor>) -> List<&2, Id.Id>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      id(h) <> S.order_of(t)

# A scene as a project writes it: its actors, each given an id in the order of the list.
def scene(+xs: List<&2, Actor>) -> Scene:
  +n = List.length(&2, Actor, xs)
  +numbered = S.numbered(xs, 0)
  Scene{numbered, Id.first(n), S.order_of(numbered)}

# The id the next actor added will have.
def next_id(+s: Scene) -> Id.Id:
  Id.next(ids(s))

# An actor added at the end, with a new id from the book.
def add(+s: Scene, +t: Actor) -> Scene:
  Scene{xs, k, os} = s
  +i = Id.next(k)
  Scene{List.append(&2, Actor, xs, [with_id(t, i)]), Id.given(k), List.append(&2, Id.Id, os, [i])}

def S.keep_unless(gone: Bool, +h: Actor, rest: List<&2, Actor>) -> List<&2, Actor>:
  match gone:
    case True{}:
      rest
    case False{}:
      h <> rest

def S.without_id(xs: List<&2, Actor>, +i: Id.Id) -> List<&2, Actor>:
  match xs:
    case Nil{}:
      []
    case Con{+h, t}:
      S.keep_unless(Id.same(id(h), i), h, S.without_id(t, i))

# The actor with id i removed; its id is given back to the book (a new generation).
def S.remove_one(+s: Scene, +i: Id.Id) -> Scene:
  Scene{xs, k, os} = s
  Scene{S.without_id(xs, i), Id.taken(k, i), Id.without(os, i)}

def S.pick_found(c: Bool, +a: Maybe<&2, Actor>, +b: Maybe<&2, Actor>) -> Maybe<&2, Actor>:
  match c:
    case True{}:
      a
    case False{}:
      b

def S.find_in(xs: List<&2, Actor>, +i: Id.Id) -> Maybe<&2, Actor>:
  match xs:
    case Nil{}:
      None{}
    case Con{+h, t}:
      S.pick_found(Id.same(id(h), i), Some{h}, S.find_in(t, i))

# The actor with id i, or None when there is none (it was removed, or the id is not this scene's).
def S.find_live(live: Bool, +s: Scene, +i: Id.Id) -> Maybe<&2, Actor>:
  match live:
    case False{}:
      None{}
    case True{}:
      S.find_in(actors(s), i)

def find(+s: Scene, +i: Id.Id) -> Maybe<&2, Actor>:
  S.find_live(Bool.not(Id.is_none(i)), s, i)

def S.ancestor_of(+s: Scene, +ancestor: Id.Id, fuel: Nat, from: Maybe<&2, Actor>) -> Bool:
  match fuel:
    case 0n:
      False{}
    case 1n+p:
      match from:
        case None{}:
          False{}
        case Some{+t}:
          (Id.same(id(t), ancestor) || S.ancestor_of(s, ancestor, p, find(s, parent(t))))

def includes_ancestor(+s: Scene, +ancestor: Id.Id, +from: Id.Id) -> Bool:
  S.ancestor_of(s, ancestor, List.length(&2, Actor, actors(s)), find(s, from))

def S.remove_if(gone: Bool, +s: Scene, +i: Id.Id) -> Scene:
  match gone:
    case True{}:
      S.remove_one(s, i)
    case False{}:
      s

def S.remove_descendants(xs: List<&2, Actor>, +source: Scene, +result: Scene, +i: Id.Id) -> Scene:
  match xs:
    case Nil{}:
      result
    case Con{+h, t}:
      S.remove_descendants(t, source, S.remove_if(includes_ancestor(source, i, id(h)), result, id(h)), i)

def remove(+s: Scene, +i: Id.Id) -> Scene:
  S.remove_descendants(actors(s), s, s, i)

def S.pick_u(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def S.index_in(xs: List<&2, Actor>, +i: Id.Id, +n: U32) -> U32:
  match xs:
    case Nil{}:
      n
    case Con{+h, t}:
      S.pick_u(Id.same(id(h), i), n, S.index_in(t, i, (n + 1 : U32)))

# Where the actor with id i is in the list (count(s) when it is not there).
def index_of(+s: Scene, +i: Id.Id) -> U32:
  S.index_in(actors(s), i, 0)

def S.look_shown(l: Look) -> Bool:
  match l:
    case Shown{_, _}:
      True{}
    case Hidden{}:
      False{}
    case Rigged{_}:
      False{}

# Is the actor drawn? (main.js asks before it reads the shape and material.)
def is_shown(+t: Actor) -> Bool:
  S.look_shown(look(t))

def S.look_rigged(l: Look) -> Bool:
  match l:
    case Rigged{_}:
      True{}
    case _:
      False{}

# Is the actor a character? (main.js draws those every frame.)
def is_rigged(+t: Actor) -> Bool:
  S.look_rigged(look(t))

def shape(l: Look) -> M.Mesh:
  match l:
    case Shown{s, _}:
      s
    case _:
      M.Mesh{Nil{}, Nil{}}

def material(l: Look) -> Mat.Material:
  match l:
    case Shown{_, m}:
      m
    case _:
      Mat.Material{N.Rgb{0.0, 0.0, 0.0}, Nil{}}

# A character's figure (an actor that is not one gets an empty figure).
def figure(l: Look) -> Fig.Figure:
  match l:
    case Rigged{f}:
      f
    case _:
      Fig.empty()

# Actor i of a list (the first is 0). Past the end: a hidden actor with no
# name, so a wrong index never breaks the editor.
def at_go(xs: List<&2, Actor>, +i: U32) -> Actor:
  match xs:
    case Nil{}:
      actor("", Tr.identity(), Hidden{})
    case h <> t:
      match i:
        case 0:
          h
        case _:
          at_go(t, (i - 1 : U32))

def at(+s: Scene, +i: U32) -> Actor:
  +xs = actors(s)
  at_go(xs, i)

# The same list with actor i replaced. Past the end, nothing changes.
def put_go(xs: List<&2, Actor>, +i: U32, +x: Actor) -> List<&2, Actor>:
  match xs:
    case Nil{}:
      Nil{}
    case h <> t:
      match i:
        case 0:
          x <> t
        case _:
          h <> put_go(t, (i - 1 : U32), x)

def put(+s: Scene, +i: U32, +x: Actor) -> Scene:
  +xs = actors(s)
  with_actors(s, put_go(xs, i, x))

def S.material_look(l: Look, m: Mat.Material) -> Look:
  match l:
    case Shown{shape, _}:
      Shown{shape, m}
    case other:
      other

def replace_material(+t: Actor, m: Mat.Material) -> Actor:
  +l = look(t)
  with_look(t, S.material_look(l, m))

# Replacing the material uses the object's single material slot.
def with_material(+s: Scene, +i: U32, m: Mat.Material) -> Scene:
  put(s, i, replace_material(at(s, i), m))

def count(+s: Scene) -> Nat:
  +xs = actors(s)
  List.length(&2, Actor, xs)

# Every drawn actor's material has a value for each of its parameters.
def complete_look(l: Look) -> Bool:
  match l:
    case Shown{_, m}:
      Mat.complete(m)
    case _:
      True{}

def all_complete(xs: List<&2, Actor>) -> Bool:
  match xs:
    case Nil{}:
      True{}
    case h <> t:
      (complete_look(look(h)) && all_complete(t))

def complete(+s: Scene) -> Bool:
  +xs = actors(s)
  all_complete(xs)

# Time
# ====

def advance_look(l: Look, +dt: F32, +reduce: Bool) -> Look:
  match l:
    case Rigged{f}:
      Rigged{Fig.advance(f, dt, reduce)}
    case _:
      l

def advance_go(xs: List<&2, Actor>, +dt: F32, +reduce: Bool) -> List<&2, Actor>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      with_look(h, advance_look(look(h), dt, reduce)) <> advance_go(t, dt, reduce)

# The scene dt seconds later: every character's animation moves on (unless
# reduce_motion is on). Nothing else in a scene moves by itself yet.
def advance(+s: Scene, +dt: F32, +reduce: Bool) -> Scene:
  +xs = actors(s)
  with_actors(s, advance_go(xs, dt, reduce))

# Playing on request (Engine/Source/Runtime/Animation/figure.bend's play): every character whose
# Play was pressed moves on, also with reduce_motion on.
def play_look(l: Look, +dt: F32, +reduce: Bool) -> Look:
  match l:
    case Rigged{f}:
      Rigged{Fig.play(f, dt, reduce)}
    case _:
      l

def play_go(xs: List<&2, Actor>, +dt: F32, +reduce: Bool) -> List<&2, Actor>:
  match xs:
    case Nil{}:
      Nil{}
    case +h <> t:
      with_look(h, play_look(look(h), dt, reduce)) <> play_go(t, dt, reduce)

def play(+s: Scene, +dt: F32, +reduce: Bool) -> Scene:
  +xs = actors(s)
  with_actors(s, play_go(xs, dt, reduce))

def on_look(l: Look) -> Bool:
  match l:
    case Rigged{f}:
      Fig.is_on(f)
    case _:
      False{}

def any_on(xs: List<&2, Actor>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (on_look(look(h)) || any_on(t))

# Is any character playing because someone pressed Play?
def playing(+s: Scene) -> Bool:
  +xs = actors(s)
  any_on(xs)

def S.figure_look(l: Look, f: Fig.Figure) -> Look:
  match l:
    case Rigged{_}:
      Rigged{f}
    case Shown{m, mat}:
      Shown{m, mat}
    case Hidden{}:
      Hidden{}

# The actor with another figure; an actor that is not a character stays.
def with_figure(+t: Actor, f: Fig.Figure) -> Actor:
  +l = look(t)
  with_look(t, S.figure_look(l, f))

# Is anything in the scene animated? (main.js runs the clock only then.)
def any_rigged(xs: List<&2, Actor>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case h <> t:
      (is_rigged(h) || any_rigged(t))

def animated(+s: Scene) -> Bool:
  +xs = actors(s)
  any_rigged(xs)
