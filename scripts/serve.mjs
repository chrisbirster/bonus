import { pathToFileURL } from "node:url";
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";

const root = process.argv[2] ? pathToFileURL(process.argv[2] + "/") : new URL("../zig-out/web/", import.meta.url);
const files = new Map([
  ["/", ["index.html", "text/html; charset=utf-8"]],
  ["/index.html", ["index.html", "text/html; charset=utf-8"]],
  ["/host.js", ["host.js", "text/javascript; charset=utf-8"]],
  ["/renderer.js", ["renderer.js", "text/javascript; charset=utf-8"]],
  ["/raylib.js", ["raylib.js", "text/javascript; charset=utf-8"]],
  ["/raylib-runner.html", ["raylib-runner.html", "text/html; charset=utf-8"]],
  ["/raylib-demo.html", ["raylib-demo.html", "text/html; charset=utf-8"]],
  ["/raylib-demo.wasm", ["raylib-demo.wasm", "application/wasm"]],
  ["/replay.js", ["replay.js", "text/javascript; charset=utf-8"]],
  ["/validation.js", ["validation.js", "text/javascript; charset=utf-8"]],
  ["/validation.html", ["validation.html", "text/html; charset=utf-8"]],
  ["/timing.html", ["timing.html", "text/html; charset=utf-8"]],
  ["/timing.js", ["timing.js", "text/javascript; charset=utf-8"]],
  ["/reference-gameplay.json", ["reference-gameplay.json", "application/json"]],
  ["/reference-measurements.json", ["reference-measurements.json", "application/json"]],
  ["/measurements.js", ["measurements.js", "text/javascript; charset=utf-8"]],
  ["/tuning.js", ["tuning.js", "text/javascript; charset=utf-8"]],
  ["/clock.js", ["clock.js", "text/javascript; charset=utf-8"]],
  ["/audio.js", ["audio.js", "text/javascript; charset=utf-8"]],
  ["/scores.js", ["scores.js", "text/javascript; charset=utf-8"]],
  ["/game.wasm", ["game.wasm", "application/wasm"]],
  ["/assets/audio/carve.wav", ["assets/audio/carve.wav", "audio/wav"]],
  ["/assets/audio/air.wav", ["assets/audio/air.wav", "audio/wav"]],
  ["/assets/atlas.json", ["assets/atlas.json", "application/json"]],
  ["/assets/animations.json", ["assets/animations.json", "application/json"]],
  ["/assets/spritesheet.png", ["assets/spritesheet.png", "image/png"]],
]);

const server = createServer(async (req, res) => {
  if (req.method !== "GET" && req.method !== "HEAD") {
    res.writeHead(405, { Allow: "GET, HEAD" }).end();
    return;
  }
  const path = (req.url ?? "/").split("?")[0];
  const entry = files.get(path);
  if (!entry) {
    res.writeHead(404).end("Not found");
    return;
  }
  try {
    const [name, type] = entry;
    const data = await readFile(new URL(name, root));
    res.writeHead(200, {
      "Content-Type": type,
      "Content-Length": data.length,
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
    });
    res.end(req.method === "HEAD" ? undefined : data);
  } catch (error) {
    const missing = error.code === "ENOENT";
    res.writeHead(missing ? 404 : 500).end(missing ? "File not found; run npm run build if needed" : "Internal server error");
  }
});

const port = Number(process.env.PORT ?? 6969);
server.listen(port, "127.0.0.1", () => {
  console.log("Bonus: http://localhost:" + server.address().port);
});
