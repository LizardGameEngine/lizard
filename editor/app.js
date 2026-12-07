// The editor: shared by every page that opens a scene (editor/index.html for the
// engine's projects, refs/*/index.html for study-only characters). It puts
// the pieces together and decides nothing: Bend says what the panels show,
// what a key does and how the camera moves; platform/web/ draws the scene
// (gpu-driver.js), reads the keyboard and the pointer (input.js) and runs the
// frames (loop.js).
//
// Only what belongs to the editor lives here: the theme, and the editor's three pages written in
// Bend, mounted with Bend-UI's driver: Editor Defaults (the axis gizmo, the info button and the
// editor's camera: editor/defaults/view.bend), the Transform handles over the scene
// (editor/viewport/transform-view.bend), and the workspace (the toolbar, Hierarchy, Inspector and
// the dock with Project, Console and Animation: editor/workspace/).
//
// Play (engine/play/play.bend) is a session this file holds: the scene being edited, and while
// playing, the copy that runs. What is drawn is the session's shown(); the toolbar's Play, Pause
// and Step (editor/workspace/) change its mode; keys reach it only in Play.
//
// The workspace asks for what a page cannot do by itself, and this file does it with the dev
// server (tools/dev.ts): Save writes the scene's places and rules, a script is checked as it is typed
// and written when saved (editor/code/), a new folder is made in the
// project, a project file is read for the Inspector. How it went is a line in the Console.
//
// What is JavaScript here, and why:
// - Mounting the three pages and handing values between them and the renderer: Bend has no
//   browser backend of its own, so a page's state is kept by Bend-UI's driver, and this file is
//   where the three drivers and the graphics driver meet.
// - Asking the dev server and changing the page's address (post, create, removeFile, check,
//   write, link): Web.bend has no command for the network or for the address
//   (docs/bend-ui-requests.txt). Bend says what to ask (effects.bend's Ask); the answers' texts
//   and what follows them are still written here.
// - The scene's own input (platform/web/input.js, and a drop on the canvas): the canvas is not a
//   node of a Bend page.
//
// Limits now:
// - The Inspector shows the running copy while playing: an edit there changes the copy, and Stop
//   forgets it (as Unity does). A rule's change is kept.
// - removeFile decides in JavaScript what follows a delete (a line in the Console when there is
//   unsaved work, the page loaded again otherwise); it moves to Bend with the network command.

import { theme } from "bend-ui";
import { mount, DRAG } from "bend-ui/web";
import { createKeys } from "bend-ui/keys";
import Keys from "./viewport/keys.bend";
import Scene from "../engine/scene/scene.bend";
import Camera from "../engine/scene/camera.bend";
import Info from "./defaults/view.bend";
import Handles from "./viewport/transform-view.bend";
import "bend-ui/panes";   // Bend-UI's tree rows (panes.css), drawn by the workspace's Hierarchy and Project
import Work from "./workspace/view.bend";
import Effects from "./workspace/effects.bend";
import Files from "./project/files_generated.bend";
import Catalog from "./shaders/catalog_generated.bend";
import Defaults from "./defaults/defaults.bend";
import Play from "../engine/play/play.bend";
import Project from "../PROJECT.bend";
import Select from "./viewport/select.bend";
import Save from "../engine/scene/save.bend";
import { createRenderer, flat } from "../platform/web/gpu-driver.js";
import { createInput } from "../platform/web/input.js";
import { createLoop, fitCanvas } from "../platform/web/loop.js";

