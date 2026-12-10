import {createRenderer,loadImage} from "./renderer.js";
import {createReplay,summarize,HZ,phases} from "./replay.js";
import {compareReference} from "./measurements.js";
const $=id=>document.getElementById(id);
async function start() {
  const fixture=await (await fetch("./reference-gameplay.json")).json();
  const evidence=await (await fetch("./reference-measurements.json")).json();
  const renderer=createRenderer($("current"));
  const atlas=await (await fetch("./assets/atlas.json")).json();
  renderer.useAtlas(atlas,await loadImage("./assets/"+atlas.meta.image,atlas.meta.size));
  const game=(await WebAssembly.instantiate(await (await fetch("./game.wasm")).arrayBuffer(),{env:renderer.env})).instance.exports;
  const replay=createReplay(game), video=$("original"), refCanvas=$("reference-view"), refCtx=refCanvas.getContext("2d");
  function drawReference() {
    if(video.readyState<2||!video.videoWidth)return;
    const crop=$("crop").checked?fixture.referenceVideo.cropNormalized:[0,0,1,1];
    const [x,y,w,h]=crop;
    refCtx.fillStyle="#080c10";refCtx.fillRect(0,0,800,600);
    const sw=w*video.videoWidth,sh=h*video.videoHeight,k=Math.min(800/sw,600/sh);
    if($("crop").checked)refCtx.drawImage(video,x*video.videoWidth,y*video.videoHeight,sw,sh,0,0,800,600);
    else refCtx.drawImage(video,x*video.videoWidth,y*video.videoHeight,sw,sh,(800-sw*k)/2,(600-sh*k)/2,sw*k,sh*k);
    if($("guides").checked && $("crop").checked) {
      const row=evidence.samples[scenario?.id]?.boxes.reduce((a,b)=>Math.abs(b[0]-video.currentTime)<Math.abs(a[0]-video.currentTime)?b:a);
      if(row && Math.abs(row[0]-video.currentTime)<=.065) {
        refCtx.strokeStyle="#ffd000";refCtx.lineWidth=3;refCtx.strokeRect(...row.slice(1));
      }
    }
  }
  let scenario, playing=false, last=null, fractional=0, url=null, report;
  function offset(){return Math.max(0,Number($("offset").value)||0);}
  function syncVideo(force=false) {
    if(!video.src||video.readyState<1)return;
    const time=Math.min(video.duration,offset()+replay.tick/HZ);
    if(force||Math.abs(video.currentTime-time)>.10)video.currentTime=time;
  }
  function show(tick,force=false) {
    const s=replay.seek(tick);
    $("timeline").value=String(s.tick);
    $("time").textContent=s.seconds.toFixed(3)+" s · simulation tick "+s.tick+" / "+$("timeline").max+" · original "+(offset()+s.seconds).toFixed(3)+" s";
    $("telemetry").textContent=JSON.stringify({...s,phase:phases[s.phase],bankDegrees:Number((s.bank*180/Math.PI).toFixed(2))},null,2);
    if($("guides").checked){const ctx=renderer.ctx;ctx.save();ctx.strokeStyle="#ffba00";ctx.lineWidth=2;ctx.beginPath();ctx.moveTo(s.boardX-12,s.boardY);ctx.lineTo(s.boardX+12,s.boardY);ctx.moveTo(s.boardX,s.boardY-12);ctx.lineTo(s.boardX,s.boardY+12);ctx.stroke();ctx.restore();}
    syncVideo(force);
  }
  function stop(){playing=false;last=null;fractional=0;video.pause();$("play").textContent="Play";}
  function select() {
    stop();scenario=fixture.scenarios.find(s=>s.id===$("scenario").value);
    $("offset").value=scenario.reference?.start??0;
    replay.reset(scenario);
    $("timeline").max=Math.round(scenario.seconds*HZ);
    replay.seek(Number($("timeline").max));
    const samples=replay.samples, metrics=summarize(samples), reference=scenario.reference;
    const comparison={};
    if(reference?.visibleSequenceSeconds&&metrics.visibleSequenceSeconds!==null) {
      comparison.visiblePoseDurationWithinObservedRange=metrics.visibleSequenceSeconds>=reference.visibleSequenceSeconds[0]&&metrics.visibleSequenceSeconds<=reference.visibleSequenceSeconds[1];
    }
    if(reference?.score!=null)comparison.firstTrickPointsMatch=metrics.trickPoints===reference.score;
    const measured=compareReference(scenario,samples,metrics,evidence.samples[scenario.id],evidence.tolerances);
    if(measured)$("offset").value=measured.alignedStart.toFixed(4);
    report={schemaVersion:2,scenario:scenario.id,reference,metrics,comparison,measured,samples};
    $("metrics").textContent=JSON.stringify({metrics,comparison,measured:measured?{...measured,frames:undefined}:null},null,2);
    $("measurements").textContent=measured?measured.frames.map(f=>f.at.toFixed(3)+"s | original red/blue bounds "+f.referenceColorBox.join(", ")+" | replay board "+(f.boardY===null?"outside replay":f.boardX.toFixed(1)+", "+f.boardY.toFixed(1))+" | pose "+(f.pose??"—")).join("\n"):"No measured reference for this scenario.";
    $("landmarks").replaceChildren();
    if(!reference) $("landmarks").textContent="No measured reference yet. Adjust start time manually.";
    else for(const landmark of reference.landmarks){
      const button=document.createElement("button");
      button.textContent=landmark.at.toFixed(3)+" s — "+landmark.label;
      button.addEventListener("click",()=>{stop();show(Math.round((landmark.at-offset())*HZ),true);});
      const p=document.createElement("p");p.append(button);$("landmarks").append(p);
    }
    show(0,true);$("status").textContent="Ready — isolated replay, default tuning";
  }
  for(const s of fixture.scenarios){const o=document.createElement("option");o.value=s.id;o.textContent=s.label;$("scenario").append(o);}
  $("scenario").value="rock-spin";$("scenario").addEventListener("change",select);
  $("reference").addEventListener("change",()=>{
    const file=$("reference").files?.[0];if(!file)return;
    stop();if(url)URL.revokeObjectURL(url);url=URL.createObjectURL(file);video.src=url;
    $("reference-status").textContent=file.name+" — local only";
  });
  video.addEventListener("loadedmetadata",()=>syncVideo(true));
  video.addEventListener("loadeddata",drawReference);
  video.addEventListener("seeked",drawReference);
  $("crop").addEventListener("change",drawReference);
  $("guides").addEventListener("change",()=>{show(replay.tick,true);drawReference();});
  video.addEventListener("error",()=>{$("reference-status").textContent="Video could not be decoded. Try a local H.264 MP4 conversion.";});
  $("offset").addEventListener("change",()=>{stop();syncVideo(true);});
  $("timeline").addEventListener("input",()=>{stop();show(Number($("timeline").value),true);});
  $("back").addEventListener("click",()=>{stop();show(replay.tick-2,true);});
  $("forward").addEventListener("click",()=>{stop();show(replay.tick+2,true);});
  $("reset").addEventListener("click",()=>{stop();show(0,true);});
  $("speed").addEventListener("change",()=>{video.playbackRate=Number($("speed").value);});
  $("play").addEventListener("click",()=>{
    if(playing){stop();return;}
    if(replay.tick>=Number($("timeline").max))show(0,true);
    playing=true;last=null;fractional=0;$("play").textContent="Pause";
    if(video.src){syncVideo(true);video.playbackRate=Number($("speed").value);video.play().catch(()=>{});}
  });
  $("export").addEventListener("click",()=>{
    const data={...report,cropNormalized:$("crop").checked?fixture.referenceVideo.cropNormalized:[0,0,1,1],referenceStart:offset(),referenceFile:$("reference").files?.[0]?.name??null};
    const blob=new Blob([JSON.stringify(data,null,2)],{type:"application/json"});
    const link=document.createElement("a");link.href=URL.createObjectURL(blob);link.download="bonus-"+scenario.id+".json";link.click();setTimeout(()=>URL.revokeObjectURL(link.href),1000);
  });
  function frame(now){
    if(playing){
      if(last!==null)fractional+=Math.min(.1,(now-last)/1000)*HZ*Number($("speed").value);
      last=now;const n=Math.floor(fractional);fractional-=n;
      if(n>0)show(replay.tick+n);
      if(replay.tick>=Number($("timeline").max)){
        if($("loop").checked){show(0,true);fractional=0;if(video.src)video.play().catch(()=>{});}
        else stop();
      }
    }
    if(playing)drawReference();
    requestAnimationFrame(frame);
  }
  select();document.documentElement.dataset.validationReady="true";requestAnimationFrame(frame);
}
start().catch(e=>{$("status").textContent=String(e);console.error(e);document.documentElement.dataset.validationReady="error";});
