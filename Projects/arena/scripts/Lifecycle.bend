# The script Lifecycle: a log of what the engine called on it, one letter a call. It is here for
# the tests (Tests/script/lifecycle.bend), and to read: the functions a script may define are in it,
# in the order the engine calls them.
#
#   c on_create   a awake   e on_enable   s start   u update   f fixed_update
#   l late_update   d on_disable
#
# With `quits` on, the script turns itself off in its update.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script

type State is Data:
  State{log: String, quits: Bool}

def initial() -> State:
  State{"", False{}}

def runs() -> Script.Runs:
  Script.both()

def Lifecycle.logged(+s: State, +x: String) -> State:
  State{log, quits} = s
  State{log ++ x, quits}

def Lifecycle.quits(+s: State) -> Bool:
  State{_, quits} = s
  quits

# Only its fields exist: the place to set them right before anything reads them (Unreal's
# PostInitProperties; Unity has no name for it).
def on_create(+s: State) -> State:
  Lifecycle.logged(s, "c")

# Its actor and its components exist; other actors may not have woken yet (Unity's Awake, Unreal's
# PostInitializeComponents).
def awake(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Lifecycle.logged(s, "a"))

# It was turned on: after awake when it wakes on, and each time its own switch or its actor's turns
# it on again (Unity's OnEnable, Unreal's Activate).
def on_enable(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Lifecycle.logged(s, "e"))

# Every script of the scene has woken (Unity's Start, Unreal's BeginPlay).
def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Lifecycle.logged(s, "s"))

# Every frame (Unity's Update, Unreal's Tick).
def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, Script.set_enabled(script, Bool.not(Lifecycle.quits(s))), Lifecycle.logged(s, "u"))

# Every fixed step of the frame: none, one or several, each 1/60 s long whatever the frame's
# length (Unity's FixedUpdate, Unreal's AsyncPhysicsTickActor).
def fixed_update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Lifecycle.logged(s, "f"))

# Every frame, after the camera moved: the frame's last work (Unity's LateUpdate, Unreal's
# TG_PostUpdateWork).
def late_update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Lifecycle.logged(s, "l"))

# It was turned off, by its own switch or its actor's (Unity's OnDisable, Unreal's Deactivate).
def on_disable(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:
  (game_object, script, Lifecycle.logged(s, "d"))
