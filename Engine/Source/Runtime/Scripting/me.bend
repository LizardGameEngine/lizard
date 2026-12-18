# What a script attached to an actor gets: its own actor (Me), and nothing else to change. As Unity's
# MonoBehaviour sees its own GameObject through `this`, a script sees its actor's id, name, place
# and tags, the World as it was at the start of the tick (Engine/Source/Runtime/Scripting/world.bend: to read the
# others, never to change them), the messages its actor received, and whether it was clicked.
#
# A script of a project is a file of Projects/<name>/scripts/ with:
#
#   type State is Data:                         its fields: each attachment has its own (Unity's
#     State{speed: F32, target: Id.Id}          serialized fields), shown in the Inspector; a field
#                                               is F32, U32, Bool, String, V.Vector or Id.Id
#   def initial() -> State                      the fields of a new attachment
#   def runs() -> Me.Runs                       where it runs in a networked game (see Runs)
#   def start(+me: Me.Me, +s: State) -> Me.Me & State             on the first tick of Play
#   def update(+me: Me.Me, +s: State, +dt: F32) -> Me.Me & State  every tick, dt seconds long
#
# start and update give back their actor and their fields, changed. The engine writes the actor's
# place and tags back into the scene, keeps the fields for the next tick, and delivers the messages
# sent (post; a project's Mail.send) on the next tick. Engine/Source/Programs/script/check.ts checks this shape.
#
# Limits now:
# - A script changes its actor's place and tags; its look (its material, its animation) not yet.
# - A script cannot make or remove actors yet.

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

# Where a script runs in a game served over a network: on the server (what decides: damage, an
# inventory, a quest), on each player's machine (what is only seen: effects, the camera), or on both
# (movement, predicted where the player is and decided on the server). Today every script runs where
# the game runs: this is the mark a server will read.
type Runs is Data:
  Runs.Server{}
  Runs.Client{}
  Runs.Both{}

def server() -> Runs:
  Runs.Server{}

def client() -> Runs:
  Runs.Client{}

def both() -> Runs:
  Runs.Both{}

def runs_name(+r: Runs) -> String:
  match r:
    case Runs.Server{}:
      "Server"
    case Runs.Client{}:
      "Client"
    case Runs.Both{}:
      "Server and client"

type Me is Data:
  Me{id: Id.Id, name: String, actor: S.Actor, tags: List<&2, String>, world: Wd.World, got: List<&2, Msg.Mail>, sent: List<&2, Msg.Mail>, clicked: Bool, writes: List<&2, Tx.Command>}

# The Me of an actor, for one tick: what it received, the World, and whether it was clicked.
def of(+t: S.Actor, +w: Wd.World, +clicked: Bool) -> Me:
  Me{S.id(t), S.name(t), t, S.tags(t), w, S.inbox(t), [], clicked, []}

# ---------- What a script reads ----------

def id(+me: Me) -> Id.Id:
  Me{i, _, _, _, _, _, _, _, writes} = me
  i

def name(+me: Me) -> String:
  Me{_, n, _, _, _, _, _, _, writes} = me
  n

def actor(+me: Me) -> S.Actor:
  Me{_, _, p, _, _, _, _, _, writes} = me
  p

def place(+me: Me) -> Tr.Transform:
  S.place(actor(me))

def commands(+me: Me) -> List<&2, Tx.Command>:
  Me{_, _, _, _, _, _, _, _, writes} = me
  writes

def position(+me: Me) -> V.Vector:
  Tr.position(place(me))

def tags(+me: Me) -> List<&2, String>:
  Me{_, _, _, g, _, _, _, _, writes} = me
  g

def world(+me: Me) -> Wd.World:
  Me{_, _, _, _, w, _, _, _, writes} = me
  w

# The messages the actor received since the last tick, as the engine keeps them (a project's
# generated Mail.received gives them typed).
def received(+me: Me) -> List<&2, Msg.Mail>:
  Me{_, _, _, _, _, r, _, _, writes} = me
  r

# The messages sent in this tick so far.
def sent(+me: Me) -> List<&2, Msg.Mail>:
  Me{_, _, _, _, _, _, s, _, writes} = me
  s

# Was the actor clicked (in Play) since the last tick?
def clicked(+me: Me) -> Bool:
  Me{_, _, _, _, _, _, _, c, writes} = me
  c

# No actor: a reference that names nothing (the World finds nothing for it).
def nobody() -> Id.Id:
  Id.none()

# ---------- What a script changes ----------

def with_actor(+me: Me, +p: S.Actor) -> Me:
  Me{i, n, _, g, w, r, s, c, writes} = me
  Me{i, n, p, g, w, r, s, c, writes}

def with_place(+me: Me, +p: Tr.Transform) -> Me:
  with_actor(me, S.with_place(actor(me), p))

def enqueue(+me: Me, +c: Tx.Command) -> Me:
  Me{i, n, p, g, w, r, s, ckd, writes} = me
  Me{i, n, p, g, w, r, s, ckd, List.append(&2, Tx.Command, writes, [c])}

# Moved by `by` meters (the World's units), in the World's axes.
def moved(+me: Me, +by: V.Vector) -> Me:
  with_place(me, Tr.with_position(place(me), V.add(position(me), by)))

# Turned by `angle` radians around the World's up.
def turned(+me: Me, +angle: F32) -> Me:
  with_place(me, Tr.with_rotation(place(me), Q.mul(Q.axis_angle(V.Vector{0.0, 1.0, 0.0}, angle), Tr.rotation(place(me)))))

def with_tags(+me: Me, +g: List<&2, String>) -> Me:
  Me{i, n, p, _, w, r, s, c, writes} = me
  Me{i, n, p, g, w, r, s, c, writes}

# A message sent, with its body as a Value (a project's Mail.send and Mail.broadcast write the body
# from its typed Message).
def post(+me: Me, +to: Msg.To, +body: Val.Value) -> Me:
  Me{i, n, p, g, w, r, s, c, writes} = me
  Me{i, n, p, g, w, r, List.append(&2, Msg.Mail, s, [Msg.Mail{i, to, body}]), c, writes}

# The actor after its script's tick: the place and tags the script left.
def apply(+t: S.Actor, +me: Me) -> S.Actor:
  S.with_tags(S.with_spatial(t, place(me), S.spatial(actor(me))), tags(me))
