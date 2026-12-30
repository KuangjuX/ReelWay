'use strict'
const $=s=>document.querySelector(s)
const native=window.webkit?.messageHandlers?.reelway
const send=(action,data={})=>native.postMessage({action,...data})
const art='Alpine.jpg'
const sample='Crossing.mp4'
const shapes={
 nearby:'<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M12 17v3m-5 0h10M8 10a6 6 0 0 1 8 0m-6 2a3 3 0 0 1 4 0m-2 2h.01"/>',
 circle:'<circle cx="12" cy="12" r="9.2"/>',
 library:'<rect x="3" y="3" width="7.2" height="7.2" rx="1.8"/><rect x="13.8" y="3" width="7.2" height="7.2" rx="1.8"/><rect x="3" y="13.8" width="7.2" height="7.2" rx="1.8"/><rect x="13.8" y="13.8" width="7.2" height="7.2" rx="1.8"/>',
 trip:'<path d="M20.9 3.1c1 1 .3 2.8-.8 3.9l-4.3 4.3 1.4 8.1-2 2-3.5-6.6-4.2 3.7.2 2.9L6.5 22l-1.9-3-3-1.9.9-1.3 2.9.3 3.7-4.3-6.6-3.4 2-2 8.1 1.4 4.3-4.3c1.1-1.1 3-1.4 4-.4Z"/>',
 jobs:'<path d="M3 15v3a2.8 2.8 0 0 0 2.8 2.8h12.4A2.8 2.8 0 0 0 21 18v-3M12 3v12m-5-5 5 5 5-5"/>',
 notes:'<rect x="3" y="3.5" width="18" height="17" rx="3"/><path d="M7.5 8h9m-9 4h9m-9 4h5"/>',
 plus:'<path d="M12 4v16M4 12h16"/>',
 minus:'<path d="M4 12h16"/>',
 search:'<circle cx="10.6" cy="10.6" r="7.3"/><path d="m16.1 16.1 5.2 5.2"/>',
 play:'<path d="M6 4.3q0-2 1.7-1L21 11q1.7 1 0 2L7.7 20.7Q6 21.7 6 19.7Z" fill="currentColor" stroke="none"/>',
 playCircle:'<circle cx="12" cy="12" r="9.5"/><path d="m10 8 6 4-6 4Z" fill="currentColor" stroke="none"/>',
 ok:'<circle cx="12" cy="12" r="9.2"/><path d="m7.6 12.1 2.9 3 6-6.1"/>',
 alert:'<circle cx="12" cy="12" r="9.2"/><path d="M12 7v6m0 4v.1"/>',
 open:'<path d="M13 4h7v7M20 4 9 15m10-1v4a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2h4"/>',
 browser:'<circle cx="12" cy="12" r="9.4"/><path d="m16.6 7.3-2.9 6.4-6.4 2.9 2.9-6.4Z"/>',
 folder:'<path d="M2.5 8.4V6a2 2 0 0 1 2-2h5l2.8 3h7a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4.5a2 2 0 0 1-2-2Z"/><path d="M3 10h18"/>',
 chain:'<path d="m9.4 14.6 5.2-5.2m-4.1-2.3L13 4.6a4.5 4.5 0 1 1 6.4 6.4l-2.5 2.5m-3.4 3.4L11 19.4A4.5 4.5 0 1 1 4.6 13l2.5-2.5"/>',
 disk:'<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M4 13h16m-5 3.5h2"/>',
 more:'<path d="M5 12h.1m6.9 0h.1m6.9 0h.1" stroke-width="3.4"/>',
 help:'<circle cx="12" cy="12" r="9.2"/><path d="M12 11v5m0-9v.2"/>',
 right:'<path d="m9 5 7 7-7 7"/>',
 x:'<path d="m5 5 14 14M5 19 19 5"/>',
 film:'<rect x="2.8" y="3.5" width="18.4" height="17" rx="2.5"/><path d="M7 4v16M17 4v16M3 9h4m10 0h4M3 15h4m10 0h4"/>',
 book:'<path d="M5.6 20V5.1a2 2 0 0 1 2-2h8.8a2 2 0 0 1 2 2V20l-6.4-3.7Z"/>',
 trash:'<path d="M3 6h18M9 6V3h6v3M6 7l1 14h10l1-14m-8 4v6m4-6v6"/>',
 edit:'<path d="m4 16 12-12a2.7 2.7 0 0 1 4 4L8 20l-5 1Z M14 6l4 4"/>',
 export:'<path d="M5 10H3v11h18V10h-2M12 15V2m-5 5 5-5 5 5"/>',
 refresh:'<path d="M4 5v5h5M4.2 10a8 8 0 1 1 1 6"/>'
}
function icon(name,size=20,fill='none'){
 return `<svg class="sym" width="${size}" height="${size}" viewBox="0 0 24 24" fill="${fill}" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${shapes[name]||''}</svg>`
}
const tabs={library:'我的片库',trip:'旅途片单',jobs:'下载与导入',notes:'平台记录'}
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
const format=n=>String(n).padStart(2,'0')
function clock(seconds){
 const n=Math.floor(seconds||0),h=Math.floor(n/3600)
 return (h?h+':':'')+format(Math.floor(n/60)%60)+':'+format(n%60)
}
function span(s){
 s=Math.round(Math.max(0,s))
 return (s>=3600?Math.floor(s/3600)+' 小时 ':'')+(s>=60&&Math.floor(s/60)%60?Math.floor(s/60)%60+' 分钟':s>=3600?'':s+' 秒')
}
function size(n){return n>=1e9?(n/1e9).toFixed(2)+' GB':n>=1e6?(n/1e6).toFixed(1)+' MB':n?Math.ceil(n/1000)+' KB':'0 MB'}
function linkOK(s){try{let u=new URL(s);return u.protocol==='https:'&&u.host&&!u.username&&!u.password&&s.length<=8192}catch{return false}}
function openURL(url){if(linkOK(url)){if(native)send('open',{url});else window.open(url,'_blank','noopener,noreferrer')}}
const progress=v=>`<div class="track"><i style="width:${Math.min(100,Math.max(0,100*v))}%"></i></div>`
const posts=new Map(), sources=new Map()
let state={items:[],jobs:[],notes:[],checking:false,free:-1,warning:''}
let tab='library',query='',journey=3,toastTimer
let nowPlaying=null,nearby=null
const selected=new Set()
const matches=s=>s.toLocaleLowerCase().includes(query)
const findFilm=id=>state.items.find(f=>f.id===id)
const dialog=$('#modal')
const running=()=>state.jobs.filter(j=>j.state==='busy').length
const when=v=>v?new Date(v*1000).toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit'}):''
function toast(s){
 const box=$('#toast')
 if(dialog.open){const alert=$('#modal .warning');if(alert){alert.textContent=s;return}}
 box.textContent=s;box.hidden=false;clearTimeout(toastTimer);toastTimer=setTimeout(()=>box.hidden=true,4200)
}
function navigate(t){
 if(!tabs[t])return
 tab=t;query='';$('#query').value='';$('#filter').classList.remove('shown');$('main').scrollTop=0
 render()
}
function receive(kind,value){
 if(kind==='nearby'&&native){
  nearby=value;tabs.nearby='家庭片库'
  if(nearby.phase!=='connected'){
   selected.clear()
   if(tab==='nearby'){query='';$('#query').value='';$('#filter').classList.remove('shown')}
  }
  render()
 }
 if(kind==='state'){state=value;render()}
 if(kind==='toast')toast(value)
 if(kind==='poster'){
   const url='data:image/jpeg;base64,'+value.jpeg;posts.set(value.id,url)
   for(let im of document.querySelectorAll('[data-cover]'))if(im.dataset.cover===value.id)im.src=url
 }
 if(kind==='tab')navigate(value)
 if(kind==='jobs'){state.jobs=value;nav();if(tab==='jobs'||tab==='nearby')render()}
}
window.receive=receive
const choiceData={
 family:['nearby','','家庭片库','查找 Mac 或管理共享'],
 browser:['browser','green','浏览器搜片',native?'搜索片名或粘贴网页':'搜索片名或查找片源'],
 import:['folder','orange','从文件导入',native?'本机、云盘或移动硬盘':'选择 MP4 或 MOV 文件'],
 download:['chain','purple','链接下载',native?'视频直链或 HLS 点播':'在浏览器中打开直链'],
 note:['notes','','记录平台缓存','记下片名、平台和有效期']
}
function choice(key){
 const [name,col,title,explain]=choiceData[key]
 return `<button class="choice" data-act="${key}"><span class="badge ${col}">${icon(name,25)}</span><span><strong>${title}</strong><small>${explain}</small></span>${icon('right',16)}</button>`
}
function nav(){
 const counts={library:state.items.length,trip:state.items.filter(f=>f.trip).length,jobs:running(),notes:state.notes.length}
 $('#nav').innerHTML=Object.keys(tabs).map(k=>`<button data-act="nav" data-id="${k}" ${tab===k?'aria-current="page"':''}>${icon(k,21)}${tabs[k]}${counts[k]?'<em>'+counts[k]+'</em>':''}</button>`).join('')
 const sharing=nearby?.phase==='sharing'
 const familyTab=$('#nav [data-id=nearby]')
 if(familyTab&&sharing){
  familyTab.classList.add('sharing')
  familyTab.setAttribute('aria-label','家庭片库，正在共享')
 }
 const used=state.items.reduce((s,f)=>s+f.bytes,0)
 $('#space').innerHTML=native?`<strong>${icon('disk',18)}影片占用 ${size(used)}</strong><p>${state.free>=0?'设备可用 '+size(state.free):'已导入 '+state.items.length+' 部'}</p>`:`<strong>${icon('browser',18)}浏览器体验版</strong><p>本次导入和进度仅在当前页面保留。</p>`
}
function hero(){
 const usable=state.items.filter(f=>!f.issue)
 const active=usable.filter(f=>f.position>0&&f.position<f.duration-.5).sort((a,b)=>b.last-a.last)[0]
 const f=active||usable[0],id=f?.id||'sample',seen=active?active.position:0
 const meta=f?[(active?'剩余 '+span(f.duration-seen):span(f.duration)),f.ext.toUpperCase(),size(f.bytes),f.audio===false?'无音轨':''].filter(Boolean).join('　·　'):'动画短片　·　24 秒　·　无声'
 return `<section class="hero"><img src="${posts.get(id)||art}" data-cover="${id}" alt="">
 <div class="headline"><div class="eyebrow">${active?'继续观看':f?'最近添加':'内置样片'}</div><h2>${esc(f?.title||'暮色列车')}</h2><p>${meta}</p>
 ${active?progress(seen/f.duration):''}
 <div class="actions"><button class="btn light" data-act="play" data-id="${id}">${icon('play',18)}${active?'继续播放':f?'立即播放':'播放样片'}</button>
 ${f?`<button class="iconbtn" aria-label="${f.trip?'移出':'加入'}旅途片单" data-act="trip" data-id="${id}">${icon(f.trip?'ok':'plus',22)}</button>`:`<button class="btn outline" data-act="keepSample">${icon('plus',18)}加入片库</button>`}</div>
 </div></section>`
}
function card(f){
 const ready=f.issue?'异常':native?'本机':'临时'
 const sub=[f.ext.toUpperCase(),size(f.bytes),f.audio===false?'无音轨':'', f.position>0?(f.position>=f.duration-.5?'已看完':'看到 '+clock(f.position)):''].filter(Boolean)
 if(tab==='trip'&&f.checked)sub.push(when(f.checked)+' 检查')
 return `<article class="card"><button data-act="play" data-id="${f.id}" class="still" aria-label="播放 ${esc(f.title)}">
 <img data-cover="${f.id}" src="${posts.get(f.id)||art}" alt=""><span class="play">${icon('playCircle',45)}</span>
 <span class="status ${f.issue?'bad':''}">${icon(f.issue?'alert':'ok',13)}${ready}</span><span class="dur">${clock(f.duration)}</span>${f.position?progress(f.position/f.duration):''}</button>
 <div class="cardtext"><div><h3 title="${esc(f.title)}">${esc(f.title)}</h3><p class="${f.issue?'bad':''}">${esc(f.issue||sub.join(' · '))}</p></div>
 <button class="iconbtn ${f.trip?'picked':''}" data-act="trip" data-id="${f.id}" aria-label="${f.trip?'移出':'加入'}旅途片单" title="${f.trip?'移出':'加入'}旅途片单">${icon('book',19,f.trip?'currentColor':'none')}</button>
 <button class="iconbtn" data-act="menu" data-id="${f.id}" aria-label="影片选项">${icon('more')}</button></div></article>`
}
function blank(sym,title,info,act='',label=''){
 return `<section class="blank ${tab==='library'?'':'center'}"><span>${icon(sym,24)}</span><div><h3>${title}</h3><p>${info}</p></div>${act?`<button data-act="${act}" class="btn">${label}</button>`:''}</section>`
}
const noResults=()=>blank('search','没有找到匹配的内容','换个关键词试试。','clearSearch','清空搜索')
function library(){
 const items=state.items.filter(f=>matches(f.title))
 return (!query?hero()+`<div class="ruler"><h2>获取影片</h2></div><div class="choices">${['import','browser','download'].map(choice).join('')}</div>`:'')+
 `<div class="ruler"><h2>${query?'搜索结果':native?'本机影片':'本次导入'}<small>${items.length} 部</small></h2>${items.length?`<button data-act="check" class="link" ${state.checking?'disabled':''}>${icon('ok',17)}${state.checking?'检查中…':'离线检查'}</button>`:!native?'<button data-act="help" class="secondary">体验版说明</button>':''}</div>`+
 (items.length?`<div class="grid">${items.map(card).join('')}</div>`:query?noResults():blank('film','还没有导入影片',native?'从「文件」选择电影，存到本机后即可离线观看。':'试试本地视频。体验版关闭后，需重新选择文件。','import','选择文件'))
}
function trip(){
 const all=state.items.filter(f=>f.trip),selection=all.filter(f=>matches(f.title))
 const usable=all.filter(f=>!f.issue)
 const t=usable.reduce((n,f)=>n+Math.max(0,f.duration-f.position),0)
 const diff=t-journey*3600
 const total=usable.reduce((a,f)=>a+f.bytes,0)
 const message=all.length?`${usable.length} 部可用 · ${size(total)}${all.length>usable.length?' · '+(all.length-usable.length)+' 部异常':''}`:'在片库点书签，把想看的电影放进来。'
 return `<div class="tripbox"><div class="eyebrow">${native?'本机剩余片长':'本页剩余片长'}</div><h2>${span(t)}</h2><p>${message}</p>
 <div class="tripline"><label for="hours">行程</label><select id="hours">${[.5,1,1.5,2,2.5,3,4,5,6,8,10,12,14,16].map(n=>`<option value="${n}" ${journey===n?'selected':''}>${n} 小时</option>`).join('')}</select>${t?`<p>${diff<0?'还差 '+span(-diff):'片长充足'}</p>`:''}</div>
 <button class="btn primary" data-act="${all.length?'check':'goLibrary'}" ${state.checking?'disabled':''}>${icon(all.length?'ok':'library',18)}${state.checking?'检查中…':all.length?'出发前检查':'去片库选片'}</button></div>
 <div class="ruler"><h2>旅途影片 <small>${selection.length} 部</small></h2></div>
 <p class="intro">${native?'检查文件大小、可解码轨道和一帧画面。':'体验版只检查本页能否读取画面。'}平台记录不计入片长。出发前请开飞行模式试播，确认声音和字幕。</p>`+
 (selection.length?`<div class="grid">${selection.map(card).join('')}</div>`:query?noResults():blank('book','片单是空的','加入片单不会再复制一份电影。'))
}
function jobList(){
 const jobs=state.jobs.filter(j=>matches(j.title))
 return `<div class="ruler" style="margin-top:0"><h2>进行中 <small>${running()} 项</small></h2>${state.jobs.some(j=>j.state!=='busy')?'<button data-act="clear" class="link">清除已结束记录</button>':''}</div>
 <p class="intro">${native?'直链下载使用 Wi-Fi 或有线网络。复制和检查期间请保持应用在前台。':'浏览器体验版只记录本页导入。请通过浏览器下载后再选择文件。'}</p>`+
 (jobs.length?jobs.map(j=>`<div class="job"><span class="badge ${j.state==='done'?'green':'orange'}">${icon(j.state==='done'?'ok':j.state==='busy'?'jobs':'alert',22)}</span>
 <div><h3>${esc(j.title)}</h3><p class="${j.state==='failed'?'bad':''}">${esc(j.detail)}${j.state==='busy'&&j.progress>=0?' · '+Math.floor(j.progress*100)+'%':''}</p>${j.state==='busy'&&j.progress>=0?progress(j.progress):''}</div>
 ${j.cancel?`<button class="btn" data-id="${j.id}" data-act="cancel">取消</button>`:findFilm(j.id)?`<button class="btn" data-id="${j.id}" data-act="play">播放</button>`:''}</div>`).join(''):query?noResults():blank('jobs','暂无传输任务','导入和下载的进度会显示在这里。','add','添加影片'))
}
function reminders(){
 const showing=state.notes.filter(n=>matches(n.title+' '+n.platform))
 const now=new Date(),date=now.getFullYear()+'-'+format(now.getMonth()+1)+'-'+format(now.getDate())
 return `<p class="intro">记录只能在原视频 App 里看的离线缓存。这里不保存视频，也无法代替原 App 检查授权。出发前请回到原 App 试播。${native?'':'体验版记录仅保留到页面关闭。'}</p><button class="btn" data-act="note">${icon('plus',18)}新增平台记录</button>
 <div class="ruler"><h2>待确认 <small>${showing.length} 部</small></h2></div>`+
 (showing.length?showing.map(n=>`<article class="note"><span class="badge">${icon('notes')}</span><div><h3>${esc(n.title)}</h3><p>${esc(n.platform)}<span class="${n.expiry&&date>=n.expiry?'bad':''}">${n.expiry?' · '+esc(n.expiry)+(date>n.expiry?' 已过期':date===n.expiry?' 今天到期':' 到期'):' · 有效期待确认'}</span></p></div>
 ${n.link?`<button class="btn" data-act="visit" data-id="${n.id}">打开链接 ${icon('open',16)}</button>`:''}
 <button class="iconbtn" data-act="forget" data-id="${n.id}" aria-label="移除记录">${icon('trash',18)}</button></article>`).join(''):query?noResults():blank('notes','没有平台记录','可导出的 MP4、MOV 文件可以直接导入片库。'))
}
function localMovies(){
 const saved=new Set(state.items.filter(f=>!f.issue).map(f=>f.digest))
 const busy=new Set(state.jobs.filter(j=>j.state==='busy').map(j=>j.remoteID))
 const movies=nearby.movies.map(f=>({...f,status:saved.has(f.digest)?'已存本机':busy.has(f.id)?'传输中':''}))
 for(const f of movies)if(f.status)selected.delete(f.id)
 const chosen=movies.filter(f=>selected.has(f.id))
 const total=chosen.reduce((sum,f)=>sum+f.bytes,0)
 const shortage=chosen.length && state.free>=0 && total+64*1024*1024>state.free
 const visible=movies.filter(f=>matches(f.title))
 return `<div class="ruler"><h2>可选影片 <small>${visible.length} 部</small></h2>
 <button class="link" data-act="selectAll">${visible.every(f=>f.status||selected.has(f.id))?'取消全选':'全选当前'}</button></div>
 <div class="selection"><div><strong>已选 ${chosen.length} 部 · ${size(total)}</strong>
 <p class="${shortage?'bad':''}">${shortage?'空间不足，请减少选择':state.free>=0?'本机可用 '+size(state.free):'下载后可离线观看'}</p></div>
 <button class="btn primary" data-act="pull" ${!chosen.length||shortage?'disabled':''}>${icon('jobs',17)}下载到本机</button></div>`+
 (visible.length?visible.map(f=>`<button class="remoteFilm" data-act="pick" data-id="${esc(f.id)}"
 aria-pressed="${selected.has(f.id)}" ${f.status?'disabled':''}>
 <span class="badge">${icon('film',21)}</span><span><strong>${esc(f.title)}</strong>
 <small>${clock(f.duration)} · ${size(f.bytes)} · ${esc(f.ext.toUpperCase())}${f.audio?'':' · 无音轨'}</small></span>
 ${f.status?`<small>${f.status}</small>`:icon(selected.has(f.id)?'ok':'circle',23)}</button>`).join(''):noResults())
}
function family(){
 const {canHost,phase,name,count,code,devices,message}=nearby
 const stop=label=>`<button class="btn outline" data-act="disconnect">${label}</button>`
 const banner=(tag,title,body,actions)=>`<section class="tripbox family"><div class="eyebrow">${tag}</div>
 <h2>${esc(title)}</h2><p>${body}</p><div class="familyActions">${actions}</div></section>`
 const warning=message?`<p role="alert" class="nearbyError">${esc(message)}</p>`:''
 if(phase==='sharing'||phase==='starting'){
  return banner(phase==='sharing'?'正在共享 · '+count+' 部':'正在开启共享',name,
    '在另一台设备上进入「家庭片库」，查找并选择这台 Mac。配对码仅供本次共享使用。',
    stop('停止共享'))+
   (code?`<div class="pairCode"><span>配对码</span><strong>${esc(code.match(/.{1,4}/g).join(' '))}</strong></div>`:'')+
   '<p class="intro">共享期间请保持 Mac 唤醒。新增影片需要停止后重新共享，关闭窗口会断开连接。</p>'
 }
 if(phase==='connected'){
  return banner('已配对 · '+nearby.movies.length+' 部',name,'下载时请保持两台设备在同一网络，并让映途留在前台。',stop('断开连接'))+localMovies()
 }
 if(phase==='pairing')return banner('正在配对',name,'正在读取 Mac 上的片库…',stop('取消配对'))
 if(phase==='searching'){
  return banner('同一 Wi-Fi','查找附近的 Mac','请在 Mac 的「家庭片库」中开启共享，并允许两端访问本地网络。',stop('停止查找'))+warning+
   (devices.length?`<div class="ruler"><h2>发现的设备</h2></div>`+devices.map(d=>
    `<button class="choice peer" data-act="pair" data-id="${esc(d.id)}"><span class="badge green">${icon('nearby',24)}</span><span><strong>${esc(d.name)}</strong><small>输入配对码</small></span>${icon('right',18)}</button>`).join(''):
    blank('nearby','正在查找…','如果一直未发现，请确认 Mac 已开启共享，并避免使用隔离设备的访客网络。'))
 }
 const available=state.items.filter(f=>!f.issue&&f.ext!=='hls').length
 const browse=`<button class="btn ${canHost?'outline':'primary'}" data-act="browse">${icon('search',17)}查找 Mac</button>`
 if(!canHost)return banner('同一 Wi-Fi','从 Mac 带走电影','在 Mac 开启共享，输入配对码后，可以一次选取多部电影下载到本机。',browse)+warning
 return banner('本机可用 · '+available+' 部','共享这台 Mac 的片库','持有配对码的设备可浏览并下载当前可用的普通视频文件，HLS 离线包除外。播放进度、旅途片单和平台记录留在本机。',
  `<button class="btn primary" data-act="share" ${available?'':'disabled'}>${icon('nearby',19)}开启共享</button>`+browse)+warning+
  (available?'':blank('film','还没有可以共享的影片','先导入电影，或在「我的片库」加入内置样片。','goLibrary','前往片库'))
}
function pairDialog(id){
 const device=nearby.devices.find(d=>d.id===id)
 if(!device)return
 form('连接 '+device.name,`<p>输入 Mac 上的 16 位配对码，空格可省略。</p>
 <label for="f_code">配对码</label><input id="f_code" name="code" maxlength="32" placeholder="XXXX XXXX XXXX XXXX"
 autocomplete="off" autocapitalize="characters" autocorrect="off" spellcheck="false" autofocus required>`,'读取片库',data=>{
  const code=data.code.toUpperCase().replace(/[\s-]/g,'')
  if(!/^[2-9A-HJ-NP-Z]{16}$/.test(code))return '请核对配对码，使用 16 位字母和数字。'
  $('#f_code').value=''
  send('pair',{id,code})
 })
}
function render(){
 nav()
 $('#heading').textContent=tabs[tab]
 $('#warn').hidden=!state.warning;$('#warn').textContent=state.warning
 const hideFilter=tab==='nearby'&&nearby.phase!=='connected'
 $('#filter').hidden=hideFilter;$('#miniSearch').hidden=hideFilter
 $('#query').placeholder=tab==='nearby'?'搜索 Mac 片库':tab==='library'?'搜索片库':tab==='trip'?'搜索片单':tab==='jobs'?'搜索任务':'搜索片名或平台'
 $('#query').setAttribute('aria-label',$('#query').placeholder)
 $('#screen').innerHTML=({library,trip,jobs:jobList,notes:reminders,nearby:family})[tab]()
}

