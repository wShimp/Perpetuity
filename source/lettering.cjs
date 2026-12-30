// Rebuild the fixed wall glyph sheet after changing fonts. Run with @napi-rs/canvas.
// One em is 40 units. The baseline and origin are identical for every cell.
const fs = require('fs'), path = require('path')
const {createCanvas,GlobalFonts} = require('@napi-rs/canvas')
const fonts = ['BarlowCondensed-Bold','PermanentMarker-Regular','PatrickHand-Regular','PatrickHand-Mission']
const canvas=createCanvas(2048,1792), g=canvas.getContext('2d')
const extras=[...'ŒœŸ–—‘’“”…•€→←↑↓×✓°']
const strings=[]
for (let j=0;j<fonts.length;j++){
  const family = fonts[j]
  if(!GlobalFonts.registerFromPath(path.join(__dirname,'art','InPerpetuityFonts',family+'.ttf'),family))
    throw Error('Missing '+family)
  g.font="40px '"+family+"'";g.fillStyle='#fff'
  const glyphs=Array.from({length:95},(_,i)=>String.fromCharCode(32+i))
    .concat(Array.from({length:96},(_,i)=>String.fromCharCode(160+i)),extras)
  let widths=''
  for (let i=0;i<glyphs.length;i++){
    let x=i%32*64+8, y=(Math.floor(i/32)+7*j)*64+44
    const ch=glyphs[i], m=g.measureText(ch)
    g.fillText(ch,x,y)
    widths+=String.fromCharCode(Math.min(126,48+Math.round(m.width*1.5)))
  }
  strings.push(widths)
}
fs.writeFileSync(path.join(__dirname,'art','InPerpetuityWalls','lettering.png'),canvas.toBuffer('image/png'))
const file=path.join(__dirname,'src','display.luau')
const original=fs.readFileSync(file,'utf8')
const data='local advances={\n    '+strings.map((s,i)=>'['+(i+2)+']='+JSON.stringify(s)).join(',\n    ')+',\n}'
if (!original.includes('-- glyph metrics')) throw Error('Missing glyph metrics anchor')
fs.writeFileSync(file,original.replace(/-- glyph metrics[^]*?-- end metrics/,()=> '-- glyph metrics\n'+data+'\n-- end metrics'))
