import test from "node:test";
import assert from "node:assert/strict";
import {findChrome} from "./find-chrome.mjs";
const system="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const user="/Users/test/Applications/Chromium.app/Contents/MacOS/Chromium";
const pick=(platform,path)=>findChrome({override:"",platform,home:"/Users/test",available:c=>c===path});
test("finds macOS system and user application bundles",()=>{
  assert.equal(pick("darwin",system),system);
  assert.equal(pick("darwin",user),user);
});
test("retains Linux PATH discovery",()=>assert.equal(pick("linux","google-chrome"),"google-chrome"));
test("explicit override is honored as one path including spaces",()=>assert.equal(findChrome({override:system,available:c=>c===system}),system));
test("invalid override or missing browser reports actionable error",()=>{
  assert.throws(()=>findChrome({override:"/missing",available:()=>false}),/CHROME_BIN is not executable/);
  assert.throws(()=>pick("darwin","missing"),/Chrome not found.*CHROME_BIN/);
});
