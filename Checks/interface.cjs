// Node 20+ and jsdom 26. Unit tests, no real WebView, network requests or media playback.
const test = require('node:test'), assert = require('node:assert/strict')
const {JSDOM} = require('jsdom')
const path = require('node:path'), fs = require('node:fs')
const read = name => fs.readFileSync(path.join(__dirname,'../Reelway.swiftpm/Resources',name),'utf8')
function surface(t,device=false){
  const dom = new JSDOM(read("Reelway.html"), {runScripts:'outside-only'})
  const w = dom.window, d=w.document, out=[],external=[]
  t.after(()=>w.close())
  w.HTMLDialogElement.prototype.showModal=function(){this.open=true}
  w.HTMLDialogElement.prototype.close=function(){this.open=false}
  if(device)w.webkit={messageHandlers:{reelway:{postMessage:m=>out.push({...m})}}}
  w.open=url=>external.push(url)
  w.eval(read('Reelway.js'))
  const q=s=>d.querySelector(s)
  const press=selector=>{assert(q(selector),selector);q(selector).click()}
  const act=a=>press('[data-act="'+a+'"]')
  const set=(sel,v)=>{q(sel).value=v;q(sel).dispatchEvent(new w.Event('input',{bubbles:true}))}
  const submit=()=>q('form').dispatchEvent(new w.Event('submit',{bubbles:true,cancelable:true}))
  return {w,q,d,press,act,set,submit,out,external,html:()=>q('#screen').textContent}
}
function film(id,seconds,position,rest={}) {
 return {id,title:'电影'+id,ext:'mp4',bytes:3900000000,trip:true,duration:seconds,position,checked:12000,issue:'',last:100,...rest}
}
const base={jobs:[],notes:[],warning:'',checking:false,free:23456789123}
test('native handshake, idle state, sample, add and importer',t=>{
 const {w,q,out,act,press}=surface(t,true)
 assert.deepEqual(out,[{action:'ready'}])
 w.receive('state',{...base,items:[]})
 assert.match(q('#space').textContent,/23.46 GB/)
 act('play');assert.equal(out.at(-1).action,'sample')
 act('add');assert(q('dialog').open)
 press('dialog [data-act="import"]');assert.equal(out.at(-1).action,'import')
})
test('looks up the current movie and excludes failed or completed items from remaining time', t=>{
 const {w,q,press,html,out}=surface(t,true)
 w.receive('state',{...base,items:[film('A',7200,1800),film('B',5000,5000),film('C',99000,0,{issue:'无效'}),film('D',400,0,{trip:false})]})
 assert.equal(q('.hero h2').textContent,'电影A')
 assert.equal(q('.hero .track i').style.width,'25%')
 press('.hero [data-act=play]');assert.deepEqual(out.at(-1),{action:'play',id:'A'})
 press('[data-act=nav][data-id=trip]')
 assert.match(html(),/1 小时 30 分钟/);assert.match(html(),/1 部异常/)
 assert.equal(q('#hours').value,'3');assert.equal(q('.tripline p').textContent,'还差 1 小时 30 分钟')
 press('[data-act=check]');assert.deepEqual(out.at(-1),{action:'check',trip:true})
 press('.card [data-act=trip]');assert.deepEqual(out.at(-1),{action:'trip',id:'A'})
})
test('progress, safe text display, search, rename, explicit removal',t=>{
 const {w,q,d,press,act,set,submit,out}=surface(t,true)
 const text='<b onmouseover=bad()> & "暮色"'
 w.receive('state',{...base,items:[film('one',11,3,{title:text}),film('two',6,0)]})
 assert.equal(q('h3').textContent,text);assert.equal(d.querySelectorAll('b').length,0)
 set('#query','暮色');assert.equal(d.querySelectorAll('.card').length,1)
 act('menu');act('rename');assert.equal(q('#f_title').value,text)
 set('#f_title','剪辑版本');submit()
 assert.deepEqual(out.at(-1),{action:'rename',id:'one',title:'剪辑版本'})
 act('menu');act('remove');assert(out.at(-1).action!=='remove')
 press('#destructive');assert.deepEqual(out.at(-1),{action:'remove',id:'one'})
 w.receive('jobs',[{title:'下载视频',id:'j',cancel:true,detail:'进度',progress:.55,state:'busy'}])
 w.receive('tab','jobs');assert.match(q('#screen').textContent,/55%/)
 act('cancel');assert.deepEqual(out.at(-1),{action:'cancel',id:'j'})
})
test('HTTPS downloads reject credentials, unsupported formats and plain HTTP',t=>{
 const {act,out,set,submit,q}=surface(t,true)
 act('download')
 for(const url of ['http://example.org/a.mp4','https://u:p@example.org/movie','https://example.org/t.mpd?q=1','https://example.org/b.zip','file:///etc/test.mp4']){
    set('#f_url',url);submit();assert(q('dialog').open);assert.equal(out.length,1)
 }
 set('#f_url','https://example.org/秋天.mp4?k=42');submit()
 assert.equal(out.at(-1).action,'download');assert.equal(out.at(-1).url,'https://example.org/秋天.mp4?k=42')
})
test('search encodes special characters and keeps the target site',t=>{
 const {act,external,set,submit}=surface(t)
 act('browser');set('#f_q','原片 ① & ②');submit()
 const u=new URL(external[0]);assert.equal(u.hostname,'www.bing.com');assert.match(u.searchParams.get('q'),/① & ②/)
})
test('platform-only movie cannot contribute to offline runtime',t=>{
 const {act,press,html,set,submit}=surface(t)
 act('add');act('note');set('#f_title','尚未试播');set('#f_platform','视频平台');set('#f_expiry','2001-02-03');submit()
 assert.match(html(),/已过期/);press('[data-id=trip]');assert.match(html(),/0 秒/)
 press('[data-id=notes]');act('forget');press('#destructive');assert.match(html(),/没有平台记录/)
})
test('empty video rejected before player and no dummy movie added',async t=>{
 const {w,q,html}=surface(t)
 const picker=q('#files')
 Object.defineProperty(picker,'files',{value:[new w.File([], 'zero.mov')]})
 picker.dispatchEvent(new w.Event('change'))
 await Promise.resolve();assert.match(q('#toast').textContent,/非空/);assert.match(html(),/还没有导入/)
})
test('failed media is visible and is not offered as the hero',t=>{
 const {w,q,press}=surface(t,true)
 w.receive('state',{...base,items:[film('error',600,3,{issue:'源文件缺失'})]})
 assert.equal(q('.hero h2').textContent,'暮色列车')
 press('.card [data-act=play]');assert.match(q('#toast').textContent,/缺失/)
})

