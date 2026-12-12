import {readFile} from "node:fs/promises";
import assert from "node:assert/strict";
const bytes=await readFile(new URL("../zig-out/web/game.wasm",import.meta.url));
const module=await WebAssembly.compile(bytes);
const atlas=Object.values(JSON.parse(await readFile(new URL("../assets/atlas.json",import.meta.url),"utf8")).frames);
let game,calls=0,lines=0,draws=[],texts=[];
const view=()=>new DataView(game.memory.buffer);
const floats=(p,n)=>Array.from({length:n},(_,i)=>view().getFloat32(p+i*4,true));
function str(p){const b=new Uint8Array(game.memory.buffer);let e=p;while(b[e])e++;return new TextDecoder().decode(b.subarray(p,e));}
const env=Object.fromEntries(WebAssembly.Module.imports(module).map(i=>{
  assert.equal(i.module,"env");assert.equal(i.kind,"function");assert.match(i.name,/^[A-Z]/);
  return [i.name,(...a)=>{
    assert.ok(a.every(Number.isFinite));calls++;
    if(i.name==="LoadTexture"){[1,1024,898,1,7].forEach((n,j)=>view().setUint32(a[0]+4*j,n,true));}
    if(i.name==="DrawTexturePro"){
      const src=floats(a[1],4),dst=floats(a[2],4);
      const frame=atlas.find(f=>[f.frame.x,f.frame.y,f.frame.w,f.frame.h].every((n,j)=>n===src[j]));
      assert.ok(frame,"unknown atlas frame");
      draws.push([frame.id,...dst]);
    }
    if(i.name==="DrawText")texts.push(str(a[0]));
    if(i.name==="DrawLineEx")lines++;
    return 0;
  }];
}));
game=(await WebAssembly.instantiate(module,{env})).exports;
assert.equal(game.InitGame(),1);game.render();assert.ok(calls>0);
assert.ok(texts.includes("Score: 0")&&texts.includes("Level 1")&&texts.includes("Exit at 30,000"));
const grounded=draws.find(a=>a[0]===0);assert.ok(grounded);
assert.ok(grounded[2]>565&&grounded[2]<574);
assert.equal(game.toggle_debug(),1);game.render();assert.ok(lines>4);
assert.equal(game.toggle_debug(),0);lines=0;game.render();assert.equal(lines,0);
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
game.update(1/120,16);texts=[];game.render();assert.ok(texts.includes("Paused"));
game.update(0,4);
for(let i=0;i<360;i++) {game.update(1/120,i===60?8:0);if(i%30===0)game.render();}
assert.ok(game.get_score()>=0);
// Replay calibrated aerial poses using the real WASM at 120 Hz.
// These are regression targets from the audit, not exact original engine traces.
function replay(key, frames) {
  assert.equal(game.validation_setup(2),1);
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
    draws=[];game.render();
    assert.equal(game.is_finished(),0,"clear center-lane replay unexpectedly crashed");
    const rider=draws.find(a=>a[0]<=11);assert.ok(rider);
    samples.push({t:i/120,id:rider[0],y:rider[2]});
  }
  return samples;
}
const spin = replay(1,132);
for(const id of [4,7,5,6]) assert.ok(spin.some(s=>s.id===id));
assert.equal(game.validation_read(10),1000);
assert.ok(spin[47].y < grounded[2]-45);
assert.equal(spin[96].id,1,"scored landing should recover to arms-raised pose");
const combo = replay(512,198);
for(const id of [8,9,11,10])assert.ok(combo.some(s=>s.id===id),"missing combination pose "+id);
assert.equal(game.validation_read(10),3000);
for(const [bits,label,points,pose] of [[32768,"Tail Grab",300,10],[32769,"Edge Grab",500,4],[16385,"Huge 720",2500,5],[16384,"Double Backflip to Tail Grab",3000,9]]) {
  texts=[];
  const flight=replay(bits,180);
  assert.ok(flight.some(s=>s.id===pose));
  assert.ok(texts.includes(label));
  assert.equal(game.validation_read(10),points);
}
game.init();texts=[];draws=[];game.preview(.04);
assert.ok(texts.includes("Click here or press SPACE"));
assert.ok(!draws.some(a=>a[0]<=11));
assert.equal(game.get_score(),0);
game.validation_setup(2);
for(let i=0;i<65;i++)game.update(1/120,0);
assert.equal(game.is_finished(),1);
const frozen=game.get_score();
const depth=game.validation_read(18);
for(let i=0;i<240;i++)game.update(1/120,0);
texts=[];draws=[];game.render();
assert.equal(game.get_score(),frozen);
assert.notEqual(game.validation_read(18),depth);
assert.ok(texts.includes("Click here or press SPACE"));
assert.ok(!draws.some(a=>a[0]<=11));
// Verify real DrawTexturePro commands keep the rider on its projected anchor.
game.update(0,4);
for(let i=0;i<48;i++)game.update(1/120,2);
draws=[];game.render();assert.ok(game.validation_read(2)<-.15);
let rider=draws.find(a=>a[0]<=11);
assert.ok(Math.abs(rider[1]-game.validation_read(16))<.001);
assert.ok(Math.abs(rider[2]-game.validation_read(17))<.001);
for(let i=0;i<24;i++)game.update(1/120,1);
draws=[];game.render();assert.ok(game.validation_read(2)>0);
rider=draws.find(a=>a[0]<=11);
assert.ok(Math.abs(rider[2]-game.validation_read(17))<.001);
assert.equal(game.validation_setup(2),1);draws=[];game.render();assert.ok(draws.some(a=>a[0]===14));
// Preserve the tree dimensions requested in cbb6bb6 (+50% over the
// earlier base). Compare actual WASM drawing commands at the original
// initial row depths, independently of later camera position changes.
game.init();draws=[];game.render();
const large=draws.filter(a=>a[0]===12).sort((a,b)=>b[3]-a[3])[0];
const small=draws.filter(a=>a[0]===13).sort((a,b)=>b[3]-a[3])[0];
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
game.set_tuning(0,1);draws=[];game.render();
const reduced=draws.filter(a=>a[0]===12).sort((a,b)=>b[3]-a[3])[0];
assert.ok(Math.abs(large[3]/reduced[3]-1.5)<.001);
game.reset_tuning();draws=[];game.render();
const restored=draws.filter(a=>a[0]===12).sort((a,b)=>b[3]-a[3])[0];
assert.ok(Math.abs(restored[3]-large[3])<.001);
console.log("Approved tree size regression passed",{large:large.slice(3),small:small.slice(3)});
console.log("WASM smoke passed", {drawCalls:calls, spinSamples:spin.length, comboSamples:combo.length});
