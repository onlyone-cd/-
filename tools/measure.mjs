import fs from 'node:fs';
import { decodePng } from './artlib/pngdec.mjs';

const f = process.argv[2];
const { width, height, rgba } = decodePng(f);
const A = (x,y)=>rgba[(y*width+x)*4+3];

let top=-1, bot=-1, rows=[];
for(let y=0;y<height;y++){
  let l=-1,r=-1;
  for(let x=0;x<width;x++){ if(A(x,y)>12){ if(l<0)l=x; r=x; } }
  rows.push([l,r]);
  if(l>=0){ if(top<0)top=y; bot=y; }
}
// 最宽的一行
let maxW=0, yOfMax=0;
for(let y=top;y<=bot;y++){ const [l,r]=rows[y]; if(l>=0&&r-l+1>maxW){maxW=r-l+1;yOfMax=y;} }
console.log('文件', f.split(/[\\/]/).pop(), `${width}x${height}`);
console.log('alpha 行范围', top, '->', bot, ' 高', bot-top+1);
console.log('最宽行 y=', yOfMax, ' 宽', maxW, ' 左右', rows[yOfMax]);
// 打印关键行的左右边界，找菱形角
for(const y of [top, top+Math.round((bot-top)*0.15), yOfMax, top+Math.round((bot-top)*0.6), bot]){
  const [l,r]=rows[y]||[];
  console.log(`  y=${y}  x ${l}~${r}  w=${l>=0?r-l+1:0}`);
}
// 若菱形全宽 = maxW，高 = 2*(yOfMax-top)，算比例
console.log('推测菱形: 宽', maxW, ' 高', 2*(yOfMax-top), ' 比例', (maxW/(2*(yOfMax-top))).toFixed(3));
