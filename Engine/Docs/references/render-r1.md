# Render R1: the kernel IR

Phase R1 of `Engine/Docs/render-plan.md`, done on 2026-11-25.

## What exists

| File | What it is |
|---|---|
| `Engine/Source/Runtime/Renderer/shader/ir.bend` | The IR: `Ty`, `Fun`, `Op`, `Expr`, `Body`, `Program`; `ty()` and `ok()` |
| `Engine/Source/Runtime/Renderer/shader/emit_glsl.bend` | IR to GLSL ES 3.00 |
| `Engine/Source/Runtime/Renderer/shader/emit_wgsl.bend` | IR to WGSL (uniform struct, texture + sampler bindings, `inverse4` and `mat3_of` helpers) |
| `Engine/Source/Runtime/Renderer/shader/eval.bend` | IR expressions computed on the CPU (floats and vectors) |
| `Engine/Source/Runtime/Renderer/shader/builtin.bend` | The engine's five programs and the material fragment, in the IR |
| `Engine/Source/Runtime/Renderer/shader/compile.bend` | Gains `lets`, `result`, `slots`: a material graph lowered to the IR |
| `Engine/Source/Runtime/Renderer/shader/glsl.bend` | Now a facade: each program is `Emit.text(Builtin.<program>())`; `draw.js` is unchanged |
| `Engine/Source/Programs/wgsl.ts` | Hands every program's WGSL to Chromium's WebGPU compiler |

Bend allows no mutual recursion, so an argument list is a chain of `Arg`/`End` cells inside `Expr`
itself, and a body is a chain where each statement holds the rest. Shader helper functions are Bend
defs that build an `Expr` (Bend is the macro language), so the IR needs no functions of its own.

## Measured

- Pictures: 0 differing pixels on all four projects against R0's baseline (`Engine/Source/Programs/shot.ts`).
- WGSL: all six programs accepted by Chromium's WebGPU compiler on this Mac, with no warnings
  (`Engine/Source/Programs/wgsl.ts`).
- Laws: 11 new in `Engine/Source/Runtime/Renderer/LAWS.bend` (each built-in program is well typed; the water's
  program; type errors are `Bad`). The first run found a real gap: the checker rejected `.rgb`
  and `.a` swizzles that `skinned_frag` uses. Fixed in `ir.bend`.
- Tests: 16 in `Tests/render/eval.bend` (built-ins against hand-worked values, within 1e-5).

## Not done in R1 (moved)

- `Block.offsets` (std140 layout of a uniform block) moves to R2, where the frame block exists.
- The n² text comparison in `compile.bend` stays; a string-keyed `Map` dedup is not needed at the
  graph sizes the engine has today.
- Shader text generation time on an emulated phone is not measured.
- A law over a graph with numbers cannot be proved: lowering compares F32 values, which the law
  checker does not work out (`compile.bend`'s Limits). Laws use parameters and time instead.

## Read for this phase

Read in this session: Bend's `GUIDE.md` (Arrays, JS interop), `base.bend` (Array, F32 laws, Char,
List), the WGSL and GLSL ES behaviour was checked by the browser compilers themselves. Not read:
three.js `NodeBuilder.js` / `WGSLNodeBuilder.js`, Babylon node materials, Gregory (remembered only).
The 4x4 inverse follows gl-matrix's `mat4.invert` (MIT), from memory, and is checked only by the
WGSL compiler, not by a drawing (WGSL draws nothing until R3).
