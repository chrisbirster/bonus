import {createRenderer,loadImage} from "./renderer.js";
import {HZ,phases} from "./replay.js";
export const CONTACT=1.5, END=3.6;
export const outcomes=["Not crossed yet","Boulder cleared","Wipeout","Ramp launched at lip","Crossed ramp already airborne","Missed lateral hit area"];
export function setupTiming(game,settings){
  if(!game.validation_timing_setup(settings.kind,settings.offset,settings.speed,settings.duration,settings.scale))throw Error("Timing setup unavailable");
}
export function timingSample(game,tick,events=0){
  const read=id=>game.validation_read(id);
  return {tick,time:tick/HZ,x:read(0),air:read(3),armed:!!read(27),elevation:read(5),liftPixels:read(6),phase:read(8),pose:read(9),points:read(10),z:read(18),targetX:read(19),radius:read(20),contact:read(21),contactDistance:read(22),contactX:read(23),contactAir:read(24),rampFlight:!!read(25),visualRadius:read(26),crashed:!!game.is_finished(),events};
}
export function jumpBits(direction){return 8|4096|(direction<<10)|direction;}
export function pressTick(lead){return Math.max(1,Math.round((CONTACT-lead/1000)*HZ)+1);}
export function runTiming(game,settings,lead){
  setupTiming(game,settings);
  const at=lead===null?0:pressTick(lead),samples=[timingSample(game,0)];
  for(let tick=1;tick<=Math.round(END*HZ);tick++){
    game.update(1/HZ,tick===at?jumpBits(settings.direction):0);
    samples.push(timingSample(game,tick,game.take_events()>>>0));
  }
  const final=samples.at(-1),press=at?samples[at-1]:null,contact=samples.find(s=>s.contact!==0);
  const takeoff=samples.find(s=>s.events&1),landing=samples.find(s=>s.events&2);
  const passed=!!contact&& !final.crashed && final.points>0 && (settings.kind===0?contact.contact===1:contact.contact===3||contact.contact===4);
  return {lead,at,samples,press,contact,takeoff,landing,final,passed};
}
export function classify(result,kind){
  if(result.final.crashed)return "crash";
  if(result.contact?.contact===5)return "miss";
  if(!result.passed)return "none";
  if(kind===1&&!result.takeoff?.rampFlight)return "manual";
  return "success";
}
export function sweepTiming(game,settings){
  const rows=[];
  for(let lead=1200;lead>=-200;lead-=25){
    const r=runTiming(game,settings,lead);
    rows.push({lead,classification:classify(r,settings.kind),points:r.final.points,contact:r.contact?.contact??0,contactX:r.contact?.contactX??null});
  }
  return rows;
}
const $=id=>document.getElementById(id);
async function start(){
  const renderer=createRenderer($("slope"));
  const atlas=await (await fetch("./assets/atlas.json")).json();
  renderer.useAtlas(atlas,await loadImage("./assets/"+atlas.meta.image,atlas.meta.size));
  const {instance}=await WebAssembly.instantiate(await (await fetch("./game.wasm")).arrayBuffer(),{env:renderer.env});
  const game=renderer.attach(instance), map=$("plan").getContext("2d");
  if(game.InitGame()===0)throw Error("InitGame failed");
  let settings,run,rows,tick=0,playing=false,practice=false,last=null,frac=0,pressed=0,manualSamples=[],manualPress=null;
  const inputs=["kind","direction","offset","speed","duration","scale"];
  function config(){
    const settings=Object.fromEntries(inputs.map(k=>{
      const e=$(k);let v=Number(e.value);
      if(e.type==="number"){
        v=Math.max(Number(e.min),Math.min(Number(e.max),Number.isFinite(v)?v:Number(e.defaultValue)));
        e.value=v;
      }
      return [k,v];
    }));
    return settings;
  }
  function stop(){playing=false;last=null;frac=0;$("play").textContent="Play replay";}
  function rebuild(){
    stop();practice=false;settings=config();
    rows=sweepTiming(game,settings);
    $("sweep").replaceChildren();
    for(const row of rows){
      const b=document.createElement("button");b.type="button";b.className="cell "+row.classification;
      b.textContent=row.lead%100===0?String(row.lead):"";
      b.title=row.lead+" ms lead · "+row.classification+" · "+row.points+" points";
      b.setAttribute("aria-label",b.title);b.dataset.lead=row.lead;
      b.addEventListener("click",()=>{$("no-jump").checked=false;$("lead").value=row.lead;select();});
      $("sweep").append(b);
    }
    const good=rows.filter(r=>r.classification==="success");
    $("window").textContent=good.length?"Sampled success: "+Math.min(...good.map(r=>r.lead))+" to "+Math.max(...good.map(r=>r.lead))+" ms before contact (may contain gaps). Select any cell.":"No successful timing samples with this alignment. Try centering the obstacle.";
    $("sweep").dataset.rows=JSON.stringify(rows);select();
  }
  function select(){
    stop();practice=false;run=runTiming(game,settings,$("no-jump").checked?null:Number($("lead").value));
    $("lead-value").textContent=$("no-jump").checked?"No press":$("lead").value+" ms";
    for(const b of $("sweep").children)b.classList.toggle("selected",!$("no-jump").checked&&Number(b.dataset.lead)===Number($("lead").value));
    $("result").textContent=(run.contact?outcomes[run.contact.contact]:"No crossing")+" · "+run.final.points+" trick points"+(run.final.crashed?" · Run ended":"");
    $("details").textContent=JSON.stringify({pressSeconds:run.press?.time??null,pressDistance:run.press?.z??null,contactSeconds:run.contact?run.contact.contactDistance/settings.speed:null,lateralError:run.contact?.contactX??null,airAtContact:run.contact?.contactAir??null,launch:run.takeoff?.rampFlight?"ramp":run.takeoff?"snow jump":null,landingSeconds:run.landing?.time??null,points:run.final.points},null,2);
    $("result").dataset.classification=classify(run,settings.kind);
    setupTiming(game,settings);tick=0;show();
  }
  function drawPlan(s){
    map.clearRect(0,0,420,260);map.fillStyle="#eaf6ff";map.fillRect(0,0,420,260);
    const x=v=>210+v*120,y=z=>218-z*(195/(settings.speed*CONTACT));
    map.strokeStyle="#899eae";map.setLineDash([5,4]);map.beginPath();map.moveTo(210,10);map.lineTo(210,250);map.stroke();map.setLineDash([]);
    const yy=y(s.z),xx=x(s.targetX);
    map.fillStyle=settings.kind===0?"#65bed7":"#e8a3b1";
    map.fillRect(xx-s.visualRadius*120,yy-7,s.visualRadius*240,14);
    map.strokeStyle="#b52522";map.lineWidth=3;map.beginPath();map.moveTo(xx-s.radius*120,yy);map.lineTo(xx+s.radius*120,yy);map.stroke();
    map.fillStyle="#243746";map.beginPath();map.arc(x(s.x),218,6,0,Math.PI*2);map.fill();
    map.strokeStyle="#243746";map.lineWidth=1;map.beginPath();map.moveTo(0,218);map.lineTo(420,218);map.stroke();
    map.font="12px system-ui";map.fillText("Rider contact line (z=0)",8,239);map.fillText("Blue/pink: visual width · red: actual hit area",8,16);
  }
  function display(s){
    game.render();drawPlan(s);
    $("timeline").value=s.tick;$("time").textContent=s.time.toFixed(3)+" s";
    const ms=Math.round(s.z/settings.speed*1000);
    $("countdown").textContent=ms>0?ms+" ms until contact":s.contact?outcomes[s.contact]:"Past contact line";
    const scheduled=practice?manualPress:run.press;
    const active=scheduled&&s.tick>=scheduled.tick;
    const pressState=active?(s.tick===scheduled.tick?"PRESS NOW at "+scheduled.time.toFixed(3)+" s":"pressed at "+scheduled.time.toFixed(3)+" s"):"not pressed yet";
    $("live").textContent="Space: "+pressState+(s.armed?" · ARMED (waiting for contact)":"")+" · "+phases[s.phase]+" · pose "+s.pose+" · "+s.points+" points";
    $("live").dataset.pressed=String(!!active);
    $("geometry").textContent="Obstacle z "+s.z.toFixed(2)+" · rider x "+s.x.toFixed(3)+" · hit half-width "+s.radius.toFixed(3)+" · visual half-width "+s.visualRadius.toFixed(3);
  }
  function show(){
    if(practice){display(manualSamples.at(-1));return;}
    setupTiming(game,settings);
    for(let i=1;i<=tick;i++)game.update(1/HZ,i===run.at?jumpBits(settings.direction):0);
    display(run.samples[tick]);
  }
  function beginPractice(){
    stop();keys.clear();practice=true;setupTiming(game,settings);manualSamples=[timingSample(game,0)];manualPress=null;pressed=0;tick=0;playing=true;$("play").textContent="Stop practice";$("slope").focus();
    $("result").textContent="Practice: press Space when ready. Direction uses the selected mode (or held arrow).";
    display(manualSamples[0]);
  }
  const keys=new Set();
  function practicePress(){if(!practice||!playing||manualPress)return;const dir=keys.has("ArrowLeft")?1:keys.has("ArrowRight")?2:settings.direction;pressed=jumpBits(dir);manualPress=timingSample(game,tick);}
  $("slope").addEventListener("keydown",e=>{
    if(!["Space","ArrowLeft","ArrowRight"].includes(e.code))return;e.preventDefault();keys.add(e.code);if(e.code==="Space"&&!e.repeat)practicePress();
  });
  window.addEventListener("keyup",e=>keys.delete(e.code));window.addEventListener("blur",()=>keys.clear());
  $("press").addEventListener("click",()=>{practicePress();$("slope").focus();});
  $("practice").addEventListener("click",beginPractice);
  $("play").addEventListener("click",()=>{if(playing){stop();return;}if(practice||tick>=Math.round(END*HZ)){practice=false;tick=0;show();}playing=true;$("play").textContent="Pause";});
  $("at-press").addEventListener("click",()=>{stop();practice=false;tick=run.press?.tick??0;show();});
  $("at-contact").addEventListener("click",()=>{stop();practice=false;tick=run.contact?.tick??Math.round(CONTACT*HZ);show();});
  $("timeline").max=Math.round(END*HZ);
  $("timeline").addEventListener("input",()=>{stop();practice=false;tick=Number($("timeline").value);show();});
  $("lead").addEventListener("input",select);$("no-jump").addEventListener("change",select);
  for(const k of inputs)$(k).addEventListener("change",rebuild);
  $("saved").addEventListener("click",()=>{try{const s=JSON.parse(localStorage.getItem("bonus.tuning.v1")||"{}");for(const [k,v] of [["speed","downhill_speed"],["duration","jump_duration"],["scale","boulder_scale"]])if(Number.isFinite(s[v]))$(k).value=s[v];rebuild();}catch(e){$("result").textContent="Could not load saved tuning: "+e.message;}});
  function frame(now){
    if(playing){
      if(last!==null)frac+=Math.min(.1,(now-last)/1000)*HZ*Number($("rate").value);
      last=now;const n=Math.floor(frac);frac-=n;
      if(n){
        if(practice){
          for(let i=0;i<n&&tick<Math.round(END*HZ);i++){game.update(1/HZ,pressed);pressed=0;manualSamples.push(timingSample(game,++tick,game.take_events()>>>0));}
          display(manualSamples.at(-1));
          if(tick>=Math.round(END*HZ)){stop();const s=manualSamples.at(-1);$("result").textContent="Practice result: "+outcomes[s.contact]+" · "+s.points+" trick points · "+(manualPress?Math.round(manualPress.z/settings.speed*1000)+" ms lead":"no Space press");
          $("details").textContent=JSON.stringify({pressSeconds:manualPress?.time??null,pressDistance:manualPress?.z??null,contactSeconds:s.contact?s.contactDistance/settings.speed:null,lateralError:s.contact?s.contactX:null,airAtContact:s.contact?s.contactAir:null,points:s.points},null,2);}
        }else{tick=Math.min(Math.round(END*HZ),tick+n);show();if(tick>=Math.round(END*HZ))stop();}
      }
    }
    requestAnimationFrame(frame);
  }
  rebuild();document.documentElement.dataset.timingReady="true";requestAnimationFrame(frame);
}
if(typeof document!=="undefined")start().catch(e=>{$("result").textContent=String(e);document.documentElement.dataset.timingReady="error";console.error(e);});