function modal(title,body){
 dialog.innerHTML=`<div class="dialogtop"><h2 id="dialogTitle">${esc(title)}</h2><button class="iconbtn" data-act="close" aria-label="关闭">${icon('x',18)}</button></div>${body}<p role="alert" class="warning"></p>`
 if(!dialog.open)dialog.showModal()
 dialog.scrollTop=0
 const input=dialog.querySelector('[autofocus]')
 if(input)input.focus()
}
function form(title,fields,label,accept){
 modal(title,`<form>${fields}<div class="row"><button type="button" data-act="close" class="btn">取消</button><button type="submit" class="btn primary">${label}</button></div></form>`)
 $('#modal form').onsubmit=e=>{
  e.preventDefault()
  const data=Object.fromEntries(Array.from(new FormData(e.currentTarget),([k,v])=>[k,v.trim()]))
  const error=accept(data)
  if(error){$('#modal .warning').textContent=error}
  else if(dialog.open)dialog.close()
 }
}
function field(name,label,hint='',type='text',autofocus=false,required=false,value=''){
 return `<label for="f_${name}">${label}</label><input type="${type}" id="f_${name}" name="${name}" placeholder="${esc(hint)}" value="${esc(value)}" maxlength="${type==='url'?8192:name==='platform'?48:128}" ${autofocus?'autofocus':''} ${required?'required':''} autocomplete="off">`
}
function menu(action,id,symbol,label,kind=''){
 return `<button class="menubtn ${kind}" data-act="${action}" data-id="${id}">${icon(symbol)}${label}</button>`
}
function help(){
 modal('离线观影指南',`${native?'':`<p class="helper">浏览器体验版可试播样片和你选取的视频，关闭页面会清空记录。长期离线保存和应用内下载请使用随附的苹果端工程。</p>`}
 <h3>从浏览器或视频 App 添加</h3><p>${native?`选择「浏览器搜片」，搜索片名或粘贴播放页，在页面底部点「识别视频」，核对地址后点「保存」。仅支持允许下载的 HTTPS 文件和未加密 HLS 点播。也可从「文件」导入视频。`:`先在网站保存视频，再从「文件」导入。`}视频 App 如能导出原文件，也可以这样添加。遇到仅限原 App 播放的缓存，可在「平台记录」记下有效期。</p>
 <h3>在设备之间传片</h3><p>${nearby?'同一 Wi-Fi 下，可在 Mac 的「家庭片库」开启共享，另一台设备选择「查找 Mac」并输入配对码下载影片。也可以':''}在苹果端影片菜单选择「导出文件」，存到 iCloud 云盘。另一台设备从云盘导入本机副本。各设备的片库、进度和平台记录独立保存。</p>
 <h3>出发前检查</h3><p>点书签加入旅途片单，按旅程长度选片。完成检查后开启飞行模式，重新打开应用并试播几段。内置短片无声，请用自己的电影测试声音。</p>
 <h3>存储和隐私</h3><p>苹果端的离线副本不计入 iCloud 备份。请保留原件，删除应用可能清除副本。搜索词只在你主动搜索后传给所选网站。直链应当能在未登录时直接打开，请勿填写账号或密码。</p>
 ${native?`<p class="helper">影片占用 ${size(state.items.reduce((s,f)=>s+f.bytes,0))}${state.free>=0?' · 设备可用 '+size(state.free):''}</p>`:''}
 <div class="row"><button data-act="play" data-id="sample" class="btn primary">${icon('play',17)}播放内置样片</button></div>`)
}
function searchDialog(){
 const tip=native?'进入播放页后，点底部「识别视频」查看可保存的地址。':'在浏览器中查找片源，保存文件后再回到这里导入。'
 form('浏览器搜片',`<p>${tip}</p>
 <label for="f_q">片名或网页地址</label><input type="search" id="f_q" name="q" placeholder="输入片名，或粘贴 https://…" maxlength="8192" autofocus required autocomplete="off">
 <label for="engine">搜索引擎</label><select id="engine" name="engine">
 <option value="bing">必应 · 官方片源</option><option value="loc">美国国会图书馆 · National Screening Room</option>
 <option value="archive">Internet Archive · 影片馆藏</option></select>
 <p class="helper">请按网站许可保存影片。粘贴 HTTPS 网页地址时会直接打开。</p>`,native?'在映途中打开':'在浏览器中打开',data=>{
  if(!data.q)return '请填写片名或网页地址。'
  const q=encodeURIComponent(data.q)
  let url
  if(/^[a-z][a-z\d+.-]*:/i.test(data.q)){
   if(!linkOK(data.q))return '请输入不含账号密码的 HTTPS 地址。'
   url=data.q
  }else{
   url={bing:'https://www.bing.com/search?q='+q+encodeURIComponent(' 电影 官方 下载'),
    loc:'https://www.loc.gov/collections/national-screening-room/?q='+q,
    archive:'https://archive.org/search?query='+encodeURIComponent('mediatype:movies AND ('+data.q+')')}[data.engine]
  }
  if(native)send('web',{url});else openURL(url)
 })
}
function downloadDialog(){
 form('链接下载',`<p>${native?'通过 Wi-Fi 或有线网络保存到本机。':'体验版会在浏览器打开地址。下载后回到这里选择文件。'}</p>
 ${field('url','影片地址','https://…/movie.mp4','url',true,true)}
 ${native?`<label for="format">链接类型</label><select id="format" name="format"><option value="auto">自动识别 · 视频文件或 M3U8</option><option value="web">播放页 · 在映途中识别视频</option><option value="hls">HLS 点播 · 含无后缀地址</option></select>${field('title','片名（选填）','默认使用文件名')}`:''}
 <p class="helper">${native?'仅保存获准下载且无需登录的内容。HLS 仅支持未加密点播，离线包无法导出或共享。':'仅支持 HTTPS 地址。影片下载和离线入库请使用苹果端。'}</p>`,native?'继续':'打开直链',data=>{
  if(!linkOK(data.url))return '请填写 HTTPS 地址，不要包含账号或密码。'
  const path=new URL(data.url).pathname
  if(!native){openURL(data.url);return}
  if(data.format==='web'||(data.format==='auto'&&(/\.html?$/i.test(path)||/\/(?:play|watch|detail)\//i.test(path))&&!/\.(mp4|mov|m4v|m3u8)$/i.test(path))){
   send('web',{url:data.url});return
  }
  if(/\.(mpd|mkv|avi|webm|torrent|zip|ts|m4a)$/i.test(path))return '需要 MP4、MOV、M4V 或未加密的 M3U8 点播地址。'
  send('download',data)
 })
}
function addNote(){
 form('记录平台缓存',`<p>这里只记下播放信息，观看时仍需打开原视频 App。</p>
 ${field('title','片名','电影名称','text',true,true)}${field('platform','视频平台','原视频 App 名称','text',false,true)}
 ${field('expiry','有效期至（选填）','','date')}${field('link','官方页面（选填）','https://…','url')}
 <p class="helper">请勿粘贴带有登录凭证的私密链接。</p>`,'保存记录',data=>{
  if(!data.title||!data.platform)return '请填写片名和视频平台。'
  if(data.link&&!linkOK(data.link))return '请填写 HTTPS 官方页面地址，或留空。'
  if(native)send('note',data);else{state.notes.unshift({id:newID(),...data});navigate('notes')}
 })
}
function filmMenu(f){
 modal(f.title,`<p>${f.ext.toUpperCase()}　·　${size(f.bytes)}　·　${clock(f.duration)}${f.audio===false?'　·　无音轨':''}</p>
 <p class="helper">${esc(f.issue||(f.position?'已播放 '+clock(f.position)+'。':'')+(native?'副本已保存在本机。':'本页临时访问，关闭后需重新选择。'))}</p>
 ${menu('play',f.id,'playCircle',f.position&&f.position<f.duration-.5?'继续播放':'播放')}
 ${menu('trip',f.id,'book',f.trip?'移出旅途片单':'加入旅途片单')}
 ${menu('rename',f.id,'edit','修改片名')}
 ${f.position?menu('reset',f.id,'refresh','重置进度'):''}
 ${native&&f.ext!=='hls'?menu('export',f.id,'export','导出文件'):''}
 ${menu('remove',f.id,'trash',native?'删除本机副本':'从当前页面移除','danger')}`)
}
function confirmRemove(id,note){
 const obj=note?state.notes.find(n=>n.id===id):findFilm(id)
 if(!obj)return
 const msg=note?'这不会影响原视频 App 的缓存。':native?'此操作将删除映途中的本机视频和进度，无法撤销。保存在其他位置的原件不会更改。':'这只会移除本页中的影片和进度，源文件会保留。'
 modal(note?'移除平台记录':native?'删除本机副本':'移除影片',`<p>「${esc(obj.title)}」</p><p>${msg}</p><div class="row"><button data-act="close" class="btn">取消</button><button class="btn danger fill" id="destructive">确认${native&&!note?'删除':'移除'}</button></div>`)
 $('#destructive').onclick=()=>{
  dialog.close()
  if(native)send(note?'forget':'remove',{id})
  else {
   if(note)state.notes=state.notes.filter(n=>n.id!==id)
   else{state.items=state.items.filter(f=>f.id!==id);if(sources.get(id)?.startsWith("blob:"))URL.revokeObjectURL(sources.get(id));sources.delete(id);posts.delete(id)}
   render()
  }
 }
}
document.addEventListener('click',e=>{
 const button=e.target.closest('button[data-act]')
 if(!button)return
 const a=button.dataset.act,id=button.dataset.id,f=findFilm(id)
 if(dialog.open)dialog.close()
 switch(a){
  case 'family':navigate('nearby');break
  case 'browse':case 'share':if(nearby)send(a);break
  case 'pair':pairDialog(id);break
  case 'pick':
   if(selected.has(id))selected.delete(id);else selected.add(id)
   render();break
  case 'selectAll':{
   const ids=[...document.querySelectorAll('.remoteFilm:not(:disabled)')].map(b=>b.dataset.id)
   const clear=ids.every(key=>selected.has(key))
   for(const key of ids)if(clear)selected.delete(key);else selected.add(key)
   render();break
  }
  case 'pull':if(selected.size)send('pull',{ids:[...selected]});break
  case 'disconnect':
   if(state.jobs.some(j=>j.remoteID&&j.cancel)){
    modal('断开家庭片库','<p>尚未传完的影片会取消下载，已入库影片会保留。</p><div class="row"><button class="btn" data-act="close">继续下载</button><button class="btn danger fill" data-act="stopConfirmed">断开连接</button></div>')
   }else send('disconnect')
   break
  case 'stopConfirmed':send('disconnect');break
  case 'help':help();break
  case 'nav':navigate(id);break
  case 'goLibrary':navigate('library');break
  case 'clearSearch':navigate(tab);break
  case 'filter':
   $('#filter').classList.toggle('shown')
   if($('#filter').classList.contains('shown'))$('#query').focus()
   else navigate(tab)
   break
  case 'add':modal('添加影片',`<div class="choices">${['import','browser','download',...(nearby?['family']:[]),'note'].map(choice).join('')}</div><p class="helper">${native?'导入会创建本机副本。请保留原件，平台专用的缓存仍需在原 App 播放。':'当前为浏览器体验版。视频不上传，关闭页面会清空本次记录。'}</p>`);break
  case 'browser':searchDialog();break
  case 'download':downloadDialog();break
  case 'note':addNote();break
  case 'visit':openURL(state.notes.find(n=>n.id===id)?.link);break
  case 'import':if(native)send('import');else $('#files').click();break
  case 'menu':if(f)filmMenu(f);break
  case 'forget':case 'remove':confirmRemove(id,a==='forget');break
  case 'rename':
   if(f)form('修改片名',field('title','新名称','','text',true,true,f.title),'保存',d=>{
    if(!d.title)return '片名不能为空。'
    if(native)send('rename',{id,...d});else{f.title=d.title;render()}
   })
   break
  case 'export':case 'cancel':if(native)send(a,{id});break
  case 'clear':if(native)send(a);else{state.jobs=state.jobs.filter(j=>j.state==='busy');render()}break
  case 'check':if(native)send(a,{trip:tab==='trip'});else browserCheck(tab==='trip');break
  case 'keepSample':
   if(native)send('keepSample')
   else {
    const demoID='bundled-film'
    if(!findFilm(demoID)){
     state.items.unshift({id:demoID,title:'暮色列车',ext:'mp4',duration:24,bytes:2462610,position:0,trip:false,audio:false,checked:Date.now()/1000,issue:'',last:0})
     sources.set(demoID,sample)
     render()
     toast('已加入本页片库。点书签可加入旅途片单。')
    }else toast('样片已在片库中。')
   }
   break
  case 'play':
   if(f?.issue){toast(f.issue);break}
   if(native)send(id==='sample'?'sample':'play',{id});else browserPlay(id)
   break
  case 'trip':
   if(f){if(native)send(a,{id});else{f.trip=!f.trip;render()};toast((native?!f.trip:f.trip)?'已加入旅途片单':'已移出旅途片单')}
   break
  case 'reset':if(native)send(a,{id});else if(f){f.position=0;render()}break
 }
})
$('#query').oninput=e=>{query=e.target.value.trim().toLocaleLowerCase();render()}
document.addEventListener('change',e=>{if(e.target.id==='hours'){journey=Number(e.target.value);render()}})
$('#glass').innerHTML=icon('search',18)
$('#miniSearch').innerHTML=icon('search',21)
$('#helpBtn').innerHTML=icon('help',19)+'使用说明'
$('#add').innerHTML=icon('plus',20)+'<span>添加影片</span>'

// Only the standalone browser companion uses these functions. No movie bytes are sent over the bridge.
let sequence=0
const newID=()=>'view-'+Date.now()+'-'+(++sequence)
async function probe(url){
 const v=document.createElement('video')
 v.muted=true;v.playsInline=true;v.preload='auto'
 let deadline
 try{
  return await new Promise((resolve,reject)=>{
   const fail=()=>reject(Error('浏览器无法解码该文件，请检查格式和完整性。'))
   deadline=setTimeout(fail,15000)
   v.onerror=fail
   v.onloadedmetadata=()=>{
    if(!isFinite(v.duration)||v.duration<=0||!v.videoWidth)return fail()
    v.currentTime=Math.min(v.duration*.17,147)
   }
   v.onseeked=()=>{
    if(!v.videoHeight)return fail()
    const c=document.createElement('canvas')
    const scale=Math.min(1,880/v.videoWidth,600/v.videoHeight)
    c.width=Math.max(1,v.videoWidth*scale);c.height=Math.max(1,v.videoHeight*scale)
    let poster=art
    try{c.getContext('2d').drawImage(v,0,0,c.width,c.height);poster=c.toDataURL('image/jpeg',.79)}catch{}
    resolve({duration:v.duration,poster})
   }
   v.src=url
  })
 } finally {clearTimeout(deadline);v.onerror=v.onloadedmetadata=v.onseeked=null;v.removeAttribute('src');v.load()}
}
async function browserImport(files){
 for(const file of files){
  const id=newID(),ext=file.name.split('.').pop().toLowerCase(),title=file.name.replace(/\.[^.]*$/,'')||'未命名电影'
  const job={id,title,progress:-1,state:'busy',detail:'检查画面'}
  state.jobs.unshift(job);render()
  let url
  try{
   if(!['mp4','mov','m4v'].includes(ext)||!file.size)throw Error('请选择非空的 MP4、MOV 或 M4V 文件。')
   url=URL.createObjectURL(file)
   const {poster,duration}=await probe(url)
   state.items.unshift({id,title,ext,duration,bytes:file.size,position:0,trip:false,checked:Date.now()/1000,issue:'',last:0})
   sources.set(id,url);posts.set(id,poster)
   job.state='done';job.detail='已在当前页面打开'
  }catch(err){job.state='failed';job.detail=err.message;if(url)URL.revokeObjectURL(url);toast(err.message)}
  render()
 }
}
async function browserCheck(tripOnly){
 if(state.checking)return
 state.checking=true;render()
 let count=0,failed=0
 for(const film of state.items.filter(f=>!tripOnly||f.trip)){
  count++
  try{await probe(sources.get(film.id));film.issue=''}
  catch(err){film.issue=err.message;failed++}
  film.checked=Date.now()/1000
 }
 state.checking=false;render();toast('已检查 '+count+' 部，'+failed+' 部异常。')
}
const video=$('#video')
const watch=$('#watch')
function browserPlay(id){
 const movie=findFilm(id),demo=id==='sample'
 if(!movie&&!demo)return
 nowPlaying=movie
 $('#movieName').textContent=demo?'暮色列车 · 无声样片':movie.title
 watch.showModal()
 video.onloadedmetadata=()=>{
  if(movie?.position&&movie.position<movie.duration-.5)video.currentTime=movie.position
 }
 video.onerror=()=>{watch.close();toast('当前浏览器无法播放，请在 Safari 或苹果端试播。')}
 video.src=demo?sample:sources.get(id)
 video.play().catch(()=>{})
}
function remember(){
 if(nowPlaying&&Number.isFinite(video.currentTime)&&video.readyState>=1){
  nowPlaying.position=video.ended?nowPlaying.duration:video.currentTime
  nowPlaying.last=Date.now()/1000
 }
}
video.ontimeupdate=remember
watch.onclose=()=>{
 remember();nowPlaying=null;video.pause();video.onerror=video.onloadedmetadata=null
 video.removeAttribute('src');video.load();render()
}
$('#return').onclick=()=>watch.close()
$('#files').onchange=e=>{
 const files=[...e.target.files];e.target.value=''
 if(files.length&&!native){navigate('library');browserImport(files)}
}
render()
if(native)send('ready')
