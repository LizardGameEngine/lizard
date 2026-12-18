// Each project's registry: its scenes and its scripts, as Bend (Projects/<name>/project_generated.bend).
//
// A Bend import is fixed: a module nobody imports does not exist for the compiler, so a new scene or
// script must be imported somewhere before it can open or run. Bevy has the same rule ("all systems
// you want to run must be added ... in the App ahead of time") and warns that forgetting one is a
// common mistake. This file removes the mistake: it lists Projects/<name>/scenes/*.bend,
// Projects/<name>/systems/*.bend and Projects/<name>/scripts/*.bend and writes the module that
// imports them all, so a file in one of those folders is in the project. From messages.bend it
// writes messages_generated.bend (Engine/Source/Programs/script/shape.js). `bun run dev`, `check`, `build` and
// `export` write them; the dev server writes them again after the editor creates a scene or a script.
//
// What the registry gives (PROJECT.bend calls it for each project):
//   scenes()             the scenes' names, by file name
//   opened(name)         the scene as it opens: its code, minus the actors deleted in the editor,
//                        plus the actors made in it (Projects/prefabs.bend), at the places and with
//                        the tags, parts and attached scripts saved, every attachment's fields over its
//                        script's defaults
//   rules(name)          its rules: the saved ones when the editor saved its own, the code's otherwise
//   own_rules, made, removed   what its saved file holds (empty when it has none yet)
//   start(s), update(s, dt)    every system's, in file-name order (Engine/Source/Runtime/Play/game.bend runs them)
//   call(name, c, game_object, script, v)   one call of the attached script with that name: a stage
//                              of its life or one of its tick functions (Engine/Source/Runtime/Engine/Lifecycle/
//                              scheduler.bend makes it), from the code shape.js writes
//   declared(name)             the tick functions that script declares
//   scripts(), defaults(name), runs(name)   the attached scripts, a new attachment's fields, and
//                              where each runs (the Inspector's Add Component > Script)
//   problems()                 every script or system that does not compile, where, and what Bend
//                              said (Engine/Source/Runtime/Scripting/problem.bend)
//
// Every script is checked first (Engine/Source/Programs/script/check.ts). One that does not compile is left out of
// the imports, so the rest of the project compiles and the editor still opens on it; its problem
// is in problems(), which stops Play (Engine/Source/Runtime/Play/play.bend's to_mode_checked) and the Console
// says. Run as a command (`bun run build`, `bun run check`, export), a problem fails it: a game is
// never built without one of its scripts.
//
// Limits now:
// - The scripts run in the order of their file names, as Unity runs scripts in an order it does
//   not promise unless Script Execution Order sets one; here the order is fixed and written.
// - A scene or script whose file name is not a word (letters, digits, _) is left out, with a line
//   in the server's output: its name becomes a Bend name.
// - Every script is checked each time the registry is written (about a second each), as the
//   engine it uses may have changed; nothing is cached.
// - Scenes are not checked here: a scene that does not compile still stops the page.