test('bundled movie can be added, bookmarked, resumed, reset and removed in the preview',t=>{
 const {w,q,act,press,html}=surface(t)
 const v=q('video')
 v.play=async()=>{};v.load=()=>{};v.pause=()=>{}
 Object.defineProperty(v,'readyState',{value:4})
 w.URL.revokeObjectURL=()=>{}
 act('keepSample')
 assert.match(html(),/24 秒/);press('.card [data-act=trip]');press('[data-id=trip]')
 assert.match(html(),/1 部可用/)
 press('.card [data-act=play]');v.currentTime=8;v.ontimeupdate()
 q('#watch').close();q('#watch').onclose()
 assert.match(html(),/16 秒/)
 press('[data-id=library]');assert.match(html(),/继续观看/)
 v.currentTime=0;act('play');v.onloadedmetadata();assert.equal(v.currentTime,8)
 q('#watch').close();q('#watch').onclose()
 act('menu');act('reset');assert.doesNotMatch(html(),/继续观看/)
 act('menu');act('remove');press('#destructive');assert.match(html(),/还没有导入影片/)
})
test('native sample is imported via the bridge, never passed as media bytes',t=>{
 const {act,out}=surface(t,true)
 act('keepSample')
 assert.deepEqual(out.at(-1),{action:'keepSample'})
})

