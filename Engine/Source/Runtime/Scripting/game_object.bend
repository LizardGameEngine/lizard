# The game object a script is attached to, as the script sees it in Play: Unity's gameObject and
# transform inside a MonoBehaviour, and Unreal's GetOwner() inside a component. A Bend function has
# no `this`, so the engine hands it to the script, and the script gives it back, changed.
#
# What a script reads from it: its id, name, place and tags; the World as it was at the start of
# the tick (Engine/Source/Runtime/Scripting/world.bend: to read the others, never to change them, as Unity's
# GameObject.Find and FindGameObjectsWithTag); the messages it received (Unity's SendMessage); and
# whether it was clicked (Unity's OnMouseDown).
#
# What a script changes: its place (moved, turned), its tags, the messages it sends (post), and
# the scene: spawn(game_object, actor) adds an actor and destroy(game_object) removes this one,
# both at the end of the frame.
#
# A script of a project is a file of Projects/<name>/scripts/ with:
#
#   type State is Data:                         its fields: each attachment has its own (Unity's
#     State{speed: F32, target: Id.Id}          serialized fields), shown in the Inspector; a field
#                                               is F32, U32, Bool, String, V.Vector or Id.Id
#   def initial() -> State                      the fields of a new attachment
#   def runs() -> Script.Runs                   where it runs in a networked game
#                                               (Engine/Source/Runtime/Scripting/script.bend)
#   def start(+game_object: GameObject.GameObject, +s: State) -> GameObject.GameObject & State
#                                               on the first tick of Play
#   def update(+game_object: GameObject.GameObject, +s: State, +dt: F32) -> GameObject.GameObject & State
#                                               every tick, dt seconds long
#
# start and update give back the game object and the fields, changed. The engine writes the game
# object's place and tags back into the scene's actor, keeps the fields for the next tick, and
# delivers the messages sent (post; a project's Mail.send) on the next tick.
# Engine/Source/Programs/script/check.ts checks this shape.
#
# The scene calls the same thing an actor (Engine/Source/Runtime/Engine/Scene/scene.bend's Actor, Unreal's
# name): a GameObject is one actor of the scene, with what a script may read around it.
#
# Limits now:
# - A script changes its game object's place and tags; its look (its material, its animation) not
#   yet.
# - A script destroys its own game object, not another one.

import Base
import ../Core/vector.bend as V
import ../Core/quat.bend as Q
import ../Core/transform.bend as Tr
import ../Engine/Scene/scene.bend as S
import ../Engine/Scene/id.bend as Id
import ./world.bend as Wd
import ./message.bend as Msg
import ./value.bend as Val
import ./transform_command.bend as Tx

type GameObject is Data:
  GameObject{id: Id.Id, name: String, actor: S.Actor, tags: List<&2, String>, world: Wd.World, got: List<&2, Msg.Mail>, sent: List<&2, Msg.Mail>, clicked: Bool, writes: List<&2, Tx.Command>, spawned: List<&2, S.Actor>, gone: Bool}

# The GameObject of an actor, for one tick: what it received, the World, and whether it was clicked.
def of(+t: S.Actor, +w: Wd.World, +clicked: Bool) -> GameObject:
  GameObject{S.id(t), S.name(t), t, S.tags(t), w, S.inbox(t), [], clicked, [], [], False{}}

# ---------- What a script reads ----------

def id(+game_object: GameObject) -> Id.Id:
  GameObject{i, _, _, _, _, _, _, _, writes, sp, gn} = game_object
  i

def name(+game_object: GameObject) -> String:
  GameObject{_, n, _, _, _, _, _, _, writes, sp, gn} = game_object
  n

def actor(+game_object: GameObject) -> S.Actor:
  GameObject{_, _, p, _, _, _, _, _, writes, sp, gn} = game_object
  p

def place(+game_object: GameObject) -> Tr.Transform:
  S.place(actor(game_object))

def commands(+game_object: GameObject) -> List<&2, Tx.Command>:
  GameObject{_, _, _, _, _, _, _, _, writes, sp, gn} = game_object
  writes

def position(+game_object: GameObject) -> V.Vector:
  Tr.position(place(game_object))

def tags(+game_object: GameObject) -> List<&2, String>:
  GameObject{_, _, _, g, _, _, _, _, writes, sp, gn} = game_object
  g

def world(+game_object: GameObject) -> Wd.World:
  GameObject{_, _, _, _, w, _, _, _, writes, sp, gn} = game_object
  w

