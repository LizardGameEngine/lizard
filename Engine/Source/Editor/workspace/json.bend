# JSON, written by Bend: the text of what the editor sends to the dev server (wire.bend), as
# RFC 8259 writes a string, an object and an array.
#
#   text(s)          a string: between quotes, with what JSON does not let stand inside written
#                    with a bar (a quote, a bar, and every character under U+0020)
#   object(fields)   {"name":value,...}; each value is JSON already (field(name, value))
#   list(items)      [item,...]; each item is JSON already
#
# A text is walked with what is written so far handed on (Json.go's last act is its own call),
# so a long one (a script, a scene's saved file) does not fill the browser's stack
# (Engine/Docs/references/render-r2.md, "Found on the way").
#
# Limits now:
# - It writes JSON and does not read it: what the dev server answers is plain text (wire.bend).
# - Numbers, true, false and null have no def here: nothing the editor sends has them yet.

import Base

type Field is Data:
  Field{name: String, value: String}

def field(+name: String, +value: String) -> Field:
  Field{name, value}

def Json.pick(c: Bool, +a: String, +b: String) -> String:
  match c:
    case True{}:
      a
    case False{}:
      b

def Json.pick_char(c: Bool, +a: Char, +b: Char) -> Char:
  match c:
    case True{}:
      a
    case False{}:
      b

# A digit of base 16, in lower case ('0' is 48, 'a' is 97).
def Json.digit(+n: U32) -> Char:
  Json.pick_char(U32.is_lt(n, 10), Char.from_u32((n + 48 : U32)), Char.from_u32((n + 87 : U32)))

# The bar and a letter, written backwards (as Json.go keeps what it wrote).
def Json.short(+c: Char) -> String:
  SCon{c, "\\"}

# \u00XX for a character under U+0020, written backwards.
def Json.coded(+x: U32) -> String:
  SCon{Json.digit((x % 16 : U32)), SCon{Json.digit((x / 16 : U32)), "00u\\"}}

# One character as JSON writes it inside a string, backwards.
def Json.piece(+x: U32) -> String:
  Json.pick(U32.is_eq(x, 34), Json.short('"'),
    Json.pick(U32.is_eq(x, 92), Json.short(Char.from_u32(92)),
      Json.pick(U32.is_eq(x, 10), Json.short('n'),
        Json.pick(U32.is_eq(x, 13), Json.short('r'),
          Json.pick(U32.is_eq(x, 9), Json.short('t'),
            Json.pick(U32.is_lt(x, 32), Json.coded(x), SCon{Char.from_u32(x), SNil{}}))))))

def Json.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{h, t}:
      Json.go(t, Json.piece(Char.to_u32(h)) ++ acc)

def text(+s: String) -> String:
  String.reverse(SCon{'"', Json.go(s, "\"")})

def Json.member(+f: Field) -> String:
  Field{n, v} = f
  text(n) ++ ":" ++ v

def Json.members(fs: List<&2, Field>) -> List<&2, String>:
  match fs:
    case Nil{}:
      Nil{}
    case h <> t:
      Json.member(h) <> Json.members(t)

def object(+fields: List<&2, Field>) -> String:
  "{" ++ String.join(Json.members(fields), ",") ++ "}"

def list(+items: List<&2, String>) -> String:
  "[" ++ String.join(items, ",") ++ "]"
