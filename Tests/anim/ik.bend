# Numerical tests of Engine/Source/Runtime/Animation/ik.bend on the test arm: shoulder (bone 1),
# elbow (bone 2), hand (bone 4).

import Base
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Animation/skeleton.bend as Sk
import ../../Engine/Source/Runtime/Animation/pose.bend as P
import ../../Engine/Source/Runtime/Animation/ik.bend as IK
import ../../Projects/character/arm.bend as Arm

type Check is Data:
  Check{name: String, ok: Bool}

def close(+a: F32, +b: F32) -> Bool:
  F32.is_lt(F32.abs((a - b : F32)), 0.001)

def close3(+a: V.Vector, +b: V.Vector) -> Bool:
  (close(V.x(a), V.x(b)) && close(V.y(a), V.y(b)) && close(V.z(a), V.z(b)))

def head(+p: P.Pose, +i: U32) -> V.Vector:
  P.head(P.m4_at(P.model(Arm.skeleton(), p), i))

def reach(+target: V.Vector) -> P.Pose:
  IK.two_bone(Arm.skeleton(), P.rest(Arm.skeleton()), 1, 2, 4, target)

def near() -> V.Vector: V.Vector{0.5, 1.2, 0.2}
def far() -> V.Vector: V.Vector{2.0, 1.4, 0.0}

# The hand sent to one place and from there to another, so the elbow is already bent.
def again(+target: V.Vector) -> P.Pose:
  IK.two_bone(Arm.skeleton(), reach(near()), 1, 2, 4, target)

def closer() -> V.Vector: V.Vector{0.45, 1.3, 0.1}
def farther() -> V.Vector: V.Vector{0.6, 1.25, 0.2}

def checks() -> List<&2, Check>:
  [Check{"the hand reaches a target within reach",
     close3(head(reach(near()), 4), near())},
   Check{"the shoulder stays where it was",
     close3(head(reach(near()), 1), V.Vector{0.2, 1.4, 0.0})},
   Check{"the upper arm keeps its length (0.3 m)",
     close(IK.len(V.sub(head(reach(near()), 2), head(reach(near()), 1))), 0.3)},
   Check{"the forearm keeps its length (0.25 m)",
     close(IK.len(V.sub(head(reach(near()), 4), head(reach(near()), 2))), 0.25)},
   Check{"a target out of reach stretches the arm straight toward it",
     close3(head(reach(far()), 4), V.Vector{0.75, 1.4, 0.0})},
   Check{"solving again for the same target changes nothing",
     close3(head(IK.two_bone(Arm.skeleton(), reach(near()), 1, 2, 4, near()), 2), head(reach(near()), 2))},
   Check{"from a bent elbow it reaches a closer target and a farther one",
     (close3(head(again(closer()), 4), closer()) && close3(head(again(farther()), 4), farther()))}]
