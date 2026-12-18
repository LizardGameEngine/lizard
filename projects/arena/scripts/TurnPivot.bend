# Click the attached entity to turn the referenced pivot. Its child follows.
#
# Limits now:
# - The script changes one rotation per click and has no automated motion.

import Base
import ../../../engine/core/quat.bend as Q
import ../../../engine/core/vector.bend as V
import ../../../engine/scene/id.bend as Id
import ../../../engine/script/me.bend as Me
import ../../../engine/script/transform.bend as transform

type State is Data:
  State{target: Id.Id, angle: F32}

def initial() -> State:
  State{Id.none(), 0.0}

def runs() -> Me.Runs:
  Me.both()

def start(+me: Me.Me, +s: State) -> Me.Me & State:
  (me, s)

def TurnPivot.clicked(clicked: Bool, +me: Me.Me, s: State) -> Me.Me & State:
  match clicked:
    case False{}:
      (me, s)
    case True{}:
      State{+target, angle} = s
      +next = (angle + 90.0 : F32)
      (transform.setRotationOf(me, target, Q.from_degrees(V.Vector{0.0, next, 0.0})), State{target, next})

def update(+me: Me.Me, +s: State, +dt: F32) -> Me.Me & State:
  TurnPivot.clicked(Me.clicked(me), me, s)
