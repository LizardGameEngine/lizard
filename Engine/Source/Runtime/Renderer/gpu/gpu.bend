# GPU: the words Bend speaks to the graphics driver (Engine/Docs/render-plan.md, R2).
#
# The renderer (Engine/Source/Runtime/Renderer/render.bend) decides what is drawn and writes it as values of these
# types. The driver (Engine/Source/Runtime/Platform/Web/gpu-driver.js, gpu-webgl2.js) carries them out and decides
# nothing, as Bend-UI's web-driver.js carries out what PATCH.bend decides. The shape follows
# WebGPU's (a pipeline, what is bound to it, a pass of draws), which WebGL2 can do too; wgpu's
# GLES backend and three.js's WebGL fallback take the same route (render-plan.md, A1).
#
# An actor on the GPU is made by a command, under a number (its id) the renderer chooses. A command
# with an id already in use replaces what was there.
#
#   Mesh       vertices (and indices) and how a vertex is laid out
#   Texture    a picture file, or numbers the frame block gives every frame
#   Pipeline   a vertex and a fragment program, what they draw (lines or triangles), how the
#              depth buffer is used, and whether a color is laid over what is there by its
#              alpha (`over`) or replaces it
#   Bind       what a pipeline's uniforms are worth: each one by its name in the shader, and the
#              place of its numbers in the frame block, or a texture
#   Pass       one picture: the opaque color it starts from and its draws, in order
#   Reset      everything made so far is dropped, but what has an id from `kept` on
#
# The frame block is one array of F32 the renderer fills every frame (Engine/Source/Runtime/Renderer/frame/
# block.bend). A Bind names places in it, so drawing a frame sends no command: the driver uploads
# the numbers and replays the pass. `vis` is one U32 per draw condition: a draw whose `vis` cell
# is 0 is skipped.
#
# The driver answers (Answer; Base has an Event of its own): a pipeline linked (and the uniforms the GPU kept in it) or
# failed (and what the GPU said), a file or a picture arrived, or did not.
#
# Limits now:
# - One pass, to the canvas: no targets, no samplers of their own, no capabilities (render-plan.md,
#   R3 and R5, add them when a second target or a second backend needs them).
# - An index is always 32 bits. A vertex number is an F32, a 16-bit integer, or a 16-bit integer
#   read as a part of one (0 to 1).
# - A picture is always drawn with mipmaps and trilinear filtering; a block texture is RGBA32F
#   or R32F, read texel by texel.
# - A uniform takes numbers as its type in the shader says (a float, a vector, a 4x4 matrix, an
#   integer or a boolean); arrays of uniforms are not bound.

import Base

# How a vertex number is stored.
type Num is Data:
  AsFloat{}  # 32-bit float
  AsShort{}  # 16-bit unsigned integer, read as an integer
  AsUnit{}   # 16-bit unsigned integer, read as a part of one (65535 is 1)

# One attribute of a vertex: the `location` the shader gives it, how many numbers, how they are
# stored, and where they begin in the vertex (in bytes).
type Attr is Data:
  Attr{location: U32, size: U32, num: Num, offset: U32}

# A vertex is `stride` bytes.
type Layout is Data:
  Layout{stride: U32, attrs: List<&2, Attr>}

# Where a mesh's numbers come from.
type Source is Data:
  Numbers{vertices: List<&2, F32>, indices: List<&2, U32>}                 # written by Bend; no indices: drawn in order
  Bytes{url: String, index_at: U32, indices: U32}                          # a file: vertices up to byte index_at, then the indices
  Stream{at: U32, floats: U32}                                             # the frame block's numbers from `at`, every frame

# Where a texture's texels come from.
type Pixels is Data:
  Picture{url: String}              # a picture file
  Texels{w: U32, h: U32, at: U32, rows: U32}   # w x h texels of 4 floats, the frame block's numbers from `at`: in each frame only the rows that the two numbers at `rows` say (the first, and how many), drawn or not
  Single{w: U32, h: U32, at: U32, fresh: U32, mark: F32}   # w x h texels of 1 float, the same, only in a frame whose number at `fresh` is `mark`, drawn or not

# How a pipeline uses the depth buffer. `offset`: filled surfaces are pushed back by
# factor x slope + units x the smallest step (Engine/Source/Runtime/Renderer/mesh.bend's depth_offset).
type Depth is Data:
  Depth{test: Bool, write: Bool, offset: Bool, factor: F32, units: F32}

# What a uniform is worth.
type Entry is Data:
  Floats{name: String, at: U32, count: U32}       # `count` numbers of the frame block, from `at`
  Sampler{name: String, unit: U32, texture: U32}  # a texture (0: none) on a texture unit

# One draw: `count` vertices (or indices) of a mesh from `first`, with a pipeline and what is
# bound to it. It is skipped while the frame's `vis` cell is 0.
type Draw is Data:
  Draw{mesh: U32, first: U32, count: U32, pipeline: U32, bind: U32, vis: U32}

type Cmd is Data:
  Reset{kept: U32}
  Mesh{id: U32, layout: Layout, source: Source}
  Texture{id: U32, pixels: Pixels}
  Pipeline{id: U32, vert: String, frag: String, lines: Bool, depth: Depth, over: Bool}
  Bind{id: U32, pipeline: U32, entries: List<&2, Entry>}
  Pass{r: F32, g: F32, b: F32, draws: List<&2, Draw>}

# A uniform the GPU kept in a linked pipeline: its name, its type as GLSL writes it ("float",
# "vec3", "mat4", "int", "uint", "bool", "sampler2D"; "" for any other) and how many it holds
# (more than 1 for an array).
type Uniform is Data:
  Uniform{name: String, ty: String, size: U32}

type Answer is Data:
  Linked{id: U32, uniforms: List<&2, Uniform>}
  Failed{id: U32, message: String}
  Arrived{id: U32}    # a mesh's file or a texture's picture arrived
  Absent{id: U32}     # it did not

def uniform_name(u: Uniform) -> String:
  Uniform{n, _, _} = u
  n

def uniform_ty(u: Uniform) -> String:
  Uniform{_, t, _} = u
  t

def uniform_size(u: Uniform) -> U32:
  Uniform{_, _, s} = u
  s

# The answer a driver sends, made from plain values (a driver does not build Bend lists of
# constructors by hand).
def linked(+id: U32, +uniforms: List<&2, Uniform>) -> Answer:
  Linked{id, uniforms}

def uniform(+name: String, +ty: String, +size: U32) -> Uniform:
  Uniform{name, ty, size}

def failed(+id: U32, +message: String) -> Answer:
  Failed{id, message}

def arrived(+id: U32) -> Answer:
  Arrived{id}

def absent(+id: U32) -> Answer:
  Absent{id}
