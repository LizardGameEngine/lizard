# CharacterMovement: how a character is moving now, in meters per second. Unreal's
# UCharacterMovementComponent keeps the same two (its Velocity, along the ground and falling).
#
#   pace   the speed it is asked for along the ground; below 0 it walks back
#   fall   how fast it falls
#
# Play puts it on a character and changes it in every tick (Engine/Source/Runtime/Animation/locomotion.bend); an edited
# scene never has one, and Save never writes it.
#
# Limits now:
# - It holds only the speed: how fast a character may walk, turn and climb is the figure's and
#   Engine/Source/Runtime/Physics/walk.bend's, not a field of this component.

import Base

type CharacterMovement is Data:
  CharacterMovement{pace: F32, fall: F32}
