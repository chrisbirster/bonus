// A minimal browser host inspired by the architecture of zozlib.js.
// The WASM module decides what and where to draw; this file supplies browser APIs.
const canvas = document.getElementById("game");
const ctx = canvas.getContext("2d");
if (!ctx) throw new Error("Canvas 2D unavailable");
ctx.imageSmoothingEnabled = false;
const status = document.getElementById("status");
const assetInput = document.getElementById("asset");
let image = null;
let frames = [];
const color = rgb => "#" + (rgb >>> 0).toString(16).padStart(6, "0");

function rect(x, y, w, h, rgb) {
  ctx.fillStyle = color(rgb);
  ctx.fillRect(x, y, w, h);
}

function triangle(ax, ay, bx, by, cx, cy, rgb) {
  ctx.fillStyle = color(rgb);
  ctx.beginPath();
  ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.lineTo(cx, cy);
  ctx.closePath(); ctx.fill();
}

function placeholder(id, x, y, scale) {
  ctx.save();
  ctx.translate(x, y); ctx.scale(scale, scale);
  if (id <= 7) {
    rect(-16, -30, 32, 30, 0x123acb);
    rect(-30, -90, 60, 60, 0xe92824);
    rect(-70, -80, 140, 12, 0xe92824);
    rect(-13, -110, 26, 25, 0x228268);
    rect(-25, -7, 50, 7, 0x193fd0);
  } else if (id === 12 || id === 13) {
    triangle(0,-125,-58,0,58,0,0x219b88);
    triangle(0,-145,-40,-45,40,-45,0x187b70);
  } else if (id === 14) {
    triangle(0,-28,-65,0,65,0,0x79cddd);
  } else if (id === 15) {
    rect(-15,-28,30,28,0xb99764);
  } else if (id === 16) {
    triangle(-48,0,48,0,34,-40,0xe06177);
    rect(-31,-35,62,30,0xbce1ee);
  } else if (id === 17) {
    ctx.fillStyle = "#b4c1c7"; ctx.beginPath();
    ctx.ellipse(0,0,55,9,0,0,Math.PI*2); ctx.fill();
  }
  ctx.restore();
}

function sprite(id, x, y, scale) {
  const entry = frames[id];
  if (!image || !entry) return placeholder(id, x, y, scale);
  const { x: sx, y: sy, w, h } = entry.frame;
  const nominalWidth = ({12:136,13:136,14:374,15:98,16:104})[id] ?? w;
  const dw = nominalWidth * scale, dh = dw * h / w;
  ctx.drawImage(image, sx, sy, w, h,
    x - dw * entry.anchor.x, y - dh * entry.anchor.y, dw, dh);
}

function hud(score, level, crashed, paused) {
  const target = [30000,70000,120000,170000,220000,260000][level - 1] ?? 260000;
  rect(0, 0, 800, 32, 0x1552a0);
  ctx.textAlign = "left"; ctx.fillStyle = "#fff";
  ctx.font = "18px Arial, sans-serif";
  ctx.fillText("Score: " + score.toLocaleString("en-US"), 8, 23);
  ctx.textAlign = "center"; ctx.fillStyle = "#e5211a";
  ctx.font = "bold 30px Arial, sans-serif";
  ctx.fillText("Level " + level, 400, 145);
  ctx.font = "18px Arial, sans-serif"; ctx.fillStyle = "#fff";
  ctx.textAlign = "left"; ctx.fillText("Level " + level, 10, 532);
  ctx.textAlign = "center"; ctx.fillStyle = "#7dd8ff";
  ctx.fillText("Exit at " + target.toLocaleString("en-US"), 400, 532);
  if (crashed || paused) {
    ctx.fillStyle = "#20272caa"; ctx.fillRect(0, 32, 800, 468);
    ctx.fillStyle = "#fff"; ctx.font = "bold 32px Arial, sans-serif";
    ctx.fillText(crashed ? "Wipeout!" : "Paused", 400, 230);
    ctx.font = "20px Arial, sans-serif"; ctx.fillText(crashed ? "Press R to restart" : "Press P to resume", 400, 264);
  }
}

