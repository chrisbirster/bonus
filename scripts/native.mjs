import {spawnSync} from "node:child_process";
import {mkdirSync} from "node:fs";
import {join} from "node:path";
function run(cmd,args){
  const p=spawnSync(cmd,args,{stdio:"inherit"});
  if(p.error)throw p.error;
  if(p.status!==0)process.exit(p.status??1);
}
const pc=spawnSync("pkg-config",["--cflags","--libs","raylib"],{encoding:"utf8"});
if(pc.status!==0){
  console.error("Raylib development library required. On macOS: brew install raylib pkg-config");
  process.exit(1);
}
mkdirSync("zig-out/bin",{recursive:true});
const smoke=process.argv.includes("--smoke");
const output=join("zig-out","bin",smoke?"bonus-native-smoke":"bonus-native");
run("zig",["build-exe",smoke?"src/native_smoke.zig":"src/native.zig","-O","ReleaseFast","-lc",...pc.stdout.trim().split(/\s+/).filter(Boolean),"-femit-bin="+output]);
if(!process.argv.includes("--build-only"))run("./"+output,[]);
