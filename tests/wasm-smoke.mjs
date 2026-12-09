import { readFile } from "node:fs/promises";
import assert from "node:assert/strict";
const bytes = await readFile(new URL("../web/game.wasm",import.meta.url));
const module = await WebAssembly.compile(bytes);
let calls = 0, hudArgs, pivot, rider;
const env=Object.fromEntries(WebAssembly.Module.imports(module).map(i=>{
  assert.equal(i.module,"env");
  assert.equal(i.kind,"function");
  return [i.name,(...args)=>{
    assert.ok(args.every(Number.isFinite));
    calls++;
    if(i.name==="hud")hudArgs=args;
    if(i.name==="world_begin")pivot=args;
    if(i.name==="rider_sprite")rider=args;
  }];
}));
const game=(await WebAssembly.instantiate(module,{env})).exports;
game.init();game.render();
assert.ok(calls>0);
assert.deepEqual(hudArgs.slice(0,3),[0,1,30000]);
assert.equal(pivot.length,3);
assert.ok(Math.abs(pivot[1]-rider[1])<.001);
assert.ok(pivot[2]>540 && pivot[2]<558);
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
console.log("WASM smoke passed", {drawCalls:calls});
