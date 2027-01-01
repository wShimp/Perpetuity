// Edit correspondence directly in src/dispatches.luau.
const fs=require("node:fs"),path=require("node:path");
const buildVersion="0.7.4";
// 1.2.5+ accepts 1 MiB per file. Also check the older default for mod-only installs on request.
const sourceLimit=process.argv.includes("--legacy-limit")?256*1024:1024*1024;
const base=path.resolve(__dirname,'release/Perpetuity');
const read=file=>fs.readFileSync(path.join(__dirname,'src',file+'.luau'),'utf8').replace(/^\uFEFF/,'').trim();
const portrait=fs.readFileSync(path.join(__dirname,'art','JohnDog.spans'),'ascii');
// Reuse the display strings of the local VISE menu (MIT, see NOTICES.txt).
// No trainer or trainer state is needed for this lookup at runtime.
const captions=require("./art/captions.json");
if(captions.length!==106) throw Error('Incomplete VISE display strings');
// Adjacent species entries share a model-hash annotation in the bundle.
// Keep the per-model references in the source for catalog maintenance.
// Keep the editable resident list in decimeters. Two printable bytes per
// signed offset leave room for raid logic under VISE's per-module limit.
function residentSource() {
  const encoded=read('residents').replace(/\{([0-9,-]+)\}/g,(_,list)=>{
    const xyz=list.split(',').map(Number);
    if (xyz.length%3 || xyz.some(n=>!Number.isInteger(n)||n< -800||n>=800)) throw Error("Invalid resident offsets");
    return 'offsets("'+xyz.map(n=>String.fromCharCode(40+Math.floor((n+800)/40),40+(n+800)%40)).join('')+'")';
  });
  return `local function offsets(text)
local xyz=table.create(#text/2)
for i=1,#text,2 do
local a,b=string.byte(text,i,i+1)
xyz[(i+1)/2]=(a-40)*40+b-840
end
return xyz
end
`+encoded;
}
const source=file=>file==='residents'?residentSource():file==='species'?read(file).replace(/, +-- [^\n]+-- vise-validate: model-hash\r?\n *(?=\[")/g,','):read(file);
const section=(name,file)=>'\nlocal '+name+' = (function()\n'+source(file).replace('"__CONTACT_SPANS__"',()=>portrait)
  .replace('"__CLASSIC_SPANS__"',()=>JSON.stringify(fs.readFileSync(path.join(__dirname,'art','ClassicBrand.spans'),'ascii')))
  .replaceAll('__PERPETUITY_VERSION__',buildVersion)
  // The VISE menu's first 50 entries are firearms, ending with the two MGs.
  .replace('-- PERPETUITY_FIREARMS',()=>captions.slice(0,50).map(row=>row.split('=')[0]+'=true').join(','))
  .replace('-- VISE_ITEM_CAPTIONS',()=>captions.join(',')+'\n')+'\nend)()\n';
// Shared leaf library. These factories take their world dependencies from
// the caller and never require the main script or another game system.
const extraImport='local Extended=if type(vise)=="table" then require("inperpetuity_extended") else require("./inperpetuity_extended")\n';
const extensionModules={Sandbox:'sandbox',Diagnostics:'diagnostics',Duty:'duty',GuardGear:'guardgear',Species:'species',CrewPanel:'crewpanel',GivenNames:'givennames',Guide:'fieldguide',Campaigns:'campaigntags',Runs:'runs',Archive:'archive',
  Bonds:'bonds',Circumstances:'circumstances',Vehicles:'vehicles',Lineage:'lineage',Life:'life',Tactics:'tactics',
  HuntPlans:'huntplans',HuntVehicles:'huntvehicles',StreetContext:'streetcontext',SaveBudget:'savebudget',
  Vault:'vault',Records:'records'};
const extra=compact((Object.entries(extensionModules).map(([name,file])=>section(name,file)).join('')+
  '\nlocal Extended={sandbox=Sandbox,circumstances=Circumstances,duty=Duty}\n'+section('Bodyguard','bodyguard')+
  '\nreturn {sandbox=Sandbox,diagnostics=Diagnostics,duty=Duty,guardGear=GuardGear,species=Species,crewPanel=CrewPanel,given=GivenNames,bodyguard=Bodyguard,guide=Guide,campaigns=Campaigns,runs=Runs,life=Life,tactics=Tactics,huntPlans=HuntPlans,huntVehicles=HuntVehicles,streetContext=StreetContext,saveBudget=SaveBudget,vault=Vault,records=Records,archive=Archive,bonds=Bonds,circumstances=Circumstances,vehicles=Vehicles,lineage=Lineage}\n')
  .replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(extra)>sourceLimit) throw Error('VISE field library size limit exceeded: '+Buffer.byteLength(extra));
for(const dir of [path.join(base,'scripts/lib'),path.join(__dirname,'lib')]) {
  fs.mkdirSync(dir,{recursive:true});
  fs.writeFileSync(path.join(dir,'inperpetuity_extended.luau'),extra);
}
// One-way load order: extensions, gameplay, world, crew, people and content, main.
let s='-- Perpetuity '+buildVersion+' | GTA VI story mode | R3 + D-pad Down or F3 (default)\n' +
extraImport.replace('./inperpetuity_extended','./lib/inperpetuity_extended')+section('Settings','config')+'\nlocal cliModule=require\nlocal personnel=if type(vise)=="table" then require("inperpetuity_crew") else cliModule("./lib/inperpetuity_crew")\nlocal components=if type(vise)=="table" then require("inperpetuity_people") else cliModule("./lib/inperpetuity_people")\nlocal content=if type(vise)=="table" then require("inperpetuity_content") else cliModule("./lib/inperpetuity_content")\nlocal modules=personnel.modules\nlocal Transit,Radio=modules.transit,modules.radio\nlocal World,Notices=personnel.world,personnel.notices\nlocal Controller,Mail,ControlPass=content.controller,content.mail,content.control\n'+'local Emblems=content.emblems\nlocal Progress,Neighborhoods,Upgrades=modules.gameplay.progress,modules.gameplay.neighborhoods,modules.gameplay.upgrades\n'+'\nmodules.crewWall=content.crewWall\n'+section('Systems','sim')+'\nlocal MapMarkers=content.mapMarkers\nlocal Figure,People=components.figure,components.people\n'+'\nlocal Team=content.team\n'+'local Interface=modules.display(personnel,components,content)\n'+'\nlocal Journal,Ambient=personnel.journal,components.ambient\n' +section('Ink','ink')+section('Start','runtime')+
'\nif type(vise)~="table" then return {Systems,World,Settings,Start,Interface,Mail,Ink} end -- Luau CLI tests\nStart(vise, World, Settings, Systems(World, Settings), Interface, require("world_nav"), require("npc_director"), require("ui_kit_input"), require("ui_kit_game"))\n';
fs.mkdirSync(path.join(base,'scripts/lib'),{recursive:true});
const librarySource=extraImport+'local cliModule=require\nlocal CrewLib=if type(vise)=="table" then require("inperpetuity_crew") else cliModule("./inperpetuity_crew")\nlocal Figure,SiteView=CrewLib.figure,CrewLib.siteView\nlocal gameplay=CrewLib.modules.gameplay\nlocal Upgrades,Funds,Orders=gameplay.upgrades,gameplay.funds,gameplay.orders\n'+section('Features','features')+section('Options','options')+'\nlocal Species=Extended.species\n'+section("Reports","reports")+section("Anatomy","anatomy")+section("Injuries","injuries")+section("Connections","connections")+section("Replies","replies")+section("Voices","voices")+section("Reactions","reactions")+section("validLabel","labeltext")+section("Names","names")+section("Rivals","rivals")+section("Ambient","ambient")+section("People","people")+section('Anchors','anchors')+section('Residents','residents')+section('Deployment','deployment')+section('Workers','workers')+section('Kennels','kennels')+section('LocalSpawns','localspawns')+'\nreturn {features=Features,options=Options,siteView=SiteView,funds=Funds,orders=Orders,injuries=Injuries,figure=Figure,people=People,ambient=Ambient,localSpawns=LocalSpawns,deployment=Deployment}\n';
// Keep descriptive model and site notes in work/src. Retain the VISE
// validation annotations and only strip known catalog comment forms.
// Keep the source, literals, validation comments and line
// numbers intact. Only remove spaces adjoining delimiters in executable code.
function compact(text) {
  return text.replace(/--[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\[\[[\s\S]*?\]\]| +(?=[(){}\[\],=+*\/<>#~%:])|(?<=[(){}\[\],=+*\/<>#~%:]) +/g,token=>token.trim()?token:'');
}
// Keep both generations of John Dog's correspondence together. Only main
// imports this module, so loading the People library never loads a second copy.
const letters=extraImport+section("Cases","cases")+'local cliModule=require\nlocal LocationBook=if type(vise)=="table" then require("inperpetuity_crew") else cliModule("./inperpetuity_crew")\nlocal gameplay=LocationBook.modules.gameplay\nlocal Upgrades,Assault,Raid=gameplay.upgrades,gameplay.assault,gameplay.raid\nlocal Districts,Tips,Venues=LocationBook.districts,LocationBook.tips,LocationBook.venues\n'+section("Hunts","hunts")+section("HuntParty","huntparty")+section("Search","search")+section("Sight","sight")+section("Inbox","inbox")+'\nlocal CrewPanel=Extended.crewPanel\n'+section("Team","team")+section('validLabel','labeltext')+section('LocalNews','localnews')+section('Chronicle','chronicle')+section('Activity','activity')+section('Contracts','contracts')+section('Dispatches','dispatches')+section('Legacy','legacy')+section('Mail','mail')+'local modules=LocationBook.modules\n'+section('ControlPass','controlpass')+section('CrewWall','crewwall')+'local Emblems,MapMarkers=LocationBook.modules.emblems,LocationBook.modules.markers\n'+section('MapKey','mapkey')+section('Atlas','atlas')+section('Services','services')+section('Launcher','launcher')+section('PauseWall','pausewall')+'\nreturn {localNews=LocalNews,chronicle=Chronicle,activity=Activity,contracts=Contracts,mail=Mail,controller=modules.controller,control=ControlPass,crewWall=CrewWall,hunts=Hunts,huntParty=HuntParty,search=Search,assault=Assault,sight=Sight,inbox=Inbox,crewPanel=CrewPanel,raid=Raid,team=Team,emblems=Emblems,mapKey=MapKey,atlas=Atlas,mapMarkers=MapMarkers,services=Services,launcher=Launcher,pauseWall=PauseWall}\n';
const content=compact(letters.replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(content)>sourceLimit) throw Error("VISE correspondence module size limit exceeded");
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_content.luau'),content);
// Load independent team systems separately so capture and mesh data can grow
// without exceeding the host's per-module size limit.
const personnel=compact((extraImport+'local cliModule=require\nlocal modules=if type(vise)=="table" then require("inperpetuity_world") else cliModule("./inperpetuity_world")\nlocal Figure=modules.figure\nlocal Upgrades,Bodyguard=modules.gameplay.upgrades,modules.gameplay.bodyguard\n'+section("Optics","optics")+section("Economy","economy")+section("FamilyView","familyview")+section("World","catalog")+section("Districts","districts")+section("Tips","tips")+section("Venues","venues")+section("ScenePlay","sceneplay")+section("DriveBy","driveby")+section("Memorials","memorials")+section("Encounters","encounters")+section("Ownership","ownership")+section("Notices","notices")+section("Journal","history")+'\nlocal GivenNames=Extended.given\n'+section('Pointer','wallpointer')+section('WallOptions','walloptions')+section('Yard','yard')+section('SiteView','siteview')+section('PaintMap','paintmap')+section('Broadcast','broadcast')+section('CrewName','crewname')+section('Crew','crew')+
  '\nlocal function classicModel(components,Team)\n'+section('ClassicModel','classicmodel')+'\nreturn ClassicModel\nend\n'+
  '\nreturn {classicModel=classicModel,siteView=SiteView,pointer=Pointer,wallOptions=WallOptions,yard=Yard,paintMap=PaintMap,broadcast=Broadcast,parking=DriveBy.parking,modules=modules,optics=Optics,economy=Economy,familyView=FamilyView,world=World,venues=Venues,districts=Districts,tips=Tips,encounters=Encounters,ownership=Ownership,notices=Notices,figure=Figure,journal=Journal,given=GivenNames,bodyguard=Bodyguard,crewName=CrewName,crew=Crew}\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(personnel)>sourceLimit) throw Error("VISE crew module size limit exceeded");
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_crew.luau'),personnel);
const library=compact(librarySource.replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(library)>sourceLimit) throw Error("VISE module size limit exceeded: "+Buffer.byteLength(library));
fs.writeFileSync(path.join(base,'scripts/lib/inperpetuity_people.luau'),library);
fs.mkdirSync(path.join(__dirname,'lib'),{recursive:true});
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_people.luau'),library);
fs.writeFileSync(path.join(__dirname,'lib/inperpetuity_crew.luau'),personnel);
// Shared data and independent systems. Inject the display dependencies at startup
// so libraries load in one direction on both VISE and the standalone CLI.
// Separate linguistic data from game logic. English strings remain the runtime
// identifiers. Split by byte count rather than breaking a letter mid-paragraph.
const handwriting=read("handwriting")+"\n"
if(Buffer.byteLength(handwriting)>sourceLimit) throw Error("VISE handwriting size limit")
for(const dir of [path.join(base,'scripts/lib'),path.join(__dirname,'lib')]) fs.writeFileSync(path.join(dir,'inperpetuity_handwriting.luau'),handwriting)
const importCatalogs=require('./i18n/build.cjs')(base,sourceLimit)
// Independent field systems load once, before the UI and campaign.
// Create Classic on first use. Keep both renderers on the same runtime,
// modules and update manifest, including for existing installations.
const classic=`
local function classic(personnel,components,content,shared)
local modules=personnel.modules
local Notices,Team,Mail,ControlPass=personnel.notices,content.team,content.mail,content.control
local Controller,Figure,People,Emblems=content.controller,components.figure,components.people,content.emblems
local Locale=modules.locale
`+section('ClassicView','classicview')+'\nlocal Display=ClassicView(personnel,components,content,shared,Locale)\n'+
  section('ClassicInput','classicinput')+
  '\nreturn {display=Display,input=ClassicInput,model=personnel.classicModel(components,Team)}\nend\n';
const gameplay=compact((extraImport+section('Upgrades','upgrades')+section('HomeProps','homeprops')+section('Home','home')+section('Progress','progress')+section('Neighborhoods','neighborhoods')+'\nlocal Bodyguard=Extended.bodyguard\n'+section('Assault','assault')+section('Raid','raid')+section('Convoy','convoy')+section('Transit','transit')+section('Funds','funds')+section('Orders','orders')+classic+'\nreturn {classic=classic,upgrades=Upgrades,home=Home,progress=Progress,neighborhoods=Neighborhoods,bodyguard=Bodyguard,assault=Assault,raid=Raid,transit=Transit,funds=Funds,orders=Orders}\n').replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(gameplay)>sourceLimit) throw Error('VISE gameplay size limit exceeded: '+Buffer.byteLength(gameplay));
for(const dir of [path.join(base,'scripts/lib'),path.join(__dirname,'lib')]) fs.writeFileSync(path.join(dir,'inperpetuity_gameplay.luau'),gameplay);
const world=compact((extraImport+importCatalogs+'\nlocal import=require\nlocal Gameplay=if type(vise)=="table" then require("inperpetuity_gameplay") else import("./inperpetuity_gameplay")\nlocal Upgrades=Gameplay.upgrades\n'+section('Mode','interfacemode')+section('Controller','controller')+section('Locale','locale')+section('Figure','figure')+section('Emblems','emblems')+section('MapMarkers','markers')+
  section('LiveView','liveview')+section('Radio','radio')+section('PaperWall','paperwall')+
  '\nlocal function display(personnel,components,content)\nlocal modules=personnel.modules\nlocal Notices,Team=personnel.notices,content.team\n'+
  section('Portrait','portrait')+section('Lineup','lineup')+section('Interface','display')+'\nreturn Interface\nend\nreturn {mode=Mode,controller=Controller,paperWall=PaperWall,liveView=LiveView,locale=Locale,figure=Figure,emblems=Emblems,markers=MapMarkers,display=display,gameplay=Gameplay,transit=Gameplay.transit,radio=Radio}\n')
  .replace(/^[ \t]*--[^\n]*\n/gm,'').replace(/^[ \t]+/gm,''));
if(Buffer.byteLength(world)>sourceLimit) throw Error('VISE world module size limit exceeded: '+Buffer.byteLength(world));
for(const dir of [path.join(base,'scripts/lib'),path.join(__dirname,'lib')]) fs.writeFileSync(path.join(dir,'inperpetuity_world.luau'),world);
// Copy only the runtime assets.
fs.cpSync(path.join(__dirname,"art/InPerpetuityWalls"),path.join(base,"scripts/InPerpetuityWalls"),{recursive:true});
fs.cpSync(path.join(__dirname,"art/InPerpetuityAudio"),path.join(base,"scripts/InPerpetuityAudio"),{recursive:true});
const packaged=compact(s.replace(/^[ \t]*--(?! Perpetuity)[^\n]*\n/gm,'').replace(/^[ \t]+/gm,'')
  .replace(/, +-- [\w-]+ +-- vise-validate: model-hash/g,', -- vise-validate: model-hash')
  .replace(/, -- vise-validate: model-hash\r?\n(?="0x[0-9A-F]{16}")/g,',')
  .replace(/}, -- \/place\/[^\n]*/g,'},')
  .replace(/(\["0x[0-9A-F]+"\]="\w+",) -- \w+$/gm,'$1'));
if(Buffer.byteLength(packaged)>sourceLimit) throw Error('VISE script size limit exceeded: '+Buffer.byteLength(packaged));
fs.writeFileSync(path.join(base,'scripts/InPerpetuity.luau'),packaged);
let tests=fs.readFileSync(path.join(__dirname,'tests/campaign.luau'),'utf8')
.replace('require("../src/sim")','Systems').replace('require("../src/catalog")','World').replace('require("../src/config")','Settings');
let full='local Systems,World,Settings,Start,Interface,Mail=table.unpack(require("../scripts/InPerpetuity"))\n'+tests;
console.log('Luau bytes / main, people, content, crew, world:',...[packaged,library,content,personnel,world].map(x=>Buffer.byteLength(x)));
const bridge=path.join(__dirname,'tests/bridge.luau');
if(!process.argv.includes('--release') && fs.existsSync(bridge)){
  let smoke=fs.readFileSync(bridge,'utf8');
  const dir=path.join(__dirname,'../build/Files/VISE/scripts/lib');
  const lib=name=>fs.readFileSync(path.join(dir,name+'.luau'),'utf8').replace(/^\uFEFF/,'');
  const libs='local function getLibs(vise)\nlocal nav=(function()\n'+lib("world_nav")+'\nend)()\nlocal npc=(function()\n'+lib("npc_director").replace('require("world_nav")','nav')+'\nend)()\n'+
    'local input=(function()\n'+lib("ui_kit_input")+'\nend)()\nlocal gameKit=(function()\n'+lib("ui_kit_game").replace('require("ui_kit_input")','input').replace('require("ui_kit_draw").native_call','vise.native.call')+'\nend)()\nreturn nav,npc,input,gameKit end\n';
  fs.writeFileSync(path.join(__dirname,'tests/native-mock.luau'),full.split('\n')[0]+'\n'+libs+smoke);
  const testcode = fs.readFileSync(path.join(__dirname,'tests/native-mock.luau'),'utf8').replace('../scripts/InPerpetuity','../release/Perpetuity/scripts/InPerpetuity');
  fs.writeFileSync(path.join(__dirname,'tests/native-mock.luau'),testcode);
  const field=fs.readFileSync(path.join(__dirname,'tests/field.luau'),'utf8');
  const prefix=testcode.slice(0,testcode.indexOf('-- Primary menu acceptance'));
  fs.writeFileSync(path.join(__dirname,"tests/startup-mock.luau"),prefix.slice(0,prefix.indexOf("advance(4)\nlocal function civilians")).replace("cfg.startupSeconds=0","cfg.startupSeconds=Settings.startupSeconds")+fs.readFileSync(path.join(__dirname,"tests/startup.luau"),"utf8"));
  for(const scenario of ['station','variety57','map55','opcrew55','visits54','navigation51','hunt5','question5','lens4','recruit4','hits4','loyalty4','crewvisit','nemeses','people3','integration3','dogs','loyalty','raid','farmfix','staffing','garage','warehouse','defense','turfs','objectives','questionpad','writes','escorts','reactions','names','nemesis','city','leonida','bodyguard','finale','reconcile','restart','proximity','fight','returnlook','boathouse']) {
    const input=path.join(__dirname,'tests',scenario+'.luau');
    if(fs.existsSync(input)) fs.writeFileSync(path.join(__dirname,'tests',scenario+'-mock.luau'),((scenario==='hunt5'||scenario==='navigation51')?prefix.replace('cfg.hunts=false','cfg.hunts=Settings.hunts'):prefix)+fs.readFileSync(input,'utf8'));
  }
  const huntTest=fs.readFileSync(path.join(__dirname,'tests/hunt5.luau'),'utf8');
  fs.writeFileSync(path.join(__dirname,'tests/recovery52-mock.luau'),'local recovery=true\n'+prefix.replace('cfg.hunts=false','cfg.hunts=Settings.hunts')+huntTest);
  fs.writeFileSync(path.join(__dirname,'tests/lethal5-mock.luau'),'local lethal=true\n'+prefix.replace('cfg.hunts=false','cfg.hunts=Settings.hunts')+huntTest);
  fs.writeFileSync(path.join(__dirname,'tests/yard-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/yard.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/instant-mock.luau'),'for _,mode in ipairs({"approach","accept","timeout"}) do\n'+prefix+fs.readFileSync(path.join(__dirname,'tests/instant.luau'),'utf8')+'\nend\n');
  fs.writeFileSync(path.join(__dirname,'tests/slots-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/slots.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/controller-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'controller-tests.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/cross-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/cross.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/markers-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/markers.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/pad023-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/pad023.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/shacks-mock.luau'),'for _,mode in ipairs({"auto","footpath","civilian","terrain","edge"}) do\nfor i=1,39 do\n'+prefix+fs.readFileSync(path.join(__dirname,'tests/shacks.luau'),'utf8')+'\nend\nprint("PASS all 38 contract sites, terrain and contact checks / "..mode)\nend\n');
  fs.writeFileSync(path.join(__dirname,'tests/returns-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/returns.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/find-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/find.luau'),'utf8'));
  const placements=JSON.parse(fs.readFileSync(path.join(__dirname,'read-only/anchors.json'),'utf8'));
  const coords=placements.map(a=>'{'+[a.site,a.x,a.y,a.z,'"0x'+a.model+'"'].join(',')+'}');
  fs.writeFileSync(path.join(__dirname,'tests/outside-mock.luau'),prefix+'\nlocal coords={'+coords.join(',\n')+'}\n'+fs.readFileSync(path.join(__dirname,'tests/outside.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/report-mock.luau'),prefix+fs.readFileSync(path.join(__dirname,'tests/report.luau'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'tests/public-mock.luau'), 'for _,letGo in ipairs({true,false}) do\n'+testcode.slice(0,testcode.indexOf('-- Primary menu acceptance'))+field+'\nend\n');
}
fs.mkdirSync(path.join(base,'tests'),{recursive:true});
fs.writeFileSync(path.join(base,'tests/Run.luau'),full);
