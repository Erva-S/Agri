const paths={
pin:'M20 10c0 6-8 12-8 12S4 16 4 10a8 8 0 1116 0 M15 10a3 3 0 11-6 0 3 3 0 016 0',
globe:'M22 12a10 10 0 11-20 0 10 10 0 0120 0M2 12h20M12 2q-9 10 0 20 9-10 0-20',
bell:'M5 10a7 7 0 0114 0c0 5 2 6 2 7H3c0-1 2-2 2-7M10 21h4',
down:'M6 9l6 6 6-6',arrow:'M4 12h16m-6-6 6 6-6 6',back:'M20 12H4m6-6-6 6 6 6',
call:'M4 3h4l2 5-3 3q2 4 6 6l3-3 5 2v4q0 2-4 1C9 19 5 15 3 7Q2 3 4 3ZM15 3q5 1 6 6m-6-2q2 0 2 2',
user:'M16 8a4 4 0 11-8 0 4 4 0 018 0M4 21a8 7 0 0116 0',
home:'M3 10l9-8 9 8v10H15v-7H9v7H3Z',
explore:'M22 12a10 10 0 11-20 0 10 10 0 0120 0M16 8l-2 6-6 2 2-6Z',
book:'M4 5h16v16H4zM8 3v4m8-4v4M4 10h16m-12 5h4',
search:'M17 10a7 7 0 11-14 0 7 7 0 0114 0m-2 5 6 6',
mic:'M9 5a3 3 0 016 0v7a3 3 0 01-6 0ZM5 10v2a7 7 0 0014 0v-2m-7 9v3',
leaf:'M12 22V10M12 15Q1 16 2 5q10 0 10 10M12 11Q11 2 22 2q1 9-10 9',
wheat:'M3 21 18 6m-11 11q-6-2-4-7 5 1 4 7 5-2 7 3-5 2-7-3m5-5q-5-1-4-7 5 1 4 7 5-2 7 3-5 2-7-3m4-4q-1-6 6-6 0 6-6 6',
plough:'M3 9h18M5 5l2 4m13 0-4 9h-5l3-9M9 9l-4 9H2',
bolt:'M13 2 4 14h7l-1 8 10-13h-8z',
check:'M4 12l5 5L20 6',close:'M5 5l14 14M19 5 5 19',
plus:'M12 4v16M4 12h16',heart:'M12 21 4 13C-3 5 7 0 12 7 17 0 27 5 20 13Z',
shield:'M12 2 4 5v7q0 6 8 10 8-4 8-10V5ZM8 12l3 3 5-6',
filter:'M3 7h4m4 0h10M3 17h10m4 0h4M7 5h4v4H7zM13 15h4v4h-4z',
headset:'M3 15v-3a9 9 0 0118 0v6q0 3-6 3h-3M3 12h4v6H3zM17 12h4v6h-4z',
sun:'M17 12a5 5 0 11-10 0 5 5 0 0110 0M12 1v2m0 18v2M1 12h2m18 0h2M4 4l2 2m12 12 2 2M4 20l2-2M18 6l2-2',
plot:'M2 7l7-4 6 4 7-4v14l-7 4-6-4-7 4ZM9 3v14m6-10v14',
clock:'M22 12a10 10 0 11-20 0 10 10 0 0120 0M12 6v6l4 2',
eye:'M1 12Q12-4 23 12 12 28 1 12M15 12a3 3 0 11-6 0 3 3 0 016 0'
}
const icon=(name)=>'<svg class="icon" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="'+paths[name]+'"/></svg>'
const brand='<a class="brand" href="/"><svg width="40" height="40" viewBox="0 0 44 44" aria-hidden="true"><rect width="44" height="44" rx="14" fill="#EEF3EC" stroke="#B9CDB8" stroke-width="1.5"/><path fill="#6F9075" d="M22 25Q20 8 36 8q0 16-14 17M20 24Q7 24 8 12q13 0 12 12"/><path d="M6 27q17-4 27 10M8 33q9-3 15 5M26 27l11-3M32 31l5-1" fill="none" stroke="#6F9075" stroke-width="2.2" stroke-linecap="round"/></svg>Dharti<span>Rental</span></a>'
const locales=['en-IN','hi-IN','gu-IN','mr-IN']
const langs=['English','हिन्दी','ગુજરાતી','मराठी']
const langOptions=()=>langs.map((name,i)=>'<option value="'+i+'">'+name+'</option>').join('')
function langControl(){return '<label class="language">'+icon('globe')+'<select aria-label="Language" id="lang">'+langOptions()+'</select>'+icon('down')+'</label>'}
const tr=s=>s.split('|')[Number(localStorage.dhartiLang)||0]||s.split('|')[0]
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
