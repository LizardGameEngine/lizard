# Block: the frame's numbers, in one array the driver uploads (Engine/Docs/render-plan.md, A3 and 2.3).
#
# Every number a frame needs that is not a mesh or a picture (the camera, the sun, each actor's
# matrix and its material's values, each character's bone matrices and bone lines) has a fixed
# place in one Array<F32>. A Bind names a place (gpu/gpu.bend's Floats{name, at, count}); the
# renderer writes the numbers there every frame (Engine/Source/Runtime/Renderer/render.bend's frame) and no command
# is sent. Measured in Engine/Docs/references/render-r0.md (E1, E2): writing into the array is about 6
# times faster than building a list for JavaScript to copy, and the driver's Float32Array is
# written in place.
#
# The first places are the same in every scene:
#   vp        16  the camera's view-projection, from the render origin (Engine/Source/Runtime/Engine/Scene/camera.bend)
#   eye        3  the eye, from the render origin (it follows vp: Camera.frame gives both)
#   grid_vp   16  the camera's view-projection and its eye in the World, for the lines of the World
#   grid_eye   3
#   fade       2  where the grid starts and ends fading (Engine/Source/Runtime/Engine/Scene/world.bend)
#   sun        3  where the sun comes from (shader/glsl.bend)
#   tint       3  the color of a skin part with no picture (shader/glsl.bend)
# After `head`, the scene's own places follow, laid out by frame/sync.bend.
#
# Limits now:
# - The array's size is a power of two (Bend's arrays are; an index past the end wraps around),
#   at least `least`, so a small scene does not make a new array for each actor added.

import Base

def vp() -> U32: 0
def eye() -> U32: 16
def grid_vp() -> U32: 19
def grid_eye() -> U32: 35
def fade() -> U32: 38
def sun() -> U32: 40
def tint() -> U32: 43
def head() -> U32: 46

# The smallest size an array is given: 4096 numbers (a character of 171 bones needs 2736 for its
# matrices alone).
def least() -> U32: 4096

def Block.pick(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def Block.grow(fuel: Nat, +need: U32, +size: U32) -> U32:
  match fuel:
    case 0n:
      size
    case 1n+p:
      Block.pick(U32.is_lt(size, need), Block.grow(p, need, (size * 2 : U32)), size)

# The size of the array that holds `need` numbers: a power of two, at least `least`.
def size(+need: U32) -> U32:
  Block.grow(20n, need, least())

# A list written into the array from `at` on.
def put(xs: List<&2, F32>, +at: U32, buf: Array<F32>) -> Array<F32>:
  match xs:
    case Nil{}:
      buf
    case h <> t:
      put(t, (at + 1 : U32), Array.set(F32, buf, at, h))

# The same, for a list that is used once (Camera.frame, V.flat).
def put_once(xs: List<F32>, +at: U32, buf: Array<F32>) -> Array<F32>:
  match xs:
    case Nil{}:
      buf
    case h <> t:
      put_once(t, (at + 1 : U32), Array.set(F32, buf, at, h))

# At most `n` numbers of a list written from `at` on (a place never grows past what was laid out).
def put_some(n: Nat, xs: List<&2, F32>, +at: U32, buf: Array<F32>) -> Array<F32>:
  match n:
    case 0n:
      buf
    case 1n+p:
      match xs:
        case Nil{}:
          buf
        case h <> t:
          put_some(p, t, (at + 1 : U32), Array.set(F32, buf, at, h))

# How many items a list holds, counted as it goes: `n` is the count so far (0 to begin). Base's
# List.length keeps a call open for every item, and a mesh's list (9,600 indices for the water's
# plane) is as deep as the browser's stack goes.
def count(xs: List<&2, F32>, +n: U32) -> U32:
  match xs:
    case Nil{}:
      n
    case _ <> t:
      count(t, (n + 1 : U32))

def count_u32(xs: List<&2, U32>, +n: U32) -> U32:
  match xs:
    case Nil{}:
      n
    case _ <> t:
      count_u32(t, (n + 1 : U32))

def count_once(xs: List<F32>, +n: U32) -> U32:
  match xs:
    case Nil{}:
      n
    case _ <> t:
      count_once(t, (n + 1 : U32))

def one(+x: F32, +at: U32, buf: Array<F32>) -> Array<F32>:
  Array.set(F32, buf, at, x)

# A list that is used once, kept (a mesh a command carries is read by the driver and by a test).
# It is turned over twice, each time as it goes, so a long list (the World's lines are 4,824
# numbers) keeps no call open for each item.
def Block.over_once(xs: List<F32>, done: List<&2, F32>) -> List<&2, F32>:
  match xs:
    case Nil{}:
      done
    case h <> t:
      Block.over_once(t, h <> done)

def Block.over(xs: List<&2, F32>, done: List<&2, F32>) -> List<&2, F32>:
  match xs:
    case Nil{}:
      done
    case h <> t:
      Block.over(t, h <> done)

def kept(xs: List<F32>) -> List<&2, F32>:
  Block.over(Block.over_once(xs, Nil{}), Nil{})
