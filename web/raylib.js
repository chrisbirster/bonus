// Raylib subset for the Zig pointer ABI in src/raylib_web.zig.
// This module is game-independent. No snowboard state, sprite IDs or HUD rules.
export function createRaylib(canvas,{onTextureDraw=()=>{},onBegin=()=>{}}={}){
  const ctx=canvas.getContext("2d");
  if(!ctx)throw Error("Canvas 2D unavailable");
  const assets=new Map(), textures=new Map(), keys=new Set(), pressed=new Set();
  let exports, nextId=1, dt=1/60, closed=false, raf=0, scissor=false;
  const memory=()=>new DataView(exports.memory.buffer);
  const decoder=new TextDecoder();
  function str(ptr){const bytes=new Uint8Array(exports.memory.buffer);let end=ptr;while(end<bytes.length&&bytes[end]!==0)end++;return decoder.decode(bytes.subarray(ptr,end));}
  const floats=(ptr,n)=>Array.from({length:n},(_,i)=>memory().getFloat32(ptr+i*4,true));
  const rgba=p=>{const v=memory();return [v.getUint8(p),v.getUint8(p+1),v.getUint8(p+2),v.getUint8(p+3)];};
  const color=p=>{const [r,g,b,a]=rgba(p);return "rgba("+r+","+g+","+b+","+a/255+")";};
  function polygon(points,p){ctx.fillStyle=color(p);ctx.beginPath();ctx.moveTo(...points[0]);for(const v of points.slice(1))ctx.lineTo(...v);ctx.closePath();ctx.fill();}
  function font(size){ctx.font=size+"px Arial, sans-serif";ctx.textAlign="left";ctx.textBaseline="top";}
  function textureId(p){return memory().getUint32(p,true);}
  function textureDraw(texture,src,dst,origin,angle,tint){
    const image=texture.image;
    if(!image)return;
    ctx.save();ctx.translate(dst[0],dst[1]);ctx.rotate(angle*Math.PI/180);
    ctx.globalAlpha=tint[3]/255;
    // This subset supports white RGB tint and alpha. Fail loudly rather than
    // silently give unsupported tint behavior.
    if(tint[0]!==255||tint[1]!==255||tint[2]!==255)throw Error("DrawTexturePro: nonwhite RGB tint not implemented");
    ctx.drawImage(image,...src,-origin[0],-origin[1],dst[2],dst[3]);
    onTextureDraw({image,src,dst,origin,angle,transform:ctx.getTransform()});
    ctx.restore();
  }
  const env={
    InitWindow(w,h,title){canvas.width=w;canvas.height=h;ctx.imageSmoothingEnabled=false;closed=false;canvas.setAttribute?.("aria-label",str(title));},
    CloseWindow(){closed=true;},
    WindowShouldClose(){return +closed;},
    SetTargetFPS(_fps){},
    GetFrameTime(){return dt;},
    IsKeyDown(k){return +keys.has(k);},
    IsKeyPressed(k){return +pressed.has(k);},
    BeginDrawing(){ctx.setTransform(1,0,0,1,0,0);onBegin();},
    EndDrawing(){},
    ClearBackground(c){ctx.fillStyle=color(c);ctx.fillRect(0,0,canvas.width,canvas.height);},
    BeginScissorMode(x,y,w,h){ctx.save();ctx.beginPath();ctx.rect(x,y,w,h);ctx.clip();scissor=true;},
    EndScissorMode(){if(scissor){ctx.restore();scissor=false;}},
    DrawRectangle(x,y,w,h,c){ctx.fillStyle=color(c);ctx.fillRect(x,y,w,h);},
    DrawRectanglePro(r,o,a,c){const [x,y,w,h]=floats(r,4),[ox,oy]=floats(o,2);ctx.save();ctx.translate(x,y);ctx.rotate(a*Math.PI/180);ctx.fillStyle=color(c);ctx.fillRect(-ox,-oy,w,h);ctx.restore();},
    DrawTriangle(a,b,c,t){polygon([floats(a,2),floats(b,2),floats(c,2)],t);},
    DrawLineEx(a,b,w,c){ctx.strokeStyle=color(c);ctx.lineWidth=w;ctx.beginPath();ctx.moveTo(...floats(a,2));ctx.lineTo(...floats(b,2));ctx.stroke();},
    DrawText(s,x,y,size,c){font(size);ctx.fillStyle=color(c);ctx.fillText(str(s),x,y);},
    MeasureText(s,size){font(size);return Math.round(ctx.measureText(str(s)).width);},
    LoadTexture(out,path){const image=assets.get(str(path));const id=image?nextId++:0;if(image)textures.set(id,{image,path:str(path)});const v=memory();[id,image?.naturalWidth??0,image?.naturalHeight??0,1,7].forEach((n,i)=>v.setUint32(out+i*4,n,true));},
    UnloadTexture(p){textures.delete(textureId(p));},
    SetTextureFilter(p,filter){if(filter!==0)throw Error("Only point filtering implemented");},
    DrawTexturePro(t,s,d,o,a,c){const texture=textures.get(textureId(t));if(texture)textureDraw(texture,floats(s,4),floats(d,4),floats(o,2),a,rgba(c));}
  };
  const keyCode=e=>({ArrowRight:262,ArrowLeft:263,ArrowUp:265,ArrowDown:264,Space:32,Escape:256,Enter:257,F3:292}[e.code]??(/^Key[A-Z]$/.test(e.code)?e.code.charCodeAt(3):({" ":32,Spacebar:32,Space:32,ArrowLeft:263,ArrowRight:262,ArrowUp:265,ArrowDown:264,Escape:256,Enter:257,F3:292}[e.key]??(/^[a-zA-Z]$/.test(e.key??"")?e.key.toUpperCase().charCodeAt(0):0))));
  function setKey(code,down){if(down){if(!keys.has(code))pressed.add(code);keys.add(code);}else keys.delete(code);}
  function attach(instance){exports=instance.exports;if(!exports.memory)throw Error("WASM must export memory");return exports;}
  async function instantiate(bytes){const {instance}=await WebAssembly.instantiate(bytes,{env});return attach(instance);}
  function registerTexture(path,image){assets.set(path,image);for(const t of textures.values())if(t.path===path)t.image=image;}
  function start(game){
    if(raf)throw Error("Raylib runtime already running");
    if(typeof game.InitGame!=="function"||typeof game.GameFrame!=="function")throw Error("Expected InitGame and GameFrame exports");
    if(game.InitGame()===0)throw Error("InitGame failed");
    let previous=null;
    const frame=now=>{if(closed)return;dt=previous===null?1/60:Math.min(.05,(now-previous)/1000);previous=now;game.GameFrame();pressed.clear();raf=requestAnimationFrame(frame);};
    raf=requestAnimationFrame(frame);
  }
  function bindInput(target=window){
    const down=e=>{const k=keyCode(e);if(k){e.preventDefault();if(!e.repeat)setKey(k,true);}};
    const up=e=>setKey(keyCode(e),false);
    const blur=()=>{keys.clear();pressed.clear();};
    target.addEventListener("keydown",down);target.addEventListener("keyup",up);target.addEventListener("blur",blur);
    return ()=>{target.removeEventListener("keydown",down);target.removeEventListener("keyup",up);target.removeEventListener("blur",blur);blur();};
  }
  function stop(){if(raf)cancelAnimationFrame(raf);raf=0;closed=true;exports?.CloseGame?.();keys.clear();pressed.clear();}
  return {ctx,env,attach,instantiate,registerTexture,start,stop,bindInput,setKey};
}

// A complete launcher for any Zig game following the same Raylib subset.
// Texture preloading is generic and deliberately outside synchronous WASM.
export async function runRaylib(canvas,{wasmUrl="./game.wasm",textures=[],inputTarget=window}={}){
  const runtime=createRaylib(canvas);
  await Promise.all(textures.map(async ({path,url})=>{
    const image=new Image();image.src=url;await image.decode();
    runtime.registerTexture(path,image);
  }));
  const response=await fetch(wasmUrl);
  if(!response.ok)throw Error("Unable to load WASM: "+response.status);
  const game=await runtime.instantiate(await response.arrayBuffer());
  const unbind=runtime.bindInput(inputTarget);
  try{runtime.start(game);}catch(error){unbind();throw error;}
  return {game,stop(){runtime.stop();unbind();}};
}
