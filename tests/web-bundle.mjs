// Verify the server sees the installed files from zig build web, including
// the independent launcher and the samples loaded after user interaction.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import test from "node:test";

test("installed web bundle serves the Zig outputs and shared assets", { timeout: 15000 }, async t => {
  const root = new URL("../", import.meta.url);
  const server = spawn(process.execPath, ["scripts/serve.mjs"], {
    cwd: fileURLToPath(root),
    env: { ...process.env, PORT: "0" },
    stdio: ["ignore", "pipe", "inherit"],
  });
  t.after(() => server.kill());
  const [line] = await once(server.stdout, "data", { signal: t.signal });
  const port = /localhost:(\d+)/.exec(line.toString())?.[1];
  assert.ok(port);
  const url = "http://127.0.0.1:" + port;
  for (const [path, type, source] of [
    ["/", "text/html", "web/index.html"],
    ["/game.wasm", "application/wasm", "zig-out/web/game.wasm"],
    ["/raylib-demo.wasm", "application/wasm", "zig-out/web/raylib-demo.wasm"],
    ["/raylib-demo.html", "text/html", "libs/raylib-web/examples/index.html"],
    ["/raylib.js", "text/javascript", "libs/raylib-web/runtime/raylib.js"],
    ["/assets/spritesheet.png", "image/png", "assets/spritesheet.png"],
    ["/assets/atlas.json", "application/json", "assets/atlas.json"],
    ["/assets/audio/air.wav", "audio/wav", "assets/audio/air.wav"],
    ["/assets/audio/carve.wav", "audio/wav", "assets/audio/carve.wav"],
  ]) {
    const res = await fetch(url + path);
    assert.equal(res.status, 200, path);
    assert.equal(res.headers.get("content-type").split(";")[0], type, path);
    assert.deepEqual(Buffer.from(await res.arrayBuffer()), await readFile(new URL(source, root)), path);
  }
  assert.equal((await fetch(url + "/build.zig")).status, 404);
});
