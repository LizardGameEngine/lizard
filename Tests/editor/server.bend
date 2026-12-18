# Tests of what the editor says to the dev server and to the browser's address
# (Engine/Source/Editor/workspace/server.bend, wire.bend, json.bend, address.bend).
#
# Limits now:
# - A test is checked at a few chosen values, not for every value as a law is.
# - The answers are made here by hand; the dev server's own are tried by driving the page
#   (not part of `bun run check`).

import Base
import ../../node_modules/bend-ui/Web.bend as Web
import ../../Engine/Source/Runtime/Core/transform.bend as Tr
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Renderer/shader/asset.bend as A
import ../../Engine/Source/Runtime/Scripting/problem.bend as Pb
import ../../Engine/Source/Editor/workspace/state.bend as W
import ../../Engine/Source/Editor/workspace/view.bend as Work
import ../../Engine/Source/Editor/workspace/json.bend as Json
import ../../Engine/Source/Editor/workspace/address.bend as Address
import ../../Engine/Source/Editor/workspace/wire.bend as Wire
import ../../Engine/Source/Editor/project/view.bend as Pj
import ../../Engine/Source/Editor/code/code.bend as Cd

type Check is Data:
  Check{name: String, ok: Bool}

def two() -> S.Scene:
  S.scene([S.actor("Box", Tr.identity(), S.Hidden{}), S.actor("Lamp", Tr.identity(), S.Hidden{})])

def state_of(u: Web.Update<W.St, W.Ev>) -> W.St:
  match u:
    case Web.update{next, _}:
      next

def cmd_of(u: Web.Update<W.St, W.Ev>) -> Web.Cmd<W.Ev>:
  match u:
    case Web.update{_, cmd}:
      cmd

def opened() -> W.St:
  state_of(Work.start(two(), False{}, A.none(), ["scenes/Test.bend", "scripts/Mover.bend"], [], False{}, "Test", "test", "Test", [], [], [], []))

def after(+ev: W.Ev, +st: W.St) -> W.St:
  state_of(Work.on_event(ev, st))

# A command's parts: a batch's commands, or the command alone.
def parts(c: Web.Cmd<W.Ev>) -> List<&1, Web.Cmd<W.Ev>>:
  match c:
    case Web.batch{cmds}:
      cmds
    case Web.none{}:
      Nil{}
    case Web.delay{ms, ev}:
      [Web.delay{ms, ev}]
    case Web.store_get{key, some, none}:
      [Web.store_get{key, some, none}]
    case Web.store_set{key, value, ev}:
      [Web.store_set{key, value, ev}]
    case Web.store_del{key, ev}:
      [Web.store_del{key, ev}]
    case Web.post{url, kind, body, ok, fail}:
      [Web.post{url, kind, body, ok, fail}]
    case Web.address{url}:
      [Web.address{url}]
    case Web.load{url, over}:
      [Web.load{url, over}]

# What one command says, in words.
def one(c: Web.Cmd<W.Ev>) -> String:
  match c:
    case Web.post{url, _, body, _, _}:
      String.concat(["post ", url, " ", body, "; "])
    case Web.address{url}:
      String.concat(["address ", url, "; "])
    case Web.load{url, over}:
      String.concat(["load ", url, Bool.pick(String, over, " over", ""), "; "])
    case _:
      ""

def each(cs: List<&1, Web.Cmd<W.Ev>>) -> String:
  match cs:
    case Nil{}:
      ""
    case h <> t:
      String.append(one(h), each(t))

# What an event on a state sends.
def sent(+ev: W.Ev, +st: W.St) -> String:
  each(parts(cmd_of(Work.on_event(ev, st))))

# The events a command's answer makes: `text` through on_ok, or through on_fail.
def one_answer(c: Web.Cmd<W.Ev>, ok: Bool, +text: String) -> List<&2, W.Ev>:
  match c:
    case Web.post{_, _, _, on_ok, on_fail}:
      match ok:
        case True{}:
          [on_ok(text)]
        case False{}:
          [on_fail(text)]
    case _:
      Nil{}

def answers(cs: List<&1, Web.Cmd<W.Ev>>, +ok: Bool, +text: String) -> List<&2, W.Ev>:
  match cs:
    case Nil{}:
      Nil{}
    case h <> t:
      List.append(&2, W.Ev, one_answer(h, ok, text), answers(t, ok, text))

