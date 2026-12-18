# Moves this object toward an Inspector target in world coordinates during Play.
# Target is in meters and Speed is in meters per second, using the World's units.
#
# Limits now:
# - The path is a straight line. It does not check collisions or rotate the object.

import Base
import ../../../Engine/Source/Runtime/Core/vector.bend as V
import ../../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../../Engine/Source/Runtime/Scripting/me.bend as Me

type State is Data:
  State{target: V.Vector, speed: F32}

# Use the World origin and one meter per second until the Inspector supplies other values.
def initial() -> State:
  State{V.Vector{0.0, 0.0, 0.0}, 1.0}

def runs() -> Me.Runs:
  Me.both()

def start(+me: Me.Me, +state: State) -> Me.Me & State:
  (me, state)

# Lerp by the fraction of the remaining distance covered in this tick. Assign the
# target exactly when the step reaches it, including when the object is already there.
def LerpPosition.next(reaches: Bool, +here: V.Vector, +target: V.Vector, +step: F32, +remaining: F32) -> V.Vector:
  match reaches:
    case True{}:
      target
    case False{}:
      V.add(here, V.scale(V.sub(target, here), (step / remaining : F32)))

def update(+me: Me.Me, +state: State, +dt: F32) -> Me.Me & State:
  State{+target, +speed} = state
  +here = Me.position(me)
  +remaining = V.dist(here, target)
  +step = (F32.max(speed, 0.0) * F32.max(dt, 0.0) : F32)
  +position = LerpPosition.next(F32.is_le(remaining, step), here, target, step, remaining)
  (Me.with_place(me, Tr.with_position(Me.place(me), position)), state)
