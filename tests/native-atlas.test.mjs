import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
test("native Raylib atlas coordinates match the canonical web atlas",()=>{
  const canonical=Object.values(JSON.parse(readFileSync(new URL("../web/assets/atlas.json",import.meta.url),"utf8")).frames).sort((a,b)=>a.id-b.id);
  const native=readFileSync(new URL("../src/render/atlas.zig",import.meta.url),"utf8");
  const rows=[...native.matchAll(/\.\{ \.x = ([\d.]+), \.y = ([\d.]+), \.w = ([\d.]+), \.h = ([\d.]+), \.ax = ([\d.]+), \.ay = ([\d.]+) \}/g)].map(m=>m.slice(1).map(Number));
  assert.deepEqual(rows,canonical.map(e=>[e.frame.x,e.frame.y,e.frame.w,e.frame.h,e.anchor.x,e.anchor.y]));
});
