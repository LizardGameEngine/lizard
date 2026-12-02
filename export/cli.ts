// `bun run export web <game> [--scene <name>]` builds .export/web/<game>/
// `bun run export serve <game>`  play that folder at http://localhost:3200/
//
// Limits now:
// - Web only.
// - The publish commands (a release, a channel, a link) come with the publish service.

import { exportWeb, serve } from "./web";

const [cmd, slug, ...rest] = Bun.argv.slice(2);
const port = Number(rest[rest.indexOf("--port") + 1]) || 3200;

if (cmd === "web" && slug) {
  const sceneAt = rest.indexOf("--scene");
  if (sceneAt >= 0 && (!rest[sceneAt + 1] || rest[sceneAt + 1].startsWith("--"))) {
    console.error("--scene requires a scene name");
    process.exit(1);
  }
  const r = await exportWeb(slug, console.log, sceneAt >= 0 ? rest[sceneAt + 1] : "");
  process.exit(r.ok ? 0 : 1);
} else if (cmd === "serve" && slug) {
  if (!(await serve(slug, port))) process.exit(1);
} else {
  console.log("usage: bun run export web <game> [--scene <name>] | bun run export serve <game> [--port 3200]");
  process.exit(1);
}
