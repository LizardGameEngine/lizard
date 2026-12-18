# Pictures of the canvas, taken before and after a change that must not
# alter what is seen (AGENTS.md, "Before a commit"). Engine/Source/Programs/shot.ts opens
# each shot's project in a headless browser, takes the canvas, and asks
# same() whether it matches the stored picture.
#
# A shot is a project (PROJECT.bend's preview slug) at a size in pixels.
# The browser renders with software GL (SwiftShader) and reduce motion on,
# so nothing moves by itself and two runs on one machine give the same
# pixels.
#
# Limits now:
# - The camera is each project's opening camera; a shot cannot name
#   another view yet.
# - Pictures are compared on one machine only (before and after); they
#   are never committed, since GPUs and drivers differ between machines.
# - The size is the canvas's CSS size inside the editor page at the
#   window size below, not a free render size.

import Base
import ../../PROJECT.bend as P

type Check is Data:
  Check{name: String, ok: Bool}

type Shot is Data:
  Shot{project: String, width: U32, height: U32}

# Every project the engine has, at one desktop window size (1280 x 800,
# a common laptop screen in CSS pixels).
def shots() -> List<&2, Shot>:
  [Shot{"water", 1280, 800},
   Shot{"mannequin", 1280, 800},
   Shot{"character", 1280, 800},
   Shot{"animation", 1280, 800},
   Shot{"arena", 1280, 800}]

def project(s: Shot) -> String:
  Shot{p, _, _} = s
  p

def width(s: Shot) -> U32:
  Shot{_, w, _} = s
  w

def height(s: Shot) -> U32:
  Shot{_, _, h} = s
  h

# Two pictures are the same when no pixel differs in any channel (R, G,
# B, A, 0..255). The rule is exact on purpose: before and after run on the
# same machine with the same software renderer, so any difference is the
# change's. A change that is meant to alter the picture shows both
# pictures to the owner instead.
def same(+max_channel_diff: U32, +differing_pixels: U32) -> Bool:
  (U32.is_eq(max_channel_diff, 0) && U32.is_eq(differing_pixels, 0))

# A shot names a project PROJECT.bend knows: preview() of its slug gives
# that project's own folder back (an unknown slug falls back to open()).
def known(+s: String) -> Bool:
  String.eq(P.folder(P.preview(s)), s)

def all_known(xs: List<&2, Shot>) -> Bool:
  match xs:
    case Nil{}:
      True{}
    case h <> t:
      (known(project(h)) && all_known(t))

def checks() -> List<&2, Check>:
  [Check{"every shot names a project PROJECT.bend knows", all_known(shots())},
   Check{"two pictures with no differing pixel are the same", same(0, 0)},
   Check{"one differing pixel makes two pictures different", Bool.not(same(1, 1))}]
