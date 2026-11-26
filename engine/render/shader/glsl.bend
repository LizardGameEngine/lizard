# GLSL: the shader programs the GPU runs, written by Bend.
#
# The GPU does not run Bend. WebGL2 takes a shader only as GLSL ES 3.00 text,
# which the GPU driver compiles. The programs are written once in the kernel
# IR (builtin.bend, ir.bend) and turned into text here by emit_glsl.bend;
# the same programs become WGSL through emit_wgsl.bend. Unity and Unreal do
# the same with HLSL: their material graphs write the text, nobody types it.
#
# Limits now:
# - The engine's own uniform and attribute names (u_vp, a_pos…) are written
#   in builtin.bend and again in platform/web/draw.js; nothing checks that
#   the two match (docs/render-plan.md, R2, closes this).
# - Material meshes have no scene lighting. The internal skinned renderer
#   has its own lighting in skinned_frag.
# - Mesh programs are linked on first use and shared between instances
#   (platform/web/shaders.js).

import Base
import ./node.bend as N
import ./builtin.bend as Builtin
import ./emit_glsl.bend as Emit

def line_vert() -> String:
  Emit.text(Builtin.line_vert())

def line_frag() -> String:
  Emit.text(Builtin.line_frag())

def mesh_vert() -> String:
  Emit.text(Builtin.mesh_vert())

def mesh_frag(+base: N.Node) -> String:
  Emit.text(Builtin.mesh_frag(base))

def skinned_vert() -> String:
  Emit.text(Builtin.skinned_vert())

def skinned_frag() -> String:
  Emit.text(Builtin.skinned_frag())

# The base color of a skin part without a texture: a light warm grey, the
# mannequin's untextured look (it was written in platform/web/draw.js, and
# moved here because every number lives in Bend).
def tint() -> List<&2, F32>:
  [0.8, 0.78, 0.74]

# Where the sun comes from: high, in front and to the left (unit length).
def sun() -> List<&2, F32>:
  [0.42, 0.78, 0.46]
