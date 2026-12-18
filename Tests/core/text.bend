# Tests of Engine/Source/Runtime/Core/text.bend: a text's lines, as String.lines gives them, on a text longer
# than Base's own walk can take.
#
# Limits now:
# - A test is checked at a few chosen values, not for every value as a law is.

import Base
import ../../Engine/Source/Runtime/Core/text.bend as Text

type Check is Data:
  Check{name: String, ok: Bool}

# The lines as one text, each between bars, so two lists are the same when their texts are.
def shown(xs: List<&2, String>) -> String:
  match xs:
    case Nil{}:
      ""
    case h <> t:
      String.concat(["|", h, "|", shown(t)])

def same(+a: List<&2, String>, +b: List<&2, String>) -> Bool:
  String.eq(shown(a), shown(b))

def count(xs: List<&2, String>, +n: U32) -> U32:
  match xs:
    case Nil{}:
      n
    case _ <> t:
      count(t, (n + 1 : U32))

# 2,000 lines of 20 characters and a line break: 42,000 characters.
def long() -> String:
  String.repeat("def f() -> U32:    1\n", 2000n)

def checks() -> List<&2, Check>:
  [Check{"an empty text is one empty line", same(Text.lines(""), [""])},
   Check{"a text with no line break is one line", same(Text.lines("a"), ["a"])},
   Check{"a text that ends in a line break has an empty last line", same(Text.lines("a\nb\n"), ["a", "b", ""])},
   Check{"an empty line between two is kept", same(Text.lines("a\n\nb"), ["a", "", "b"])},
   Check{"the same lines as String.lines", same(Text.lines("one\ntwo\n\nfour"), String.lines("one\ntwo\n\nfour"))},
   Check{"a text of 42,000 characters has its 2,001 lines", U32.is_eq(count(Text.lines(long()), 0), 2001)}]
