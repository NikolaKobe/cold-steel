// A WASI reactor with no host filesystem or environment.
const bytes=Uint8Array.from(atob('__WASM__'),c=>c.charCodeAt(0));
const wasmReady=WebAssembly.instantiate(bytes,{wasi_snapshot_preview1:{
  environ_get:()=>0,
  environ_sizes_get(a,b){
    const view=new DataView(core.memory.buffer);
    view.setUint32(a,0,true); view.setUint32(b,0,true); return 0;
  },
  fd_close:()=>8,fd_prestat_get:()=>8,fd_prestat_dir_name:()=>8,
  fd_seek:()=>8,fd_write:()=>8,proc_exit(code){throw Error('WASM exit '+code);}
}});
let core, lastTime=0, best=[0,0];
const decoder=new TextDecoder();
try {
  const saved=JSON.parse(localStorage.getItem('coldsteel.best'));
  if(Array.isArray(saved)&&saved.length===2&&saved.every(Number.isInteger)) best=saved;
} catch {}
const browserHost=new EventTarget();
browserHost.postMessage=msg=>{
  if(msg.startsWith('error')) { console.error(msg); return; }
  const args=msg.split(' ').map(Number);
  const now=performance.now();
  const dt=lastTime?(now-lastTime)/1000:1/60;
  lastTime=now;
  const start=core.step(dt,...args);
  const data=JSON.parse(decoder.decode(new Uint8Array(core.memory.buffer,start,core.sceneSize())));
  if(data.mode && (data.floor>best[0]||data.kills>best[1])){
    best=[Math.max(data.floor,best[0]),Math.max(data.kills,best[1])];
    try {localStorage.setItem('coldsteel.best',JSON.stringify(best));} catch {}
  }
  data.best=best;
  browserHost.dispatchEvent(new MessageEvent('message',{data}));
};
wasmReady.then(({instance})=>{
  core=instance.exports;
  core._initialize();
  requestAnimationFrame(frame);
}).catch(err=>{
  document.querySelector('#scr-start .hint').textContent='WebAssembly 加载失败，请使用新版浏览器。';
  console.error(err);
});
document.addEventListener('visibilitychange',()=>{lastTime=0;});

// Touch drags share the same input mask as the keyboard.
function drag(e) {
  if(e.pointerType!=='touch') return;
  e.stopImmediatePropagation();
  const p=toLogical(e.clientX,e.clientY);
  if(e.type==='pointerdown'){
    initAudio();
    canvas.setPointerCapture(e.pointerId);
    const side=p.x<W/2?'move':'aim';
    touch[side]={id:e.pointerId,ox:p.x,oy:p.y,...p};
    if(side==='aim') taps|=1<<8;
  }
  for(const side of ['move','aim']){
    const st=touch[side];
    if(!st||st.id!==e.pointerId) continue;
    if(e.type==='pointerup'||e.type==='pointercancel'){
      touch[side]=null;
      if(side==='aim') pointer=0;
    } else Object.assign(st,p);
  }
}
for(const type of ['pointerdown','pointermove','pointerup','pointercancel'])
  canvas.addEventListener(type,drag,true);
window.addEventListener('blur',()=>{touch.move=touch.aim=null;});
function stickMask(){
  const a=touch.aim, m=touch.move;
  if(a && G){
    const dx=a.x-a.ox,dy=a.y-a.oy;
    mouse.x=G.player.x+(Math.hypot(dx,dy)<5?Math.cos(G.player.aim)*60:dx);
    mouse.y=G.player.y+(Math.hypot(dx,dy)<5?Math.sin(G.player.aim)*60:dy);
    pointer=1;
  }
  if(!m) return 0;
  const dx=m.x-m.ox,dy=m.y-m.oy;
  return (dy<-8?1:dy>8?4:0)|(dx<-8?2:dx>8?8:0);
}
