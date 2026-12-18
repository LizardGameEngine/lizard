# What the workspace asks of the dev server (Engine/Source/Programs/dev.ts) and of the browser's address, and what
# follows each answer. After every event of the workspace, after() says what is sent: Bend-UI's
# driver sends it (Web.bend's post, address and load) and brings the answer back as an event.
#
#   an ask (state.bend's Ask)   folder, read, create, delete, check, write go to the dev server
#                               (wire.bend says how each is written); open loads another scene
#   Save                        Engine/Source/Editor/app.js hands the text to save (n_save), since the scene as
#                               it was before Play is Play's to give (Engine/Source/Runtime/Play/play.bend)
#   the script open changed     the page's address says which (address.bend), so a reload opens
#                               it again
#
# An answer is an event of the workspace (n_saved, n_made, n_removed, n_kept, n_failed, n_load,
# f_text, k_checked); this file says what the state is after each.
#
# After a create or a script's write the page opens again (the dev server has built the editor
# with the new code by the time it answers). After a file is removed too, unless something is not
# saved: then a line in the Console says to reload later.
#
# Limits now:
# - Without `bun run dev` nothing answers: every ask ends as a line in the Console, or as the
#   script editor's problem.
# - An answer that comes after the page left (a load) is lost.
# - A file read that fails says nothing.

import Base
import ../../../../node_modules/bend-ui/Web.bend as Web
import ./state.bend as W
import ./pieces.bend as P
import ./wire.bend as Wire
import ./address.bend as Address
import ../project/view.bend as Pj
import ../project/templates.bend as Tp
import ../code/code.bend as Cd
import ../../Runtime/Scripting/problem.bend as Pb

# ---------- What the state says ----------

def Server.folder(+st: W.St) -> String:
  W.project_folder(W.files(st))

def Server.scene(+st: W.St) -> String:
  W.scene_name(W.cut(st))

def Server.at(+st: W.St) -> String:
  W.at(W.files(st))

# The asset picked, while the Inspector shows it.
def Server.picked(+st: W.St) -> String:
  P.pick_text(W.shows_asset(st), W.picked_path(W.files(st)), "")

# The script open in the script editor, or "".
def Server.code(+st: W.St) -> String:
  P.pick_text(Cd.is_open(W.code(st)), Cd.path(W.code(st)), "")

def unsaved(+st: W.St) -> Bool:
  (W.dirty(st) || Cd.dirty(W.code(st)))

# The page's address as the state has it.
def here(+st: W.St) -> String:
  Address.link(Server.folder(st), Server.scene(st), Server.at(st), Server.picked(st), Server.code(st))

def Server.to(+route: String) -> String:
  Wire.origin() ++ route

# ---------- An ask ----------

type Want is Data:
  Want.Folder{}
  Want.Read{}
  Want.Create{}
  Want.Delete{}
  Want.Open{}
  Want.Check{}
  Want.Write{}
  Want.Nothing{}

def Server.pick_want(c: Bool, +a: Want, +b: Want) -> Want:
  match c:
    case True{}:
      a
    case False{}:
      b

def Server.want(+what: String) -> Want:
  Server.pick_want(String.eq(what, "folder"), Want.Folder{},
  Server.pick_want(String.eq(what, "read"), Want.Read{},
  Server.pick_want(String.eq(what, "create"), Want.Create{},
  Server.pick_want(String.eq(what, "delete"), Want.Delete{},
  Server.pick_want(String.eq(what, "open"), Want.Open{},
  Server.pick_want(String.eq(what, "check"), Want.Check{},
  Server.pick_want(String.eq(what, "write"), Want.Write{}, Want.Nothing{})))))))

def Server.files(fs: List<&2, Tp.Written>) -> List<&2, Wire.NewFile>:
  match fs:
    case Nil{}:
      Nil{}
    case +h <> t:
      Wire.NewFile{Tp.path(h), Tp.text(h)} <> Server.files(t)

# The checker's answer for `text`, or that it could not be asked.
def Server.check(+folder: String, +path: String, +text: String, +name: String) -> Web.Cmd<W.Ev>:
  Web.post{Server.to("/check"), Wire.kind(), Wire.with_text(folder, path, text),
    answer => W.k_checked{text, Wire.found(answer), Wire.read(name, answer)},
    why => W.k_checked{text, True{}, Pb.Problem{name, Pb.Fault.Type{}, 0, 0, 0, "Checking needs `bun run dev` (" ++ why ++ ").", ""}}}