def all(evs: List<&2, W.Ev>, +st: W.St) -> W.St:
  match evs:
    case Nil{}:
      st
    case h <> t:
      all(t, after(h, st))

# The state after `ev`, and after the dev server answered what it sent.
def answered(+ev: W.Ev, +st: W.St, +ok: Bool, +text: String) -> W.St:
  all(answers(parts(cmd_of(Work.on_event(ev, st))), ok, text), after(ev, st))

# What is sent by the events an answer makes.
def then_sent(evs: List<&2, W.Ev>, +st: W.St) -> String:
  match evs:
    case Nil{}:
      ""
    case +h <> t:
      String.append(sent(h, st), then_sent(t, after(h, st)))

def after_answer(+ev: W.Ev, +st: W.St, +ok: Bool, +text: String) -> String:
  then_sent(answers(parts(cmd_of(Work.on_event(ev, st))), ok, text), after(ev, st))

def last_of(ls: List<&2, W.Line>, +so_far: String) -> String:
  match ls:
    case Nil{}:
      so_far
    case W.Line{_, text} <> t:
      last_of(t, text)

# The Console's last line.
def last_line(+st: W.St) -> String:
  last_of(W.log(st), "")

def named(+text: String) -> W.Ev:
  Work.on_input(W.f_name{""}, Web.typed{text})

# A folder named and Create pressed.
def folder_made() -> W.St:
  after(named("Props"), after(W.f_new{"folder"}, opened()))

def code_opened() -> W.St:
  after(W.k_open{"scripts/Mover.bend"}, opened())

def code_read() -> W.St:
  after(W.f_text{"scripts/Mover.bend", "def x"}, code_opened())

def code_typed() -> W.St:
  after(Work.on_input(W.k_typed{""}, Web.typed{"def y"}), after(W.k_checked{"def x", False{}, Cd.no_problem()}, code_read()))

def confirm() -> W.St:
  after(W.f_delete{"Assets/scripts/Mover.bend"}, opened())

def removing() -> W.St:
  after(W.f_delete_confirm{}, confirm())

def problem() -> Pb.Problem:
  Wire.read("Mover", Wire.problem("type", 8, 3, 2, "expected S.Scene,\nfound F32", "Engine/Source/Runtime/Engine/Scene/scene.bend"))

