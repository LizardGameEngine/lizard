# The Character project: a clean place to build and test the engine's
# animation system, one step at a time.
#
# This is content. It uses only the engine's own test character, a short
# arm written by hand (arm.bend). The standard character is the Mannequin
# project (Engine/Content/Mannequin/).
#
# Limits now:
# - The arm has no skin: it is drawn as lines, one per bone, colored by
#   role (Engine/Source/Runtime/Animation/pose.bend).

import Base
import ../../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../../Engine/Source/Runtime/Animation/figure.bend as Fig
import ../arm.bend as Arm

def start() -> S.Scene:
  S.scene([
    S.actor("Arm", Tr.identity(), S.Rigged{Fig.make(Arm.skeleton(), "", Arm.rules())})])

# What the scene's actors do in Play (Engine/Source/Runtime/Scripting/rule.bend).
def rules() -> List<&2, R.Rule>:
  []
