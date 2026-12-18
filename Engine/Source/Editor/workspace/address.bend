# The editor page's address: which project and scene it opens, what the Project window shows,
# and the script open in the script editor. Engine/Source/Editor/main.js reads these when the page opens;
# Bend writes them here when the page's address changes (workspace/server.bend).
#
#   ?project=<folder>&scene=<name>&at=<folder shown>&pick=<asset picked>&code=<script open>
#
# A part with nothing to say is left out. A value is written as RFC 3986 writes a query: letters,
# digits and - . _ ~ / as they are, every other character as the bytes of its UTF-8, each as
# %XX.
#
# Limits now:
# - The address is written whole: a part the editor does not know (one added by hand) is not
#   kept.
# - `at` and `pick` are the folder shown and the asset picked when the address is written, not
#   the ones the page opened with.

import Base

def Address.pick(c: Bool, +a: String, +b: String) -> String:
  match c:
    case True{}:
      a
    case False{}:
      b

def Address.pick_char(c: Bool, +a: Char, +b: Char) -> Char:
  match c:
    case True{}:
      a
    case False{}:
      b

# A digit of base 16, in upper case ('0' is 48, 'A' is 65).
def Address.digit(+n: U32) -> Char:
  Address.pick_char(U32.is_lt(n, 10), Char.from_u32((n + 48 : U32)), Char.from_u32((n + 55 : U32)))

# One byte as %XX.
def Address.byte(+b: U32) -> String:
  SCon{'%', SCon{Address.digit((b / 16 : U32)), SCon{Address.digit((b % 16 : U32)), SNil{}}}}

# A byte that goes on in UTF-8: 10xxxxxx, with six bits of the character.
def Address.next(+x: U32) -> String:
  Address.byte((128 + (x % 64 : U32) : U32))

# The bytes of a character in UTF-8 (RFC 3629): one under U+0080, two under U+0800, three under
# U+10000, four above.
def Address.bytes(+x: U32) -> String:
  Address.pick(U32.is_lt(x, 128), Address.byte(x),
    Address.pick(U32.is_lt(x, 2048), Address.byte((192 + (x / 64 : U32) : U32)) ++ Address.next(x),
      Address.pick(U32.is_lt(x, 65536), Address.byte((224 + (x / 4096 : U32) : U32)) ++ Address.next((x / 64 : U32)) ++ Address.next(x),
        Address.byte((240 + (x / 262144 : U32) : U32)) ++ Address.next((x / 4096 : U32)) ++ Address.next((x / 64 : U32)) ++ Address.next(x))))

# Does the character stand as it is?
def Address.plain(+c: Char) -> Bool:
  (Char.is_alpha(c) || Char.is_digit(c) || Char.is_eq(c, '-') || Char.is_eq(c, '.') || Char.is_eq(c, '_') || Char.is_eq(c, '~') || Char.is_eq(c, '/'))

def Address.one(+c: Char) -> String:
  Address.pick(Address.plain(c), SCon{c, SNil{}}, Address.bytes(Char.to_u32(c)))

def Address.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{+h, t}:
      Address.go(t, acc ++ Address.one(h))

# A value as the query writes it.
def encoded(+s: String) -> String:
  Address.go(s, "")

type Part is Data:
  Part{name: String, value: String}

def Address.kept(empty: Bool, +part: String, +rest: List<&2, String>) -> List<&2, String>:
  match empty:
    case True{}:
      rest
    case False{}:
      part <> rest

def Address.parts(ps: List<&2, Part>) -> List<&2, String>:
  match ps:
    case Nil{}:
      Nil{}
    case Part{+n, +v} <> t:
      Address.kept(String.is_empty(v), n ++ "=" ++ encoded(v), Address.parts(t))

# The page's address, relative to the page itself.
def link(+folder: String, +scene: String, +at: String, +pick: String, +code: String) -> String:
  "?" ++ String.join(Address.parts([Part{"project", folder}, Part{"scene", scene}, Part{"at", at}, Part{"pick", pick}, Part{"code", code}]), "&")
