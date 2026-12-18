# GLSL: the shader programs the GPU runs, written by Bend.
#
# The GPU does not run Bend. WebGL2 takes a shader only as GLSL ES 3.00 text,
# which the GPU driver compiles. The programs are written once in the kernel
# IR (builtin.bend, ir.bend) and turned into text here by emit_glsl.bend;
# the same programs become WGSL through emit_wgsl.bend. Unity and Unreal do
# the same with HLSL: their material graphs write the text, nobody types it.
#
# Limits now:
# - Material meshes have no scene lighting. The internal skinned renderer
#   has its own lighting in skinned_frag, and the ground
#   the same in land_frag.
# - The names the renderer binds (u_vp, a_pos…) are builtin.bend's:
#   Tests/render/render.bend checks each one is declared by its program.

import Base
import ../../Core/color.bend as C
import ../../Engine/Scene/world.bend as W
import ../../Landscape/lod.bend as Lod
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

def land_vert() -> String:
  Emit.text(Builtin.land_vert())

# The ground's tone and its lines, the World's grid, are Engine/Source/Runtime/Engine/Scene/world.bend's. The World's grid
# is on a dark sky, where the lighter tone is the stronger; on the ground the darker is. The lines
# reach as far as the World's do from a camera high above (world.bend's fade), from any camera:
# beside a character too, the ground is seen to pass. Where the ground ends is Engine/Source/Runtime/Landscape/lod.bend's.
def land_frag() -> String:
  Emit.text(Builtin.land_frag(C.rgb(W.ground_tone()), W.pick_tone(True{}), W.pick_tone(False{}), C.rgb(W.sky_tone()), U32.to_f32(W.major_every()), (U32.to_f32(W.half()) / 2.0 : F32), U32.to_f32(W.half()), Lod.fades_from(), Lod.end()))

# The base color of a skin part without a texture: a light warm grey, the
# mannequin's untextured look.
def tint() -> List<&2, F32>:
  [0.8, 0.78, 0.74]

# Where the sun comes from: high, in front and to the left (unit length).
def sun() -> List<&2, F32>:
  [0.42, 0.78, 0.46]