def Server.send(want: Want, +path: String, +st: W.St) -> Web.Cmd<W.Ev>:
  match want:
    case Want.Folder{}:
      Web.post{Server.to("/folder"), Wire.kind(), Wire.about(Server.folder(st), path),
        list => W.n_made{path, list}, why => W.n_failed{"Making a folder", why}}
    case Want.Read{}:
      Web.post{Server.to("/read"), Wire.kind(), Wire.about(Server.folder(st), path),
        text => W.f_text{path, text}, _ => W.a_left{}}
    case Want.Create{}:
      Web.post{Server.to("/create"), Wire.kind(), Wire.creating(Server.folder(st), Server.files(Pj.create_files(st))),
        _ => W.n_load{Address.link(Server.folder(st), Server.scene(st), Pj.created_at(st), Pj.created_file(st), Server.code(st))},
        why => W.n_failed{"Creating", why}}
    case Want.Delete{}:
      Web.post{Server.to("/delete"), Wire.kind(), Wire.about(Server.folder(st), path),
        _ => W.n_removed{path}, why => W.n_kept{why}}
    case Want.Open{}:
      Web.load{Address.link(Server.folder(st), path, Server.at(st), Server.picked(st), Server.code(st)), False{}}
    case Want.Check{}:
      Server.check(Server.folder(st), path, Cd.text(W.code(st)), Cd.name(W.code(st)))
    case Want.Write{}:
      Web.post{Server.to("/write"), Wire.kind(), Wire.with_text(Server.folder(st), path, Cd.text(W.code(st))),
        _ => W.n_load{Address.link(Server.folder(st), Server.scene(st), Server.at(st), Server.picked(st), path)},
        why => W.n_failed{"Saving the script", why}}
    case Want.Nothing{}:
      Web.none{}

# ---------- After an event ----------

def Server.asked(new: Bool, +st: W.St) -> Web.Cmd<W.Ev>:
  match new:
    case True{}:
      Server.send(Server.want(W.ask_what(W.ask(st))), W.ask_path(W.ask(st)), st)
    case False{}:
      Web.none{}

def Server.addressed(changed: Bool, +st: W.St) -> Web.Cmd<W.Ev>:
  match changed:
    case True{}:
      Web.address{here(st)}
    case False{}:
      Web.none{}

# After a file was removed the page opens again without it (and without the script editor, when
# it was the script open), unless something is not saved.
def Server.left(waits: Bool, +st: W.St, +path: String) -> Web.Cmd<W.Ev>:
  match waits:
    case True{}:
      Web.none{}
    case False{}:
      Web.load{Address.link(Server.folder(st), Server.scene(st), Server.at(st), "", P.pick_text(String.eq(Server.code(st), path), "", Server.code(st))), True{}}

# What is sent after `ev` took the state from `before` to `st`.
def after(+ev: W.Ev, +st: W.St, +before: W.St) -> Web.Cmd<W.Ev>:
  match ev:
    case W.n_save{text}:
      Web.post{Server.to("/save"), Wire.kind(), Wire.saving(Server.folder(st), Server.scene(st), text),
        path => W.n_saved{path}, why => W.n_failed{"Saving", why}}
    case W.n_load{url}:
      Web.load{url, True{}}
    case W.n_removed{path}:
      Server.left(unsaved(st), st, path)
    case _:
      Web.batch{[Server.asked(Bool.not(U32.is_eq(W.ask_n(W.ask(st)), W.ask_n(W.ask(before)))), st),
        Server.addressed(Bool.not(String.eq(Server.code(st), Server.code(before))), st)]}

# ---------- The state after an answer ----------

def saved(+st: W.St, +path: String) -> W.St:
  W.logged(st, "info", "Saved " ++ path ++ ".")

def failed(+st: W.St, +what: String, +why: String) -> W.St:
  W.logged(st, "error", what ++ " needs `bun run dev` (" ++ why ++ ").")

def made(+st: W.St, +path: String, +list: String) -> W.St:
  W.logged(Pj.listed(st, list), "info", "Made the folder " ++ path ++ ".")

def Server.told(+st: W.St, +path: String) -> W.St:
  P.pick_st(unsaved(st), W.logged(st, "info", "Deleted " ++ path ++ ". Reload the Project window after finishing your unsaved changes."), st)

def removed(+st: W.St, +path: String) -> W.St:
  Server.told(W.with_cut(st, W.settled(W.cut(st))), path)

# The file stays: the Console opens on why.
def kept(+st: W.St, +why: String) -> W.St:
  W.opened(W.logged(W.with_cut(st, W.settled(W.cut(st))), "error", why), 1)
