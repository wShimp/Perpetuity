// Recreate the optional Classic logo texture with Luau and Node. Replay
// the exact fallback paths at 2x. No graphics dependencies or game assets.
const fs=require('node:fs'), path=require('node:path'), os=require('node:os')
const {execFileSync}=require('node:child_process')
const source=fs.readFileSync(path.join(__dirname,'src/classicview.luau'),'utf8')
const code=source.match(/local brand=\(function\(\)[\s\S]+?\nend\)\(\)/)?.[0]
const colors=source.match(/local white,body,muted=[^\n]+\nlocal ink,panel,tile,rule=[^\n]+/g)?.at(-1)
if(!code || !colors) throw Error('Missing Classic logo or palette')
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'classic-brand-'))
const file=path.join(tmp,'logo.luau')
let paths
try {
  fs.writeFileSync(file,code+'\n'+colors+'\n'+[
    'local function emit(mode,x,y,u,v,w,c) print(mode,x,y,u,v,w,c[1],c[2],c[3]) end',
    'brand(function(x,y,w,h,c) emit(0,x,y,x+w,y+h,0,c) end,',
    'function(x,y,r,c) emit(1,x,y,x,y,r,c) end,',
    'function(x,y,u,v,c,w) emit(1,x,y,u,v,w/2,c) end,ink,white)'
  ].join('\n'))
  paths=execFileSync('luau',[file],{encoding:'utf8'}).trim().split(/\r?\n/).map(s=>s.split(/\s+/).map(Number))
} finally {
  fs.unlinkSync(file)
  fs.rmdirSync(tmp)
}
const w=420,h=212,n=4,scale=2*n
const pixels=new Uint32Array(w*h*n*n)
const original=new Set([0])
for(const [rounded,x,y,u,v,r,red,green,blue] of paths){
  const tone=(((Math.round(red*255)<<24)|(Math.round(green*255)<<16)|(Math.round(blue*255)<<8)|255)>>>0)
  original.add(tone)
  const a=u-x,b=v-y,d=a*a+b*b
  const x0=Math.floor((Math.min(x,u)-r)*scale),x1=Math.ceil((Math.max(x,u)+r)*scale)
  const y0=Math.floor((Math.min(y,v)-r)*scale),y1=Math.ceil((Math.max(y,v)+r)*scale)
  if(x0<0||x1>w*n||y0<0||y1>h*n)throw Error('Clip would trim logo')
  for(let j=y0;j<y1;j++)for(let i=x0;i<x1;i++){
    const dx=(i+.5)/scale-x,dy=(j+.5)/scale-y
    const t=d?Math.min(1,Math.max(0,(a*dx+b*dy)/d)):0
    if(rounded ? (dx-a*t)**2+(dy-b*t)**2<=r*r : dx>=0&&dy>=0&&dx<a&&dy<b) pixels[j*w*n+i]=tone
  }
}
// Keep the original inks and representative antialiased edges. Single
// printable bytes represent colors or repeated runs of the solid inks.
const blocks=[],counts=new Map()
const rgba=c=>[c>>>24,c>>>16&255,c>>>8&255,c&255]
for(let y=0;y<h;y++)for(let x=0;x<w;x++){
  const s=[0,0,0,0]
  for(let v=0;v<n;v++)for(let u=0;u<n;u++){
    const c=pixels[(y*n+v)*w*n+x*n+u]
    if(c) rgba(c).forEach((v,i)=>s[i]+=v)
  }
  const key=s.map((v,i)=>Math.round(v/(i===3?n*n:(s[3]/255||1)))).reduce((a,b)=>a*256+b,0)
  blocks.push(key)
  counts.set(key,(counts.get(key)||0)+1)
}
const palette=[...original]
// Evaluate how each color appears over the dark Classic background.
// Choose the worst represented blend next, favoring common edges.
const matte=paths.find(p=>!p[0]).slice(6).map(v=>Math.round(v*255))
function error(c,d){
  const a=rgba(c),b=rgba(d)
  return a.reduce((e,v,i)=>e+(i===3?(v-b[i])*.12:((v-matte[i])*a[3]-(b[i]-matte[i])*b[3])/255)**2,0)
}
const repeated=[]
for(const c of original){
  const sizes=!c?[2,4,8,16,32,64,128,255]:counts.get(c)>600?[2,4,8,16,32]:[2]
  for(const n of sizes) repeated.push([c,n])
}
const pending=new Map([...counts.keys()].map(c=>[c,Math.min(...palette.map(x=>error(c,x)))]))
while(palette.length+repeated.length<93 && palette.length<counts.size) {
  let best=-1, next
  for(const [c,d] of pending) {
    const score=d*(1+Math.log2(counts.get(c))*.15)
    if(score>best){best=score;next=c}
  }
  palette.push(next)
  for(const [c,d] of pending)pending.set(c,Math.min(d,error(c,next)))
}
const nearest=new Map([...counts.keys()].map(c=>[c,palette.reduce((a,b)=>error(c,a)<=error(c,b)?a:b)]))
const runs=[]
for(const c of blocks){
  const k=nearest.get(c), last=runs.at(-1)
  if(last?.[0]===k)last[1]++
  else runs.push([k,1])
}
const table=palette.map(c=>[c,1]).concat(repeated)
if(table.length>93) throw Error('Too many colors')
let data=table.map(([c,n])=>c.toString(16).padStart(8,'0')+n.toString(16).padStart(2,'0')).join('')
for(let [c,n] of runs)for(let i=table.length-1;i>=0&&n;i--){
  if(table[i][0]!==c) continue
  const size=table[i][1]
  data+=String.fromCharCode(i+33).repeat(Math.floor(n/size))
  n%=size
}
fs.writeFileSync(path.join(__dirname,'art/ClassicBrand.spans'),String.fromCharCode(33+table.length)+data)
console.log(paths.length+' shapes, '+(data.length+1)+' bytes')
