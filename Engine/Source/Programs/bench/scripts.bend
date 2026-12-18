# What a tick of Play costs with many scripts attached: n actors, each with the Arena's Walker
# (Projects/arena/scripts/Walker.bend), run for k ticks through the whole tick (Engine/Source/Runtime/Play/game.bend:
# input, rules, systems, attached scripts, messages, clocks). Engine/Source/Programs/bench/scripts.ts times it in
# JavaScript (where the editor runs in a browser), and `bend Engine/Source/Programs/bench/scripts.bend` (main) runs
# it compiled for this machine.
#
# Limits now:
# - Every actor stands at the origin and no script sends a message: it measures the scripts' own
#   step and the World's index, not a crowd talking.

import Base
import ../../Runtime/Engine/Scene/scene.bend as S
import ../../Runtime/Core/transform.bend as Tr
import ../../Runtime/Core/vector.bend as V
import ../../Runtime/Animation/locomotion.bend as Loco
import ../../Runtime/Play/game.bend as Game
import ../../Runtime/Scripting/attach.bend as At
import ../../Runtime/Scripting/value.bend as Val
import ../../Runtime/Scripting/world.bend as World
import ../../Runtime/Engine/Scene/id.bend as Id
import ../../../../Projects/arena/project_generated.bend as Arena

def walker() -> S.Actor:
  S.with_scripts(S.with_tags(S.actor("Walker", Tr.identity(), S.Hidden{}), ["crowd"]), [At.of("Walker", Val.Value.Rec{["speed", "pings"], [Val.Value.Num{1.0}, Val.Value.Int{0}]})])

def walkers(n: Nat) -> List<&2, S.Actor>:
  match n:
    case 0n:
      []
    case 1n+k:
      walker() <> walkers(k)

def ticks(k: Nat, +s: S.Scene) -> S.Scene:
  match k:
    case 0n:
      s
    case 1n+j:
      ticks(j, Game.frame_with(~Arena.start, ~Arena.update, ~Arena.call, ~Arena.declared, s, Loco.still(), [], []))

# n actors, k ticks: the first actor's X after them (1 m per second of ticks), so the work is done.
def run(+n: Nat, +k: Nat) -> F32:
  V.x(Tr.position(S.place(S.at(ticks(k, S.scene(walkers(n))), 0))))

def main() -> String:
  "1000 actors, 60 ticks: x = " ++ F32.show(run(1000n, 60n))

def plain(n: Nat) -> List<&2, S.Actor>:
  match n:
    case 0n:
      []
    case 1n+k:
      S.actor("Actor", Tr.identity(), S.Hidden{}) <> plain(k)

# The same ticks with no script attached: what the tick costs without the scripts' step.
def run_plain(+n: Nat, +k: Nat) -> F32:
  V.x(Tr.position(S.place(S.at(ticks(k, S.scene(plain(n))), 0))))

def Bench.indexes(k: Nat, +s: S.Scene, +n: Nat) -> Nat:
  match k:
    case 0n:
      n
    case 1n+j:
      Bench.indexes(j, s, List.length(&2, Id.Id, World.tagged(World.of(s), "crowd")))

# The World's index alone (Engine/Source/Runtime/Scripting/world.bend's of), made k times over n actors.
def run_index(+n: Nat, +k: Nat) -> Nat:
  Bench.indexes(k, S.scene(walkers(n)), 0n)
