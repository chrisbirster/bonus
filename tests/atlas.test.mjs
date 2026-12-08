import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import test from "node:test";
import { createHash } from "node:crypto";

const atlas = JSON.parse(readFileSync(new URL("../web/assets/atlas.json", import.meta.url)));
const animations = JSON.parse(readFileSync(new URL("../web/assets/animations.json", import.meta.url)));
test(atlas.meta.image + " has 19 unique bounded and nonoverlapping rectangles", () => {
  const entries = Object.values(atlas.frames);
  assert.equal(entries.length, 19);
  assert.deepEqual(entries.map(x=>x.id), Array.from({length:19},(_,i)=>i));
  for (const [i, {frame:a}] of entries.entries()) {
    assert.ok(a.w > 0 && a.h > 0 && a.x >= 0 && a.y >= 0);
    assert.ok(a.x+a.w <= atlas.meta.size.w && a.y+a.h <= atlas.meta.size.h);
    for (const {frame:b} of entries.slice(i+1)) {
      assert.ok(a.x+a.w <= b.x || b.x+b.w <= a.x || a.y+a.h <= b.y || b.y+b.h <= a.y);
    }
  }
});
test("animations reference existing atlas frames", () => {
  for (const value of Object.values(animations)) {
    if (value.frames) for (const name of value.frames) assert.ok(atlas.frames[name], name);
  }
});

test("canonical PNG matches atlas dimensions and SHA-256", () => {
  assert.equal(atlas.meta.image, "spritesheet.png");
  const png = readFileSync(new URL("../web/assets/spritesheet.png", import.meta.url));
  assert.equal(png.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
  assert.equal(png.readUInt32BE(16), atlas.meta.size.w);
  assert.equal(png.readUInt32BE(20), atlas.meta.size.h);
  assert.equal(createHash("sha256").update(png).digest("hex"), atlas.meta.sha256);
});
