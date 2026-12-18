// The script checker (Engine/Source/Programs/script/check.ts): each kind of problem is found, at Bend's place for
// it, and a script that checks has none. The registry (Engine/Source/Programs/project/registry.js) leaves a script
// with a problem out, lists it in problems(), and fails as a command.

import { expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { checkScript } from "../../Engine/Source/Programs/script/check.ts";
import { registryOf } from "../../Engine/Source/Programs/project/registry.js";

const ROOT = join(import.meta.dir, "..", "..");
const HEAD = "import Base\nimport ../../../Engine/Source/Runtime/Engine/Scene/scene.bend as S\n\n";
const START = "def start(+s: S.Scene) -> S.Scene:\n  s\n\n";
const GOOD = HEAD + START + "def update(+s: S.Scene, +dt: F32) -> S.Scene:\n  s\n";

// A system (systems/): start(s) and update(s, dt) over the whole scene.
const check = (text: string) => checkScript("animation", "Mover", text, "systems");

test("a script that keeps the engine's shape has no problem", async () => {
  expect(await check(GOOD)).toBeNull();
});

test("a type error is found where Bend points: line 8, column 3, two characters (dt)", async () => {
  const p = await check(HEAD + START + "def update(+s: S.Scene, +dt: F32) -> S.Scene:\n  dt\n");
  expect(p).toMatchObject({ kind: "type", line: 8, col: 3, len: 2, where: "", text: "expected S.Scene, found F32" });
  expect(p!.text).toContain("F32");
});

test("a syntax error is found where the parser stopped", async () => {
  const p = await check(HEAD + "def start(+s: S.Scene) -> S.Scene:\n  s +\n\n" + "def update(+s: S.Scene, +dt: F32) -> S.Scene:\n  s\n");
  expect(p).toMatchObject({ kind: "syntax", line: 7, col: 1, where: "" });
});

test("a script without update says what the engine calls", async () => {
  const p = await check(HEAD + START);
  expect(p).toMatchObject({ kind: "shape", line: 0 });
  expect(p!.text).toContain("def update(+s: S.Scene, +dt: F32) -> S.Scene");
});

test("an update with the wrong parameters is marked on its def", async () => {
  const p = await check(HEAD + START + "def update(+s: S.Scene) -> S.Scene:\n  s\n");
  expect(p).toMatchObject({ kind: "shape", line: 7, col: 5, len: 6 });
});

test("an import of a file that is not there is an import error, on its line", async () => {
  const p = await check("import Base\nimport ../../../Engine/Source/Runtime/nope.bend as N\n" + GOOD.slice("import Base\n".length));
  expect(p).toMatchObject({ kind: "import", line: 2, text: "no such file: Engine/Source/Runtime/nope.bend" });
});

test("the draft folder is gone after a check", async () => {
  await check(GOOD);
  expect(readdirSync(join(ROOT, "Projects", "animation")).some((dir) => dir.startsWith(`.checking-${process.pid}-`))).toBe(false);
});

test("the registry leaves a script that does not compile out, and lists its problem", async () => {
  const project = mkdtempSync(join(ROOT, "Projects", ".checking-registry-"));
  try {
    const systems = join(project, "systems");
    const scripts = join(project, "scripts");
    mkdirSync(systems);
    mkdirSync(scripts);
    writeFileSync(join(systems, "Zbroken.bend"), HEAD + START + "def update(+s: S.Scene, +dt: F32) -> S.Scene:\n  dt\n");
    writeFileSync(join(systems, "Zgood.bend"), GOOD);
    writeFileSync(join(scripts, "Legacy.bend"), GOOD);
    const reg = await registryOf(project);
    expect(reg.text).toContain("import ./scripts/Legacy.bend as System0");
    expect(reg.text).toContain("import ./systems/Zgood.bend as System1");
    expect(reg.text).not.toContain("Zbroken.bend");
    expect(reg.text).toContain('Pb.Problem{"Zbroken", Pb.kind_of("type"), 8, 3, 2, "expected S.Scene, found F32", ""}');
    expect(reg.problems).toHaveLength(1);
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
});

// A script attached to actors (scripts/): its State, initial(), runs(), start(game_object, script, s), update(game_object, script, s, dt).
const ME = "import Base\nimport ../../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject\nimport ../../../Engine/Source/Runtime/Scripting/script.bend as Script\nimport ../../../Engine/Source/Runtime/Core/vector.bend as V\n\n";
const OBJECT = ME + "type State is Data:\n  State{speed: F32}\n\ndef initial() -> State:\n  State{1.0}\n\ndef runs() -> Script.Runs:\n  Script.both()\n\n" +
  "def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:\n  (game_object, script, s)\n\ndef update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:\n  State{v} = s\n  (GameObject.moved(game_object, V.Vector{(v * dt : F32), 0.0, 0.0}), script, State{v})\n";
const attached = (text: string) => checkScript("animation", "Mover", text);

test("an attached script that keeps its shape has no problem", async () => {
  expect(await attached(OBJECT)).toBeNull();
});

test("a script that defines no start is not asked for one", async () => {
  expect(await attached(OBJECT.replace("def start(+game_object: GameObject.GameObject, +script: Script.Script, +s: State) -> GameObject.GameObject & Script.Script & State:\n  (game_object, script, s)\n\n", ""))).toBeNull();
});

test("an awake that is not what the engine calls is marked on its def", async () => {
  const p = await attached(OBJECT + "\ndef awake(+s: State) -> State:\n  s\n");
  expect(p).toMatchObject({ kind: "shape", line: 22 });
  expect(p!.text).toContain("awake must be def awake(+game_object: GameObject.GameObject, +script: Script.Script, +s: State)");
});

test("an on_create is given the fields alone", async () => {
  expect(await attached(OBJECT + "\ndef on_create(+s: State) -> State:\n  s\n")).toBeNull();
  const p = await attached(OBJECT + "\ndef on_create(+game_object: GameObject.GameObject, +s: State) -> State:\n  s\n");
  expect(p).toMatchObject({ kind: "shape", line: 22 });
  expect(p!.text).toContain("on_create must be def on_create(+s: State) -> State");
});

test("an on_destroy is given the reason", async () => {
  const LIFE = "import ../../../Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend as Life\n";
  const given = "+game_object: GameObject.GameObject, +script: Script.Script, +s: State";
  expect(await attached(OBJECT.replace("import Base\n", "import Base\n" + LIFE) + `\ndef on_destroy(${given}, +why: Life.Reason) -> GameObject.GameObject & Script.Script & State:\n  (game_object, script, s)\n`)).toBeNull();
  const p = await attached(OBJECT + `\ndef on_destroy(${given}) -> GameObject.GameObject & Script.Script & State:\n  (game_object, script, s)\n`);
  expect(p).toMatchObject({ kind: "shape", line: 22 });
  expect(p!.text).toContain("on_destroy must be def on_destroy(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +why: Life.Reason)");
});

test("an on_validate is given the fields and the name of the field that was edited", async () => {
  expect(await attached(OBJECT + "\ndef on_validate(+s: State, +field: String) -> State:\n  s\n")).toBeNull();
  const p = await attached(OBJECT + "\ndef on_validate(+s: State) -> State:\n  s\n");
  expect(p).toMatchObject({ kind: "shape", line: 22 });
  expect(p!.text).toContain("on_validate must be def on_validate(+s: State, +field: String) -> State");
});

// A script that declares its tick functions: ticks(), and the functions it names.
const TICKS = "import ../../../Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend as Tick\n";
const SCAN = "def scan(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:\n  (game_object, script, s)\n";
const DECLARED = "\ndef ticks() -> List<&2, Tick.Function>:\n  [Tick.every(Tick.post_physics(\"scan\"), 0.5)]\n\n";

test("a script that declares its tick functions in ticks() has no problem", async () => {
  expect(await attached(OBJECT.replace("import Base\n", "import Base\n" + TICKS) + DECLARED + SCAN)).toBeNull();
});

test("a function ticks() names that the script does not have is a problem", async () => {
  const p = await attached(OBJECT.replace("import Base\n", "import Base\n" + TICKS) + DECLARED);
  expect(p).toMatchObject({ kind: "shape" });
  expect(p!.text).toContain("the script has no scan; it must have def scan(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32)");
});

test("a field of a kind the engine cannot keep is a shape error on the State's line", async () => {
  const p = await attached(OBJECT.replace("State{speed: F32}", "State{speed: List<F32>}"));
  expect(p).toMatchObject({ kind: "shape", line: 7 });
  expect(p!.text).toContain("F32, U32, Bool, String, V.Vector or Id.Id");
});

test("an attached script without runs says what the engine calls", async () => {
  const p = await attached(OBJECT.replace("def runs() -> Script.Runs:\n  Script.both()\n\n", ""));
  expect(p).toMatchObject({ kind: "shape" });
  expect(p!.text).toContain("def runs() -> Script.Runs");
});

test("an update with the old shape (a system's) is marked on its def", async () => {
  const p = await attached(OBJECT.replace("def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State:\n  State{v} = s\n  (GameObject.moved(game_object, V.Vector{(v * dt : F32), 0.0, 0.0}), script, State{v})", "def update(+s: State, +dt: F32) -> State:\n  s"));
  expect(p).toMatchObject({ kind: "shape", line: 18 });
  expect(p!.text).toContain("def update(+game_object: GameObject.GameObject, +script: Script.Script, +s: State, +dt: F32) -> GameObject.GameObject & Script.Script & State");
});
