# The script Lifecycle: a log of what the engine called on it, one letter a call. It is here for
# the tests (Tests/script/lifecycle.bend), and to read: the functions a script may define are in it,
# in the order the engine calls them.
#
#   c on_create   a awake   e on_enable   s start   u update   f fixed_update
#   l late_update   d on_disable   x on_destroy
#
# With `quits` on, the script turns itself off in its update. With `dies` on, it destroys its game
# object there, and its on_destroy leaves an actor named "Ash" where it was. With `breeds` on, its
# start spawns an actor named "Chick" that carries this script too. `level` is kept from 0 to 10 by
# its on_validate, in the editor.

import Base
import ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../../Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend as Life
import ../../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../../Engine/Source/Runtime/Scripting/attach.bend as At
import ../../../Engine/Source/Runtime/Scripting/value.bend as Val

type State is Data:
  State{log: String, quits: Bool, dies: Bool, breeds: Bool, level: F32}

def initial() -> State:
  State{"", False{}, False{}, False{}, 1.0}

def runs() -> Script.Runs:
  Script.both()

def Lifecycle.logged(+s: State, +x: String) -> State:
  State{log, quits, dies, breeds, level} = s
  State{log ++ x, quits, dies, breeds, level}

def Lifecycle.quits(+s: State) -> Bool:
  State{_, quits, _, _, _} = s
  quits

def Lifecycle.dies(+s: State) -> Bool:
  State{_, _, dies, _, _} = s
  dies

def Lifecycle.breeds(+s: State) -> Bool:
  State{_, _, _, breeds, _} = s
  breeds

# The actor it spawns: it carries this script, with no field given, so each is its initial().
def Lifecycle.chick(+game_object: GameObject.GameObject) -> S.Actor:
  S.with_scripts(S.actor("Chick", GameObject.place(game_object), S.Hidden{}), [At.of("Lifecycle", Val.Value.Rec{[], []})])

def Lifecycle.bred(breeds: Bool, +game_object: GameObject.GameObject) -> GameObject.GameObject:
  match breeds:
    case True{}:
      GameObject.spawn(game_object, Lifecycle.chick(game_object))
    case False{}:
      game_object

def Lifecycle.ended(dies: Bool, +game_object: GameObject.GameObject) -> GameObject.GameObject:
  match dies:
    case True{}:
      GameObject.destroy(game_object)
    case False{}:
      game_object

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
  (Lifecycle.bred(Lifecycle.breeds(s), game_object), script, Lifecycle.logged(s, "s"))

# Every frame (Unity's Update, Unreal's Tick).
def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:
  (Lifecycle.ended(Lifecycle.dies(s), game_object), Script.set_enabled(script, Bool.not(Lifecycle.quits(s))), Lifecycle.logged(s, "u"))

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

# Its end, and why: its game object leaves the scene at the end of this frame (Unity's OnDestroy,
# Unreal's EndPlay and its EEndPlayReason). What it writes here is the last it writes.
def on_destroy(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +why: Life.Reason) -> GameObject.GameObject & Script.Script & State:
  match why:
    case Life.Destroyed{}:
      (GameObject.spawn(game_object, S.actor("Ash", GameObject.place(game_object), S.Hidden{})), script, Lifecycle.logged(s, "x"))
    case _:
      (game_object, script, Lifecycle.logged(s, "x"))

# In the editor, after one of its fields was changed in the Inspector, with the field's name: the
# place to keep the fields valid (Unity's OnValidate, Unreal's PostEditChangeProperty). Play never
# calls it.
def on_validate(+s: State, +field: String) -> State:
  State{log, quits, dies, breeds, level} = s
  State{log, quits, dies, breeds, F32.min(F32.max(level, 0.0), 10.0)}
