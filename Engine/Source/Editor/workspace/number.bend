# A number as the editor's fields show it: fixed(x, d) is x with exactly d decimals ("2.50").
# Every window that writes a number in a field uses it, so they all write it the same way.
#
# Limits now:
# - A number is shown with `fixed`, which rounds in F32. The browser's own toFixed rounds the exact
#   decimal, so a value that sits on a half (2.675 with two decimals) can show its last digit one off.
# - `fixed` shows at most 4 decimals.
# - Dragging is measured in horizontal CSS pixels. It uses the viewport's click slop for one step.

import Base
import ../../Runtime/Input/pointer.bend as Pointer

def pow10(+d: U32) -> F32:
  match d:
    case 0:
      1.0
    case 1:
      10.0
    case 2:
      100.0
    case 3:
      1000.0
    case _:
      10000.0

# The last d digits of n, with their zeros.
def digits(d: Nat, +n: U32) -> String:
  match d:
    case 0n:
      ""
    case 1n+p:
      digits(p, (n / 10 : U32)) ++ U32.show((n % 10 : U32))

def sign_text(negative: Bool) -> String:
  match negative:
    case True{}:
      "-"
    case False{}:
      ""

def after_dot(none: Bool, +ds: String) -> String:
  match none:
    case True{}:
      ""
    case False{}:
      "." ++ ds

# x with exactly d decimals: fixed(2.5, 2) is "2.50".
def fixed(+x: F32, +d: U32) -> String:
  +scale = pow10(d)
  +unit = F32.to_u32(scale)
  +n = F32.to_u32(F32.round((F32.abs(x) * scale : F32)))
  sign_text(F32.is_lt(x, 0.0)) ++ U32.show((n / unit : U32)) ++ after_dot(U32.is_eq(d, 0), digits(U32.to_nat(d), (n % unit : U32)))

# The same hundredth used by material graphs and shader color channels.
def fine_step() -> F32:
  0.01

def dragging(+from: F32, +at: F32) -> Bool:
  F32.is_ge(F32.abs((at - from : F32)), Pointer.slop())

def Number.step_size(step: Maybe<&2, F32>) -> F32:
  match step:
    case None{}:
      fine_step()
    case Some{s}:
      s

def Number.minimum(lo: Maybe<&2, F32>, +x: F32) -> F32:
  match lo:
    case None{}:
      x
    case Some{bound}:
      F32.max(x, bound)

def Number.maximum(hi: Maybe<&2, F32>, +x: F32) -> F32:
  match hi:
    case None{}:
      x
    case Some{bound}:
      F32.min(x, bound)

def Number.decimal(start: Maybe<&2, F32>, +step: F32, +steps: F32, lo: Maybe<&2, F32>, hi: Maybe<&2, F32>) -> String:
  match start:
    case None{}:
      ""
    case Some{x}:
      F32.show(Number.maximum(hi, Number.minimum(lo, (x + step * steps : F32))))

# Use the whole U32 lane, including values that cannot be represented exactly as F32.
def Number.whole_step(left: Bool, +start: Nat, +steps: Nat) -> Nat:
  match left:
    case True{}:
      (start - steps : Nat)
    case False{}:
      Nat.min((start + steps : Nat), U32.to_nat(4294967295))

def Number.whole(start: Maybe<&2, U32>, +steps: F32) -> String:
  match start:
    case None{}:
      ""
    case Some{x}:
      +next = Number.whole_step(F32.is_lt(steps, 0.0), U32.to_nat(x), U32.to_nat(F32.to_u32(F32.abs(steps))))
      U32.show(U32.from_nat(next))

def Number.next(whole: Bool, +start: String, +step: String, +steps: F32, +lo: String, +hi: String) -> String:
  match whole:
    case True{}:
      Number.whole(U32.read(start), steps)
    case False{}:
      Number.decimal(F32.read(start), Number.step_size(F32.read(step)), steps, F32.read(lo), F32.read(hi))

# Relative to the value at the press: moving back restores it without rounding each mouse event.
def dragged(+start: String, +step: String, +whole: Bool, +from: F32, +at: F32, +lo: String, +hi: String) -> String:
  +delta = (at - from : F32)
  +steps = F32.floor((F32.abs(delta) / Pointer.slop() : F32))
  +signed = Bool.pick(F32, F32.is_lt(delta, 0.0), (0.0 - steps : F32), steps)
  Number.next(whole, start, step, signed, lo, hi)

def Number.drag_label(value: Maybe<&2, F32>, decimals: Maybe<&2, U32>, +otherwise: String) -> String:
  match value decimals:
    case Some{x} Some{d}:
      fixed(x, d)
    case _ _:
      otherwise

# Keep the angle the person is dragging on screen until release. The normal Inspector then
# shows the scene's canonical decomposition of the resulting quaternion again.
def drag_label(+value: String, +decimals: String) -> String:
  Number.drag_label(F32.read(value), U32.read(decimals), value)
