import { readFile } from "node:fs/promises";
import assert from "node:assert/strict";
const bytes = await readFile(new URL("../web/game.wasm",import.meta.url));
const module = await WebAssembly.compile(bytes);
let calls = 0, hudArgs, pivot, rider, trick, iceDrawn=false, treeDraws=[], debugLines=0, debugEnabled=0;
const env=Object.fromEntries(WebAssembly.Module.imports(module).map(i=>{
  assert.equal(i.module,"env");
  assert.equal(i.kind,"function");
  return [i.name,(...args)=>{
    assert.ok(args.every(Number.isFinite));
    calls++;
    if(i.name==="debug_begin")debugEnabled=args[0];
    if(i.name==="debug_line")debugLines++;
    if(i.name==="hud")hudArgs=args;
    if(i.name==="world_begin")pivot=args;
    if(i.name==="rider_sprite")rider=args;
    if(i.name==="sprite"&&args[0]===14)iceDrawn=true;
    if(i.name==="sprite"&&(args[0]===12||args[0]===13))treeDraws.push(args);
    if(i.name==="trick_text")trick=args;
  }];
}));
const game=(await WebAssembly.instantiate(module,{env})).exports;
game.init();game.render();
assert.ok(calls>0);
assert.equal(debugEnabled,0);assert.equal(debugLines,0);
assert.equal(game.toggle_debug(),1);game.render();
assert.equal(debugEnabled,1);assert.ok(debugLines>4);
assert.equal(game.toggle_debug(),0);debugLines=0;game.render();
assert.equal(debugEnabled,0);assert.equal(debugLines,0);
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
assert.equal(game.take_events()&1,0);
assert.equal(game.validation_setup(2),1);
for(let i=0;i<48;i++)game.update(1/120,0);
game.update(1/120,8);
assert.equal(game.take_events()&1,0);
assert.equal(game.validation_read(27),1);
for(let i=0;i<12;i++)game.update(1/120,0);
assert.ok(game.take_events()&1);
assert.equal(game.take_events(),0);
game.update(1/120,16);game.render();assert.equal(hudArgs[4],1);
game.update(0,4);
for(let i=0;i<360;i++) {game.update(1/120,i===60?8:0);if(i%30===0)game.render();}
assert.ok(game.get_score()>=0);
// Replay calibrated aerial poses using the real WASM at 120 Hz.
// These are regression targets from the audit, not exact original engine traces.
function replay(key, frames) {
  assert.equal(game.validation_setup(2),1); trick=undefined;
  for(let i=0;i<48;i++)game.update(1/120,0);
  game.update(1/120,8|key);
  assert.equal(game.validation_read(27),1);
  assert.equal(game.take_events()&1,0);
  for(let i=0;i<20;i++){
    game.update(1/120,0);
    if(game.take_events()&1)break;
  }
  assert.ok(game.validation_read(3)>0);
  const samples=[];
  for(let i=1;i<=frames;i++) {
    game.update(1/120,0);
    game.render();
    assert.equal(hudArgs[3],0,"clear center-lane replay unexpectedly crashed");
    samples.push({t:i/120,id:rider[0],y:rider[2]});
  }
  return samples;
}
const spin = replay(1,132);
for(const id of [4,7,5,6]) assert.ok(spin.some(s=>s.id===id));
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
// Preserve the tree dimensions requested in cbb6bb6 (+50% over the
// earlier base). Compare actual WASM drawing commands at the original
// initial row depths, independently of later camera position changes.
game.init();treeDraws=[];game.render();
const large=treeDraws.filter(a=>a[0]===12).sort((a,b)=>b[3]-a[3])[0];
const small=treeDraws.filter(a=>a[0]===13).sort((a,b)=>b[3]-a[3])[0];
assert.ok(large&&small);
const pitch=5*Math.PI/180,focal=300/Math.tan(69*Math.PI/360);
function projectedSize(z,w,h){
  const project=y=>{
    const dy=y-1.55,dz=z+2.6,depth=dz*Math.cos(pitch)-dy*Math.sin(pitch);
    return {y:347-focal*(dy*Math.cos(pitch)+dz*Math.sin(pitch))/depth,k:focal/depth};
  };
  const ground=project(0);
  return [w*ground.k,ground.y-project(h).y];
}
// First large tree at z=18 and first small tree at z=20.1.
for(const [actual,expected] of [[large,projectedSize(18,3.19125,3.036)],[small,projectedSize(20.1,1.63875,1.6905)]]){
  assert.ok(Math.abs(actual[3]-expected[0])<.01,"tree width changed from approved baseline");
  assert.ok(Math.abs(actual[4]-expected[1])<.01,"tree height changed from approved baseline");
}
assert.equal(game.get_tuning(0),1.5);
game.set_tuning(0,1);treeDraws=[];game.render();
const reduced=treeDraws.filter(a=>a[0]===12).sort((a,b)=>b[3]-a[3])[0];
assert.ok(Math.abs(large[3]/reduced[3]-1.5)<.001);
game.reset_tuning();treeDraws=[];game.render();
const restored=treeDraws.filter(a=>a[0]===12).sort((a,b)=>b[3]-a[3])[0];
assert.ok(Math.abs(restored[3]-large[3])<.001);
console.log("Approved tree size regression passed",{large:large.slice(3),small:small.slice(3)});
console.log("WASM smoke passed", {drawCalls:calls, spinSamples:spin.length, comboSamples:combo.length});
