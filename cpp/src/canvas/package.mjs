import {readFileSync,writeFileSync} from 'node:fs';
const read=p=>readFileSync(p,'utf8');
let html=read('../index.html');
function cut(start,end){
  const a=html.indexOf(start),b=html.indexOf(end,a);
  if(a<0||b<a) throw Error(start);
  html=html.slice(0,a)+html.slice(b);
}
cut("canvas.addEventListener('pointerdown'", "const DIRS =");
cut("let lastT = 0;", "const overlays =");
cut("function buildPickCards()", "</script>");
const wasm=readFileSync('build/game.wasm').toString('base64');
const bridge=read('src/canvas/bridge.js').replaceAll('\r','').replace('window.chrome.webview','browserHost')
  .replace('resize();\nrequestAnimationFrame(frame);','resize();')
  .replace('held|taps,','held|taps|stickMask(),');
const code=read('src/canvas/browser.js').replace('__WASM__',wasm)+'\n'+bridge;
html=html.replaceAll('x: CX - 46','x: doorX - 46').replaceAll('y: CY - 46','y: doorY - 46')
  .replace('</script>',()=>code+'\n</script>');
writeFileSync('../../冷刃回廊-网页版.html',html);
