document.getElementById('header').innerHTML='<div class="wrap bar">'+brand+langControl()+'</div>'
const select=document.querySelector('#lang')
select.value=localStorage.dhartiLang||0
select.onchange=()=>{localStorage.dhartiLang=select.value;location.reload()}
document.documentElement.lang=locales[select.value]
function choice(method,i,title,text){
 return '<a class="choice '+method+'" href="signin.html?method='+method+'"><b>'+icon(i)+'</b><div><h3>'+tr(title)+'</h3><span>'+tr(text)+'</span></div>'+icon('arrow')+'</a>'
}
if(document.querySelector('#entry')){
document.querySelector('#entry').innerHTML=`
<section class="hero introduction"><div class="heroInner">
<small class="eyebrow">${icon('leaf')} ${tr('Farm equipment rentals|कृषि उपकरण किराए पर|ખેતીનાં સાધનો ભાડે|शेतीची उपकरणे भाड्याने')}</small>
<h1>${tr('The right machine.<br>Right on time.|सही मशीन।<br>सही समय पर।|યોગ્ય મશીન.<br>યોગ્ય સમયે.|योग्य यंत्र.<br>योग्य वेळी.')}</h1>
<p>${tr('Rent nearby equipment with an operator, delivered to your farm.|ऑपरेटर सहित मशीन अब आपके खेत तक।|ઓપરેટર સાથે મશીન તમારા ખેતર સુધી.|ऑपरेटरसह यंत्र थेट तुमच्या शेतात.')}</p>
</div></section>
<div class="chooser"><h2>${tr('How would you like to sign in?|आप कैसे साइन इन करेंगे?|તમે કેવી રીતે સાઇન ઇન કરશો?|तुम्ही कसे साइन इन कराल?')}</h2>
<div class="choices">
${choice('voice','call','Sign In Through AI Call|एआई कॉल से साइन इन|AI કૉલથી સાઇન ઇન|AI कॉलने साइन इन','Speak in your preferred language|अपनी भाषा में बात करें|તમારી ભાષામાં વાત કરો|तुमच्या भाषेत बोला')}
${choice('manual','user','Sign In Manually|खुद साइन इन करें|જાતે સાઇન ઇન કરો|स्वतः साइन इन करा','Verify by call, then type your details|कॉल से पुष्टि करके जानकारी भरें|કૉલથી ખાતરી કરી વિગતો ભરો|कॉलवर पडताळणी करून माहिती भरा')}
</div>
<a class="preview" href="farmer-dashboard.html?demo=1">${icon('eye')}${tr('Preview farmer dashboard|डैशबोर्ड देखें|ડેશબોર્ડ જુઓ|डॅशबोर्ड पहा')} ${icon('arrow')}</a></div>`
fetch('/api/auth/me').then(r=>{
  if(!r.ok)return
  const link=document.querySelector('#entry .preview')
  link.href='/farmer-dashboard.html'
  link.innerHTML=icon('user')+tr('Open my dashboard|मेरा डैशबोर्ड खोलें|મારું ડેશબોર્ડ ખોલો|माझे डॅशबोर्ड उघडा')+icon('arrow')
}).catch(()=>{})
}
