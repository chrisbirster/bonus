import {createRenderer,loadImage} from "./renderer.js";
import {createReplay,summarize,HZ,phases} from "./replay.js";
import {compareReference} from "./measurements.js";
import {controls,snapshot} from "./tuning.js";
const $=id=>document.getElementById(id);
async function start() {
  const fixture=await (await fetch("./reference-gameplay.json")).json();
  const evidence=await (await fetch("./reference-measurements.json")).json();
  const renderer=createRenderer($("current"),()=>0,true);
  const atlas=await (await fetch("./assets/atlas.json")).json();
  renderer.useAtlas(atlas,await loadImage("./assets/"+atlas.meta.image,atlas.meta.size));
  const game=await renderer.instantiate(await (await fetch("./game.wasm")).arrayBuffer());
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
  let scenario, playing=false, last=null, fractional=0, url=null, report, tuning={};
  const tuneFields=controls.filter(c=>[3,5,6,8,9].includes(c.id));
  if(game.InitGame()===0)throw Error("InitGame failed");const defaults=snapshot(game);
  for(const c of tuneFields){
    const label=document.createElement("label"),input=document.createElement("input");
    label.textContent=c.label+" ";input.type="number";input.min=c.min;input.max=c.max;input.step=c.step;input.value=defaults[c.key];input.id="lab-"+c.key;
    label.append(input);$("lab-tuning").append(label);
  }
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
    if($("guides").checked){const ctx=renderer.ctx;ctx.save();ctx.strokeStyle="#ffba00";ctx.lineWidth=2;ctx.beginPath();ctx.moveTo(s.screenBoardX-12,s.screenBoardY);ctx.lineTo(s.screenBoardX+12,s.screenBoardY);ctx.moveTo(s.screenBoardX,s.screenBoardY-12);ctx.lineTo(s.screenBoardX,s.screenBoardY+12);ctx.stroke();const box=renderer.riderColorBox();if(box)ctx.strokeRect(...box);ctx.restore();}
    syncVideo(force);
  }
  function stop(){playing=false;last=null;fractional=0;video.pause();$("play").textContent="Play";}
  function select() {
    stop();scenario=fixture.scenarios.find(s=>s.id===$("scenario").value);
    $("offset").value=scenario.reference?.start??0;
    replay.reset(scenario,tuning);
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
    // Compare actual projected rider color boxes at the recorded sample
    // times. This uses the shared Canvas renderer, not a duplicate model.
    if(measured){
      for(const row of measured.frames){
        if(row.tick===null)continue;
        replay.seek(row.tick);row.replayColorBox=renderer.riderColorBox();
        if(row.replayColorBox)row.sizeDelta=[row.replayColorBox[2]-row.referenceColorBox[2],row.replayColorBox[3]-row.referenceColorBox[3]];
      }
      const deltas=measured.frames.filter(row=>row.sizeDelta);
      measured.meanAbsoluteSizeDelta=deltas.length?[0,1].map(i=>deltas.reduce((sum,row)=>sum+Math.abs(row.sizeDelta[i]),0)/deltas.length):null;
    }
    report={schemaVersion:3,scenario:scenario.id,reference,metrics,comparison,measured,samples,tuning:replay.tuning};
    $("metrics").textContent=JSON.stringify({metrics,comparison,measured:measured?{...measured,frames:undefined}:null},null,2);
    // Retain the full numeric comparison for browser regression and export.
    $("measurements").dataset.frames=JSON.stringify(measured?.frames??[]);
    $("measurements").textContent=measured?measured.frames.map(f=>f.at.toFixed(3)+"s | original red/blue bounds "+f.referenceColorBox.join(", ")+" | replay board "+(f.boardY===null?"outside replay":f.boardX.toFixed(1)+", "+f.boardY.toFixed(1))+" | replay color box "+(f.replayColorBox?.join(", ")??"—")+" | size delta "+(f.sizeDelta?.join(", ")??"—")+" | pose "+(f.pose??"—")).join("\n"):"No measured reference for this scenario.";
    $("landmarks").replaceChildren();
    if(!reference) $("landmarks").textContent="No measured reference yet. Adjust start time manually.";
    else for(const landmark of reference.landmarks){
      const button=document.createElement("button");
      button.textContent=landmark.at.toFixed(3)+" s — "+landmark.label;
      button.addEventListener("click",()=>{stop();show(Math.round((landmark.at-offset())*HZ),true);});
      const p=document.createElement("p");p.append(button);$("landmarks").append(p);
    }
    show(0,true);$("status").textContent="Ready — isolated replay"+(Object.keys(tuning).length?", custom tuning":", default tuning");
  }
  for(const s of fixture.scenarios){const o=document.createElement("option");o.value=s.id;o.textContent=s.label;$("scenario").append(o);}
  $("scenario").value="rock-spin";$("scenario").addEventListener("change",select);
  $("apply-tuning").addEventListener("click",()=>{tuning=Object.fromEntries(tuneFields.map(c=>[c.key,Number($("lab-"+c.key).value)]));select();});
  $("reset-tuning").addEventListener("click",()=>{tuning={};for(const c of tuneFields)$("lab-"+c.key).value=defaults[c.key];select();});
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
