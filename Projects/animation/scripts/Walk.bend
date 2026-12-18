# The script Walk: what one actor does in Play. Attach it to an actor (the Inspector's
# Add Component > Script); each actor it is on runs its own copy, with its own State.
#
# Me (Engine/Source/Runtime/Scripting/me.bend) is the actor: Me.position(me), Me.moved(me, by), Me.turned(me, a),
# Me.tags(me), Me.clicked(me). Me.world(me) is the World at the start of the tick, to read the
# others, never to change them (Engine/Source/Runtime/Scripting/world.bend: position_of, first_named, tagged).
# To talk to them, declare the project's messages in ../messages.bend and import it with
# ../messages_generated.bend as Mail: Mail.send, Mail.broadcast, Mail.received.

import Base
import ../../../Engine/Source/Runtime/Scripting/me.bend as Me

# This script's fields: each actor it is on has its own, shown in the Inspector. A field is
# F32, U32, Bool, String, V.Vector or Id.Id (a reference to an actor), written name: Type.
type State is Data:
  State{}

def initial() -> State:
  State{}

# Where it runs in a game served over a network: Me.server(), Me.client() or Me.both().
def runs() -> Me.Runs:
  Me.both()

# Once, on the first tick of Play, before the first update (Unity's Start).
def start(+me: Me.Me, +s: State) -> Me.Me & State:
  (me, s)

# Every tick, dt seconds long (1/60 s) (Unity's Update).
def update(+me: Me.Me, +s: State, +dt: F32) -> Me.Me & State:
  (me, s)
