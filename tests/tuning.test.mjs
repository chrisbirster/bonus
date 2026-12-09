import test from "node:test";
import assert from "node:assert/strict";
import { controls, snapshot, restore } from "../web/tuning.js";
test("tuning IDs and settings round-trip", () => {
  assert.deepEqual(controls.map(c=>c.id),Array.from({length:10},(_,i)=>i));
  const values = controls.map(c=>c.min);
  const game = {get_tuning:id=>values[id],set_tuning:(id,v)=>values[id]=v};
  restore(game,{tree_scale:1.5,active_objects:24,downhill_speed:20,camera_follow:.42,unknown:5,stump_scale:NaN});
  const saved = snapshot(game);
  assert.equal(saved.tree_scale,1.5);
  assert.equal(saved.active_objects,24);
  assert.equal(saved.downhill_speed,20);
  assert.equal(saved.camera_follow,.42);
  assert.equal(saved.stump_scale,.5);
  assert.equal(Object.hasOwn(saved,"unknown"),false);
  assert.equal(Object.keys(saved).length,10);
});
