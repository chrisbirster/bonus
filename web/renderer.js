// Canvas drawing primitives shared by the live game and comparison replay.
export function createRenderer(canvas, getBest = () => 0, captureRider = false) {
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("Canvas 2D unavailable");
  ctx.imageSmoothingEnabled = false;
  let image = null, frames = [];
  const layer = captureRider ? document.createElement('canvas') : null;
  if(layer){layer.width=800;layer.height=600;}
  const layerCtx=layer?.getContext('2d',{willReadFrequently:true});
  if(layerCtx)layerCtx.imageSmoothingEnabled=false;
const color = rgb => "#" + (rgb >>> 0).toString(16).padStart(6, "0");

function rect(x, y, w, h, rgb) {
  ctx.fillStyle = color(rgb);
  ctx.fillRect(x, y, w, h);
}

function triangle(ax, ay, bx, by, cx, cy, rgb) {
  ctx.fillStyle = color(rgb);
  ctx.beginPath();
  ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.lineTo(cx, cy);
  ctx.closePath(); ctx.fill();
}

// Bank only the world layer; HUD and pause text remain fixed.
let worldBank = 0, debugEnabled = false;
let debugBounds = [];
function debug_begin(enabled) { debugEnabled = Boolean(enabled); debugBounds = []; }
function debug_line(ax,ay,bx,by) {
  ctx.save();ctx.strokeStyle="#00e83c";ctx.lineWidth=2;ctx.setLineDash([]);
  ctx.beginPath();ctx.moveTo(ax,ay);ctx.lineTo(bx,by);ctx.stroke();ctx.restore();
}
function debug_end() {
  if(!debugEnabled)return;
  ctx.save();ctx.strokeStyle="#00e83c";ctx.lineWidth=1.5;ctx.setLineDash([5,3]);
  for(const box of debugBounds){
    ctx.setTransform(box.transform);ctx.strokeRect(box.x,box.y,box.w,box.h);
  }
  ctx.restore();
}
function world_begin(bank, pivotX, pivotY) {
  worldBank = bank;
  if(layerCtx){layerCtx.setTransform(1,0,0,1,0,0);layerCtx.clearRect(0,0,800,600);}
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 58, 800, 516);
  ctx.clip();
  ctx.translate(pivotX, pivotY);
  ctx.rotate(bank);
  ctx.translate(-pivotX, -pivotY);
}
function world_end() { ctx.restore(); }
function path_begin(x, y) { ctx.beginPath(); ctx.moveTo(x, y); }
function path_point(x, y) { ctx.lineTo(x, y); }
function path_fill(rgb) {
  ctx.closePath(); ctx.fillStyle = color(rgb); ctx.fill();
}

function placeholder(id, x, y, scale) {
  ctx.save();
  ctx.translate(x, y); ctx.scale(scale, scale);
  if (id <= 11) {
    rect(-16, -30, 32, 30, 0x123acb);
    rect(-30, -90, 60, 60, 0xe92824);
    rect(-70, -80, 140, 12, 0xe92824);
    rect(-13, -110, 26, 25, 0x228268);
    rect(-25, -7, 50, 7, 0x193fd0);
  } else if (id === 12 || id === 13) {
    triangle(0,-125,-58,0,58,0,0x219b88);
    triangle(0,-145,-40,-45,40,-45,0x187b70);
  } else if (id === 14) {
    triangle(0,-28,-65,0,65,0,0x79cddd);
  } else if (id === 15) {
    rect(-15,-28,30,28,0xb99764);
  } else if (id === 16) {
    triangle(-48,0,48,0,34,-40,0xe06177);
    rect(-31,-35,62,30,0xbce1ee);
  } else if (id === 17) {
    ctx.fillStyle = "#b4c1c7"; ctx.beginPath();
    ctx.ellipse(0,0,55,9,0,0,Math.PI*2); ctx.fill();
  }
  ctx.restore();
}

