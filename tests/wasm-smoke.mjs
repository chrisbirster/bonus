import { readFile } from "node:fs/promises";
import assert from "node:assert/strict";
const bytes = await readFile(new URL("../web/game.wasm",import.meta.url));
const module = await WebAssembly.compile(bytes);
let calls = 0, hudArgs, pivot, rider, trick, iceDrawn=false;
const env=Object.fromEntries(WebAssembly.Module.imports(module).map(i=>{
  assert.equal(i.module,"env");
  assert.equal(i.kind,"function");
  return [i.name,(...args)=>{
    assert.ok(args.every(Number.isFinite));
    calls++;
    if(i.name==="hud")hudArgs=args;
    if(i.name==="world_begin")pivot=args;
    if(i.name==="rider_sprite")rider=args;
    if(i.name==="sprite"&&args[0]===14)iceDrawn=true;
    if(i.name==="trick_text")trick=args;
  }];
}));
const game=(await WebAssembly.instantiate(module,{env})).exports;
game.init();game.render();
assert.ok(calls>0);
assert.deepEqual(hudArgs.slice(0,3),[0,1,30000]);
assert.equal(pivot.length,3);
assert.ok(Math.abs(pivot[1]-rider[1])<.001);
assert.ok(pivot[2]>565 && pivot[2]<574);
assert.equal(game.get_tuning(7),16);
assert.equal(game.set_tuning(7,40),40);
assert.equal(game.set_tuning(4,100),12);
assert.equal(game.set_tuning(99,1),0);
game.update(0,4);
assert.equal(game.get_tuning(7),40);
game.reset_tuning();
assert.equal(game.get_tuning(7),16);
game.update(1/120,8);
assert.ok(game.take_events()&1);
assert.equal(game.take_events(),0);
game.update(1/120,16);game.render();assert.equal(hudArgs[4],1);
game.update(0,4);
for(let i=0;i<360;i++) {game.update(1/120,i===60?8:0);if(i%30===0)game.render();}
assert.ok(game.get_score()>=0);
// Replay calibrated aerial poses using the real WASM at 120 Hz.
// These are regression targets from the audit, not exact original engine traces.
function replay(key, frames) {
  game.update(0,4); trick=undefined;
  const samples=[];
  for(let i=1;i<=frames;i++) {
    game.update(1/120,i===1?(8|key):0);
    game.render();
    assert.equal(hudArgs[3],0,"clear center-lane replay unexpectedly crashed");
    samples.push({t:i/120,id:rider[0],y:rider[2]});
  }
  return samples;
}
const spin = replay(1,132);
for(const [frame,id] of [[12,4],[33,7],[49,5],[54,6],[65,4]]) assert.equal(spin[frame-1].id,id);
assert.deepEqual(trick,[1,0,0,0,1,1000]);
assert.ok(spin[47].y < pivot[2]-45);
assert.equal(spin[96].id,1,"scored landing should recover to arms-raised pose");
const combo = replay(512,198);
for(const id of [8,9,11,10])assert.ok(combo.some(s=>s.id===id),"missing combination pose "+id);
assert.deepEqual(trick,[0,0,0,1,1,3000]);
// At full left/right bank the grounded board stays on the camera pivot.
game.update(0,4);
for(let i=0;i<48;i++)game.update(1/120,2);
game.render();assert.ok(pivot[0]<-.15);assert.ok(Math.abs(pivot[1]-rider[1])<.001);
assert.ok(Math.abs(pivot[2]-rider[2])<.001);
for(let i=0;i<24;i++)game.update(1/120,1);
game.render();assert.ok(pivot[0]>0);
assert.ok(Math.abs(pivot[2]-rider[2])<.001);
// Verify the actual blue ice-mound atlas sprite is rendered in the isolated boulder fixture.
iceDrawn=false;assert.equal(game.validation_setup(2),1);game.render();assert.equal(iceDrawn,true);
console.log("WASM smoke passed", {drawCalls:calls, spinSamples:spin.length, comboSamples:combo.length});
