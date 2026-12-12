import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {runTiming,sweepTiming,classify} from "../zig-out/web/timing.js";
const module=await WebAssembly.compile(await readFile(new URL("../zig-out/web/game.wasm",import.meta.url)));
const env=Object.fromEntries(WebAssembly.Module.imports(module).map(i=>[i.name,()=>{}]));
const game=(await WebAssembly.instantiate(module,{env})).exports;
const base={kind:0,offset:0,speed:18,duration:.7,scale:1.75,direction:0};
for(const direction of [0,1,2]){
  const settings={...base,direction};
  const r=runTiming(game,settings,100);
  assert.equal(r.contact.contact,1);
  assert.equal(r.final.points,direction===0?1500:1000);
  assert.equal(r.final.crashed,false);
  assert.ok(r.contact.contactAir>0);
  assert.ok(r.takeoff.time>=1.5-1/120 && r.takeoff.time<=1.5+1/120);
  assert.ok(r.samples.some(s=>s.armed&&s.air===0));
  assert.ok(r.samples.filter(s=>s.time<1.5-1/120).every(s=>s.air===0 && s.elevation===0));
  assert.ok(r.samples.some(s=>s.time>1.5 && s.elevation>0.3));
}
assert.equal(runTiming(game,base,null).contact.contact,2);
assert.equal(runTiming(game,base,-100).final.crashed,true);
assert.equal(runTiming(game,base,1000).final.crashed,true);
assert.equal(runTiming(game,{...base,offset:.25},100).contact.contact,5);
const ramp={...base,kind:1};
assert.equal(runTiming(game,ramp,null).contact.contact,3);
assert.equal(classify(runTiming(game,ramp,50),1),"success");
assert.equal(classify(runTiming(game,ramp,300),1),"success");
assert.equal(classify(runTiming(game,ramp,550),1),"none");
assert.equal(runTiming(game,ramp,null).final.points,0);
assert.equal(runTiming(game,base,300).final.points,1500);
assert.equal(runTiming(game,base,400).final.points,1500);
assert.equal(runTiming(game,base,550).final.crashed,true);
for(const speed of [5,40]){
  const fast=runTiming(game,{...base,speed},100);
  assert.equal(fast.contact.contact,1);
  assert.equal(fast.final.crashed,false);
  assert.equal(fast.final.points,1500);
}
const rows=sweepTiming(game,base);
assert.equal(rows.length,57);
assert.ok(rows.some(r=>r.classification==="crash")&&rows.some(r=>r.classification==="success"));
console.log("Jump timing sweep",JSON.stringify(rows.filter(r=>r.classification==="success").map(r=>r.lead)));
console.log("Timing regression passed: Space selection, late/early collision, lateral miss, ramp launch");
