// What Bend cannot write for itself, written from a script's and a project's own declarations.
//
// Bend has no reflection and no call by name (Engine/Source/Runtime/Scripting/value.bend): the engine keeps an
// attached script's fields, and a message's body, as a Value, and each project's registry needs,
// for every script and every message, the two functions between its type and a Value, and the
// match that picks a script's code by its name. This file reads the declarations and writes them:
//
//   fieldsOf(text)       a script's `type State is Data: State{...}`: its fields, each a name and a
//                        kind (num, int, flag, text, vec, ref), or an error saying why not
//   messagesOf(text)     a project's messages.bend `type Message is Data:` constructors, the same way
//   hooksOf(text)        which functions of the lifecycle a script defines
//   stateCode(alias, k, fields, hooks)   the Bend that turns script k's State into a Value and back,
//                        and calls its functions for the engine's scheduler
//                        (Engine/Source/Runtime/Engine/Lifecycle/scheduler.bend)
//   mailText(messages)   the project's messages_generated.bend: Mail.send, broadcast, received
//
// Bend checks everything written here when the project compiles, and Engine/Source/Programs/script/check.ts checks
// a script with this same code, so a field of a kind the engine cannot keep is an error in the
// editor, on the field's line.
//
// Limits now:
// - The declarations are read as text: the State and each Message constructor on one line, fields
//   as `name: Type`. A State written over several lines is not read.
// - Which functions a script has is read from its `def` lines, at the start of a line.

// Which types a field may have, and the kind and the Value constructor of each, are Bend's to say
// (Engine/Source/Runtime/Scripting/value.bend's field_kind, field_ctor and field_types). This file loads Bend's
// plugin for that, as every tool that imports a .bend file does (Engine/Source/Programs/layers.ts).
import { join } from "node:path";
Bun.plugin((await import(join(import.meta.dir, "..", "..", "..", "..", "..", "bend", "bend2", "main.ts"))).default);
const Val = (await import(join(import.meta.dir, "..", "..", "Runtime", "Scripting", "value.bend"))).default;

// The parts of a list of fields, split at the commas outside any <...> (List<&2, F32> is one type).
function parts(body) {
  const out = [];
  let depth = 0, start = 0;
  for (let i = 0; i < body.length; i++) {
    if (body[i] === "<") depth++;
    if (body[i] === ">") depth--;
    if (body[i] === "," && depth === 0) { out.push(body.slice(start, i)); start = i + 1; }
  }
  return [...out, body.slice(start)];
}

function fieldsIn(inner, where) {
  const body = inner.trim();
  if (body === "") return { fields: [] };
  const fields = [];
  for (const part of parts(body)) {
    const m = /^\s*([a-z_][A-Za-z0-9_]*)\s*:\s*(.+?)\s*$/.exec(part);
    if (!m) return { error: `${where}: a field is written name: Type, and "${part.trim()}" is not` };
    // A field's kind, from the last part of its type's name (V.Vector -> Vector, Id.Id -> Id).
    const kind = /^[A-Za-z0-9_.]+$/.test(m[2]) ? Val.field_kind(m[2].split(".").pop()) : "";
    if (!kind) return { error: `${where}: the field ${m[1]} is a ${m[2]}, and a field is ${Val.field_types()}` };
    fields.push({ name: m[1], kind });
  }
  return { fields };
}

// The line (counted from 1) of an offset in a text.
const lineAt = (text, at) => text.slice(0, at).split("\n").length;

// A script's State: { fields } or { error, line }.
export function fieldsOf(text) {
  const head = /^type\s+State\s+is\s+Data\s*:\s*$/m.exec(text);
  if (!head) return { error: "a script declares its fields: type State is Data: then State{...} on the next line (State{} for none)", line: 0 };
  const after = text.slice(head.index + head[0].length);
  const m = /^\s*\n(\s+)State\{([^}]*)\}\s*$/m.exec(after);
  if (!m || after.slice(0, m.index).trim() !== "") return { error: "type State is Data: is followed by its one constructor, State{...}, on the next line", line: lineAt(text, head.index) };
  const r = fieldsIn(m[2], "State");
  return r.error ? { error: r.error, line: lineAt(text, head.index + head[0].length + m.index + 1) } : r;
}

// A project's messages: [{ name, fields }] or { error }.
export function messagesOf(text) {
  const head = /^type\s+Message\s+is\s+Data\s*:\s*$/m.exec(text);
  if (!head) return { error: "messages.bend declares type Message is Data: and its kinds of message, one per line" };
  const out = [];
  for (const line of text.slice(head.index + head[0].length).split("\n")) {
    if (line.trim() === "" || line.trim().startsWith("#")) { if (out.length && line.trim() === "") break; continue; }
    if (!/^\s/.test(line)) break;
    const m = /^\s+([A-Z][A-Za-z0-9_]*)\{([^}]*)\}\s*(#.*)?$/.exec(line);
    if (!m) return { error: `a message is written Name{field: Type, ...}, and "${line.trim()}" is not` };
    const r = fieldsIn(m[2], m[1]);
    if (r.error) return { error: r.error };
    out.push({ name: m[1], fields: r.fields });
  }
  if (!out.length) return { error: "type Message is Data: has no message under it" };
  return { messages: out };
}

