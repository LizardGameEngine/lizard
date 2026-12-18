# What is the script's own, and not its game object's (Engine/Source/Runtime/Scripting/game_object.bend). In Unity
# it is what a MonoBehaviour reaches as `this`; in Unreal, a component's own members.
#
# Where a script runs in a game served over a network: on the server (what decides: damage, an
# inventory, a quest), on each player's machine (what is only seen: effects, the camera), or on both
# (movement, predicted where the player is and decided on the server). A script says it with
# runs():
#
#   def runs() -> Script.Runs:
#     Script.both()
#
# Limits now:
# - Today every script runs where the game runs: Runs is the mark a server will read.
# - A script cannot turn itself off, nor one of its tick functions, yet.

import Base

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