const nearby = {canHost:false,phase:'idle',message:'',name:'',code:'',count:0,devices:[],movies:[]}
test('home sharing is opt-in and absent in the browser and unconfigured native builds',t=>{
 for(const native of [false,true]){
  const {q,w}=surface(t,native)
  assert.equal(q('[data-id=nearby]'),null)
  if(!native){w.receive('nearby',nearby);assert.equal(q('[data-id=nearby]'),null)}
 }
})
test('Mac can share playable films, see the current code, and stop sharing',t=>{
 const {act,press,w,q,out,html}=surface(t,true)
 w.receive('state',{...base,items:[film('bad',123,0,{issue:'缺失'})]})
 w.receive('nearby',{...nearby,canHost:true})
 press('[data-id=nearby]');assert(q('[data-act=share]').disabled)
 w.receive('state',{...base,items:[film('A',360,0)]})
 act('share');assert.deepEqual(out.at(-1),{action:'share'})
 w.receive('nearby',{...nearby,phase:'sharing',code:'ABCD4567WXYZ2345',name:'映途 Mac · 1234',count:1})
 assert.match(html(),/ABCD 4567 WXYZ 2345/)
 act('disconnect');assert.deepEqual(out.at(-1),{action:'disconnect'})
 w.receive('nearby',nearby);assert.doesNotMatch(html(),/ABCD/)
})
test('pairing validates and normalizes the code, treats Bonjour names as text',t=>{
 const {act,press,w,q,d,out,set,submit}=surface(t,true)
 w.receive('nearby',nearby)
 press('[data-id=nearby]')
 assert.equal(q('[data-act=share]'),null)
 act('browse');assert.deepEqual(out.at(-1),{action:'browse'})
 w.receive('nearby',{...nearby,phase:'searching',devices:[{id:'p1',name:'<img src=x>'}]})
 act('pair');assert.equal(d.querySelectorAll('img').length,0)
 set('#f_code','bad');submit();assert(q('dialog').open)
 set('#f_code','abcd-4567 wxyz 2345');submit()
 assert.deepEqual(out.at(-1),{action:'pair',id:'p1',code:'ABCD4567WXYZ2345'})
})
test('home selection skips existing and busy movies, persists across filtering and sends IDs only',t=>{
 const {act,press,w,q,out,set,html}=surface(t,true)
 const movie=id=>film(id,600,0,{digest:'digest'+id})
 const items=[movie('a')],movies=['a','b','c','d'].map(movie)
 const jobs=[{id:'t',remoteID:'b',state:'busy',cancel:true}]
 w.receive('state',{...base,items,jobs})
 w.receive('nearby',{...nearby,phase:'connected',name:'Mac',movies})
 press('[data-id=nearby]')
 assert.match(html(),/已存本机/);assert.match(html(),/传输中/)
 assert(q('[data-id=a]').disabled);assert(q('[data-id=b]').disabled)
 press('[data-id=c]');set('#query','电影d');act('selectAll')
 assert.match(html(),/已选 2 部 · 7.80 GB/)
 w.receive('state',{...base,items,jobs,free:7800000000})
 assert(q('[data-act=pull]').disabled)
 w.receive('state',{...base,items,jobs})
 act('pull')
 assert.deepEqual(JSON.parse(JSON.stringify(out.at(-1))),{action:'pull',ids:['c','d']})
 act('disconnect');assert(q('dialog').open)
 act('stopConfirmed');assert.deepEqual(out.at(-1),{action:'disconnect'})
})

test('native search opens isolated browser without sending pasted URLs to search',t=>{
 const {act,set,submit,q,out,external}=surface(t,true)
 act('browser')
 set('#f_q','https://user:pass@example.org/watch');submit();assert(q('dialog').open)
 set('#f_q','https://example.org/play/5?token=a&b=1');submit()
 assert.deepEqual(out.at(-1),{action:'web',url:'https://example.org/play/5?token=a&b=1'})
 act('browser');set('#f_q','山与海');submit()
 const event=out.at(-1)
 assert.equal(event.action,'web');assert.match(new URL(event.url).searchParams.get('q'),/山与海/)
 assert.deepEqual(external,[])
})
test('link dialog routes playback pages to the browser, M3U8 and explicit HLS to the downloader',t=>{
 const {act,set,submit,out}=surface(t,true)
 for(const url of ['https://example.org/vod/play/123/1/2','https://example.org/item.html']){
  act('download');set('#f_url',url);submit();assert.deepEqual(out.at(-1),{action:'web',url})
 }
 act('download');set('#f_url','https://example.org/v/movie.m3u8?k=1');submit()
 assert.equal(out.at(-1).action,'download')
 act('download');set('#f_url','https://example.org/resource');set('#format','hls');submit()
 assert.equal(out.at(-1).format,'hls')
})
test('HLS packages can be watched and bookmarked but are excluded from export and sharing',t=>{
 const {w,act,q,press}=surface(t,true)
 w.receive('state',{...base,items:[film('h',60,3,{ext:'hls'})]})
 w.receive('nearby',{...nearby,canHost:true})
 act('menu');assert.equal(q('[data-act=export]'),null)
 assert(q('dialog [data-act=trip]'));assert(q('dialog [data-act=play]'))
 act('close');press('[data-id=nearby]');assert(q('[data-act=share]').disabled)
})