// World-space sizing and projection are owned by Zig. A zero width
// means preserve the sprite aspect ratio at the requested height.
function sprite(id, x, y, w, h) {
  if (!(h > 0)) return;
  const entry = frames[id];
  if (!image || !entry) return placeholder(id, x, y, h / (id <= 11 ? 110 : id === 12 || id === 13 ? 145 : id === 14 ? 28 : id === 17 ? 18 : 28));
  const { x: sx, y: sy, w: sw, h: sh } = entry.frame;
  const dw = w > 0 ? w : h * sw / sh;
  const left=x-dw*entry.anchor.x,top=y-h*entry.anchor.y;
  ctx.drawImage(image,sx,sy,sw,sh,left,top,dw,h);
  if(debugEnabled && id<=15)debugBounds.push({transform:ctx.getTransform(),x:left,y:top,w:dw,h});
}

function rider_sprite(id, x, y, w, h, lean) {
  ctx.save();
  ctx.translate(x, y);
  // Keep the rider upright in screen space while its anchor follows terrain.
  ctx.rotate(lean - worldBank);
  sprite(id, 0, 0, w, h);
  if(layerCtx && image && frames[id] && h>0){
    const e=frames[id], f=e.frame, dw=w>0?w:h*f.w/f.h;
    layerCtx.save();layerCtx.beginPath();layerCtx.rect(0,58,800,516);layerCtx.clip();
    layerCtx.setTransform(ctx.getTransform());
    layerCtx.drawImage(image,f.x,f.y,f.w,f.h,-dw*e.anchor.x,-h*e.anchor.y,dw,h);
    layerCtx.restore();
  }
  ctx.restore();
}

function trick_text(spins, flips, grabs, jumps, multiplier, points) {
  const labels = [];
  if (spins) labels.push(multiplier >= 3 ? "Huge spin" : "Great spin");
  if (flips) labels.push(multiplier >= 4 ? "Awesome flip" : "Nice flip");
  if (grabs) labels.push("Sweet grab");
  if (jumps) labels.push("Sweet jump");
  const label = labels.join(" + ") + " " + multiplier + "x";
  ctx.textAlign = "center";
  ctx.fillStyle = "#e5211a";
  ctx.font = "bold 26px Arial, sans-serif";
  ctx.fillText(label + ": " + points.toLocaleString("en-US"), 400, 137, 760);
}

function hud(score, level, target, crashed, paused, banner) {
  rect(0, 0, 800, 58, 0x1552a0);
  ctx.textAlign = "left"; ctx.fillStyle = "#fff";
  ctx.font = "23px Arial, sans-serif";
  ctx.fillText("Score: " + score.toLocaleString("en-US"), 8, 37);
  ctx.textAlign = "right"; ctx.fillText("Best: " + getBest().toLocaleString("en-US"), 792, 37);
  ctx.textAlign = "center"; ctx.fillStyle = "#e5211a";
  ctx.font = "bold 30px Arial, sans-serif";
  if (banner) ctx.fillText("Level " + level, 400, 245);
  ctx.font = "22px Arial, sans-serif"; ctx.fillStyle = "#fff";
  ctx.textAlign = "left"; ctx.fillText("Level " + level, 10, 594);
  ctx.textAlign = "center"; ctx.fillStyle = "#7dd8ff";
  ctx.fillText(target === 0 ? "NO LIMIT" : "Exit at " + target.toLocaleString("en-US"), 400, 594);
  if (crashed || paused) {
    ctx.fillStyle = "#20272caa"; ctx.fillRect(0, 58, 800, 516);
    ctx.fillStyle = "#fff"; ctx.font = "bold 32px Arial, sans-serif";
    ctx.fillText(crashed ? "Wipeout!" : "Paused", 400, 295);
    ctx.font = "20px Arial, sans-serif"; ctx.fillText(crashed ? "R: restart · Esc: menu" : "P: resume · Esc: menu", 400, 330);
  }
}


  return {
    ctx,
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
    env: { debug_begin, debug_end, debug_line, rect, world_begin, world_end, path_begin, path_point, path_fill, sprite, hud, trick_text, rider_sprite },
    useAtlas(atlas, png) { frames = Object.values(atlas.frames).sort((a,b) => a.id - b.id); image = png; }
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


