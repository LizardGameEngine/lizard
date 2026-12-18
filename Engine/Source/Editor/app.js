// The editor: shared by every page that opens a scene (Engine/Source/Editor/index.html for the
// engine's projects, refs/*/index.html for study-only characters). It puts
// the pieces together and decides nothing: Bend says what the panels show,
// what a key does and how the camera moves; Engine/Source/Runtime/Platform/Web/ draws the scene
// (gpu-driver.js), reads the keyboard and the pointer (input.js) and runs the
// frames (loop.js).
//
// Only what belongs to the editor lives here: the theme, and the editor's three pages written in
// Bend, mounted with Bend-UI's driver: Editor Defaults (the axis gizmo, the info button and the
// editor's camera: Engine/Source/Editor/defaults/view.bend), the Transform handles over the scene
// (Engine/Source/Editor/viewport/transform-view.bend), and the workspace (the toolbar, Hierarchy, Inspector and
// the dock with Project, Console and Animation: Engine/Source/Editor/workspace/).
//
// Play (Engine/Source/Runtime/Play/play.bend) is a session this file holds: the scene being edited, and while
// playing, the copy that runs. What is drawn is the session's shown(); the toolbar's Play, Pause
// and Step (Engine/Source/Editor/workspace/) change its mode; keys reach it only in Play.
//
// What the workspace asks of the dev server (Engine/Source/Programs/dev.ts) and of the page's address is not
// here: Bend says it (Engine/Source/Editor/workspace/server.bend) and Bend-UI's driver sends it and brings the
// answer back (Web.bend's post, address and load).
//
// What is JavaScript here, and why:
// - Mounting the three pages and handing values between them and the renderer: Bend has no
//   browser backend of its own, so a page's state is kept by Bend-UI's driver, and this file is
//   where the three drivers and the graphics driver meet.
// - Holding Play's session, and so handing Save the scene as it was before Play: the frames come
//   from Engine/Source/Runtime/Platform/Web/loop.js, and each one is a Bend function of the session.
// - The scene's own input (Engine/Source/Runtime/Platform/Web/input.js, and a drop on the canvas): the canvas is not a
//   node of a Bend page.
//
// Limits now:
// - The Inspector shows the running copy while playing: an edit there changes the copy, and Stop
//   forgets it (as Unity does). A rule's change is kept.

import { theme } from "bend-ui";
import { mount, DRAG } from "bend-ui/web";
import { createKeys } from "bend-ui/keys";
import Keys from "./viewport/keys.bend";
import Scene from "../Runtime/Engine/Scene/scene.bend";
import Camera from "../Runtime/Engine/Scene/camera.bend";
import Info from "./defaults/view.bend";
import Handles from "./viewport/transform-view.bend";
import "bend-ui/panes";   // Bend-UI's tree rows (panes.css), drawn by the workspace's Hierarchy and Project
import Work from "./workspace/view.bend";
import Effects from "./workspace/effects.bend";
import Validate from "./inspector/validate.bend";
import Files from "./project/files_generated.bend";
import Catalog from "./shaders/catalog_generated.bend";
import Defaults from "./defaults/defaults.bend";
import Play from "../Runtime/Play/play.bend";
import Project from "../../../PROJECT.bend";
import Save from "../Runtime/Engine/Scene/save.bend";
import { createRenderer, flat } from "../Runtime/Platform/Web/gpu-driver.js";
import { createInput } from "../Runtime/Platform/Web/input.js";
import { createLoop, fitCanvas } from "../Runtime/Platform/Web/loop.js";
import { installNumberDrag } from "./inspector/number-drag.js";

