import {restore,snapshot} from "./tuning.js";
export const fields = ["x","steer","bank","air","airtime","elevation","liftPixels","distance","phase","pose","lastPoints","level","boardX","boardY","obstacleZ","obstacleWidthPixels","screenBoardX","screenBoardY"];
export const phases = ["riding","takeoff","trick","airborne","landing","celebration","wipeout"];
export const HZ = 120;
export function bitsAt(scenario, tick) {
  return scenario.inputs.reduce((bits, e) => tick >= e.from && tick <= e.to ? bits | e.bits : bits, 0);
}
export function readSample(game, tick, events = 0) {
  return {tick, seconds:tick/HZ, ...Object.fromEntries(fields.map((key,id)=>[key,game.validation_read(id)])),score:game.get_score()>>>0,crashed:Boolean(game.is_finished()),events};
}
export function createReplay(game) {
  let scenario, tick=0, samples=[], settings={};
  function reset(next, tuning={}) {
    settings={...tuning};
    scenario=next;
    if(!game.validation_setup(scenario.setup)) throw Error("Unknown validation setup");
    restore(game,settings);
    tick=0; samples=[readSample(game,0)];
  }
  function seek(target) {
    const end=Math.round(scenario.seconds*HZ);
    target=Math.min(end,Math.max(0,Math.round(target)));
    if(target<tick) reset(scenario,settings);
    while(tick<target) {
      tick++;
      game.update(1/HZ,bitsAt(scenario,tick));
      samples.push(readSample(game,tick,game.take_events()>>>0));
    }
    game.render();
    return samples[tick];
  }
  return {reset,seek,get tuning(){return snapshot(game);},get samples(){return samples.slice();},get tick(){return tick;}};
}
export function summarize(samples) {
  const event=bit=>samples.find(s=>s.events&bit)?.seconds??null;
  const trick=samples.filter(s=>s.phase===2);
  const poseOrder=[];
  for(const s of trick) if(poseOrder.at(-1)!==s.pose)poseOrder.push(s.pose);
  const celebration=samples.find(s=>s.phase===5)?.seconds??null;
  return {takeoff:event(1),landing:event(2),crash:event(4),celebration,
    visibleSequenceSeconds:trick.length? (trick.at(-1).tick-trick[0].tick+1)/HZ:null,
    maxLiftPixels:Math.max(...samples.map(s=>s.liftPixels)),
    maxBankDegrees:Math.max(...samples.map(s=>Math.abs(s.bank)))*180/Math.PI,
    lateralRangePixels:Math.max(...samples.map(s=>s.boardX))-Math.min(...samples.map(s=>s.boardX)),
    travelDistance:samples.at(-1).distance,
    obstacleApproach:samples.filter(s=>s.obstacleWidthPixels>0&&s.tick%15===0).map(s=>({seconds:s.seconds,z:s.obstacleZ,width:s.obstacleWidthPixels})),
    trickPoints:Math.max(...samples.map(s=>s.lastPoints)),poseOrder};
}