// Opens the editor on a scene (a Bend value, engine/scene/scene.bend).
//
// `camera` is where the editor's camera starts (engine/scene/camera.bend; its
// start() when none). `skins` gives, for each figure's skin name, the files
// to draw it with (platform/web/gpu-driver.js says their shape).
export function startEditor(opening, { skins = {}, camera = null, shaders = {}, folder = "", name = "", rules = [], ownRules = false, base = opening,
  project = null, scene: sceneName = "", made = { $: "Nil" }, removed = { $: "Nil" }, at = "", pick = "", problems = { $: "Nil" }, code = "", offers = { $: "Nil" } } = {}) {
  theme({ mode: "dark", radius: "pill" });   // every button and segmented in the layout is a pill

  const canvas = document.getElementById("scene");
  let session = Play.with_rules(Play.edit(opening), rules);
  let scene = opening;
  // The camera drawn: the person's (Editor Defaults keeps it) while editing; in Play it follows
  // the character (Bend's rule).
  const view = () => Play.camera(session, Info.cam(defaults.state));

  // The system asking for reduced motion (ACCESSIBILITY.bend decides what it means, through Editor Defaults).
  const still = matchMedia("(prefers-reduced-motion: reduce)");

  // The frames: Bend says whether a frame changes what is drawn (runs) and what the session
  // becomes (frame): the editor's clock while editing, fixed ticks while playing.
  const loop = createLoop({
    draw: () => { renderer.draw(scene, view()); see(); },
    tick: (dt) => {
      if (Info.flying(defaults.state)) defaults.dispatch(Info.frame_event(dt));
      const reduce = Defaults.reduce_motion(still.matches);
      if (Play.runs(session, reduce)) {
        // The project's scripts run in Play's ticks (PROJECT.bend's frame); a page with no project
        // (refs/) plays with none.
        session = project ? Project.frame(project, session, dt, reduce) : Play.frame(session, dt, reduce);
        moved(Play.shown(session));
        redraw();
      }
    },
  });
  const redraw = loop.redraw;

  const renderer = createRenderer(canvas, opening, { skins, redraw, shaders });
  // Every shown thing gets its place and values again (after Play starts or stops).
  const redrawAll = () => flat(Scene.things(scene)).forEach((_, i) => renderer.edited(scene, i));

  // Editor Defaults: the axis gizmo and the info button, and the camera they show and move. The
  // scene is drawn again after each of its events.
  const defaults = mount(document.getElementById("editor-defaults"), {
    init: () => Info.start(still.matches, camera ?? Camera.start()),
    render: Info.render, on_event: Info.on_event, on_input: Info.on_input,
  }, { adopt: true, changed: redraw });

  // The Transform handles of the selected thing, over the scene: before each picture, and before
  // a press is tried on them, the page gets what it draws from.
  const handles = mount(document.getElementById("transform-gizmo"), { init: Handles.start, render: Handles.render, on_event: Handles.on_event }, { adopt: true });
  const see = () => handles.set(Handles.seen(handles.state, Work.gizmo_target(work.state), Work.transform_tool(work.state), view(), canvas.clientWidth, canvas.clientHeight));

  // The workspace (editor/workspace/view.bend): the toolbar, the Hierarchy, the Inspector and the
  // dock. It is one page written in Bend, drawn on the body around the editor's window; Bend says
  // everything it shows and does. Here it is only mounted, and the scene goes back and forth.
  // What follows a change of its state (a shader to try, Play's mode, Save) is Bend's to say too:
  // editor/workspace/effects.bend.
  const SERVER = "http://localhost:3101";
  const post = (route, body) => fetch(SERVER + route, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ folder, ...body }) })
    .then(async (r) => { const text = await r.text(); if (!r.ok) throw new Error(text); return text; });
  const say = (tone, text) => work.dispatch(Work.log_event(tone, text));
  const offline = (what) => (e) => say("error", `${what} needs \`bun run dev\` (${e.message}).`);

  const work = mount(document.body, {
    init: () => Work.start(scene, still.matches, Catalog.of(folder), Files.of(folder), rules, ownRules, name, folder, sceneName, made, removed, problems, offers),
    render: Work.render, on_event: Work.on_event, on_input: Work.on_input,
  }, {
    adopt: true,
    // What an event's change of state asks of the page is Bend's to say
    // (editor/workspace/effects.bend): here each effect is carried out, in the order given.
    changed: (st, before) => run(Effects.after(st, before, Work.scene(st) === scene, Work.rules(st) === Work.rules(before)), st, before),
  });

  function run(effects, st, before) {
    for (let l = effects; l.$ === "Con"; l = l.tail) carry[l.head.$](l.head, st, before);
  }
  // The scene `next` is the one Play edits and the renderer draws: thing i of it changed.
  const take = (next, i) => { session = Play.with_scene(session, next); scene = next; renderer.edited(scene, i); redraw(); };
  const carry = {
    Redraw: () => redraw(),
    // Save: Bend writes the scene's saved file (editor/hierarchy/make.bend's save_text); the dev
    // server writes it where Bend says (tools/dev.ts).
    Save: (_, st) => post("/save", { scene: sceneName, text: Work.save_text(st, base, Play.edited(session)) }).then((path) => say("info", `Saved ${path}.`), offline("Saving")),
    // What the page asked: a folder made, a file read, created or deleted, a scene opened, a
    // script checked or written.
    Ask: ({ what, path }, st) => asked[what]?.(path, st),
    // The script open stays in the page's address, so a reload (after Save) opens it again.
    Address: ({ code }) => history.replaceState(null, "", link({ code })),
    Rules: (_, st) => { session = Play.with_rules(session, Work.rules(st)); },
    // A project whose script does not compile stays in Edit (PROJECT.bend's to_mode).
    Mode: ({ step }, st) => {
      session = project ? Project.to_mode(project, session, Work.play_mode(st)) : Play.to_mode(session, Work.play_mode(st));
      if (step) session = project ? Project.step(project, session) : Play.step(session);
      moved(Play.shown(session));
      redrawAll();
      redraw();
    },
    // A thing made or deleted: the scene's list changed, and every thing is uploaded again.
    Rebuild: (_, st) => { session = Play.with_scene(session, Work.scene(st)); scene = Work.scene(st); renderer.rebuild(scene); redraw(); },
    // The selected thing got another shader: the renderer says what is wrong with it, and Bend
    // what follows (the thing is edited, or the state before comes back with the problem).
    Shader: ({ i }, st, before) => run(Effects.tried(i, renderer.edited(Work.scene(st), i)), st, before),
    Refused: ({ i, problem }, st, before) => { renderer.edited(scene, i); work.set(Work.failed(before, Work.shader_of(st), problem)); },
    Edited: ({ i }, st) => take(Work.scene(st), i),
  };
  const asked = {
    folder: (path) => post("/folder", { path }).then((list) => { work.dispatch(Work.listed_event(list)); say("info", `Made the folder ${path}.`); }, offline("Making a folder")),
    read: (path) => post("/read", { path }).then((text) => work.dispatch(Work.text_event(path, text)), () => {}),
    create: (_, st) => create(st),
    delete: (path) => removeFile(path),
    open: (path) => location.assign(link({ scene: path })),
    check: (path, st) => check(path, Work.code_text(st)),
    write: (path, st) => write(path, Work.code_text(st)),
  };

  // This page's address with some of its parameters changed (an empty value drops one).
  function link(change) {
    const params = new URLSearchParams(location.search);
    for (const [k, v] of Object.entries(change)) v ? params.set(k, v) : params.delete(k);
    return `${location.pathname}?${params}`;
  }

  // These mutations answer after the new bundle is available at the same address.
  // Create opens the new file in its folder.
  function create(st) {
    const files = [];
    for (let l = Work.create_files(st); l.$ === "Con"; l = l.tail) files.push({ path: Work.file_path(l.head), text: Work.file_text(l.head) });
    const shown = link({ at: Work.created_at(st), pick: Work.created_file(st) });
    post("/create", { files }).then(() => { location.replace(shown); }, offline("Creating"));
  }

  let removingFile = false;
  async function removeFile(path) {
    if (removingFile) return;
    removingFile = true;
    try {
      await post("/delete", { path });
      const latest = work.state;
      if (Work.unsaved(latest)) {
        say("info", `Deleted ${path}. Reload the Project window after finishing your unsaved changes.`);
        return;
      }
      const code = Work.code_path(latest);
      location.replace(link({ at: Work.project_at(latest), pick: "", code: code === path ? "" : code }));
    } catch (error) {
      say("error", error.message);
      work.dispatch(Work.console_event());
    } finally {
      removingFile = false;
    }
  }

  // The script editor (editor/code/): the text goes to Bend's checker (the dev server's /check,
  // tools/script/check.ts), and its answer back to Bend, with the text it was for. Without the
  // dev server, the answer says so.
  function check(path, text) {
    const answer = (p) => work.dispatch(Work.checked_event(text, !!p, p?.kind ?? "type", p?.line ?? 0, p?.col ?? 0, p?.len ?? 0, p?.text ?? "", p?.where ?? "", work.state));
    post("/check", { path, text }).then((t) => answer(JSON.parse(t)), (e) => answer({ text: `Checking needs \`bun run dev\` (${e.message}).` }));
  }

  // Save opens the script again after the compiler has checked it.
  function write(path, text) {
    post("/write", { path, text }).then(() => { location.replace(link({ code: path })); }, offline("Saving the script"));
  }

  // A script dragged from the Project window and let go on the scene: the canvas is not a node of
  // a Bend page, so its drop is read here, as its pointer is (platform/web/input.js), and Bend says
  // what was under it. A drop on a thing's row or on the Inspector is the workspace's own event.
  canvas.addEventListener("dragover", (e) => { if (e.dataTransfer?.types.includes(DRAG)) e.preventDefault(); });
  canvas.addEventListener("drop", (e) => {
    if (!e.dataTransfer?.types.includes(DRAG)) return;
    e.preventDefault();
    const { left, top, width, height } = canvas.getBoundingClientRect();
    work.dispatch(Work.script_drop_at(work.state, view(), e.clientX - left, e.clientY - top, width, height, e.dataTransfer.getData(DRAG)));
  });

  // The page opened on a file just made: the Project window shows its folder, and it.
  if (at) work.dispatch(Work.go_event(at));
  if (pick) work.dispatch(Work.pick_event(pick));
  // The page opened on a script (?code=, after its Save or a reload): the script editor opens it.
  if (code) work.dispatch(Work.code_event(code));

  // The scene or the selection changed outside the page: it gets them, and is drawn again when
  // asked (`draw`), or when Bend says it shows a time that moves every frame.
  function follow(next, selected, draw) {
    const st = Work.follow(work.state, next, selected);
    work.set(st, { render: draw || Work.draws_frames(st) });
    if (draw) redraw();
  }
  still.addEventListener("change", () => { work.dispatch(Work.motion_event(still.matches)); defaults.dispatch(Info.motion_event(still.matches)); });
  // The scene moved on outside the page (a tick, the clock, Play or Stop): it gets it, and draws
  // it at its next event (the Inspector's fields are not drawn again every frame).
  const moved = (next) => {
    scene = next;
    follow(scene, Work.selected(work.state), false);
  };

  // Shortcuts: the editor's keymap and what each view looks from are editor/viewport/keys.bend.
  {
    const handlers = {};
    for (let l = Keys.keymap(); l.$ === "Con"; l = l.tail) {
      const action = l.head.action;
      handlers[action] = () => defaults.dispatch(Info.shortcut_event(action));
    }
    createKeys(Keys.keymap(), handlers);
  }

  loop.start();

  // Keys go to the session (heard only in Play); a drag and the wheel on the scene go to the
  // camera (editor/defaults/view.bend: drag orbits, right-drag or Shift-drag pans, the wheel zooms).
  createInput(canvas, {
    key: (code, down) => {
      session = Play.key(session, code, down);
      if (!down) return;
      const action = Work.gizmo_key(work.state, code);
      if (action.$ === "Some") work.dispatch(action.value);
    },
    focus: (on) => { session = Play.focus(session, on); },
    // A press goes to the Transform handles first: when one takes it, the drag is its own, and
    // each move is the thing's new Transform for the workspace.
    press: (x, y) => {
      see();
      handles.dispatch(Handles.press_event(x, y));
      if (!Handles.holding(handles.state)) return null;
      return {
        move: (px, py) => { const ev = Handles.moved(handles.state, px, py); if (ev.$ === "Some") work.dispatch(ev.value); },
        end: () => handles.dispatch(Handles.release_event()),
      };
    },
    drag: (dx, dy, pan) => defaults.dispatch(Info.turn_event(dx, dy, pan, canvas.clientHeight)),
    wheel: (dy) => defaults.dispatch(Info.zoom_event(dy)),
    // A click: while editing it selects the thing under it (editor/viewport/select.bend); while
    // playing it is the scene's to answer (engine/play/play.bend's click, the rules).
    release: (x0, y0, x, y) => {
      const w = canvas.clientWidth, h = canvas.clientHeight;
      if (!Play.is_editing(session)) { session = Play.click(session, view(), x0, y0, x, y, w, h); return; }
      const now = Work.selected(work.state);
      const i = Select.picked(scene, view(), x0, y0, x, y, w, h, now);
      if (i === now) return;
      follow(scene, i, true);
    },
  });

  fitCanvas(canvas, redraw);
}
