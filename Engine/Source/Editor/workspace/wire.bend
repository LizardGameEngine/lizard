# The wire: what the editor and the dev server say to each other (Engine/Source/Programs/dev.ts), written once.
# The editor's page builds each request with it (server.bend); the dev server reads its port
# here, and writes a script check's answer with it.
#
# A request is an HTTP POST to http://localhost:<port()>/<route>, its body a JSON object
# (json.bend):
#
#   /folder   {folder, path}          make a folder; answers the project's files, one per line
#   /read     {folder, path}          answers a text file's text
#   /create   {folder, files}         write new files, each {path, text}
#   /delete   {folder, path}          remove a file
#   /check    {folder, path, text}    check a script's text; answers a problem (below)
#   /write    {folder, path, text}    write a script that is there already
#   /save     {folder, scene, text}   write a scene's saved file; answers where it went
#
# `folder` is the project's folder (PROJECT.bend knows it); a path is inside it.
#
# A check's answer is plain text: nothing at all when the script checks; or six parts, one per
# line, the last one taking every line that is left:
#
#   kind      syntax, import, type, shape or unfinished (Engine/Source/Runtime/Scripting/problem.bend)
#   line      counted from 1; 0 when Bend gave no place
#   col
#   len       how many characters the error covers
#   where     the module the error is in, or an empty line for the script itself
#   text      what is wrong
#
# Limits now:
# - The dev server is on this machine: the address is localhost and the port is fixed.
# - A number that cannot be read in an answer counts as 0.

import Base
import ./json.bend as Json
import ../../Runtime/Core/text.bend as Text
import ../../Runtime/Scripting/problem.bend as Pb

def port() -> U32:
  3101

def origin() -> String:
  "http://localhost:" ++ U32.show(port())

# The Content-Type of a request's body.
def kind() -> String:
  "application/json"

# ---------- A request's body ----------

type NewFile is Data:
  NewFile{path: String, text: String}

def about(+folder: String, +path: String) -> String:
  Json.object([Json.field("folder", Json.text(folder)), Json.field("path", Json.text(path))])

def with_text(+folder: String, +path: String, +text: String) -> String:
  Json.object([Json.field("folder", Json.text(folder)), Json.field("path", Json.text(path)), Json.field("text", Json.text(text))])

def saving(+folder: String, +scene: String, +text: String) -> String:
  Json.object([Json.field("folder", Json.text(folder)), Json.field("scene", Json.text(scene)), Json.field("text", Json.text(text))])

def Wire.files(fs: List<&2, NewFile>) -> List<&2, String>:
  match fs:
    case Nil{}:
      Nil{}
    case NewFile{+p, +t} <> rest:
      Json.object([Json.field("path", Json.text(p)), Json.field("text", Json.text(t))]) <> Wire.files(rest)

def creating(+folder: String, +files: List<&2, NewFile>) -> String:
  Json.object([Json.field("folder", Json.text(folder)), Json.field("files", Json.list(Wire.files(files)))])

# ---------- A check's answer ----------

# What the dev server writes when the checker found a problem.
def problem(+kind: String, +line: U32, +col: U32, +len: U32, +text: String, +inside: String) -> String:
  String.join([kind, U32.show(line), U32.show(col), U32.show(len), inside, text], "\n")

# Did the checker find a problem?
def found(+answer: String) -> Bool:
  Bool.not(String.is_empty(answer))

def Wire.number(n: Maybe<&2, U32>) -> U32:
  match n:
    case Some{x}:
      x
    case None{}:
      0

# The k-th line (from 0), or "" past the end.
def Wire.line(ls: List<&2, String>, k: Nat) -> String:
  match ls:
    case Nil{}:
      ""
    case h <> t:
      match k:
        case 0n:
          h
        case 1n+p:
          Wire.line(t, p)

# Every line from the k-th on, as one text.
def Wire.rest(ls: List<&2, String>, k: Nat) -> String:
  match ls:
    case Nil{}:
      ""
    case h <> t:
      match k:
        case 0n:
          String.join(h <> t, "\n")
        case 1n+p:
          Wire.rest(t, p)

def Wire.read(+script: String, +ls: List<&2, String>) -> Pb.Problem:
  Pb.Problem{script, Pb.kind_of(Wire.line(ls, 0n)), Wire.number(U32.read(Wire.line(ls, 1n))), Wire.number(U32.read(Wire.line(ls, 2n))), Wire.number(U32.read(Wire.line(ls, 3n))), Wire.rest(ls, 5n), Wire.line(ls, 4n)}

# The problem an answer tells of, for the script of that name.
def read(+script: String, +answer: String) -> Pb.Problem:
  Wire.read(script, Text.lines(answer))
