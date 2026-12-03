// Compiles the editor away from the HTTP thread, including Bend's generated catalogs.
//
// Limits now:
// - Each refresh builds the editor and study pages together.

import { parentPort } from "node:worker_threads";
import { join } from "node:path";
import { ROOT } from "./layers";
import { writeRegistries } from "./project/registry.js";
import { writeProjectFiles } from "./project/files.js";
import { writeShaderCatalog } from "./shaders/catalog.js";

export type EditorFile = { path: string; type: string; body: ArrayBuffer };
export type EditorBuild = { files: EditorFile[] } | { error: string };

const port = parentPort;
if (port) {
  port.once("message", async (entrypoints: string[]) => {
    try {
      writeShaderCatalog();
      writeProjectFiles();
      await writeRegistries();
      const plugin = (await import(join(ROOT, "..", "bend", "bend2", "main.ts"))).default;
      const result = await Bun.build({
        entrypoints,
        root: ROOT,
        target: "browser",
        publicPath: "/",
        sourcemap: "inline",
        plugins: [plugin],
        throw: true,
      });
      const files = await Promise.all(result.outputs.map(async (file) => ({
        path: "/" + file.path.replaceAll("\\", "/").replace(/^\.\//, ""),
        type: file.type,
        body: await file.arrayBuffer(),
      })));
      port.postMessage({ files } satisfies EditorBuild, files.map((file) => file.body));
    } catch (error) {
      const detail = error instanceof AggregateError ? error.errors.map(String).join("\n") : String(error);
      port.postMessage({ error: detail } satisfies EditorBuild);
    }
  });
}
