import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {createRaylib} from "../zig-out/web/raylib.js";
// Generic demo exercises actual WASM pointers, colors, strings, input and
// lifecycle against the same runtime; no Bonus import names allowed.
const rects=[],labels=[];
const ctx={setTransform(){},fillRect(...a){rects.push({a,color:this.fillStyle});},fillText(...a){labels.push(a);}};
const canvas={getContext:()=>ctx,setAttribute(){}};
const runtime=createRaylib(canvas);
const game=await runtime.instantiate(await readFile(new URL("../zig-out/web/raylib-demo.wasm",import.meta.url)));
game.InitGame();assert.equal(canvas.width,400);assert.equal(canvas.height,240);
game.GameFrame();assert.deepEqual(rects.at(-1).a,[60,100,48,48]);assert.equal(rects.at(-1).color,"rgba(0,228,48,1)");
assert.equal(labels.at(-1)[0],"Arrow keys move the square");
runtime.setKey(262,true);game.GameFrame();assert.equal(rects.at(-1).a[0],62);
game.CloseGame();
const bonus=await WebAssembly.compile(await readFile(new URL("../zig-out/web/game.wasm",import.meta.url)));
for(const i of WebAssembly.Module.imports(bonus))assert.ok(i.module==="env"&&typeof runtime.env[i.name]==="function","non-Raylib import "+i.name);
console.log("Raylib ABI verified with independent Zig WASM demo and Bonus import contract");

// Raylib key edges survive a short tap before the next frame; repeat does not create new edges.
runtime.setKey(32,true);runtime.setKey(32,false);assert.equal(runtime.env.IsKeyDown(32),0);assert.equal(runtime.env.IsKeyPressed(32),1);
