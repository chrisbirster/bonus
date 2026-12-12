// Bonus asset/validation adapter. All Raylib primitives live in raylib.js.
import {createRaylib} from "./raylib.js";
export function createRenderer(canvas,getBest=()=>0,captureRider=false){
  const layer=captureRider?document.createElement("canvas"):null;
  if(layer){layer.width=800;layer.height=600;}
  const layerCtx=layer?.getContext("2d",{willReadFrequently:true});
  if(layerCtx)layerCtx.imageSmoothingEnabled=false;
  let riderSources=new Set();
  const runtime=createRaylib(canvas,{
    onBegin(){if(layerCtx){layerCtx.setTransform(1,0,0,1,0,0);layerCtx.clearRect(0,0,800,600);}},
    onTextureDraw({image,src,dst,origin,transform}){
      if(!layerCtx||!riderSources.has(src.join(",")))return;
      layerCtx.save();layerCtx.beginPath();layerCtx.rect(0,58,800,516);layerCtx.clip();
      layerCtx.setTransform(transform);layerCtx.drawImage(image,...src,-origin[0],-origin[1],dst[2],dst[3]);layerCtx.restore();
    }
  });
  return {...runtime,
    useAtlas(atlas,png){
      riderSources=new Set(Object.values(atlas.frames).filter(f=>f.id<=11).map(({frame:f})=>[f.x,f.y,f.w,f.h].join(",")));
      runtime.registerTexture("web/assets/"+atlas.meta.image,png);
    },
    riderColorBox() {
      if(!layerCtx)return null;
      // Match the original frame measurement's color definition. Isolate
      // rider pixels so ramp borders and HUD text cannot pollute the bounds.
      const {data}=layerCtx.getImageData(0,275,800,299);
      let x0=800,y0=600,x1=-1,y1=-1,count=0;
      for(let i=0;i<data.length;i+=4){
        if(data[i+3]<128)continue;
        const r=data[i],g=data[i+1],b=data[i+2],max=Math.max(r,g,b),min=Math.min(r,g,b),d=max-min;
        if(max<=45||d*255<=210*max)continue;
        let hue=max===r?60*(g-b)/d:max===g?120+60*(b-r)/d:240+60*(r-g)/d;
        if(hue<0)hue+=360;
        if(!(hue<20||hue>340||(hue>220&&hue<280)))continue;
        const p=i/4,x=p%800,y=275+Math.floor(p/800);
        x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y);count++;
      }
      return count>=25?[x0,y0,x1-x0+1,y1-y0+1]:null;
    },

  };
}
export async function loadImage(url, expectedSize) {
  const candidate = new Image();
  candidate.src = url;
  await candidate.decode();
  if (candidate.naturalWidth !== expectedSize.w || candidate.naturalHeight !== expectedSize.h) {
    throw new Error("PNG dimensions do not match the atlas");
  }
  return candidate;
}


