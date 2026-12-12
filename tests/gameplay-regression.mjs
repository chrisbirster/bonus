import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {createReplay,summarize,HZ} from "../web/replay.js";
import {compareReference} from "../web/measurements.js";
const evidence=JSON.parse(await readFile(new URL("../web/reference-measurements.json",import.meta.url),"utf8"));
const fixture=JSON.parse(await readFile(new URL("../web/reference-gameplay.json",import.meta.url),"utf8"));
const module=await WebAssembly.compile(await readFile(new URL("../zig-out/web/game.wasm",import.meta.url)));
const env=Object.fromEntries(WebAssembly.Module.imports(module).map(i=>[i.name,(...args)=>assert.ok(args.every(Number.isFinite))]));
const game=(await WebAssembly.instantiate(module,{env})).exports;
const replay=createReplay(game), reports={};
for(const s of fixture.scenarios){
  replay.reset(s);const end=Math.round(s.seconds*HZ);replay.seek(end);
  const samples=replay.samples, summary=summarize(samples);
  assert.equal(samples.length,end+1);
  assert.ok(samples.every(v=>Object.values(v).every(x=>typeof x!=="number"||Number.isFinite(x))));
  replay.seek(0);replay.seek(end);assert.deepEqual(replay.samples,samples,"non-deterministic seek "+s.id);
  reports[s.id]={...summary,final:samples.at(-1),measured:compareReference(s,samples,summary,evidence.samples[s.id],evidence.tolerances)};
}
for(const id of ["rock-crash","tree-crash"]) {
  assert.ok(reports[id].final.crashed);
  assert.ok(Math.abs(reports[id].crash-.5)<.03);
  assert.equal(reports[id].trickPoints,0);
}
for(const id of ["straight","carve-left","carve-right","reverse","rock-spin","ramp","spin","720","flip","combo"])assert.equal(reports[id].final.crashed,false,id);
assert.ok(reports["carve-left"].final.x<0);
assert.ok(reports["carve-right"].final.x>0);
assert.ok(reports.reverse.final.x<reports["carve-right"].final.x);
assert.ok(Math.abs(reports["carve-left"].maxBankDegrees-reports["carve-right"].maxBankDegrees)<.001);
assert.ok(Math.abs(reports["rock-spin"].takeoff-.5)<=1/HZ+1e-6);
assert.equal(reports["rock-spin"].trickPoints,1000);
assert.equal(reports.ramp.trickPoints,0);
assert.equal(reports['empty-space'].takeoff,null);
assert.equal(reports['empty-space'].trickPoints,0);
assert.equal(reports['empty-space'].final.crashed,false);
for(const [id,points] of [["rock-flip",1500],["rock-spin-right",1000],["ramp-flip",1500],["ramp-spin-left",1000],["ramp-spin-right",1000]]){
  assert.equal(reports[id].final.crashed,false,id);
  assert.equal(reports[id].trickPoints,points,id);
  assert.ok(reports[id].landing>reports[id].takeoff,id);
}
assert.deepEqual(reports["rock-spin-right"].poseOrder,[4,6,5,7,4]);
assert.equal(reports.spin.trickPoints,1000);
assert.equal(reports["720"].trickPoints,2500);
assert.equal(reports.flip.trickPoints,1500);
assert.equal(reports.combo.trickPoints,3000);
assert.deepEqual(reports.spin.poseOrder,[4,7,5,6,4]);
assert.deepEqual(reports["720"].poseOrder,[4,7,5,6,4,7,5,6,4]);
assert.ok(reports.spin.celebration>reports.spin.landing);
assert.ok(reports.combo.celebration>reports.combo.landing);
for(const s of fixture.scenarios.filter(s=>s.reference?.visibleSequenceSeconds)){
  const actual=reports[s.id],range=s.reference.visibleSequenceSeconds;
  console.log("Reference diagnostic",s.id,{observedSeconds:range,replaySeconds:actual.visibleSequenceSeconds,withinObserved:actual.visibleSequenceSeconds>=range[0]&&actual.visibleSequenceSeconds<=range[1],poseOrder:actual.poseOrder,celebration:actual.celebration});
}
assert.equal(reports["rock-spin"].measured.plateau.withinTolerance,true);
assert.equal(reports["forest-carve"].final.crashed,false);
assert.equal(reports["forest-carve"].measured.camera.withinProvisionalTolerance,true);
assert.ok(reports["forest-carve"].final.score>385670);
assert.ok(reports["rock-spin"].obstacleApproach.length>=4);
const widths=reports["rock-spin"].obstacleApproach.map(s=>s.width);
assert.ok(widths.every((w,i)=>i===0||w>=widths[i-1]));
console.log("Forest camera and approach diagnostics",reports["forest-carve"].measured.camera,reports["rock-spin"].measured.approach);
for(const id of ["rock-spin","combo"]) {
  console.log("Measured alignment",id,{celebration:reports[id].measured.celebration,error:reports[id].measured.celebrationError,withinTolerance:reports[id].measured.celebrationWithinTolerance});
  assert.equal(reports[id].measured.celebrationWithinTolerance,true,id+" landing timing");
}
console.log("Gameplay regression passed:",Object.keys(reports).length,"deterministic scenarios");
