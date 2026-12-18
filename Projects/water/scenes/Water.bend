# The Water project's scene: the water plane, written by hand.
#
# This is content. The types (Scene, Actor, Look) are engine code, in
# Engine/Source/Runtime/Engine/Scene/scene.bend. A scene is a Bend value, so a scene is a .bend file like this one, and
# the laws check it like any other code. What the editor saves for it (places, actors made or
# deleted, rules) is saved/Water.bend, beside it (Engine/Source/Runtime/Engine/Scene/save.bend).
#
# Limits now:
# - The editor shows actors in this order; there is no other id.

import Base
import ../../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../water.bend as Water

def start() -> S.Scene:
  S.scene([
    S.actor("Water", Tr.identity(), S.Shown{Water.shape(), Water.material()})])

# What the scene's actors do in Play (Engine/Source/Runtime/Scripting/rule.bend).
def rules() -> List<&2, R.Rule>:
  []
