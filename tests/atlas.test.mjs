import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import test from "node:test";

const atlas = JSON.parse(readFileSync(new URL("../web/assets/atlas.json", import.meta.url)));
const animations = JSON.parse(readFileSync(new URL("../web/assets/animations.json", import.meta.url)));
const v2 = JSON.parse(readFileSync(new URL("../web/assets/atlas-v2.json", import.meta.url)));
for (const current of [atlas, v2]) test(current.meta.image + " has 19 unique bounded and nonoverlapping rectangles", () => {
  const entries = Object.values(current.frames);
  assert.equal(entries.length, 19);
  assert.deepEqual(entries.map(x=>x.id), Array.from({length:19},(_,i)=>i));
  for (const [i, {frame:a}] of entries.entries()) {
    assert.ok(a.w > 0 && a.h > 0 && a.x >= 0 && a.y >= 0);
    assert.ok(a.x+a.w <= current.meta.size.w && a.y+a.h <= current.meta.size.h);
    for (const {frame:b} of entries.slice(i+1)) {
      assert.ok(a.x+a.w <= b.x || b.x+b.w <= a.x || a.y+a.h <= b.y || b.y+b.h <= a.y);
    }
  }
});
test("animations reference existing atlas frames", () => {
  for (const value of Object.values(animations)) {
    if (value.frames) for (const name of value.frames) assert.ok(atlas.frames[name] && v2.frames[name], name);
  }
});