async function loadImage(url, expectedSize) {
  const candidate = new Image();
  candidate.src = url;
  await candidate.decode();
  if (candidate.naturalWidth !== expectedSize.w || candidate.naturalHeight !== expectedSize.h) {
    throw new Error("PNG dimensions do not match the atlas");
  }
  return candidate;
}

async function start() {
  async function readAtlas(name) {
    const response = await fetch("./assets/" + name);
    if (!response.ok) throw new Error("Atlas could not be loaded");
    return response.json();
  }
  const original = await readAtlas("atlas.json");
  const improved = await readAtlas("atlas-v2.json");
  const atlases = [improved, original];
  function useAtlas(atlas, png) {
    frames = Object.values(atlas.frames).sort((a,b) => a.id - b.id);
    image = png;
    status.textContent = atlas === improved ? "V2 sprites loaded" : "Original sprites loaded";
  }
  for (const atlas of atlases) {
    try {
      useAtlas(atlas, await loadImage("./assets/" + atlas.meta.image, atlas.meta.size));
      break;
    } catch {}
  }
  if (!image) status.textContent = "Placeholder graphics — choose master or V2 PNG";
  assetInput.addEventListener("change", async () => {
    const file = assetInput.files?.[0];
    if (!file) return;
    const url = URL.createObjectURL(file);
    try {
      const bytes = await file.arrayBuffer();
      let chosen;
      if (globalThis.crypto?.subtle) {
        const digest = await crypto.subtle.digest("SHA-256", bytes);
        const hex = Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2,"0")).join("");
        chosen = atlases.find(a => a.meta.sha256 === hex);
        if (!chosen) throw new Error("PNG does not match either atlas SHA-256");
      } else {
        const probe = new Image(); probe.src = url; await probe.decode();
        chosen = atlases.find(a => a.meta.size.w === probe.naturalWidth && a.meta.size.h === probe.naturalHeight);
        if (!chosen) throw new Error("PNG does not match either atlas dimensions");
      }
      useAtlas(chosen, await loadImage(url, chosen.meta.size));
    } catch (error) { status.textContent = String(error); }
    finally { URL.revokeObjectURL(url); }
  });
  const response = await fetch("./game.wasm");
  if (!response.ok) throw new Error("game.wasm missing; build Zig first");
  const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(),
    { env: { rect, triangle, sprite, hud } });
  const game = instance.exports;
  game.init();
  const keys = new Set();
  let reset = false, jump = false, pause = false;
  const recognized = new Set(["ArrowLeft","ArrowRight","KeyA","KeyD","KeyR","Space","KeyP"]);
  window.addEventListener("keydown", event => {
    if (!recognized.has(event.code) || event.target instanceof HTMLInputElement) return;
    event.preventDefault(); keys.add(event.code);
    if (!event.repeat) {
      if (event.code === "KeyR") reset = true;
      if (event.code === "Space") jump = true;
      if (event.code === "KeyP") pause = true;
    }
  });
  window.addEventListener("keyup", event => keys.delete(event.code));
  window.addEventListener("blur", () => { keys.clear(); reset = jump = pause = false; });
  let previous;
  function frame(now) {
    const dt = previous === undefined ? 0 : Math.min((now - previous) / 1000, 0.05);
    previous = now;
    const bits = (keys.has("ArrowLeft") || keys.has("KeyA") ? 1 : 0)
      | (keys.has("ArrowRight") || keys.has("KeyD") ? 2 : 0) | (reset ? 4 : 0) | (jump ? 8 : 0) | (pause ? 16 : 0);
    reset = jump = pause = false;
    game.update(dt, bits);
    game.render();
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
}
start().catch(error => { status.textContent = String(error); console.error(error); });
