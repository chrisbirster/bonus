import test from "node:test";
import assert from "node:assert/strict";
import { makeClock } from "../web/clock.js";
import { loadBest, saveBest } from "../web/scores.js";
import { createAudio } from "../web/audio.js";
test("fixed clock runs equally at 30, 60 and 120 fps",()=>{
  for(const fps of [30,60,120]){
    let count=0,seconds=0;
    const c=makeClock(dt=>{count++;seconds+=dt;});
    for(let i=0;i<=fps;i++)c.tick(i*1000/fps,0,0);
    assert.equal(count,120);
    assert.ok(Math.abs(seconds-1)<1e-8);
  }
});
test("clock retains edges, consumes once, caps catch-up",()=>{
  const calls=[];const c=makeClock((dt,bits)=>calls.push(bits));
  c.tick(0,0,8); c.tick(2,0,32); c.tick(20,1,0);
  assert.deepEqual(calls,[41,1]);
  c.tick(10000,0,0);assert.equal(calls.length,14);
  c.reset();c.tick(10001,0,0);assert.equal(calls.length,14);
});
test("high score monotonic and blocked storage safe",()=>{
  const m=new Map(),s={getItem:k=>m.get(k),setItem:(k,v)=>m.set(k,v)};
  assert.equal(loadBest(s),0);assert.equal(saveBest(s,0,500),500);
  assert.equal(saveBest(s,500,100),500);assert.equal(loadBest(s),500);
  assert.equal(saveBest(undefined,500,600),600);
  assert.equal(loadBest(undefined),0);
});
test("audio is safe before user interaction",()=>{
  const a=createAudio();a.setMuted(true);a.setVolume(.2);a.riding(true,1);a.events(31);
});
