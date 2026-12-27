const $=s=>document.querySelector(s)
const demo=new URLSearchParams(location.search).get('demo')==='1'
const modal=$('dialog'), main=$('#dash')
const tabs=['Home|होम|હોમ|मुख्य','Explore|खोजें|શોધો|शोधा','My Bookings|मेरी बुकिंग|મારી બુકિંગ|माझी बुकिंग','Profile|प्रोफ़ाइल|પ્રોફાઇલ|प्रोफाइल']
const categories=['Tractors|ट्रैक्टर|ટ્રેક્ટર|ट्रॅक्टर','Harvesters|हार्वेस्टर|હાર્વેસ્ટર|हार्वेस्टर','Rotavators|रोटावेटर|રોટાવેટર|रोटावेटर','Cultivators|कल्टीवेटर|કલ્ટીવેટર|कल्टिव्हेटर','Seed Drills|बीज ड्रिल|સીડ ડ્રિલ|पेरणी यंत्र','Sprayers|स्प्रेयर|સ્પ્રેયર|फवारणी यंत्र']
const tasks=['Sowing|बुवाई|વાવણી|पेरणी','Ploughing|जुताई|ખેડાણ|नांगरणी','Harvesting|कटाई|લણણી|कापणी']
const demoMachines=[
 ['Mahindra Arjun 555 DI',50,850,1.5,4.9,[0,1]],
 ['John Deere W70',100,2100,3.6,4.8,[2]],
 ['Shaktiman Regular Plus',45,650,2.2,4.9,[1]],
 ['Fieldking Cultivator',40,550,4.1,4.7,[1]],
 ['Khedut Seed Drill',35,700,5.2,4.8,[0]],
 ['Aspee Boom Sprayer',30,450,6.3,4.6,[]]
].map(([name,hp,rate,km,rating,tasks],i)=>({name,hp,rate,km,rating,tasks,i,available:i!==5,isDemo:true}))
let machines=demo?demoMachines:[]
const fmt=n=>'₹'+n.toLocaleString('en-IN')
const toAcres=(area,unit)=>{
  const factors={Acres:1,Acre:1,Bigha:0.625,Vigha:0.59,Hectare:2.47105}
  return Number((Number(area||0)*(factors[unit]||1)).toFixed(2))
}
function machinePhoto(m){
  const name=m.rental?.name||m.name
  const file=/water pump/i.test(name)?'water-pump':/cultivator/i.test(name)?'cultivator':/sprayer/i.test(name)?'sprayer':null
  if(!file)return photo(Math.max(0,m.i))
  const fit=file==='sprayer'?'cover':'contain'
  return `style="background:white url('equipment/${file}.png') center / ${fit} no-repeat"`
}
const photo=i=>`style="--x:${i%3*50}%;--y:${i<3?50.4:100}%"`
const btn=(action,label,cls='')=>`<button class="${cls}" data-do="${action}">${label}</button>`
const option=(id,text,selected)=>`<option value="${id}" ${id===selected?'selected':''}>${esc(text)}</option>`
const farmLabel='My farms|मेरे खेत|મારાં ખેતરો|माझी शेती'
const support='Need help? Call support|मदद के लिए कॉल करें|મદદ માટે કૉલ કરો|मदतीसाठी कॉल करा'
const offer='Sowing special · 15% off|बुवाई पर 15% छूट|વાવણી પર 15% છૂટ|पेरणीवर 15% सूट'
const states={pending:'Pending approval',upcoming:'Confirmed',route:'En route · 20 min away',working:'Working at farm',past:'Completed'}
let farmer,key,data,page=0,q='',task=-1,category=-1,price=2500,hp=0,only=false,favorites=false,timeout,recognizer
const farm=()=>data.farms[data.selected]
const storage=demo?localStorage:sessionStorage
const save=()=>storage.setItem(key,JSON.stringify(data))
const when=t=>new Date(t).toLocaleString(document.documentElement.lang,{dateStyle:'medium',timeStyle:'short'})
const total=b=>Math.round(b.hours*machines[b.i].rate*(machines[b.i].tasks.includes(0)?.85:1))
function initialData(){
  const farms=demo?[{name:'Plot 42, Ramgarh',area:4,unit:'Acres',lat:27.59,lng:76.81},{name:'East field, Alwar',area:8,unit:'Bigha',lat:27.56,lng:76.65}]:[{name:farmer.village}]
  const sample={farm:farms[0],hours:3,pay:'Cash'}
  return {farms,selected:0,pay:'Cash',likes:[],bookings:demo?[
    {...sample,id:102,i:0,date:Date.now()+86400000,state:'upcoming'},
    {...sample,id:101,i:2,date:Date.now()-604800000,state:'past'}]:[]}
}
function toast(text){
  clearTimeout(timeout)
  $('#toast').textContent=text
  timeout=setTimeout(()=>$('#toast').textContent='',4000)
}
function popup(title,content){
  modal.innerHTML=`<div class="line"><h2 id="modalTitle">${esc(title)}</h2>${btn('close',icon('close'),'circle')}</div>${content}`
  modal.querySelector('button').ariaLabel='Close'
  if(!modal.open)modal.showModal()
}
function render(){
  const lang=data.lang??Math.max(0,locales.indexOf(farmer.language))
  localStorage.dhartiLang=lang
  document.documentElement.lang=locales[lang]
  $('#header').innerHTML=`<div class="bar wrap">${brand}
  <label class="location">${icon('pin')}<span><small>${tr('Current farm|वर्तमान खेत|હાલનું ખેતર|सध्याचे शेत')}</small>
  <select id="location" aria-label="Current farm">${data.farms.map((f,i)=>option(i,f.name,data.selected)).join('')}</select></span></label>
  ${langControl()}${btn('alerts',icon('bell'),'circle bell'+(data.read?'':' dot'))}
  ${btn('tab:3',esc(farmer.name[0]),'avatar')}</div>`
  $('.bell').ariaLabel='Notifications'
  $('.avatar').ariaLabel='Profile'
  $('#location').onchange=e=>{data.selected=+e.target.value;save();render()}
  $('#lang').value=lang
  $('#lang').onchange=e=>{data.lang=+e.target.value;save();render()}
  $('nav').innerHTML=tabs.map((t,i)=>btn('tab:'+i,icon(['home','explore','book','user'][i])+tr(t),page===i?'current':'')).join('')
  main.innerHTML=`${page?'<h1>'+tr(tabs[page])+'</h1>':''}
  ${demo?"":'<div class="line"><a class="primary" href="/operations.html?view=farmer">My Khata · Payments</a><a href="/operations.html?view=farmer&tab=My%20farms">Saved farms →</a></div>'}
  ${page<2?catalog():page===2?(demo?bookings():rentalHistory()):profile()}
  <div class="help">${btn('support',icon('headset')+tr(support),'primary')}<small>${demo?'Preview · <a href="/">Exit preview</a>':'Signed in'} · Demo equipment · Signed-in requests use Supabase</small></div>`
  if(!demo && page===0){$('.offer')?.remove();$('.hero').insertAdjacentHTML('afterend',rentalBanner())}
  if(page<2){
    $('#query').oninput=e=>{q=e.target.value;results()}
    $('#query').onkeydown=e=>{if(e.key==='Enter')$('#results').scrollIntoView({behavior:'smooth'})}
    if(page)$('#filters').oninput=()=>{
      price=+$('#price').value;hp=+$('#hp').value;only=$('#available').checked;$('#amount').textContent=fmt(price);results()
    }
    results()
  }
  if(!demo && page===3){
    const summary=main.querySelector('.panel strong')
    if(summary)summary.textContent='Approved estimates · '+fmt(rentals.orders.filter(b=>b.status==='approved').reduce((a,b)=>a+Number(b.estimate),0))

  }
  if(page===3){
    $('#payment').onchange=e=>{data.pay=e.target.value;save()}
    $('#preferred').value=lang
    $('#preferred').onchange=$('#lang').onchange
  }
}
function catalog(){
  const search=`<div class="search">${icon('search')}<input id="query" aria-label="Search equipment" type="search" value="${esc(q)}" placeholder="${tr('Search equipment…|ट्रैक्टर, रोटावेटर खोजें…|ટ્રેક્ટર, રોટાવેટર શોધો…|ट्रॅक्टर, रोटावेटर शोधा…')}"><button aria-label="Voice search" data-do="mic">${icon('mic')}</button></div>`
  return `${page?search+filters():data.bookings.filter(active).map(activeCard).join('')+`
  <section class="hero">
    <small class="eyebrow">${icon('sun')} ${tr('Namaste|नमस्ते|નમસ્તે|नमस्कार')}, ${esc(farmer.name.split(' ')[0])}</small>
    <h1>${tr('What do you need today?|आज आपको क्या चाहिए?|આજે શું જોઈએ છે?|आज तुम्हाला काय हवे आहे?')}</h1>
    ${search}
    <div class="tasks">${tasks.map((t,i)=>btn('task:'+i,icon(['leaf','plough','wheat'][i])+tr(t),task===i?'selected':'')).join('')}</div>
    ${btn('offer',icon('bolt')+tr(offer)+icon('arrow'),'offer')}
  </section>`}
  <div class="line"><h2>${tr('Browse by category|श्रेणी चुनें|શ્રેણી પસંદ કરો|श्रेणी निवडा')}</h2>${btn(page?'reset':'tab:1',page?tr('Reset|रीसेट|રીસેટ|रीसेट'):tr('View all|सभी देखें|બધા જુઓ|सर्व पहा')+icon('arrow'),'link')}</div>
  <div class="categories">${categories.map((c,i)=>btn('cat:'+i,`<span class="thumb" ${photo(i)}></span>${tr(c)}`,category===i?'selected':'')).join('')}</div>
  <div id="results"></div>${page?'':plots()}`
}
function filters(){
  return `<div id="filters" class="row"><label>Max rate <b id="amount">${fmt(price)}</b><input type="range" min="400" max="2500" step="50" value="${price}" id="price"></label>
  <label>Minimum HP<select id="hp">${[0,30,40,50,75,100].map(n=>option(n,n||'Any',hp)).join('')}</select></label>
  <label class="agree"><input type="checkbox" id="available" ${only?'checked':''}>Available now</label>
  ${btn('likes',icon('heart')+'Saved',favorites?'selected':'')}</div>`
}
function results(){
  const term=q.toLowerCase().trim().replace(/s$/,'')
  const rows=machines.filter(m=>(category<0||category===m.i)&&(task<0||m.tasks.includes(task))&&
    (m.name+' '+categories[m.i]+' '+m.tasks.map(t=>tasks[t]).join(' ')).toLowerCase().includes(term)&&
    m.rate<=price&&m.hp>=hp&&(!only||m.available)&&(!favorites||data.likes.includes(m.i)))
    .sort((a,b)=>Number(b.available)-Number(a.available)||a.km-b.km)
  const filtered=category>=0||task>=0||q||page
  $('#results').innerHTML=`<div class="line"><h2>${filtered?tr('Equipment|उपकरण|સાધનો|उपकरणे')+' ('+rows.length+')':tr('Popular near you|पास के लोकप्रिय उपकरण|નજીકનાં લોકપ્રિય સાધનો|जवळची लोकप्रिय उपकरणे')}</h2>
  ${filtered?btn('reset',tr('Clear filters|फ़िल्टर हटाएँ|ફિલ્ટર દૂર કરો|फिल्टर काढा'),'link'):'<small>Demo catalog</small>'}</div>
  <div class="grid">${(filtered?rows:rows.slice(0,3)).map(m=>`<article class="machine">
    <button class="photo" ${machinePhoto(m)} data-do="book:${machines.indexOf(m)}" aria-label="${esc(m.name)}"><span class="badge">${m.available?tr('Available|उपलब्ध|ઉપલબ્ધ|उपलब्ध'):'Booked'}${m.isDemo?' · Demo':''}</span></button>
    <button aria-label="Save ${esc(m.name)}" aria-pressed="${data.likes.includes(m.i)}" data-do="like:${m.i}" class="circle heart">${icon('heart')}</button>
    <div class="body"><div class="line"><strong>${esc(m.name)}</strong>${m.rating?`<b><em>★</em> ${m.rating}</b>`:''}</div>
    <p>${m.hp?`${icon('bolt')}${m.hp} HP · `:''}${m.km!=null?`${icon('pin')}${m.km} km `:''}<small class="operator">${icon('user')} ${tr('Operator included|ऑपरेटर सहित|ઓપરેટર સાથે|ऑपरेटरसह')}</small></p>
    <div class="line"><div><strong>${fmt(m.rate)}</strong> /${esc(m.unitLabel||'hr')}<br><small>${demo?fmt(m.rate*7)+'/day · '+fmt(m.rate*2)+'/acre':'Check dates for availability'}</small></div>
    ${btn('book:'+machines.indexOf(m),tr('Details|विवरण|વિગતો|तपशील')+icon('arrow'),'primary')}</div></div></article>`).join('')||'<p>No matches. Try another search.</p>'}</div>`
}