def checks() -> List<&2, Check>:
  [Check{"JSON: a text goes between quotes", String.eq(Json.text("Main"), "\"Main\"")},
   Check{"JSON: a quote, a bar and a line break are written with a bar", String.eq(Json.text("a\"b\\c\nd"), "\"a\\\"b\\\\c\\nd\"")},
   Check{"JSON: a character under U+0020 is written by its number", String.eq(Json.text(String.from_list([Char.from_u32(1), Char.from_u32(31)])), "\"\\u0001\\u001f\"")},
   Check{"JSON: an object of two fields", String.eq(Json.object([Json.field("a", Json.text("x")), Json.field("b", Json.list([Json.text("y"), Json.text("z")]))]), "{\"a\":\"x\",\"b\":[\"y\",\"z\"]}")},
   Check{"address: a path stands as it is", String.eq(Address.encoded("scripts/Mover.bend"), "scripts/Mover.bend")},
   Check{"address: a space and what a query reads as its own are written as bytes", String.eq(Address.encoded("a b&c=d"), "a%20b%26c%3Dd")},
   Check{"address: a letter outside ASCII is the bytes of its UTF-8", String.eq(Address.encoded(String.from_list([Char.from_u32(233)])), "%C3%A9")},
   Check{"address: a part with nothing to say is left out", String.eq(Address.link("water", "Main", "", "", "scripts/Mover.bend"), "?project=water&scene=Main&code=scripts/Mover.bend")},
   Check{"wire: no answer is no problem", Bool.not(Wire.found(""))},
   Check{"wire: a problem written and read is the same problem",
     (U32.is_eq(Pb.line(problem()), 8) && U32.is_eq(Pb.col(problem()), 3) && U32.is_eq(Pb.len(problem()), 2)
       && String.eq(Pb.text(problem()), "expected S.Scene,\nfound F32") && String.eq(Pb.inside(problem()), "Engine/Source/Runtime/Engine/Scene/scene.bend")
       && String.eq(Pb.kind_name(Pb.kind(problem())), "Type error") && String.eq(Pb.script(problem()), "Mover"))},
   Check{"an event that asks nothing sends nothing", String.is_empty(sent(W.a_tab{1}, opened()))},
   Check{"a new folder is asked of the dev server, by its path in the project",
     String.eq(sent(W.f_make{}, folder_made()), "post http://localhost:3101/folder {\"folder\":\"test\",\"path\":\"Props\"}; ")},
   Check{"the folder made: the project's files are the ones answered, and the Console says so",
     String.eq(last_line(answered(W.f_make{}, folder_made(), True{}, "scenes/Test.bend\nProps/")), "Made the folder Props.")},
   Check{"no dev server: the Console says what it needs",
     String.eq(last_line(answered(W.f_make{}, folder_made(), False{}, "Failed to fetch")), "Making a folder needs `bun run dev` (Failed to fetch).")},
   Check{"a script opened: its text is asked for, and the address says which script",
     String.eq(sent(W.k_open{"scripts/Mover.bend"}, opened()),
       "post http://localhost:3101/read {\"folder\":\"test\",\"path\":\"scripts/Mover.bend\"}; address ?project=test&scene=Test&at=Assets&code=scripts/Mover.bend; ")},
   Check{"its text arriving is checked, as it is",
     String.eq(sent(W.f_text{"scripts/Mover.bend", "def \"x\""}, code_opened()), "post http://localhost:3101/check {\"folder\":\"test\",\"path\":\"scripts/Mover.bend\",\"text\":\"def \\\"x\\\"\"}; ")},
   Check{"the checker's answer is the problem the script editor shows",
     Cd.failing(W.code(answered(W.f_text{"scripts/Mover.bend", "def x"}, code_opened(), True{}, Wire.problem("type", 1, 5, 1, "x has no body", ""))))},
   Check{"no answer at all means no problem", Bool.not(Cd.failing(W.code(answered(W.f_text{"scripts/Mover.bend", "def x"}, code_opened(), True{}, ""))))},
   Check{"no dev server: the script editor says what checking needs",
     Cd.failing(W.code(answered(W.f_text{"scripts/Mover.bend", "def x"}, code_opened(), False{}, "Failed to fetch")))},
   Check{"Save of a script writes its text", String.eq(sent(W.k_save{}, code_typed()), "post http://localhost:3101/write {\"folder\":\"test\",\"path\":\"scripts/Mover.bend\",\"text\":\"def y\"}; ")},
   Check{"the script written: the page opens again on it, in this page's place",
     String.eq(after_answer(W.k_save{}, code_typed(), True{}, "Projects/test/scripts/Mover.bend"), "load ?project=test&scene=Test&at=Assets&code=scripts/Mover.bend over; ")},
   Check{"Save's text goes to the dev server with the scene's name",
     String.eq(sent(Work.save_event("saved"), opened()), "post http://localhost:3101/save {\"folder\":\"test\",\"scene\":\"Test\",\"text\":\"saved\"}; ")},
   Check{"the scene saved: the Console says where", String.eq(last_line(answered(Work.save_event("saved"), opened(), True{}, "Projects/test/scenes/saved/Test.bend")), "Saved Projects/test/scenes/saved/Test.bend.")},
   Check{"another scene opens as a new page the browser can come back from",
     String.eq(sent(W.f_open{"Other", False{}}, opened()), "load ?project=test&scene=Other&at=Assets; ")},
   Check{"a delete confirmed is asked of the dev server", String.eq(sent(W.f_delete_confirm{}, confirm()), "post http://localhost:3101/delete {\"folder\":\"test\",\"path\":\"scripts/Mover.bend\"}; ")},
   Check{"while it has not answered no other file can be deleted, and no menu opens",
     (Bool.not(Pj.can_delete(removing(), "Assets/scenes/Test.bend")) && W.removing(W.cut(after(W.f_menu{1.0, 1.0, 1.0, ""}, removing()))))},
   Check{"the file removed: the page opens again without it", String.eq(after_answer(W.f_delete_confirm{}, confirm(), True{}, "scripts/Mover.bend"), "load ?project=test&scene=Test&at=Assets over; ")},
   Check{"the file kept: the Console opens on why, and a file can be deleted again",
     (String.eq(last_line(answered(W.f_delete_confirm{}, confirm(), False{}, "Remove the import in PROJECT.bend first.")), "Remove the import in PROJECT.bend first.")
       && U32.is_eq(W.dock(answered(W.f_delete_confirm{}, confirm(), False{}, "x")), 1)
       && Pj.can_delete(answered(W.f_delete_confirm{}, confirm(), False{}, "x"), "Assets/scripts/Mover.bend"))}]
