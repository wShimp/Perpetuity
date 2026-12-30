const fs=require('node:fs')
const path=require('node:path')
module.exports=function catalogs(base) {
  const read=name=>JSON.parse(fs.readFileSync(path.join(__dirname,name+'.json'),'utf8').replace(/^\uFEFF/, ''))
  const words={...read('ui'),...read('sky')}, letters=read('letters')
  const groups={words:[],stories:[],letters:[]}
  for(const [name,entries] of [['ui',words],['letters',letters]]){
    for(const [src,targets] of Object.entries(entries)){
      if(!src||!Array.isArray(targets)||targets.length!==2||!targets.every(t=>typeof t==='string'&&t.trim().length&&!/[\x00-\x08\x0b\x0c\x0e-\x1f\ufffd]/u.test(t))) throw Error('Invalid translation: '+src)
      if(name==='ui'&&Object.hasOwn(letters,src)) continue
      const group=name==='letters'?'letters':src.length<38?'words':'stories'
      groups[group].push('['+JSON.stringify(src)+']={'+targets.map(t=>JSON.stringify(t)).join(',')+'},')
    }
  }
  let out='local import=require\nlocal catalogs={\n'
  for(const [key,lines] of Object.entries(groups)){
    const name='inperpetuity_'+key
    const body='return {\n'+lines.join('\n')+'\n}\n'
    if(Buffer.byteLength(body)>262144) throw Error('VISE locale size limit: '+name+' '+Buffer.byteLength(body))
    for(const dir of [path.join(base,'scripts/lib'),path.join(__dirname,'../lib')])fs.writeFileSync(path.join(dir,name+'.luau'),body)
    out+='if type(vise)=="table" then require("'+name+'") else import("./'+name+'"),\n'
    console.log(name,lines.length,'entries',Buffer.byteLength(body),'bytes')
  }
  return out+'}\n'
}