function plots(){
  return `<div class="line"><h2>${tr(farmLabel)}</h2>${btn('add',icon('plus')+tr('Add farm|खेत जोड़ें|ખેતર ઉમેરો|शेत जोडा'),'link')}</div>
  <div class="grid">${data.farms.map((f,i)=>`<article class="panel"><strong>${icon('plot')} ${esc(f.name)}</strong>
  <p>${f.area?esc(f.area+' '+f.unit+' (≈ '+toAcres(f.area,f.unit)+' acres)'):'Add land area'} · ${f.lat!=null?`<a href="https://maps.google.com/?q=${encodeURIComponent(f.lat+','+f.lng)}" target="_blank" rel="noopener">GPS pin ↗</a>`:'No GPS pin'}</p>
  ${btn('use:'+i,i===data.selected?'✓ Selected':'Select','link')} ${btn('edit:'+i,'Edit','link')}</article>`).join('')}</div>`
}
function edit(i,next){
  const f=data.farms[i]||{}
  popup(tr(farmLabel),`<form id="plot"><label>Plot and village<input required maxlength="90" name="plotName" value="${esc(f.name)}"></label>
  <div class="row"><label>Land area<input type="number" name="area" step=".01" min=".01" value="${esc(f.area)}" required></label>
  <label>Unit<select name="unit">${['Acres','Bigha','Vigha','Hectare'].map(u=>option(u,u,f.unit)).join('')}</select></label></div>
  <div class="row"><label>Latitude<input name="lat" type="number" min="-90" max="90" step="any" value="${esc(f.lat)}"></label>
  <label>Longitude<input name="lng" type="number" min="-180" max="180" step="any" value="${esc(f.lng)}"></label></div>
  <button type="button" class="link" id="gps">${icon('pin')}Use my location</button>
  <p id="note">Optional GPS pin. Stored only on this device.</p><button class="primary">Save farm</button></form>`)
  const form=$('#plot'), note=$('#note')
  $('#gps').onclick=()=>navigator.geolocation.getCurrentPosition(({coords})=>{
    form.lat.value=coords.latitude;form.lng.value=coords.longitude
  },()=>note.textContent='Location unavailable. Enter coordinates manually.')
  form.onsubmit=e=>{
    e.preventDefault()
    const {plotName,area,unit,lat,lng}=Object.fromEntries(new FormData(form))
    if(!plotName.trim()||!!lat!==!!lng){note.textContent='Enter a name and either both coordinates or neither.';return}
    data.farms[i]={name:plotName.trim(),area:+area,unit,acres:toAcres(+area,unit),...(lat?{lat:+lat,lng:+lng}:{})}
    data.selected=i;save();modal.close();render();if(next!=null)checkout(next)
  }
}
const methods=pay=>['Cash','UPI','Khata'].map(p=>option(p,p,pay)).join('')
function checkout(i){
  const m=machines[i], f=farm()
  popup(m.name,`<div class="photo" ${machinePhoto(m)}></div>
  <p>${m.hp} HP · Operator included · ${fmt(m.rate)}/hr</p>
  ${!m.available?'<p>Booked. Please choose another machine.</p>':`
  <form id="checkout">
  <label>Deliver to<select id="deliver">${data.farms.map((x,j)=>option(j,x.name+(x.area?' · '+x.area+' '+x.unit:''),data.selected)).join('')}</select></label>
  ${!f.area?btn('area:'+i,'Add land area','primary'):`
  <label>Date and start time<input type="datetime-local" name="start" required></label>
  <div class="row"><label>Hours<input type="number" min="1" max="24" value="3" name="hours" required></label>
  <label>Payment<select name="pay">${methods(data.pay)}</select></label></div>
  <label>Crop<input name="crop" required maxlength="50"></label>
  <p>${m.tasks.includes(0)?'15% sowing discount applied · ':''}Estimate <strong id="estimate"></strong></p>
  <button class="primary">${tr('Request demo booking|डेमो बुकिंग करें|ડેમો બુકિંગ કરો|डेमो बुकिंग करा')}</button>`}</form>`}
  <small>Simulation only. No payment, dispatch or real reservation.</small>`)
  if(!m.available)return
  const form=$('#checkout')
  $('#deliver').onchange=e=>{data.selected=+e.target.value;save();render();checkout(i)}
  if(!f.area)return
  form.hours.oninput=()=>$('#estimate').textContent=fmt(total({i,hours:+form.hours.value}))
  form.hours.oninput()
  form.start.oninput=()=>form.start.setCustomValidity('')
  form.onsubmit=e=>{
    e.preventDefault()
    const date=Date.parse(form.start.value), hours=+form.hours.value
    if(date<=Date.now()||data.bookings.some(b=>b.i===i&&b.state!=='past'&&date<b.date+b.hours*3600000&&date+hours*3600000>b.date)){
      form.start.setCustomValidity('Choose a future time without an overlapping rental.');form.reportValidity();return
    }
    data.bookings.unshift({i,date,hours,crop:form.crop.value,pay:form.pay.value,farm:f,id:Date.now(),state:'pending'})
    data.read=false;save();go(2)
  }
}
function active(b){return ['working','route'].includes(b.state)}
function activeCard(b){
  return `<section class="panel active"><small>Demo rental · ${states[b.state]}</small><h2>${machines[b.i].name}</h2>
  <p>${b.state==='working'?'End':'Start'} OTP <strong>${String(b.id+(b.state==='working'?7512:3513)).slice(-4)}</strong></p>
  <div class="row">${btn('track:'+b.id,icon('pin')+'Live Track','primary')}${btn('operator',icon('call')+'Call Operator','primary')}
  ${btn('advance:'+b.id,b.state==='working'?'Simulate completion':'Simulate arrival','link')}</div></section>`
}
function bookings(){
  return `<small>Rental simulation · No actual orders</small>${['Active','Upcoming','Past'].map((title,i)=>{
    const rows=data.bookings.filter(b=>i===0?active(b):i===1?['pending','upcoming'].includes(b.state):b.state==='past')
    return `<h2>${title}</h2>${rows.map(b=>active(b)?activeCard(b):`<div class="panel"><strong>${machines[b.i].name} · ${states[b.state]}</strong>
    <p>${when(b.date)} · ${esc(b.farm.name)} · ${b.hours} hr · ${fmt(total(b))} · ${b.pay}</p>
    ${i===2?btn('receipt:'+b.id,'Receipt','link')+btn('book:'+b.i,'Re-book','primary'):btn('advance:'+b.id,b.state==='pending'?'Simulate approval':'Simulate dispatch','primary')+btn('cancel:'+b.id,'Cancel','link')}</div>`).join('')||'<p>None yet</p>'}`
  }).join('')}`
}
function profile(){
  return `<section class="panel"><h2>${esc(farmer.name)}</h2><p>${esc(farmer.phone)} · ${esc(farmer.village)}</p>
  <strong>Total demo spend · ${fmt(data.bookings.reduce((n,b)=>n+(b.state==='past'?total(b):0),0))}</strong>
  <div class="row"><label>Payment method<select id="payment">${methods(data.pay)}</select></label><label>Language<select id="preferred">${langOptions()}</select></label></div>
  ${btn('logout',demo?'Exit preview':'Sign out','link')}</section>${plots()}`
}
function listen(){
  const Speech=window.SpeechRecognition||window.webkitSpeechRecognition
  if(!Speech)return toast('Voice search unavailable. Please type your search.')
  if(recognizer){recognizer.stop();return}
  const speech=recognizer=new Speech()
  speech.lang=document.documentElement.lang
  speech.onresult=e=>{reset();q=e.results[0][0].transcript.replace(/[.।]$/,'');render()}
  speech.onerror=()=>toast('Could not hear you. Check microphone permissions or type instead.')
  speech.onend=()=>{recognizer=null;$('.search')?.classList.remove('listening')}
  $('.search').classList.add('listening');toast('Listening…');speech.start()
}
function reset(){q='';task=category=-1;price=2500;hp=0;only=favorites=false}
function go(i){modal.close();page=i;reset();render();scrollTo(0,0)}
document.addEventListener('click',async e=>{
  const button=e.target.closest('[data-do]')
  if(!button)return
  const [action,value]=button.dataset.do.split(':'),i=+value
  const b=data.bookings.find(x=>x.id===i)
  switch(action){
    case 'close':return modal.close()
    case 'tab':go(i);if(i===2&&!demo)await refreshRentalPage();return
    case 'mic':return listen()
    case 'reset':reset();break
    case 'task':case 'offer':{
      modal.close();const chosen=action==='offer'?0:task===i?-1:i;reset();task=chosen;break
    }
    case 'cat':{const chosen=category===i?-1:i;reset();category=chosen;break}
    case 'like':data.likes=data.likes.includes(i)?data.likes.filter(x=>x!==i):[...data.likes,i];save();results();return
    case 'likes':favorites=!favorites;break
    case 'use':data.selected=i;break
    case 'add':return edit(data.farms.length)
    case 'edit':return edit(i)
    case 'area':return edit(data.selected,i)
    case 'book':return demo?checkout(i):manualRental(i)
    case 'manualRental':return manualRental()
    case 'repeatRental':return manualRental(undefined,value)
    case 'bill':return showBill(value)
    case 'refreshRentals':return refreshRentalPage()
    case 'cancelRental':
      if(confirm('Cancel this booking?')){
        try{await rentalAPI('/'+value+'/cancel',{});await refreshRentalPage()}catch(e){toast(e.message)}
      }
      return
    case 'advance':
      b.state=({pending:'upcoming',upcoming:'route',route:'working',working:'past'})[b.state]
      data.read=false;save();return go(active(b)?0:2)
    case 'cancel':if(confirm('Cancel this sample booking?'))data.bookings=data.bookings.filter(x=>x!==b);break
    case 'track':return popup('Live Track · Demo',`<p>${machines[b.i].name} → ${esc(b.farm.name)}</p><progress max="100" value="${b.state==='working'?100:55}"></progress><h3>${states[b.state]}</h3><p>Simulated progress. No operator GPS feed connected.</p>`)
    case 'receipt':return popup('Dharti Rental · Demo receipt',`<p>#${b.id} · ${when(b.date)}</p><h3>${machines[b.i].name}</h3><p>${esc(b.farm.name)} · ${b.hours} hr × ${fmt(machines[b.i].rate)} ${machines[b.i].tasks.includes(0)?'− 15%':''}</p><strong>${fmt(total(b))} · ${b.pay}</strong><p>No money collected</p>${btn('print','Print / PDF','primary')}`)
    case 'print':return window.print()
    case 'alerts':
      if(!demo){go(2);return refreshRentalPage()}
      data.read=true;$('.bell').classList.remove('dot');save()
      return popup('Notifications · Demo',btn('offer',tr(offer),'primary')+data.bookings.map(x=>`<p>${machines[x.i].name} · ${states[x.state]}</p>`).join('')+btn('tab:2',tr(tabs[2]),'link'))
    case 'support':case 'operator':{
      const phone=action==='support'?farmer.support:farmer.demoOperator
      if(phone){location.href='tel:'+phone;return}
      return popup(action==='support'?'Call support':'Call operator','<p>No phone number configured for this demo.</p>')
    }
    case 'logout':
      if(!demo){
        try{if(!(await fetch('/api/auth/logout',{method:'POST',headers:{'Content-Type':'application/json'},body:'{}'})).ok)throw Error()}
        catch{return toast('Could not sign out. Try again.')}
      }
      if(!demo)storage.removeItem(key)
      location.replace('/');return
  }
  save();render()
})
async function start(){
  if(demo)farmer={id:'preview',name:'Ramesh Patel',phone:'Demo account',village:'Ramgarh',language:locales[localStorage.dhartiLang||0]}
  else {
    const r=await fetch('/api/auth/me',{cache:'no-store'})
    if(r.status===401){location.replace('/');return}
    if(!r.ok)throw Error()
    farmer=await r.json()
  }
  if(!demo)try{await reloadRentals()}catch{toast('Inventory unavailable. Please refresh.')}
  key='dharti:demo-rentals:'+farmer.id
  data=JSON.parse(storage.getItem(key))||initialData()
  if(!demo){
    const signedIn=sessionStorage.getItem('dharti:select-profile-farm')
    if(signedIn||data.profileVillage!==farmer.village){
      // Only the unedited registration row follows the profile. Keep custom plots intact.
      const first=data.farms[0]
      if(first&&Object.keys(first).length===1&&'name' in first)data.farms.shift()
      const match=data.farms.findIndex(plot=>plot.name===farmer.village)
      if(match<0)data.farms.unshift({name:farmer.village})
      data.selected=Math.max(0,match)
      data.profileVillage=farmer.village
      save()
      sessionStorage.removeItem('dharti:select-profile-farm')
    }
  }
  render()
}
window.addEventListener('pageshow',e=>{if(e.persisted&&!demo)location.reload()})
start().catch(()=>main.innerHTML='Unable to load your profile. <a href="/">Return home</a>')
