import {HZ} from "./replay.js";
export function compareReference(scenario,samples,metrics,reference,tolerance) {
  if(!reference)return null;
  const alignedStart=metrics.takeoff==null?scenario.reference.start:reference.alignTakeoff-metrics.takeoff;
  const celebration=metrics.celebration==null?null:alignedStart+metrics.celebration;
  const celebrationError=celebration==null||!reference.celebration?null:celebration<reference.celebration[0]?celebration-reference.celebration[0]:celebration>reference.celebration[1]?celebration-reference.celebration[1]:0;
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
  const camera=reference.observedColorCenterRangePixels==null?null:{observedColorCenterRangePixels:reference.observedColorCenterRangePixels,replayBoardRangePixels:metrics.lateralRangePixels,withinProvisionalTolerance:metrics.lateralRangePixels<=tolerance.carveAnchorRangePixels};
  const approach=reference.approach?.map(o=>{const s=samples[Math.round((o.at-alignedStart)*HZ)];return {...o,replayProjectedWidth:s?.obstacleWidthPixels??null};})??null;
  return {alignedStart,celebration,celebrationError,celebrationWithinTolerance:celebrationError===null?null:Math.abs(celebrationError)<=tolerance.celebrationSeconds,plateau,camera,approach,frames};
}
