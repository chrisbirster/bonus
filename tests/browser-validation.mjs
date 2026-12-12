import {spawn} from "node:child_process";
import {findChrome} from "./find-chrome.mjs";
import {mkdtemp,rm,mkdir,writeFile} from "node:fs/promises";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import assert from "node:assert/strict";
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const chrome=findChrome();
console.log("Browser executable:",chrome);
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
    if(r.exceptionDetails)throw Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
    return r.result.value;
  }
  async function until(expression){
    for(let i=0;i<100;i++){if(await evaluate(expression))return;await sleep(100);}
    throw Error("Browser condition timeout: "+expression);
  }
  await cdp("Runtime.enable");await cdp("Page.enable");
  // The generic launcher is tested without the Bonus host or custom imports.
  await cdp("Page.navigate",{url:url+"/raylib-demo.html"});
  await until('document.querySelector("#status")?.textContent==="Running"');
  await until('document.querySelector("#game").getContext("2d").getImageData(70,110,1,1).data[1]===228');
  await cdp("Input.dispatchKeyEvent",{type:"keyDown",key:"ArrowRight",code:"ArrowRight",windowsVirtualKeyCode:39});
  await until('document.querySelector("#game").getContext("2d").getImageData(120,110,1,1).data[1]===228');
  await cdp("Input.dispatchKeyEvent",{type:"keyUp",key:"ArrowRight",code:"ArrowRight",windowsVirtualKeyCode:39});
  const genericProbe=await cdp("Page.addScriptToEvaluateOnNewDocument",{source:`
    const instantiate=WebAssembly.instantiate.bind(WebAssembly);
    WebAssembly.instantiate=async (...args)=>{
      const result=await instantiate(...args);
      if(result.instance?.exports.validation_setup)window.__genericGame=result.instance.exports;
      return result;
    };
  `});
  await cdp("Page.navigate",{url:url+"/raylib-runner.html"});
  await until('document.querySelector("#status")?.textContent==="Running"');
  await until('document.querySelector("#game").getContext("2d").getImageData(0,0,1,1).data[2]===160');
  assert.equal(await evaluate('document.querySelector("#game").width'),800);
  // Drive the genuine generic runner via its Raylib keyboard API, not the
  // specialized Bonus host or replay input bitmask.
  for(const [setup,arrow,points,modifier] of [[2,null,1500],[2,"ArrowLeft",1000],[2,"ArrowRight",1000],[3,null,1500],[3,"ArrowRight",1000],[2,null,300,"ArrowDown"],[3,"ArrowRight",500,"ArrowDown"],[2,"ArrowLeft",2500,"ArrowUp"],[3,null,3000,"ArrowUp"]]){
    await evaluate(`(()=>{
      const g=window.__genericGame;g.validation_setup(${setup});
      for(let i=0;i<24;i++)g.update(1/120,0);
      const key=(type,code)=>window.dispatchEvent(new KeyboardEvent(type,{code,bubbles:true,cancelable:true}));
      const modifier=${JSON.stringify(modifier)};
      if(modifier)key("keydown",modifier);
      const arrow=${JSON.stringify(arrow)};
      if(arrow)key("keydown",arrow);
      key("keydown","Space");key("keyup","Space");
      if(arrow)key("keyup",arrow);
      if(modifier)key("keyup",modifier);
      return true;
    })()`);
    await until('window.__genericGame.validation_read(27)===1');
    await until(`window.__genericGame.validation_read(10)===${points}`);
    assert.equal(await evaluate('window.__genericGame.is_finished()'),0);
  }
  await evaluate(`(()=>{const g=window.__genericGame;g.validation_setup(1);window.dispatchEvent(new KeyboardEvent("keydown",{key:" ",bubbles:true,cancelable:true}));window.dispatchEvent(new KeyboardEvent("keyup",{key:" ",bubbles:true,cancelable:true}));return true;})()`);
  await sleep(300);
  assert.equal(await evaluate('window.__genericGame.validation_read(3)'),0);
  assert.equal(await evaluate('window.__genericGame.validation_read(10)'),0);
  await cdp("Page.removeScriptToEvaluateOnNewDocument",{identifier:genericProbe.identifier});
  await cdp("Page.navigate",{url:url+"/validation.html"});
  await until('document.documentElement?.dataset.validationReady==="true"');
  assert.equal(await evaluate('document.querySelector("#scenario").options.length'),19);
  assert.equal(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).metrics.trickPoints'),1000);
  assert.ok(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).measured.meanAbsoluteSizeDelta.every(Number.isFinite)'));
  const visualReports={};
  async function captureReport(name){
    const report=await evaluate('({summary:JSON.parse(document.querySelector("#metrics").textContent),frames:JSON.parse(document.querySelector("#measurements").dataset.frames)})');
    visualReports[name]=report;
    // Compare only poses for which the original sample classification is
    // known. Pose-to-pose comparison avoids pretending inputs are identical.
    const targets = name==="combo"?{8:[274,199,447],9:[293,268,424],10:[188,285,431],11:[255,202,457]}:name==="rock-spin"?{4:[238,152,402]}:{};
    for(const [id,target] of Object.entries(targets)){
      const rows=report.frames.filter(row=>row.pose===Number(id)&&row.replayColorBox);
      assert.ok(rows.length>0,"missing rendered pose "+id);
      const candidates=rows.map(row=>{
        const [,y,w,h]=row.replayColorBox;
        return {w,h,cy:y+h/2,at:row.at,err:Math.abs(w-target[0])+Math.abs(h-target[1])+Math.abs(y+h/2-target[2])};
      });
      const best=candidates.sort((a,b)=>a.err-b.err)[0];
      assert.ok(Math.abs(best.w-target[0])<=45&&Math.abs(best.h-target[1])<=45&&Math.abs(best.cy-target[2])<=45,"pose bounds diverge "+name+" "+id+" "+JSON.stringify(best));
    }
    console.log("Rendered reference comparison",name,JSON.stringify(report.frames.map(f=>({at:f.at,ref:f.referenceColorBox,actual:f.replayColorBox??null,pose:f.pose}))));
  }
  await captureReport("rock-spin");
  // Use a local real recording when supplied, without committing/uploading it.
  // Otherwise a synthetic two-second browser-generated video tests the file
  // input and video-to-canvas path (not fidelity to original gameplay).
  if(process.env.BONUS_REFERENCE_VIDEO){
    const doc=await cdp("DOM.getDocument");
    const node=await cdp("DOM.querySelector",{nodeId:doc.root.nodeId,selector:"#reference"});
    await cdp("DOM.setFileInputFiles",{nodeId:node.nodeId,files:[resolve(process.env.BONUS_REFERENCE_VIDEO)]});
    await until('document.querySelector("#original").readyState>=2');
  }else{
    await evaluate(`(async()=>{
      const c=document.createElement("canvas");c.width=320;c.height=240;
      const ctx=c.getContext("2d"),stream=c.captureStream(15),rec=new MediaRecorder(stream),chunks=[];
      const done=new Promise(r=>{rec.ondataavailable=e=>chunks.push(e.data);rec.onstop=r;});
      rec.start();const timer=setInterval(()=>{ctx.fillStyle="#83bdcd";ctx.fillRect(0,0,320,240);ctx.fillStyle="#f23";ctx.fillRect(80,80,100,100);},60);
      await new Promise(r=>setTimeout(r,900));clearInterval(timer);rec.stop();await done;stream.getTracks().forEach(t=>t.stop());
      const dt=new DataTransfer();dt.items.add(new File(chunks,"synthetic-ui-test.webm",{type:rec.mimeType}));
      const input=document.querySelector("#reference");input.files=dt.files;document.querySelector("#offset").value=0;document.querySelector("#crop").checked=false;
      input.dispatchEvent(new Event("change"));return true;
    })()`);
    await until('document.querySelector("#original").readyState>=2');
  }
  await evaluate('document.querySelector("#guides").checked=true;document.querySelector("#guides").dispatchEvent(new Event("change"))');
  await evaluate('document.querySelector("#forward").click()');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#telemetry").textContent).tick'),2);
  await evaluate('document.querySelector("#scenario").value="combo";document.querySelector("#scenario").dispatchEvent(new Event("change"))');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).metrics.trickPoints'),3000);
  await captureReport("combo");
  await evaluate('document.querySelector("#timeline").value=80;document.querySelector("#timeline").dispatchEvent(new Event("input"))');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#telemetry").textContent).tick'),80);
  // Assert the real canvas draws nonblank distinct pixels, not just a mock draw call.
  assert.ok(await evaluate('(()=>{const c=document.querySelector("#current").getContext("2d");return new Set([c.getImageData(10,10,1,1).data.join(),c.getImageData(400,110,1,1).data.join(),c.getImageData(400,500,1,1).data.join()]).size>1})()'));
  const out=process.env.VALIDATION_SCREENSHOTS||"test-results";
  await mkdir(out,{recursive:true});
  const image=await cdp("Page.captureScreenshot",{format:"png"});
  await writeFile(join(out,"validation-combo.png"),Buffer.from(image.data,"base64"));
  await evaluate('document.querySelector("#scenario").value="forest-carve";document.querySelector("#scenario").dispatchEvent(new Event("change"))');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).measured.camera.withinProvisionalTolerance'),true);
  await captureReport("forest-carve");
  await writeFile(join(out,"rendered-reference-metrics.json"),JSON.stringify(visualReports,null,2));
  await evaluate('document.querySelector("#lab-camera_follow").value=.42;document.querySelector("#apply-tuning").click()');
  assert.ok(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).measured.camera.replayBoardRangePixels>80'));
  await evaluate('document.querySelector("#reset-tuning").click()');
  assert.equal(await evaluate('JSON.parse(document.querySelector("#metrics").textContent).measured.camera.withinProvisionalTolerance'),true);
  await cdp("Page.navigate",{url:url+"/timing.html"});
  await until('document.documentElement?.dataset.timingReady==="true"');
  assert.equal(await evaluate('document.querySelector("#sweep").children.length'),57);
  assert.equal(await evaluate('document.querySelector("#result").dataset.classification'),"success");
  await evaluate('document.querySelector("#at-press").click()');
  assert.ok(await evaluate('Number(document.querySelector("#timeline").value)>0'));
  await evaluate('document.querySelector("#offset").value=.25;document.querySelector("#offset").dispatchEvent(new Event("change"))');
  assert.equal(await evaluate('document.querySelector("#result").dataset.classification'),"miss");
  await evaluate('document.querySelector("#offset").value=0;document.querySelector("#offset").dispatchEvent(new Event("change"));document.querySelector("#rate").value=1;document.querySelector("#practice").click()');
  await evaluate('document.querySelector("#slope").dispatchEvent(new KeyboardEvent("keydown",{code:"Space",bubbles:true,cancelable:true}))');
  await until('document.querySelector("#live").dataset.pressed==="true"');
  // Instrument only the test page, preserving the real WASM implementation.
  // Verify actual keyboard events reach the engine with the Space-edge
  // direction snapshot, even when the arrow is released before a frame.
  await cdp("Page.addScriptToEvaluateOnNewDocument",{source:`
    const instantiate=WebAssembly.instantiate.bind(WebAssembly);
    WebAssembly.instantiate=async (...args)=>{
      const result=await instantiate(...args);
      const game=result.instance?.exports;
      if(!game?.validation_setup)return result;
      window.__bonusGame=game;window.__bonusJumpEdges=[];
      return {...result,instance:{exports:{...game,update(dt,bits){
        if(bits&8)window.__bonusJumpEdges.push(bits);
        game.update(dt,bits);
      }}}};
    };
  `});
  await cdp("Page.navigate",{url:url+"/"});
  await until('document.querySelector("#status")?.textContent==="Sprites loaded" && document.querySelector("#tuning-fields")?.children.length===10');
  await evaluate('document.querySelector("#play-game").click()');
  await until('Boolean(window.__bonusGame)');
  for(const [setup,arrow,points,direction,modifier] of [[2,null,1500,0],[2,"ArrowLeft",1000,1],[2,"ArrowRight",1000,2],[3,"ArrowRight",1000,2],[2,null,300,0,"ArrowDown"],[3,"ArrowRight",500,2,"ArrowDown"],[2,"ArrowLeft",2500,1,"ArrowUp"],[3,null,3000,0,"ArrowUp"]]) {
    await evaluate(`(()=>{
      window.__bonusGame.validation_setup(${setup});
      for(let i=0;i<48;i++)window.__bonusGame.update(1/120,0);
      window.__bonusJumpEdges.length=0;
      const canvas=document.querySelector("#game");canvas.focus();
      const key=(type,code)=>canvas.dispatchEvent(new KeyboardEvent(type,{code,bubbles:true,cancelable:true}));
      const modifier=${JSON.stringify(modifier)};
      if(modifier)key("keydown",modifier);
      const arrow=${JSON.stringify(arrow)};
      if(arrow)key("keydown",arrow);
      key("keydown","Space");key("keyup","Space");
      if(arrow)key("keyup",arrow);
      if(modifier)key("keyup",modifier);
      return true;
    })()`);
    await until('window.__bonusJumpEdges.length===1');
    const edge=await evaluate('window.__bonusJumpEdges[0]');
    assert.equal(edge&4096,4096);
    assert.equal((edge>>10)&3,direction);
    assert.equal(edge& (32|64|128|256|512),0);
    await until(`window.__bonusGame.validation_read(10)===${points}`);
    assert.equal(await evaluate('window.__bonusGame.is_finished()'),0);
  }
  assert.deepEqual(errors,[]);
  console.log("Browser validation passed: real Canvas, scenario switching, frame step, scrub, and all six live keyboard tricks");
} finally {
  ws?.close();browser?.kill();server.kill();
  if(browser&&browser.exitCode===null)await Promise.race([new Promise(r=>browser.once("exit",r)),sleep(2000)]);
  await rm(profile,{recursive:true,force:true,maxRetries:4,retryDelay:100});
}