const str = (s) => JSON.stringify(s);
const list = (xs) => `[${xs.join(", ")}]`;
const valueOf = (f, x) => `Val.Value.${Val.field_ctor(f.kind)}{${x}}`;
const readOf = (f, v) => `Val.${f.kind}(Val.at(${v}, ${str(f.name)}))`;

// The functions of a script the engine calls: which of the lifecycle's it has, read from its defs.
//   has(name)   does the script define this function?
//   declares    does it declare its tick functions, in ticks()?
//   ticks       the names of its tick functions, in the order of their slots: the ones ticks() names
//               (each a text inside Tick.pre_physics("..."), Tick.post_physics("...") and the other
//               two), or, with no ticks(), update and late_update when it has them
//               (Engine/Source/Runtime/Engine/Lifecycle/tick_function.bend).
export function hooksOf(text) {
  const source = text.replace(/^\s*#.*$/gm, "");
  const defs = [...source.matchAll(/^def[ \t]+([a-z_][A-Za-z0-9_]*)[ \t]*\(/gm)].map((m) => m[1]);
  const has = (name) => defs.includes(name);
  const declares = has("ticks");
  const named = [...source.matchAll(/\.(?:pre_physics|during_physics|post_physics|post_update_work)\(\s*"([^"]*)"\s*\)/g)].map((m) => m[1]);
  const ticks = declares ? named.filter((n, i) => named.indexOf(n) === i) : ["update", "late_update"].filter(has);
  return { has, declares, ticks };
}

// A script that defines nothing the engine calls (a probe of the State alone).
export const noHooks = { has: () => false, declares: false, ticks: [] };

// The calls of a script's stages (Engine/Source/Runtime/Engine/Lifecycle/lifecycle.bend's Call), and the function of
// the script each one reaches, with what it is given after its fields.
const CALLS = [
  { pattern: "Create{}", def: "on_create", fields: true },
  { pattern: "Awake{}", def: "awake", more: "" },
  { pattern: "Enable{}", def: "on_enable", more: "" },
  { pattern: "Start{}", def: "start", more: "" },
  { pattern: "Disable{}", def: "on_disable", more: "" },
  { pattern: "Destroy{why}", def: "on_destroy", more: ", why" },
  { pattern: "Fixed{dt}", def: "fixed_update", more: ", dt" },
];

// Script k (imported as `alias`): its State to a Value and back, its defaults, and what the engine's
// scheduler calls: one call of a stage (call), one tick function by its slot (frame), and what it
// declares (declared); and, for the editor, its fields after one of them was edited (validated). A
// function the script does not define is not called: the game object, the
// script and the fields go through. Every def is named S<k>.<x>.
export function stateCode(alias, k, fields, hooks) {
  const p = `S${k}`, T = `${alias}.State`;
  const xs = fields.map((_, i) => `a${i}`);
  const given = "+game_object: GameObject.GameObject, +script: Script.Script, +v: Val.Value";
  const back = "GameObject.GameObject & Script.Script & Val.Value";
  const through = "(game_object, script, v)";
  // The first stage (on_create) is given only the fields, and leaves the game object and the script
  // as they are. The fields it starts from are the script's initial() with the attachment's own put
  // in, so an attachment made with no fields (an actor a script spawned) has every one.
  const made = `Val.merged(${p}.defaults(), v)`;
  const created = (c) => `(game_object, script, ${hooks.has(c.def) ? `${p}.to(${alias}.${c.def}(${p}.from(${made})))` : made})`;
  const reached = (c) => `${p}.packed(${alias}.${c.def}(game_object, script, ${p}.from(v)${c.more}))`;
  const stage = (c) => `    case Life.${c.pattern}:\n      ${c.fields ? created(c) : c.def && hooks.has(c.def) ? reached(c) : through}`;
  const slot = (name, i) => `    case ${i}:\n      ${p}.packed(${alias}.${name}(game_object, script, ${p}.from(v), dt))\n`;
  // What it declares: its own ticks(), or Unity's two; the slots are the places of the names.
  const functions = hooks.declares ? `${alias}.ticks()` : list(hooks.ticks.map((name) => `Tick.${name}()`));
  const running = `Tick.numbered(${functions}, ${list(hooks.ticks.map(str))})`;
  return [
    `def ${p}.from(+v: Val.Value) -> ${T}:\n  ${T}{${fields.map((f) => readOf(f, "v")).join(", ")}}`,
    `def ${p}.to(+s: ${T}) -> Val.Value:\n  ${T}{${xs.join(", ")}} = s\n  Val.Value.Rec{${list(fields.map((f) => str(f.name)))}, ${list(fields.map((f, i) => valueOf(f, xs[i])))}}`,
    `def ${p}.packed(r: GameObject.GameObject & Script.Script & ${T}) -> ${back}:\n  (g, sc, s) = r\n  (g, sc, ${p}.to(s))`,
    `def ${p}.defaults() -> Val.Value:\n  ${p}.to(${alias}.initial())`,
    `def ${p}.validated(+v: Val.Value, +field: String) -> Val.Value:\n  ${hooks.has("on_validate") ? `${p}.to(${alias}.on_validate(${p}.from(v), field))` : "v"}`,
    `def ${p}.frame(slot: U32, ${given}, +dt: F32) -> ${back}:\n  match slot:\n${hooks.ticks.map(slot).join("")}    case _:\n      ${through}`,
    `def ${p}.call(c: Life.Call, ${given}) -> ${back}:\n  match c:\n${CALLS.map(stage).join("\n")}\n    case Life.Frame{slot, dt}:\n      ${p}.frame(slot, game_object, script, v, dt)`,
    `def ${p}.declared() -> Life.Declared:\n  Life.Declared{${running}, ${hooks.has("fixed_update") ? "True{}" : "False{}"}}`,
  ].join("\n\n") + "\n";
}

// The project's messages_generated.bend: the typed side of messages for its scripts.
export function mailText(messages) {
  const enc = messages.map((m) => {
    const xs = m.fields.map((_, i) => `a${i}`);
    return `    case Msg.${m.name}{${xs.join(", ")}}:\n      Val.Value.Rec{${list([str("$"), ...m.fields.map((f) => str(f.name))])}, ${list([`Val.Value.Text{${str(m.name)}}`, ...m.fields.map((f, i) => valueOf(f, xs[i]))])}}`;
  }).join("\n");
  const dec = messages.reduceRight((rest, m) =>
    `Mail.pick(String.eq(k, ${str(m.name)}), Some{Msg.${m.name}{${m.fields.map((f) => readOf(f, "v")).join(", ")}}}, ${rest})`, "None{}");
  return `# GENERATED by Engine/Source/Programs/project/registry.js (Engine/Source/Programs/script/shape.js) from this project's messages.bend.
# Do not edit: bun run dev, check, build and export write it again.
#
# A script sends and reads the project's messages typed (Msg.Message), and the engine carries them as
# Values (Engine/Source/Runtime/Scripting/message.bend, Engine/Source/Runtime/Scripting/value.bend):
#   send(game_object, to, m)          to one actor, by its id (delivered on the next tick)
#   broadcast(game_object, tag, m)    to every actor with a tag
#   received(game_object)             what the actor received since the last tick, as Got: from, message

import Base
import ../../Engine/Source/Runtime/Engine/Scene/id.bend as Id
import ../../Engine/Source/Runtime/Core/vector.bend as V
import ../../Engine/Source/Runtime/Scripting/value.bend as Val
import ../../Engine/Source/Runtime/Scripting/message.bend as M
import ../../Engine/Source/Runtime/Scripting/game_object.bend as GameObject
import ./messages.bend as Msg

type Got is Data:
  Got{from: Id.Id, message: Msg.Message}

def from(+g: Got) -> Id.Id:
  Got{f, _} = g
  f

def message(+g: Got) -> Msg.Message:
  Got{_, m} = g
  m

def encode(+m: Msg.Message) -> Val.Value:
  match m:
${enc}

def Mail.pick(c: Bool, +a: Maybe<&2, Msg.Message>, +b: Maybe<&2, Msg.Message>) -> Maybe<&2, Msg.Message>:
  match c:
    case True{}:
      a
    case False{}:
      b

def decode(+v: Val.Value) -> Maybe<&2, Msg.Message>:
  +k = Val.text(Val.at(v, "$"))
  ${dec}

def send(+game_object: GameObject.GameObject, +to: Id.Id, +m: Msg.Message) -> GameObject.GameObject:
  GameObject.post(game_object, M.To.One{to}, encode(m))

def broadcast(+game_object: GameObject.GameObject, +tag: String, +m: Msg.Message) -> GameObject.GameObject:
  GameObject.post(game_object, M.To.Tagged{tag}, encode(m))

def Mail.got(+from: Id.Id, d: Maybe<&2, Msg.Message>, rest: List<&2, Got>) -> List<&2, Got>:
  match d:
    case Some{m}:
      Got{from, m} <> rest
    case None{}:
      rest

def Mail.all(ms: List<&2, M.Mail>) -> List<&2, Got>:
  match ms:
    case Nil{}:
      []
    case Con{+h, t}:
      Mail.got(M.from(h), decode(M.body(h)), Mail.all(t))

# What the actor received since the last tick, in the order it was sent.
def received(+game_object: GameObject.GameObject) -> List<&2, Got>:
  Mail.all(GameObject.received(game_object))
`;
}
