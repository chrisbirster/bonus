// A minimal browser host inspired by the architecture of zozlib.js.
// The WASM module decides what and where to draw; this file supplies browser APIs.
import { mountTuning } from "./tuning.js";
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

// Bank only the world layer; HUD and pause text remain fixed.
function world_begin(bank, horizonY) {
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 58, 800, 500);
  ctx.clip();
  ctx.translate(400, horizonY);
  ctx.rotate(bank);
  ctx.translate(-400, -horizonY);
}
function world_end() { ctx.restore(); }
function path_begin(x, y) { ctx.beginPath(); ctx.moveTo(x, y); }
function path_point(x, y) { ctx.lineTo(x, y); }
function path_fill(rgb) {
  ctx.closePath(); ctx.fillStyle = color(rgb); ctx.fill();
}

function placeholder(id, x, y, scale) {
  ctx.save();
  ctx.translate(x, y); ctx.scale(scale, scale);
  if (id <= 11) {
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

// World-space sizing and projection are owned by Zig. A zero width
// means preserve the sprite aspect ratio at the requested height.
function sprite(id, x, y, w, h) {
  if (!(h > 0)) return;
  const entry = frames[id];
  if (!image || !entry) return placeholder(id, x, y, h / (id <= 11 ? 110 : id === 12 || id === 13 ? 145 : id === 14 ? 28 : id === 17 ? 18 : 28));
  const { x: sx, y: sy, w: sw, h: sh } = entry.frame;
  const dw = w > 0 ? w : h * sw / sh;
  ctx.drawImage(image, sx, sy, sw, sh,
    x - dw * entry.anchor.x, y - h * entry.anchor.y, dw, h);
}

function rider_sprite(id, x, y, w, h, lean) {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(lean);
  sprite(id, 0, 0, w, h);
  ctx.restore();
}

function trick_text(spins, flips, grabs, multiplier, points, ramp) {
  const labels = [];
  if (spins) labels.push(spins === 1 ? "360" : spins === 2 ? "720" : spins + " spins");
  if (flips) labels.push(flips === 1 ? "Backflip" : flips + " flips");
  if (grabs) labels.push(grabs === 1 ? "Grab" : grabs + " grabs");
  if (ramp) labels.push("Air");
  const label = labels.join(" + ") + (multiplier > 1 ? " " + multiplier + "x" : "");
  ctx.textAlign = "center";
  ctx.fillStyle = "#e5211a";
  ctx.font = "bold 26px Arial, sans-serif";
  ctx.fillText(label + ": " + points.toLocaleString("en-US"), 400, 137, 760);
}

function gate_sign(x,y,w) {
  const height = Math.max(2,w*0.22);
  rect(x-w/2,y,w,height,0x1552a0);
  ctx.fillStyle = "#fff"; ctx.textAlign = "center";
  ctx.font = "bold " + Math.max(2,height*0.72) + "px Arial";
  ctx.fillText("EXIT",x,y+height*0.78,w);
}

function hud(score, level, target, crashed, paused, gate, completed, banner) {
  rect(0, 0, 800, 58, 0x1552a0);
  ctx.textAlign = "left"; ctx.fillStyle = "#fff";
  ctx.font = "23px Arial, sans-serif";
  ctx.fillText("Score: " + score.toLocaleString("en-US"), 8, 37);
  ctx.textAlign = "center"; ctx.fillStyle = "#e5211a";
  ctx.font = "bold 30px Arial, sans-serif";
  if (banner || level === 1 && score === 0) ctx.fillText("Level " + level, 400, 245);
  ctx.font = "22px Arial, sans-serif"; ctx.fillStyle = "#fff";
  ctx.textAlign = "left"; ctx.fillText("Level " + level, 10, 586);
  ctx.textAlign = "center"; ctx.fillStyle = "#7dd8ff";
  ctx.fillText(gate ? "EXIT OPEN — ride through the gate" : "Exit at " + target.toLocaleString("en-US"), 400, 586);
  if (crashed || paused || completed) {
    ctx.fillStyle = "#20272caa"; ctx.fillRect(0, 58, 800, 500);
    ctx.fillStyle = "#fff"; ctx.font = "bold 32px Arial, sans-serif";
    ctx.fillText(completed ? "Mountain conquered!" : crashed ? "Wipeout!" : "Paused", 400, 295);
    ctx.font = "20px Arial, sans-serif"; ctx.fillText(completed || crashed ? "Press R to restart" : "Press P to resume", 400, 330);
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
  const responseAtlas = await fetch("./assets/atlas.json");
  if (!responseAtlas.ok) throw new Error("Atlas could not be loaded");
  const atlas = await responseAtlas.json();
  function useAtlas(png) {
    frames = Object.values(atlas.frames).sort((a,b) => a.id - b.id);
    image = png;
    status.textContent = "Sprites loaded";
  }
  try {
    useAtlas(await loadImage("./assets/" + atlas.meta.image, atlas.meta.size));
  } catch {
    status.textContent = "Placeholder graphics — choose spritesheet.png";
  }
  assetInput.addEventListener("change", async () => {
    const file = assetInput.files?.[0];
    if (!file) return;
    const url = URL.createObjectURL(file);
    try {
      const bytes = await file.arrayBuffer();
      if (globalThis.crypto?.subtle) {
        const digest = await crypto.subtle.digest("SHA-256", bytes);
        const hex = Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2,"0")).join("");
        if (hex !== atlas.meta.sha256) throw new Error("PNG does not match atlas SHA-256");
      }
      useAtlas(await loadImage(url, atlas.meta.size));
    } catch (error) { status.textContent = String(error); }
    finally { URL.revokeObjectURL(url); assetInput.blur(); }
  });
  const response = await fetch("./game.wasm");
  if (!response.ok) throw new Error("game.wasm missing; build Zig first");
  const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(),
    { env: { rect, world_begin, world_end, path_begin, path_point, path_fill, sprite, hud, trick_text, rider_sprite, gate_sign } });
  const game = instance.exports;
  game.init();
  const keys = new Set();
  let reset = false, jump = false, pause = false, trick = 0;
  function clearInput() { keys.clear(); reset = jump = pause = false; trick = 0; }
  const tuning = mountTuning(game,clearInput);
  const recognized = new Set(["ArrowLeft","ArrowRight","KeyA","KeyD","KeyR","Space","KeyP","KeyZ","KeyX","KeyC","KeyV"]);
  window.addEventListener("keydown", event => {
    if (event.code === "F2") {
      event.preventDefault();
      if (!event.repeat) tuning.toggle();
      return;
    }
    if (!recognized.has(event.code) || tuning.contains(event.target) || event.target instanceof HTMLInputElement || event.target instanceof HTMLButtonElement) return;
    event.preventDefault();
    keys.add(event.code);
    if (!event.repeat) {
      if (event.code === "KeyR") reset = true;
      if (event.code === "Space") jump = true;
      if (event.code === "KeyP") pause = true;
      if (event.code === "KeyZ") trick |= 32;
      if (event.code === "KeyX") trick |= 64;
      if (event.code === "KeyC") trick |= 128;
      if (event.code === "KeyV") trick |= 256;
    }
  });
  window.addEventListener("keyup", event => keys.delete(event.code));
  window.addEventListener("blur", clearInput);
  let previous;
  function frame(now) {
    const dt = previous === undefined ? 0 : Math.min((now - previous) / 1000, 0.05);
    previous = now;
    const bits = (keys.has("ArrowLeft") || keys.has("KeyA") ? 1 : 0)
      | (keys.has("ArrowRight") || keys.has("KeyD") ? 2 : 0) | (reset ? 4 : 0) | (jump ? 8 : 0) | (pause ? 16 : 0) | trick;
    reset = jump = pause = false; trick = 0;
    game.update(dt, bits);
    game.render();
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
}
start().catch(error => { status.textContent = String(error); console.error(error); });
