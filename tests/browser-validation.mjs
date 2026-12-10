import {spawn,execFileSync} from "node:child_process";
import {mkdtemp,rm,mkdir,writeFile} from "node:fs/promises";
import {tmpdir} from "node:os";
import {join} from "node:path";
import assert from "node:assert/strict";
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const chrome=process.env.CHROME_BIN||["google-chrome","chromium","chromium-browser"].find(name=>{try{execFileSync(name,["--version"],{stdio:"ignore"});return true}catch{return false}});
if(!chrome)throw Error("Install Chromium/Chrome or set CHROME_BIN");
const profile=await mkdtemp(join(tmpdir(),"bonus-browser-"));
const server=spawn(process.execPath,["scripts/serve.mjs"],{env:{...process.env,PORT:"0"},stdio:["ignore","pipe","inherit"]});
let browser,ws;
try {
  const url=await new Promise((resolve,reject)=>{
    const timeout=setTimeout(()=>reject(Error("server timeout")),10000);
    server.stdout.on("data",d=>{const m=String(d).match(/http:\/\/localhost:\d+/);if(m){clearTimeout(timeout);resolve(m[0]);}});
    server.on("exit",()=>{clearTimeout(timeout);reject(Error("server exited"));});
  });
  browser=spawn(chrome,["--headless","--no-sandbox","--disable-dev-shm-usage","--no-first-run","--remote-debugging-port=0","--user-data-dir="+profile,"--window-size=1440,1000","about:blank"],{stdio:["ignore","ignore","pipe"]});
  const base=await new Promise((resolve,reject)=>{
    const timeout=setTimeout(()=>reject(Error("Chrome debug endpoint timeout")),15000);
    browser.stderr.on("data",d=>{const m=String(d).match(/DevTools listening on ws:\/\/([^/]+)/);if(m){clearTimeout(timeout);resolve("http://"+m[1]);}});
    browser.on("exit",()=>{clearTimeout(timeout);reject(Error("Chrome exited"));});
  });
  const pages=await (await fetch(base+"/json/list")).json();
  ws=new WebSocket(pages.find(p=>p.type==="page").webSocketDebuggerUrl);
  await new Promise((resolve,reject)=>{ws.onopen=resolve;ws.onerror=reject;});
  let id=0;const pending=new Map(),errors=[];
  ws.onmessage=e=>{
    const m=JSON.parse(e.data);
    if(m.id){const cb=pending.get(m.id);if(cb){pending.delete(m.id);m.error?cb.reject(Error(m.error.message)):cb.resolve(m.result);}}
    if(m.method==="Runtime.exceptionThrown")errors.push(m.params.exceptionDetails.text);
  };
  function cdp(method,params={}){
    return new Promise((resolve,reject)=>{const n=++id;pending.set(n,{resolve,reject});ws.send(JSON.stringify({id:n,method,params}));setTimeout(()=>{if(pending.delete(n))reject(Error("CDP timeout "+method));},10000).unref();});
  }
  async function evaluate(expression){
    const r=await cdp("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true});
    if(r.exceptionDetails)throw Error(r.exceptionDetails.text);
    return r.result.value;
  }
  async function until(expression){
    for(let i=0;i<100;i++){if(await evaluate(expression))return;await sleep(100);}
    throw Error("Browser condition timeout: "+expression);
  }
  await cdp("Runtime.enable");await cdp("Page.enable");
  await cdp("Page.navigate",{url:url+"/validation.html"});
  await until('document.documentElement.dataset.validationReady==="true"');
  assert.equal(await evaluate('document.querySelector("#scenario").options.length'),12);
  assert.equal(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).metrics.trickPoints'),1000);
  await evaluate('document.querySelector("#forward").click()');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#telemetry").textContent).tick'),2);
  await evaluate('document.querySelector("#scenario").value="combo";document.querySelector("#scenario").dispatchEvent(new Event("change"))');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).metrics.trickPoints'),3000);
  await evaluate('document.querySelector("#timeline").value=80;document.querySelector("#timeline").dispatchEvent(new Event("input"))');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#telemetry").textContent).tick'),80);
  // Assert the real canvas draws nonblank distinct pixels, not just a mock draw call.
  assert.ok(await evaluate('(()=>{const c=document.querySelector("#current").getContext("2d");return new Set([c.getImageData(10,10,1,1).data.join(),c.getImageData(400,110,1,1).data.join(),c.getImageData(400,500,1,1).data.join()]).size>1})()'));
  const out=process.env.VALIDATION_SCREENSHOTS||"test-results";
  await mkdir(out,{recursive:true});
  const image=await cdp("Page.captureScreenshot",{format:"png"});
  await writeFile(join(out,"validation-combo.png"),Buffer.from(image.data,"base64"));
  await cdp("Page.navigate",{url:url+"/"});
  await until('document.querySelector("#status")?.textContent==="Sprites loaded" && document.querySelector("#tuning-fields")?.children.length===10');
  await evaluate('document.querySelector("#play-game").click()');
  await sleep(150);
  assert.deepEqual(errors,[]);
  console.log("Browser validation passed: real Canvas, scenario switching, frame step, scrub and game startup");
} finally {
  ws?.close();browser?.kill();server.kill();
  if(browser&&browser.exitCode===null)await Promise.race([new Promise(r=>browser.once("exit",r)),sleep(2000)]);
  await rm(profile,{recursive:true,force:true,maxRetries:4,retryDelay:100});
}
