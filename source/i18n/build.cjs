const fs=require('node:fs')
const path=require('node:path')
module.exports=function catalogs(base,sourceLimit=1024*1024) {
  const read=name=>JSON.parse(fs.readFileSync(path.join(__dirname,name+'.json'),'utf8').replace(/^\uFEFF/, ''))
  const words={...read('ui'),...read('sky')}, letters=read('letters')
  const groups={words:[],stories:[],letters:[]}
  // Composite messages are matched longest first. Precompute only the byte
  // lengths per leading word so language switches never rebuild or sort a
  // second copy of all translation tables on the game thread.
  const sizes=new Map()
  for(const [name,entries] of [['ui',words],['letters',letters]]){
    for(const [src,targets] of Object.entries(entries)){
      if(!src||!Array.isArray(targets)||targets.length!==2||!targets.every(t=>typeof t==='string'&&t.trim().length&&!/[\x00-\x08\x0b\x0c\x0e-\x1f\ufffd]/u.test(t))) throw Error('Invalid translation: '+src)
      if(name==='ui'&&Object.hasOwn(letters,src)) continue
      const word=src.match(/^([A-Za-z][A-Za-z0-9']*)/)?.[1]
      const bytes=Buffer.byteLength(src)
      if(word && bytes<=300){
        if(!sizes.has(word)) sizes.set(word,new Set())
        sizes.get(word).add(bytes)
      }
      const group=name==='letters'?'letters':src.length<38?'words':'stories'
      groups[group].push('['+JSON.stringify(src)+']={'+targets.map(t=>JSON.stringify(t)).join(',')+'},')
    }
  }
  const lengths=[...sizes].map(([word,ns])=>'['+JSON.stringify(word)+']={'+[...ns].sort((a,b)=>b-a).join(',')+'},').join('\n')
  let out='local import=require\nlocal catalogs={\n'
  for(const [key,lines] of Object.entries(groups)){
    const name='inperpetuity_'+key
    const entries='{\n'+lines.join('\n')+'\n}'
    // The smallest catalog has room for the shared lookup without a new file.
    const body='return '+(key==='letters'?'{entries='+entries+',lengths={\n'+lengths+'\n}}':entries)+'\n'
    if(Buffer.byteLength(body)>sourceLimit) throw Error('VISE locale size limit: '+name+' '+Buffer.byteLength(body))
    for(const dir of [path.join(base,'scripts/lib'),path.join(__dirname,'../lib')])fs.writeFileSync(path.join(dir,name+'.luau'),body)
    out+='if type(vise)=="table" then require("'+name+'") else import("./'+name+'"),\n'
    console.log(name,lines.length,'entries',Buffer.byteLength(body),'bytes')
  }
  return out+'}\n'
}
