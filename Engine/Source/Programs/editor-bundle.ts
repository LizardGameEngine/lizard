// Compiles the editor away from the dev server's process, including Bend's generated catalogs:
//
//   bun Engine/Source/Programs/editor-bundle.ts <page.html>...
//
// It is run by Engine/Source/Programs/dev.ts as a process of its own, and answers over the channel between the
// two (process.send): where it wrote the built files and what each one is, or what went wrong.
//
// A process, not a worker of the dev server: when it ends, its memory goes back to the system.
// As a worker it did not (Bun 1.3.2): the dev server grew with each build, to 6.8 GB after
// seven, and then crashed with a bus error (measured on 2026-12-07).
//
// Limits now:
// - Each refresh builds the editor and study pages together.
// - The built files go through a folder of the system's temporary files, which the dev server
//   reads and removes.

import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { ROOT } from "./layers";
import { writeRegistries } from "./project/registry.js";
import { writeProjectFiles } from "./project/files.js";
import { writeShaderCatalog } from "./shaders/catalog.js";

export type EditorFile = { path: string; type: string; body: ArrayBuffer };
// What the build answers: each file's served path, its type, and its name inside `dir`.
export type EditorBuild = { dir: string; files: { path: string; type: string; name: string }[] } | { error: string };

if (import.meta.main) {
  const answer = (build: EditorBuild) => process.send!(build);
  try {
    writeShaderCatalog();
    writeProjectFiles();
    await writeRegistries();
    const plugin = (await import(join(ROOT, "..", "bend", "bend2", "main.ts"))).default;
    const result = await Bun.build({
      entrypoints: process.argv.slice(2),
      root: ROOT,
      target: "browser",
      publicPath: "/",
      sourcemap: "inline",
      plugins: [plugin],
      throw: true,
    });
    const dir = mkdtempSync(join(tmpdir(), "editor-build-"));
    const files = await Promise.all(result.outputs.map(async (file, i) => {
      writeFileSync(join(dir, String(i)), new Uint8Array(await file.arrayBuffer()));
      return { path: "/" + file.path.replaceAll("\\", "/").replace(/^\.\//, ""), type: file.type, name: String(i) };
    }));
    answer({ dir, files });
  } catch (error) {
    answer({ error: error instanceof AggregateError ? error.errors.map(String).join("\n") : String(error) });
  }
}