import { existsSync, readdirSync, readFileSync, renameSync, statSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { checkScript, scriptContract } from "../script/check.ts";
import { fieldsOf, hooksOf, messagesOf, mailText, stateCode } from "../script/shape.js";

// A Bend string literal (Bend's escapes: \n \t \r \0 \\ \' \" \u{...}).
const bendString = (s) => '"' + [...s].map((c) => {
  if (c === "\\") return "\\\\";
  if (c === '"') return '\\"';
  if (c === "\n") return "\\n";
  if (c === "\t") return "\\t";
  if (c === "\r") return "\\r";
  const n = c.codePointAt(0);
  return n < 32 || n === 127 ? `\\u{${n.toString(16)}}` : c;
}).join("") + '"';

const WORD = /^[A-Za-z][A-Za-z0-9_]*$/;

function names(dir, suffix) {
  if (!existsSync(dir)) return [];
  return readdirSync(dir).filter((f) => f.endsWith(suffix) && statSync(join(dir, f)).isFile())
    .map((f) => f.slice(0, -suffix.length))
    .filter((n) => { if (WORD.test(n)) return true; console.warn(`[${dir}] ${n}${suffix} is left out: its name must be a word`); return false; })
    .sort();
}

const quote = (s) => JSON.stringify(s);

// One def that picks by the scene's place: case 0 .. n-1, and the default.
function byIndex(name, type, cases, none) {
  let out = `def ${name}(+i: U32) -> ${type}:\n  match i:\n`;
  cases.forEach((c, i) => { out += `    case ${i}:\n      ${c}\n`; });
  return out + `    case _:\n      ${none}\n`;
}

// The project's scripts of one kind, each with its problem (null when it compiles).
async function checked(dir, folder, location) {
  const out = [];
  for (const n of names(join(dir, location), ".bend")) {
    const text = readFileSync(join(dir, location, `${n}.bend`), "utf8");
    out.push({ name: n, location, kind: scriptContract(location, text), text, problem: await checkScript(folder, n, text, location) });
  }
  return out;
}

function problemText(name, p) {
  return `Pb.Problem{${bendString(name)}, Pb.kind_of(${bendString(p.kind)}), ${p.line}, ${p.col}, ${p.len}, ${bendString(p.text)}, ${bendString(p.where)}}`;
}

// The project's messages_generated.bend (Engine/Source/Programs/script/shape.js's mailText), from its messages.bend;
// a messages.bend that cannot be read is a problem, as a script's is.
function writeMail(dir) {
  const src = join(dir, "messages.bend"), out = join(dir, "messages_generated.bend");
  if (!existsSync(src)) return null;
  const r = messagesOf(readFileSync(src, "utf8"));
  if (r.error) return { kind: "shape", line: 0, col: 0, len: 0, text: r.error, where: "" };
  const text = mailText(r.messages);
  if (!existsSync(out) || readFileSync(out, "utf8") !== text) writeFileSync(out, text);
  return null;
}

// The registry's text, and the problems of the scripts it left out.
export async function registryOf(dir) {
  const folder = dir.split(/[\\/]/).filter(Boolean).pop();
  const scenes = names(join(dir, "scenes"), ".bend");
  const mailProblem = writeMail(dir);
  const all = [...await checked(dir, folder, "systems"), ...await checked(dir, folder, "scripts")];
  const systems = all.filter((s) => s.kind === "systems" && !s.problem);
  systems.sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
  const scripts = all.filter((s) => s.kind === "scripts" && !s.problem).map((s) => ({ name: s.name, fields: fieldsOf(s.text).fields, hooks: hooksOf(s.text) }));
  const broken = [...(mailProblem ? [{ name: "messages", location: "", problem: mailProblem }] : []), ...all.filter((s) => s.problem)];
  const savedSource = scenes.map((n) => {
    const file = join(dir, "scenes", "saved", `${n}.bend`);
    return existsSync(file) ? readFileSync(file, "utf8") : null;
  });
  const saved = savedSource.map((text) => text !== null);
  // A name or script field can contain the same words as an optional definition.
  const savedHas = (i, def) => new RegExp(`^def ${def}\\(\\)`, "m").test(savedSource[i] ?? "");
  let t = `# GENERATED by Engine/Source/Programs/project/registry.js from this project's scenes/, systems/ and scripts/. Do not
# edit: bun run dev, check, build and export write it again. (Engine/Source/Programs/project/registry.js says what each
# def is.)

import Base
import ../../Engine/Source/Runtime/Engine/Scene/scene.bend as S
import ../../Engine/Source/Runtime/Engine/Scene/save.bend as Save
import ../../Engine/Source/Runtime/Scripting/rule.bend as R
import ../../Engine/Source/Runtime/Scripting/problem.bend as Pb
import ../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ../../Engine/Source/Runtime/Scripting/script.bend as Script
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend as Life
import ../../Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend as Tick
import ../prefabs.bend as Pre
`;
  scenes.forEach((n, i) => {
    t += `import ./scenes/${n}.bend as Scene${i}\n`;
    if (saved[i]) t += `import ./scenes/saved/${n}.bend as Saved${i}\n`;
  });
  systems.forEach((s, i) => { t += `import ./${s.location}/${s.name}.bend as System${i}\n`; });
  scripts.forEach((s, k) => { t += `import ./scripts/${s.name}.bend as Script${k}\n`; });
  t += `\ndef scenes() -> List<&2, String>:\n  [${scenes.map(quote).join(", ")}]\n\n`;
  t += `def Reg.pick(c: Bool, +a: U32, +b: U32) -> U32:\n  match c:\n    case True{}:\n      a\n    case False{}:\n      b\n\n`;
  t += `# A scene's place among scenes() (${scenes.length} for a name that is not one).\ndef index(+name: String) -> U32:\n  `;
  t += scenes.map((n, i) => `Reg.pick(String.eq(name, ${quote(n)}), ${i}, `).join("") + `${scenes.length}` + ")".repeat(scenes.length) + "\n\n";
  t += byIndex("code_at", "S.Scene", scenes.map((_, i) => `Scene${i}.start()`), "S.scene([])") + "\n";
  t += byIndex("code_rules_at", "List<&2, R.Rule>", scenes.map((_, i) => `Scene${i}.rules()`), "[]") + "\n";
  t += byIndex("places_at", "List<&2, Save.Placed>", scenes.map((_, i) => saved[i] ? `Saved${i}.places()` : "[]"), "[]") + "\n";
  t += byIndex("made_at", "List<&2, Pre.Made>", scenes.map((_, i) => saved[i] ? `Saved${i}.made()` : "[]"), "[]") + "\n";
  t += byIndex("removed_at", "List<&2, String>", scenes.map((_, i) => saved[i] ? `Saved${i}.removed()` : "[]"), "[]") + "\n";
  t += byIndex("renamed_at", "List<&2, Save.Renamed>", scenes.map((_, i) => savedHas(i, "renamed") ? `Saved${i}.renamed()` : "[]"), "[]") + "\n";
  t += byIndex("own_rules_at", "Bool", scenes.map((_, i) => saved[i] ? `Saved${i}.has_rules()` : "False{}"), "False{}") + "\n";
  t += byIndex("saved_rules_at", "List<&2, R.Rule>", scenes.map((_, i) => saved[i] ? `Saved${i}.rules()` : "[]"), "[]") + "\n";
  // A file saved before tags or attached scripts were saved has no tagged() or attached(): its
  // actors keep the code's.
  t += byIndex("tagged_at", "List<&2, Save.Tagged>", scenes.map((_, i) => savedHas(i, "tagged") ? `Saved${i}.tagged()` : "[]"), "[]") + "\n";
  t += byIndex("parted_at", "List<&2, Save.Parted>", scenes.map((_, i) => savedHas(i, "parted") ? `Saved${i}.parted()` : "[]"), "[]") + "\n";
  t += byIndex("tag_options_at", "List<&2, String>", scenes.map((_, i) => savedHas(i, "tag_options") ? `Saved${i}.tag_options()` : "[]"), "[]") + "\n";
  t += byIndex("own_attached_at", "Bool", scenes.map((_, i) => savedHas(i, "attached") ? "True{}" : "False{}"), "False{}") + "\n";
  t += byIndex("attached_at", "List<&2, Save.Attachment>", scenes.map((_, i) => savedHas(i, "attached") ? `Saved${i}.attached()` : "[]"), "[]") + "\n";
  t += byIndex("spatial_at", "List<&2, Save.SpatialRow>", scenes.map((_, i) => savedHas(i, "spatial") ? `Saved${i}.spatial()` : "[]"), "[]") + "\n";
  t += `# ---------- Scripts attached to actors (scripts/) ----------
# Each script's State to a Value and back, and what the scheduler calls of it (Engine/Source/Programs/script/shape.js
# wrote them).

`;
  scripts.forEach((s, k) => { t += stateCode(`Script${k}`, k, s.fields, s.hooks) + "\n"; });
  t += `# The scripts actors may carry, by name.
def scripts() -> List<&2, String>:
  [${scripts.map((s) => quote(s.name)).join(", ")}]

# A script's place among scripts() (${scripts.length} for a name that is not one).
def Reg.script_index(+name: String) -> U32:
  ${scripts.map((s, k) => `Reg.pick(String.eq(name, ${quote(s.name)}), ${k}, `).join("")}${scripts.length}${")".repeat(scripts.length)}

def Reg.call_at(i: U32, +c: Life.Call, +game_object: GameObject.GameObject, +script: Script.Script, +v: Val.Value) -> GameObject.GameObject & Script.Script & Val.Value:
  match i:
${scripts.map((_, k) => `    case ${k}:\n      S${k}.call(c, game_object, script, v)\n`).join("")}    case _:
      (game_object, script, v)

# One call of the script with this name (Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend makes it); a name
# that is not a script runs nothing.
def call(+name: String, +c: Life.Call, +game_object: GameObject.GameObject, +script: Script.Script, +v: Val.Value) -> GameObject.GameObject & Script.Script & Val.Value:
  Reg.call_at(Reg.script_index(name), c, game_object, script, v)

`;
  t += byIndex("Reg.declared_at", "Life.Declared", scripts.map((_, k) => `S${k}.declared()`), "Life.Declared{[], False{}}") + "\n";
  t += `# What the script with this name declares: its tick functions, and whether it has a fixed_update.
def declared(+name: String) -> Life.Declared:
  Reg.declared_at(Reg.script_index(name))

`;
  t += byIndex("Reg.defaults_at", "Maybe<&2, Val.Value>", scripts.map((_, k) => `Some{S${k}.defaults()}`), "None{}") + "\n";
  t += `def Reg.known_defaults(+name: String) -> Maybe<&2, Val.Value>:
  Reg.defaults_at(Reg.script_index(name))

def Reg.or_empty(v: Maybe<&2, Val.Value>) -> Val.Value:
  match v:
    case Some{fields}:
      fields
    case None{}:
      Val.Value.Rec{[], []}

# The fields a new attachment of this script has (its initial()).
def defaults(+name: String) -> Val.Value:
  Reg.or_empty(Reg.known_defaults(name))

`;
  t += `def Reg.validated_at(i: U32, +v: Val.Value, +field: String) -> Val.Value:
  match i:
${scripts.map((_, k) => `    case ${k}:\n      S${k}.validated(v, field)\n`).join("")}    case _:
      v

# A script's fields after the editor changed one of them: what its on_validate makes of them (the
# fields as they are, for a script with none).
def validated(+name: String, +v: Val.Value, +field: String) -> Val.Value:
  Reg.validated_at(Reg.script_index(name), v, field)

`;
  t += byIndex("Reg.runs_at", "Script.Runs", scripts.map((_, k) => `Script${k}.runs()`), "Script.both()") + "\n";
  t += `# Where this script runs in a networked game (its runs()).
def runs(+name: String) -> Script.Runs:
  Reg.runs_at(Reg.script_index(name))

# ---------- The scene ----------

# The scene as it opens: its code, minus what was deleted, with the saved names and new objects,
# at the saved places, with
# the tags, the parts and the attached scripts saved; every attachment's fields are its script's defaults with
# its own values put in, and its references (by name) are the actors' ids.
def opened(+name: String) -> S.Scene:
  +i = index(name)
  +base = code_at(i)
  +authored = Save.renamed(renamed_at(i), Save.without(base, removed_at(i)))
  +saved = Save.apply(Pre.add(authored, base, made_at(i)), places_at(i))
  +scene = Save.restore_spatial(spatial_at(i), Save.components(Save.tag(saved, tagged_at(i)), parted_at(i)))
  Save.settled(~Reg.known_defaults, Save.attach(scene, own_attached_at(i), attached_at(i)))

def code(+name: String) -> S.Scene:
  Save.settled(~Reg.known_defaults, code_at(index(name)))

def rules(+name: String) -> List<&2, R.Rule>:
  Save.rules(own_rules_at(index(name)), saved_rules_at(index(name)), code_rules_at(index(name)))

def own_rules(+name: String) -> Bool:
  own_rules_at(index(name))

def made(+name: String) -> List<&2, Pre.Made>:
  made_at(index(name))

def removed(+name: String) -> List<&2, String>:
  removed_at(index(name))

def tag_options(+name: String) -> List<&2, String>:
  tag_options_at(index(name))

# ---------- Systems (systems/): over the whole scene, in file-name order ----------

def start(+s: S.Scene) -> S.Scene:
  ${systems.reduce((acc, _, i) => `System${i}.start(${acc})`, "s")}

def update(+s: S.Scene, +dt: F32) -> S.Scene:
  ${systems.reduce((acc, _, i) => `System${i}.update(${acc}, dt)`, "s")}

# The scripts and systems left out above: each does not compile (Engine/Source/Programs/script/check.ts says where,
# and why).
def problems() -> List<&2, Pb.Problem>:
  [${broken.map((s) => problemText(s.name, s.problem)).join(",\n   ")}]
`;
  return { text: t, problems: broken.map((s) => ({ folder, name: s.name, dir: s.location, ...s.problem })) };
}

// One problem, as the dev server's output and a failed build say it: the script, the kind of error
// (Engine/Source/Runtime/Scripting/problem.bend's kind_name says the same words), its line, and what is wrong.
const KIND = { syntax: "Syntax error", import: "Import error", type: "Type error", shape: "Wrong shape", unfinished: "Unfinished code" };
export function said(p) {
  const at = p.line ? ` on line ${p.line}, column ${p.col}` : "";
  const file = p.dir ? `Projects/${p.folder}/${p.dir}/${p.name}.bend` : `Projects/${p.folder}/${p.name}.bend`;
  return `${file} — ${KIND[p.kind] ?? "Type error"}${p.where ? ` in ${p.where}` : ""}${at}: ${p.text}`;
}

// Writes every project's registry. Says whether any changed (a scene, script or saved file came
// or went, or a script began or stopped compiling), so the dev server knows the page's code must
// be compiled again, and every script's problem.
export async function writeRegistries(root = resolve("Projects")) {
  let changed = false;
  const problems = [];
  for (const p of readdirSync(root).filter((d) => !d.startsWith(".") && statSync(join(root, d)).isDirectory()).sort()) {
    const out = join(root, p, "project_generated.bend");
    const reg = await registryOf(join(root, p));
    problems.push(...reg.problems);
    if (existsSync(out) && readFileSync(out, "utf8") === reg.text) continue;
    changed = true;
    writeFileSync(`${out}.${process.pid}.tmp`, reg.text);
    renameSync(`${out}.${process.pid}.tmp`, out);
  }
  for (const p of problems) console.error(`error: ${said(p)}`);
  return { changed, problems };
}

// As a command: a script that does not compile fails it (the build and the export stop).
if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const { problems } = await writeRegistries();
  if (problems.length) {
    console.error(`${problems.length} script${problems.length === 1 ? " does" : "s do"} not compile: fix ${problems.length === 1 ? "it" : "them"} before building.`);
    process.exit(1);
  }
}
