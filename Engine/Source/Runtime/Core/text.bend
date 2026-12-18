# Text: a long text walked without filling the stack.
#
# Bend runs a def whose last act is its own call as a loop; any other recursion keeps one call
# open for each step. Base's String.split (and String.lines, which is split at a line break)
# keeps one open for each character, so a text of some 15,000 characters (a script of 400 lines,
# a project's list of files) stops with "Maximum call stack size exceeded" (measured on
# 2026-12-07: 12,000 characters pass, 20,000 do not; Engine/Docs/references/render-r2.md, "Found on the
# way", has the same finding for List.length). lines() below gives what String.lines gives, as a
# loop.
#
# Limits now:
# - Only lines(): the other walks of Base (String.split at another character, List.length) are
#   still Base's, and are used on short texts and lists only.

import Base

def Text.pick(c: Bool, +a: String, +b: String) -> String:
  match c:
    case True{}:
      a
    case False{}:
      b

def Text.pick_list(c: Bool, +a: List<&2, String>, +b: List<&2, String>) -> List<&2, String>:
  match c:
    case True{}:
      a
    case False{}:
      b

def Text.over(xs: List<&2, String>, +acc: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      acc
    case h <> t:
      Text.over(t, h <> acc)

# `line` is the line being read; `done` the lines before it, the last one first.
def Text.go(s: String, +line: String, +done: List<&2, String>) -> List<&2, String>:
  match s:
    case SNil{}:
      Text.over(line <> done, Nil{})
    case SCon{+h, t}:
      Text.go(t, Text.pick(Char.is_eq(h, '\n'), "", line ++ SCon{h, SNil{}}), Text.pick_list(Char.is_eq(h, '\n'), line <> done, done))

# The text's lines: a text that ends in a line break has an empty last line, and an empty text
# is one empty line (as String.lines gives them).
def lines(+s: String) -> List<&2, String>:
  Text.go(s, "", Nil{})