// Opens the editor on a scene (a Bend value, Engine/Source/Runtime/Engine/Scene/scene.bend).
//
// `camera` is where the editor's camera starts (Engine/Source/Runtime/Engine/Scene/camera.bend; its
// start() when none). `skins` gives, for each figure's skin name, the files
// to draw it with (Engine/Source/Runtime/Platform/Web/gpu-driver.js says their shape).
export function startEditor(opening, { skins = {}, camera = null, shaders = {}, folder = "", name = "", rules = [], ownRules = false, base = opening,
  project = null, scene: sceneName = "", made = { $: "Nil" }, removed = { $: "Nil" }, at = "", pick = "", problems = { $: "Nil" }, code = "", offers = { $: "Nil" }, tagOptions = { $: "Nil" } } = {}) {
  theme({ mode: "dark", radius: "pill" });   // every button and segmented in the layout is a pill

  // The system asking for reduced motion (ACCESSIBILITY.bend decides what it means, through Editor Defaults).
  const still = matchMedia("(prefers-reduced-motion: reduce)");
  const initial = Work.start_with_tags(opening, still.matches, Catalog.of(folder), Files.of(folder), rules, ownRules, name, folder, sceneName, made, removed, problems, offers, base, tagOptions);
  let scene = Work.scene(initial.state);
  const canvas = document.getElementById("scene");
  let session = Play.with_rules(Play.edit(scene), rules);
  // The camera drawn: the person's (Editor Defaults keeps it) while editing; in Play it follows
  // the character (Bend's rule).
  const view = () => Play.camera(session, Info.cam(defaults.state));

  // The frames: Bend says whether a frame changes what is drawn (runs) and what the session
  // becomes (frame): the editor's clock while editing, fixed ticks while playing.
  const loop = createLoop({
    draw: () => { renderer.draw(Work.viewport_scene(work.state, scene), view()); see(); },
    tick: (dt) => {
      if (Info.flying(defaults.state)) defaults.dispatch(Info.frame_event(dt));
      const reduce = Defaults.reduce_motion(still.matches);
      // The project's scripts run in Play's frame (PROJECT.bend's frame, then its looked, which
      // moves the camera and ends the frame); a page with no project (refs/) plays with none.
      const runs = Play.runs(session, reduce);
      const began = performance.now();
      if (runs) session = project ? Project.frame(project, session, dt, reduce) : Play.frame(session, dt, reduce);
      session = project ? Project.looked(project, session, Info.cam(defaults.state), dt, reduce) : Play.looked(session, Info.cam(defaults.state), dt, reduce);
      if (runs) {
        // How long that took is read like dt: whether it is too long is Bend's rule
        // (Engine/Source/Runtime/Play/authority.bend).
        session = Play.took(session, (performance.now() - began) / 1000, dt);
        moved(Play.shown(session));
        redraw();
      }
      if (Play.camera_moves(session)) redraw();
    },
  });
  const redraw = loop.redraw;

  const renderer = createRenderer(canvas, scene, { skins, redraw, shaders });
  // Every shown actor gets its place and values again (after Play starts or stops).
  const redrawAll = () => flat(Scene.actors(scene)).forEach((_, i) => renderer.edited(scene, i));

  // Editor Defaults: the axis gizmo and the info button, and the camera they show and move. The
  // scene is drawn again after each of its events.
  const defaults = mount(document.getElementById("editor-defaults"), {
    init: () => Info.start(still.matches, camera ?? Camera.start()),
    render: Info.render, on_event: Info.on_event, on_input: Info.on_input,
  }, { adopt: true, changed: redraw });

  // The Transform handles of the selected actor, and its Collider's outline, over the scene: before each picture, and before
  // a press is tried on them, the page gets what it draws from.
  const handles = mount(document.getElementById("transform-gizmo"), { init: Handles.start, render: Handles.render, on_event: Handles.on_event }, { adopt: true });
  const see = () => handles.set(Handles.seen(handles.state, Work.gizmo_target(work.state), Work.transform_tool(work.state), Work.outlined(work.state), view(), canvas.clientWidth, canvas.clientHeight));

  // The workspace (Engine/Source/Editor/workspace/view.bend): the toolbar, the Hierarchy, the Inspector and the
  // dock. It is one page written in Bend, drawn on the body around the editor's window; Bend says
  // everything it shows and does. Here it is only mounted, and the scene goes back and forth.
  // What follows a change of its state (a shader to try, Play's mode, Save) is Bend's to say too:
  // Engine/Source/Editor/workspace/effects.bend.

  let numberDragOrigin = null;
  const work = mount(document.body, {
    init: () => initial,
    render: Work.render,
    // After an event, a script's field it edited goes through the script's on_validate
    // (Engine/Source/Editor/inspector/validate.bend); a page with no project has no script.
    on_event: (event, state) => {
      const next = numberDragOrigin ? Work.inspector_drag_event(event, state, numberDragOrigin) : Work.on_event(event, state);
      return project ? Validate.validated(project, next, state) : next;
    },
    on_input: Work.on_input,
  }, {
    adopt: true,
    // What an event's change of state asks of the page is Bend's to say
    // (Engine/Source/Editor/workspace/effects.bend): here each effect is carried out, in the order given.
    changed: updateWorkspace,
  });

  function updateWorkspace(st, before) {
    run(Effects.after(st, before, Work.scene(st) === scene, Work.rules(st) === Work.rules(before)), st, before);
  }

  const numberDrag = installNumberDrag(work, (input, value, origin) => {
    numberDragOrigin = origin;
    try {
      input.value = value;
      input.dispatchEvent(new Event("change", { bubbles: true }));
    } finally {
      numberDragOrigin = null;
    }
  }, (origin) => {
    const before = work.state;
    work.set(origin);
    updateWorkspace(origin, before);
  });

  // Bend-UI's click event carries no modifiers. Forward them for the Hierarchy's row buttons.
  document.body.addEventListener("click", (e) => {
    const label = e.target.closest("[data-hierarchy-index]");
    if (!label) return;
    document.getElementById(Work.hierarchy_tree_id())?.focus({ preventScroll: true });
    const action = Work.modified_pick(label.dataset.hierarchyIndex, e.ctrlKey || e.metaKey, e.shiftKey);
    if (action.$ !== "Some") return;
    e.preventDefault();
    e.stopPropagation();
    work.dispatch(action.value);
  }, true);

  // Carry out Bend's field commands and cancel the browser's default action for editor shortcuts.
  document.body.addEventListener("keydown", (e) => {
    if (!e.isComposing && numberDrag.cancel(e.key)) {
      e.preventDefault();
      e.stopPropagation();
      return;
    }
    if (e.target.matches?.("[data-inspector-tag-input]")) {
      if (e.isComposing) e.stopPropagation();
      else if (Work.inspector_key(e.key)) e.preventDefault();
      return;
    }
    if (e.isComposing) return;
    if (e.target.matches?.("[data-inspector-edit]")) {
      const action = Work.inspector_key(e.key);
      if (!action) return;
      e.preventDefault();
      e.stopPropagation();
      if (action === "cancel") e.target.value = e.target.defaultValue;
      e.target.blur();
      return;
    }
    const tree = document.getElementById(Work.hierarchy_tree_id());
    if (!tree?.contains(e.target)) return;
    const action = Work.hierarchy_shortcut(work.state, e.key, e.ctrlKey, e.metaKey, e.shiftKey, e.altKey);
    if (action.$ !== "Some") return;
    e.preventDefault();
    e.stopPropagation();
    if (!e.repeat) work.dispatch(action.value);
  }, true);

  function run(effects, st, before) {
    for (let l = effects; l.$ === "Con"; l = l.tail) carry[l.head.$](l.head, st, before);
  }
  // The scene `next` is the one Play edits and the renderer draws: actor i of it changed.
  const take = (next, i) => { session = Play.with_scene(session, next); scene = next; renderer.edited(scene, i); redraw(); };
  const carry = {
    FocusControl: ({ id, select }) => {
      const control = document.getElementById(id);
      control?.focus();
      if (select) control?.select();
    },
    Redraw: () => redraw(),
    // Save: Bend writes the scene's saved file (Engine/Source/Editor/hierarchy/make.bend's save_text) from the
    // scene as it was before Play, and the page sends it to the dev server (server.bend).
    Save: (_, st) => work.dispatch(Work.save_event(Work.save_text(st, base, Play.edited(session)))),
    Rules: (_, st) => { session = Play.with_rules(session, Work.rules(st)); },
    // A project whose script does not compile stays in Edit (PROJECT.bend's to_mode).
    Mode: ({ step }, st) => {
      session = project ? Project.to_mode(project, session, Work.play_mode(st)) : Play.to_mode(session, Work.play_mode(st));
      if (step) session = project ? Project.step(project, session) : Play.step(session);
      moved(Play.shown(session));
      redrawAll();
      redraw();
    },
    // An actor made or deleted: the scene's list changed, and every actor is uploaded again.
    Rebuild: (_, st) => { session = Play.with_scene(session, Work.scene(st)); scene = Work.scene(st); renderer.rebuild(scene); redraw(); },
    // The selected actor got another shader: the renderer says what is wrong with it, and Bend
    // what follows (the actor is edited, or the state before comes back with the problem).
    Shader: ({ i }, st, before) => run(Effects.tried(i, renderer.edited(Work.scene(st), i)), st, before),
    Refused: ({ i, problem }, st, before) => { renderer.edited(scene, i); work.set(Work.failed(before, Work.shader_of(st), problem)); },
    Edited: ({ i }, st) => take(Work.scene(st), i),
  };
  // A script dragged from the Project window and let go on the scene: the canvas is not a node of
  // a Bend page, so its drop is read here, as its pointer is (Engine/Source/Runtime/Platform/Web/input.js), and Bend says
  // what was under it. A drop on an actor's row or on the Inspector is the workspace's own event.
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

  // Shortcuts: the editor's keymap and what each view looks from are Engine/Source/Editor/viewport/keys.bend.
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
  // camera (Engine/Source/Editor/defaults/view.bend: drag orbits, right-drag or Shift-drag pans, the wheel zooms).
  createInput(canvas, {
    key: (code, down) => {
      session = Play.key(session, code, down);
      if (!down) return;
      const action = Work.gizmo_key(work.state, code);
      if (action.$ === "Some") work.dispatch(action.value);
    },
    focus: (on) => { session = Play.focus(session, on); },
    // A press goes to the Transform handles first: when one takes it, the drag is its own, and
    // each move is the actor's new Transform for the workspace.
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
    // A click: while editing it selects the actor under it (Engine/Source/Editor/viewport/select.bend); while
    // playing it is the scene's to answer (Engine/Source/Runtime/Play/play.bend's click, the rules).
    release: (x0, y0, x, y) => {
      const w = canvas.clientWidth, h = canvas.clientHeight;
      if (!Play.is_editing(session)) { session = Play.click(session, view(), x0, y0, x, y, w, h); return; }
      const now = Work.selected(work.state);
      const i = Work.viewport_picked(work.state, view(), x0, y0, x, y, w, h);
      if (i === now) return;
      follow(scene, i, true);
    },
  });

  fitCanvas(canvas, redraw);
}
