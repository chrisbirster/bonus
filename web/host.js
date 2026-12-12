// A minimal browser host inspired by the architecture of zozlib.js.
// The WASM module decides what and where to draw; this file supplies browser APIs.
import { mountTuning } from "./tuning.js";
import { makeClock } from "./clock.js";
import { createAudio } from "./audio.js";
import { loadBest, saveBest } from "./scores.js";
import { createRenderer, loadImage } from "./renderer.js";
const canvas = document.getElementById("game");
const renderer = createRenderer(canvas, () => best);
const {ctx} = renderer;
const status = document.getElementById("status");
const assetInput = document.getElementById("asset");
let best = 0;
let screen = "title";
function drawMenu() {
  ctx.save();
  ctx.textBaseline="alphabetic";
  ctx.fillStyle="#102944df"; ctx.fillRect(0,58,800,516);
  ctx.textAlign="center"; ctx.fillStyle="#fff";
  ctx.font="bold 52px Arial"; ctx.fillText("XTREME SNOWBOARDING",400,185,760);
  ctx.font="22px Arial"; ctx.fillText("Best score: "+best.toLocaleString("en-US"),400,236);
  ctx.fillStyle="#7dd8ff"; ctx.font="bold 30px Arial"; ctx.fillText(screen==="help"?"HOW TO PLAY":"Press Enter or Space to start",400,300);
  ctx.fillStyle="#fff"; ctx.font="20px Arial";
  ctx.fillText("← → / A D: carve   ·   Space near boulder/ramp",400,350);
  ctx.fillText("Space: backflip   ·   ← / → + Space: spin",400,382);
  ctx.fillText("↑ + Space: double flip · add ←/→ for 720",400,414);
  ctx.fillText("↓ + Space: tail grab · add ←/→ for edge grab",400,446);
  ctx.fillText("P: pause   R: restart   F2: tune   F3: hitbox outlines",400,478);
  ctx.restore();
}

