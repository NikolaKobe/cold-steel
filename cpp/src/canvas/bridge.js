// One outstanding request at a time. Only the native World advances the game.
const host = window.chrome.webview;
window.addEventListener('error', e => host.postMessage('error ' + e.message + ' line ' + e.lineno));
const el = id => document.getElementById(id);
const keyCodes = ['KeyW','KeyA','KeyS','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight',
                  'KeyJ','KeyK','KeyR','KeyP','Escape','Space'];
let held=0, taps=0, command=0, pointer=-1, click=false, waiting=false, deadline=0;
let doorX=CX, doorY=CY, grid, lastMode=-1, lastChoice=-1;
const decorations=new Map();
function key(e) {
  const i=keyCodes.indexOf(e.code);
  if(i<0) return;
  e.preventDefault();
  if(e.type==='keyup') held &= ~(1<<i);
  else if(!e.repeat) { initAudio(); held |= 1<<i; taps |= 1<<i; }
}
window.addEventListener('keydown',key);
window.addEventListener('keyup',key);
window.addEventListener('blur',()=>{ held=taps=0; pointer=-1; click=false; });
function aim(e) {
  Object.assign(mouse,toLogical(e.clientX,e.clientY));
  pointer=e.buttons & 1;
}
canvas.onpointermove=aim;
canvas.onpointerdown=e=>{
  initAudio();
  canvas.setPointerCapture(e.pointerId);
  aim(e);
  click=!!pointer;
};
canvas.onpointerup=aim;
canvas.onpointercancel=()=>{pointer=-1;};
for(const id of ['btnStart','btnRetry']) el(id).onclick=()=>{initAudio(); command=1;};
el('pauseBtn').onclick=el('btnResume').onclick=()=>{taps|=1<<11;};
el('btnQuit').onclick=()=>{command=2;};
el('btnBack').hidden=true;
el('btnBack').style.display='none';
document.querySelector('.pickTitle').textContent='选择一件宝物';
document.querySelector('.pickSub').textContent='A / D 选择，J 确认，或直接点击';
function overlaysFor(s) {
  if(s.mode===lastMode && (s.mode!==3 || lastChoice===s.choice)) return;
  lastMode=s.mode;
  lastChoice=s.choice;
  hideAllOverlays();
  el('pauseBtn').style.display=s.mode===1?'block':'none';
  state=['menu','play','pause','pick','dead','dead'][s.mode];
  if(!s.mode) {
    decorations.clear();
    showOverlay('scr-start');
    document.querySelector('#scr-start .hint').innerText=
      'WASD / 方向键移动　鼠标瞄准　按住左键或点按 J 出招　ESC 暂停\n靠近商品按 J 购买　Lv3 突刺 · Lv6 环斩 · Lv9 剑气'+
      (s.best[0]?'\n最高层数 '+s.best[0]+'　单局最高击杀 '+s.best[1]:'');
  } else if(s.mode===2) showOverlay('scr-pause');
  else if(s.mode===3) {
    showOverlay('scr-pick');
    el('pickCards').replaceChildren(...s.offers.map(([id,name,desc],i)=>{
      const b=document.createElement('button');
      b.className='btn'+(i===s.choice?'':' ghost');
      b.innerText=name+'\n'+desc;
      b.onclick=()=>{command=3+i;};
      return b;
    }));
  } else if(s.mode>=4) {
    showOverlay('scr-dead');
    document.querySelector('#scr-dead h2').textContent=s.mode===5?'踏出回廊':'刀锋折断';
    el('deadStats').innerText='第 '+s.floor+' 层　击杀 '+s.kills+'　等级 '+s.level;
  }
}
const color=n=>'#'+(n&0xffffff).toString(16).padStart(6,'0');
const passive=(id,name)=>({type:'passive',key:['leech','bracer','whet','heart','crit','arc','boots','stone'][id],name});
function scene(s) {
  overlaysFor(s);
  if(!s.mode) { G=null; return; }
  const prev=G;
  G=s;
  grid=s.grid;
  const [left,top,tile,cols,rows]=grid, tw=ARENA.w/cols, th=ARENA.h/rows;
  const pos=(x,y)=>({x:ARENA.x+(x-left)*tw/tile,y:ARENA.y+(y-top)*th/tile});
  doorX=ARENA.x+Math.floor((cols+2)/2)*tw;
  doorY=ARENA.y+Math.floor((rows+2)/2)*th;
  s.weapon=WEAPONS.katana;
  s.floorName=FLOOR_NAMES[s.floor-1];
  s.hintT=9-s.time;
  s.items=s.inventory.map(a=>passive(...a));
  if(s.banner.t<=0) s.banner=null;
  s.wipe=0;
  s.levelAt=prev && prev.level<s.level ? performance.now() : prev?.levelAt;
  s.roomList=s.map.map(([x,y,k,visited])=>({gx:x+2,gy:y+3,visited,doors:{},
    type:['start','fight','treasure','shop','boss','rest'][k]}));
  for(const [i,r] of s.roomList.entries()) for(const j of s.map[i].slice(4)) {
    const n=s.roomList[j];
    r.doors[n.gx>r.gx?'right':n.gx<r.gx?'left':n.gy>r.gy?'down':'up']=n;
  }
  const r=s.cur=s.roomList[s.room];
  r.cleared=s.open;
  const roomKey=s.floor+'-'+s.room;
  if(!decorations.has(roomKey)) decorations.set(roomKey,Array.from({length:10},()=>({
    k:pick(floorTheme().decors), x:rand(ARENA.x+30,ARENA.x+ARENA.w-30),
    y:rand(ARENA.y+30,ARENA.y+ARENA.h-30), s:rand(14,50), a:rand(0,TAU), al:rand(.12,.28)
  })));
  r.decor=decorations.get(roomKey);
  r.obstacles=s.walls.map(([x,y])=>({x:ARENA.x+x*tw,y:ARENA.y+y*th,w:tw,h:th}));
  r.enemies=s.enemies.map(([x,y,k,r,hp,maxHp,flash,seed,dead])=>({
    ...pos(x,y),r,hp,maxHp,flash,seed,dead,type:['fly','charger','archer','boss'][k],
    boss:['butcher','spider','bone'][(s.floor-1)%3],color:['#9a6dba','#a44545','#439baf','#a03d32'][k]
  }));
  r.boss=r.enemies.find(e=>e.type==='boss');
  r.bullets=s.bullets.map(([x,y,r,c])=>({...pos(x,y),r,color:color(c)}));
  r.pickups=s.pickups.map(([x,y,t,price,id,name])=>({...pos(x,y),price,bob:t*4,
    kind:id===-3?'portal':id===-1?'heart':'item',
    item:id===-2?passive(7,'宝箱'):passive(id,name)}));
  s.waves=s.waves.map(([x,y,ang,t,life])=>({...pos(x,y),ang,t,life}));
  s.particles=s.parts.map(([x,y,life,max,c])=>({...pos(x,y),life,max,color:color(c)}));
  s.texts=s.texts.map(([x,y,life,text,c,k])=>({...pos(x,y),life,text,max:.8,color:color(c),size:10+3*k}));
  const p=s.player;
  Object.assign(p,pos(p.x,p.y));
  p.r=13;
  p.trail=s.trail.map(([x,y,t])=>({...pos(x,y),t}));
  p.ghosts=[];
  if(prev && prev.room===s.room && prev.floor===s.floor) {
    p.ghosts=prev.player.ghosts.filter(g=>(g.t+=s.time-prev.time)<g.life);
    if(p.hp<prev.player.hp) SFX.hurt();
    if(s.kills>prev.kills) SFX.kill();
    if(s.open && !prev.open) SFX.clear();
  } else if(prev) SFX.door();
  if(s.swing) {
    const mv=KATANA_MOVES[s.moveIdx];
    p.swing={...s.swing,move:mv.id,moveDef:mv,arc:mv.arc*Math.PI/180,range:mv.range*s.rangeMul,dir:1};
    if(!prev?.swing || prev.swing.t>s.swing.t) {
      SFX.swing();
      p.ghosts.push({x:p.x,y:p.y,aim:p.aim,t:0,life:.22});
    }
  }
}
host.addEventListener('message',e=>{
  scene(e.data);
  render();
  waiting=false;
});
function frame(ts) {
  requestAnimationFrame(frame);
  if(waiting || ts<deadline-.5) return;
  deadline=(deadline && ts-deadline<1000/60 ? deadline : ts)+1000/60;
  const [x,y,t,w,h]=grid||[0,0,1,1,1];
  waiting=true;
  host.postMessage([held|taps,x+(mouse.x-ARENA.x)*w*t/ARENA.w,y+(mouse.y-ARENA.y)*h*t/ARENA.h,click?1:pointer,command].join(' '));
  taps=command=0;
  click=false;
}
resize();
requestAnimationFrame(frame);
