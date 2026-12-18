# The script Walk: what one actor does in Play. Attach it to an actor (the Inspector's
# Add Component > Script); each actor it is on runs its own copy, with its own State.
#
# GameObject (Engine/Source/Runtime/Scripting/game_object.bend) is the actor: GameObject.position(game_object), GameObject.moved(game_object, by), GameObject.turned(game_object, a),
# GameObject.tags(game_object), GameObject.clicked(game_object). GameObject.world(game_object) is the World at the start of the tick, to read the
# others, never to change them (Engine/Source/Runtime/Scripting/world.bend: position_of, first_named, tagged).
# To talk to them, declare the project's messages in ../messages.bend and import it with
# ../messages_generated.bend as Mail: Mail.send, Mail.broadcast, Mail.received.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script

# This script's fields: each actor it is on has its own, shown in the Inspector. A field is
# F32, U32, Bool, String, V.Vector or Id.Id (a reference to an actor), written name: Type.
type State is Data:
  State{}

def initial() -> State:
  State{}

# Where it runs in a game served over a network: Script.server(), Script.client() or Script.both().
def runs() -> Script.Runs:
  Script.both()

# Once, before its first update, when every script of the scene has woken (Unity's Start).
def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, s)

# Every frame, dt seconds long (Unity's Update).
def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, s)
