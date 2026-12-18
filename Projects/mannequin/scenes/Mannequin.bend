# The Mannequin project's scene: the standard character alone, at the World's origin, as
# Engine/Content/Mannequin/scene.bend makes it.

import Base
import ../../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../../Engine/Content/Mannequin/scene.bend as Mannequin

def start() -> S.Scene:
  Mannequin.start()

# What the scene's actors do in Play (Engine/Source/Runtime/Scripting/rule.bend).
def rules() -> List<&2, R.Rule>:
  []
