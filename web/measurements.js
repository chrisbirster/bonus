import {HZ} from "./replay.js";
export function compareReference(scenario,samples,metrics,reference,tolerance) {
  if(!reference)return null;
  const alignedStart=metrics.takeoff==null?scenario.reference.start:reference.alignTakeoff-metrics.takeoff;
  const celebration=metrics.celebration==null?null:alignedStart+metrics.celebration;
  const [lo,hi]=reference.celebration;
  const celebrationError=celebration==null?null:celebration<lo?celebration-lo:celebration>hi?celebration-hi:0;
  const frames=reference.boxes.map(([at,x,y,w,h])=>{
    const tick=Math.round((at-alignedStart)*HZ),s=samples[tick];
    return {at,referenceColorBox:[x,y,w,h],tick:s?tick:null,boardX:s?.boardX??null,boardY:s?.boardY??null,pose:s?.pose??null};
  });
  let plateau=null;
  if(reference.boardBand){
    const values=samples.filter(s=>s.phase===2&&s.airtime>0&&(1-s.air/s.airtime)>=.15&&(1-s.air/s.airtime)<=.85).map(s=>s.liftPixels);
    if(values.length){
      const min=Math.min(...values),max=Math.max(...values);
      plateau={min,max,variation:max-min,withinTolerance:min>=tolerance.spinBoardLiftPixels[0]&&max<=tolerance.spinBoardLiftPixels[1]&&max-min<=tolerance.spinPlateauVariationPixels};
    }
  }
  return {alignedStart,celebration,celebrationError,celebrationWithinTolerance:celebrationError!==null&&Math.abs(celebrationError)<=tolerance.celebrationSeconds,plateau,frames};
}