async function start() {
  const responseAtlas = await fetch("./assets/atlas.json");
  if (!responseAtlas.ok) throw new Error("Atlas could not be loaded");
  const atlas = await responseAtlas.json();
  let resolveAtlas;
  const readyAtlas=new Promise(resolve=>{resolveAtlas=resolve;});
  function useAtlas(png) {
    renderer.useAtlas(atlas, png);
    status.textContent = "Sprites loaded";
    resolveAtlas();
  }
  try {
    useAtlas(await loadImage("./assets/" + atlas.meta.image, atlas.meta.size));
  } catch {
    status.textContent = "Spritesheet missing — choose spritesheet.png";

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
  await readyAtlas;
  const response = await fetch("./game.wasm");
  if (!response.ok) throw new Error("game.wasm missing; build Zig first");
  const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(),
    { env: renderer.env });
  const game = renderer.attach(instance);
  if(game.InitGame()===0)throw Error("Raylib texture could not load; refresh after restoring the atlas");
  const audio = createAudio();
  let storage; try { storage=globalThis.localStorage; } catch {}
  best=loadBest(storage);
  const keys = new Set();
  const touchHeld = new Map();
  let clock;
  let reset = false, jump = 0, pause = false;
  function steeringBits() {
    let held=(keys.has("ArrowLeft")||keys.has("KeyA")?1:0)|(keys.has("ArrowRight")||keys.has("KeyD")?2:0);
    if(keys.has("ArrowUp")) held|=16384;
    if(keys.has("ArrowDown")) held|=32768;
    for(const bit of touchHeld.values()) held|=bit;
    return held;
  }
  // Snapshot steering when Space is pressed, even if the arrow is released
  // before the next animation frame / simulation tick.
  function pressJump(){
    const held=steeringBits();
    jump=8|4096|((held&3)<<10)|(held&0xc000);
  }
  function clearInput() { keys.clear(); touchHeld.clear(); clock?.clearEdges(); reset = pause = false; jump = 0; }
  const tuning = mountTuning(game,clearInput);
  const hitboxes=document.getElementById("debug-hitboxes");
  function toggleHitboxes(){hitboxes.checked=Boolean(game.toggle_debug());}
  hitboxes.addEventListener("change",()=>{toggleHitboxes();canvas.focus();});
  clock = makeClock((dt,bits)=>game.update(dt,bits));
  function begin() {
    audio.unlock(); clearInput(); game.update(0,4); clock.reset(); screen="playing"; canvas.focus();
  }
  function menu(mode="title") { clearInput(); game.update(0,4); clock.reset(); screen=mode; audio.riding(false); canvas.focus(); }
  document.getElementById("play-game").addEventListener("click",begin);
  document.getElementById("help-game").addEventListener("click",()=>menu("help"));
  document.getElementById("menu-game").addEventListener("click",()=>menu());
  const sound=document.getElementById("sound-toggle");
  let muted=false;
  sound.addEventListener("click",()=>{ audio.unlock(); muted=!muted; audio.setMuted(muted); sound.textContent=muted?"Sound off":"Sound on"; canvas.focus(); });
  document.getElementById("sound-volume").addEventListener("input",e=>audio.setVolume(e.target.value));
  canvas.addEventListener("pointerdown",()=>{audio.unlock(); if(screen!=="playing"||game.is_finished())begin(); else canvas.focus();});
  for (const button of document.querySelectorAll("[data-game-key]")) {
    button.addEventListener("pointerdown",event=>{
      event.preventDefault(); audio.unlock();
      if(screen!=="playing"||game.is_finished()) { begin(); return; }
      button.setPointerCapture(event.pointerId);
      const bit=Number(button.dataset.gameKey);
      if(bit===1||bit===2||bit===16384||bit===32768) touchHeld.set(event.pointerId,bit);
      else if(bit===8) pressJump();
      else if(bit===16) pause=true;
    });
    for(const name of ["pointerup","pointercancel","lostpointercapture"]) button.addEventListener(name,event=>touchHeld.delete(event.pointerId));
  }
  const recognized = new Set(["ArrowUp","ArrowDown","ArrowLeft","ArrowRight","KeyA","KeyD","KeyR","Space","KeyP","Enter","Escape","F3"]);
  window.addEventListener("keydown", event => {
    if (event.code === "F2") {
      event.preventDefault();
      if (!event.repeat) tuning.toggle();
      return;
    }
    if(event.code==="F3"){event.preventDefault();if(!event.repeat)toggleHitboxes();return;}
    if (!recognized.has(event.code) || tuning.contains(event.target) || event.target instanceof HTMLInputElement || event.target instanceof HTMLButtonElement) return;
    event.preventDefault();
    audio.unlock();
    if(event.code==="Escape" && !event.repeat) { menu(); return; }
    if(screen!=="playing") {
      if(!event.repeat && (event.code==="Space"||event.code==="Enter"||event.code==="KeyR")) begin();
      return;
    }
    if((event.code==="Enter"||event.code==="Space") && game.is_finished() && !event.repeat) { begin(); return; }
    keys.add(event.code);
    if (!event.repeat) {
      if (event.code === "KeyR") reset = true;
      if (event.code === "Space") pressJump();
      if (event.code === "KeyP") pause = true;
    }
  });
  window.addEventListener("keyup", event => keys.delete(event.code));
  window.addEventListener("blur", () => {clearInput();clock.reset();audio.riding(false);});
  document.addEventListener("visibilitychange",()=>{clearInput();clock.reset();audio.riding(false);});
  let previous=0;
  function frame(now) {
    if(screen==="playing" && !document.hidden) {
      const held=steeringBits()&3;
      const edges=(reset?4:0)|jump|(pause?16:0);
      reset=pause=false; jump=0;
      clock.tick(now,held,edges);
      audio.events(game.take_events());
      audio.riding(Boolean(game.is_riding()),game.get_steer());
      best=saveBest(storage,best,game.get_score()>>>0);
    }
    game.set_best(best);
    if(screen==="playing") game.render();
    else {
      game.preview((now-previous)/1000);
      if(screen==="help") drawMenu();
    }
    previous=now;
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
}
start().catch(error => { status.textContent = String(error); console.error(error); });