# The messages the actor received since the last tick, as the engine keeps them (a project's
# generated Mail.received gives them typed).
def received(+game_object: GameObject) -> List<&2, Msg.Mail>:
  GameObject{_, _, _, _, _, r, _, _, writes, sp, gn} = game_object
  r

# The messages sent in this tick so far.
def sent(+game_object: GameObject) -> List<&2, Msg.Mail>:
  GameObject{_, _, _, _, _, _, s, _, writes, sp, gn} = game_object
  s

# Was the actor clicked (in Play) since the last tick?
def clicked(+game_object: GameObject) -> Bool:
  GameObject{_, _, _, _, _, _, _, c, writes, sp, gn} = game_object
  c

# What it asked to add to the scene, and whether it asked to leave it: the scheduler reads both
# (Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend).
def spawned(+game_object: GameObject) -> List<&2, S.Actor>:
  GameObject{_, _, _, _, _, _, _, _, _, sp, _} = game_object
  sp

def destroyed(+game_object: GameObject) -> Bool:
  GameObject{_, _, _, _, _, _, _, _, _, _, gn} = game_object
  gn

# No actor: a reference that names nothing (the World finds nothing for it).
def nobody() -> Id.Id:
  Id.none()

# ---------- What a script changes ----------

def with_actor(+game_object: GameObject, +p: S.Actor) -> GameObject:
  GameObject{i, n, _, g, w, r, s, c, writes, sp, gn} = game_object
  GameObject{i, n, p, g, w, r, s, c, writes, sp, gn}

def with_place(+game_object: GameObject, +p: Tr.Transform) -> GameObject:
  with_actor(game_object, S.with_place(actor(game_object), p))

def enqueue(+game_object: GameObject, +c: Tx.Command) -> GameObject:
  GameObject{i, n, p, g, w, r, s, ckd, writes, sp, gn} = game_object
  GameObject{i, n, p, g, w, r, s, ckd, List.append(&2, Tx.Command, writes, [c]), sp, gn}

# Moved by `by` meters (the World's units), in the World's axes.
def moved(+game_object: GameObject, +by: V.Vector) -> GameObject:
  with_place(game_object, Tr.with_position(place(game_object), V.add(position(game_object), by)))

# Turned by `angle` radians around the World's up.
def turned(+game_object: GameObject, +angle: F32) -> GameObject:
  with_place(game_object, Tr.with_rotation(place(game_object), Q.mul(Q.axis_angle(V.Vector{0.0, 1.0, 0.0}, angle), Tr.rotation(place(game_object)))))

def with_tags(+game_object: GameObject, +g: List<&2, String>) -> GameObject:
  GameObject{i, n, p, _, w, r, s, c, writes, sp, gn} = game_object
  GameObject{i, n, p, g, w, r, s, c, writes, sp, gn}

# Another actor, in the scene from the end of this frame (Unity's Instantiate, Unreal's SpawnActor).
# Its scripts wake and start in the next frame.
def spawn(+game_object: GameObject, +t: S.Actor) -> GameObject:
  GameObject{i, n, p, g, w, r, s, c, writes, sp, gn} = game_object
  GameObject{i, n, p, g, w, r, s, c, writes, List.append(&2, S.Actor, sp, [t]), gn}

# This game object and the ones under it leave the scene at the end of this frame (Unity's
# Destroy(gameObject), Unreal's Destroy()). Its scripts are told first: on_disable, then on_destroy.
def destroy(+game_object: GameObject) -> GameObject:
  GameObject{i, n, p, g, w, r, s, c, writes, sp, _} = game_object
  GameObject{i, n, p, g, w, r, s, c, writes, sp, True{}}

# A message sent, with its body as a Value (a project's Mail.send and Mail.broadcast write the body
# from its typed Message).
def post(+game_object: GameObject, +to: Msg.To, +body: Val.Value) -> GameObject:
  GameObject{i, n, p, g, w, r, s, c, writes, sp, gn} = game_object
  GameObject{i, n, p, g, w, r, List.append(&2, Msg.Mail, s, [Msg.Mail{i, to, body}]), c, writes, sp, gn}

# The actor after its script's tick: the place and tags the script left.
def apply(+t: S.Actor, +game_object: GameObject) -> S.Actor:
  S.with_tags(S.with_spatial(t, place(game_object), S.spatial(actor(game_object))), tags(game_object))
