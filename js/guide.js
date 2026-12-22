/* Standalone KAWANI player. No account, database or network API is used by this page. */
(function(){
'use strict';
const lessons=window.KAWANI_LESSONS;
if(!Array.isArray(lessons)||!lessons.length)return;
const $=id=>document.getElementById(id), esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
const iconPaths={
 back:'<path d="m12 19-7-7 7-7M5 12h14"/>',right:'<path d="m10 6 6 6-6 6"/>',play:'<path d="m9 5 11 7-11 7z"/>',pause:'<path d="M8 5v14m8-14v14" stroke-width="3"/>','skip-back':'<path d="M5 5v14m14-14-11 7 11 7z"/>','skip-forward':'<path d="M19 5v14M5 5l11 7-11 7z"/>',refresh:'<path d="M20 11a8 8 0 1 0-3 7M20 3v8h-8"/>',volume:'<path d="M3 9h4l5-4v14l-5-4H3zM16 8a6 6 0 0 1 0 8m3-11a10 10 0 0 1 0 14"/>',mute:'<path d="M3 9h4l5-4v14l-5-4H3zm13 1 5 5m0-5-5 5"/>',mic:'<rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 10v2a7 7 0 0 0 14 0v-2M12 19v3m-3 0h6"/>',settings:'<circle cx="12" cy="12" r="3"/><path d="m10 3 4 0 1 3 2 1 3 0 2 4-2 2v2l1 3-3 3-3-1-2 1-1 2h-4l-1-3-2-1-3 0-2-4 2-2v-2l-1-3 3-3 3 1z"/>',
 home:'<path d="m3 10 9-7 9 7v10h-6v-6H9v6H3z"/>',user:'<circle cx="12" cy="8" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>',tasks:'<rect x="4" y="3" width="16" height="18" rx="3"/><path d="m7 9 2 2 4-4m-6 9h10"/>',wallet:'<rect x="3" y="5" width="18" height="15" rx="3"/><path d="M21 11h-6a2 2 0 0 0 0 4h6m-3-2h.01"/>',coins:'<ellipse cx="9" cy="5" rx="6" ry="3"/><path d="M3 5v5c0 4 12 4 12 0V5M3 10v5c0 4 12 4 12 0v-5"/><ellipse cx="15" cy="17" rx="6" ry="3"/>',truck:'<path d="M3 5h11v12H3zm11 5h4l3 4v3h-7"/><circle cx="6" cy="18" r="2"/><circle cx="18" cy="18" r="2"/>',spaces:'<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>',grid:'<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>',file:'<path d="M5 3h9l5 5v13H5zM14 3v5h5m-11 5h8m-8 4h8"/>',folder:'<path d="M3 7a2 2 0 0 1 2-2h5l2 3h7a2 2 0 0 1 2 2v10H3z"/>',calendar:'<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4m10-4v4M3 10h18"/>',link:'<path d="m10 13 4-4m-5 6-2 2a4 4 0 1 1-5-6l4-4a4 4 0 0 1 5 0m2 2 2-2a4 4 0 1 1 6 5l-4 4a4 4 0 0 1-5 0"/>',card:'<rect x="2" y="5" width="20" height="14" rx="3"/><circle cx="7" cy="10" r="2"/><path d="M4 15h6m4-5h5m-5 4h5"/>',growth:'<path d="M3 20h18M6 16v-4m6 4V8m6 8V4M4 8l7-5 7 1"/>',folder2:'<path d="M3 3h8l2 4h8v14H3z"/>',shield:'<path d="m12 3 8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6zM8 12l3 3 5-6"/>',lock:'<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/>',mail:'<rect x="3" y="5" width="18" height="14" rx="2"/><path d="m4 7 8 6 8-6"/>',check:'<path d="m5 12 4 4L19 6"/>',school:'<path d="M3 21h18M4 21V9l8-6 8 6v12M9 21v-6h6v6M10 10h4"/>',package:'<path d="m3 7 9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10"/>',clipboard:'<rect x="5" y="5" width="14" height="16" rx="2"/><rect x="8" y="3" width="8" height="4" rx="1"/><path d="m8 12 2 2 4-4m-6 8h8"/>',edit:'<path d="m5 16 10-10 4 4-10 10H5zM14 7l4 4"/>',pin:'<path d="M12 22s7-6 7-13a7 7 0 1 0-14 0c0 7 7 13 7 13z"/><circle cx="12" cy="9" r="2"/>',camera:'<path d="M3 7h4l2-3h6l2 3h4v13H3z"/><circle cx="12" cy="13" r="4"/>',inbox:'<path d="M3 4h18v16H3zM3 13h5l2 3h4l2-3h5"/>',people:'<circle cx="9" cy="8" r="3"/><path d="M3 21v-3a6 6 0 0 1 12 0v3m2-16a3 3 0 0 1 0 6m-1 3a5 5 0 0 1 5 5v2"/>',book:'<path d="M12 6C9 3 5 3 2 4v16c4-1 7 0 10 2 3-2 6-3 10-2V4c-3-1-7-1-10 2zM12 6v16"/>',briefcase:'<rect x="3" y="7" width="18" height="14" rx="2"/><path d="M8 7V3h8v4M3 12h18"/>',computer:'<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M12 17v4m-5 0h10"/>',target:'<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1"/>',journal:'<rect x="4" y="3" width="16" height="18" rx="2"/><path d="M8 3v18m3-13h6m-6 4h6m-6 4h4"/>',download:'<path d="M12 3v12m-5-5 5 5 5-5M4 17v4h16v-4"/>',print:'<path d="M6 9V3h12v6M6 18H3V9h18v9h-3"/><rect x="6" y="14" width="12" height="7" rx="1"/>',share:'<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="m9 10 6-3m-6 7 6 3"/>',scan:'<path d="M3 8V3h5m8 0h5v5m0 8v5h-5m-8 0H3v-5M7 7h4v4H7zm6 0h4v4h-4zm-6 6h4v4H7zm6 0h2v2h2v2h-4z"/>'
};
const icon=k=>'<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">'+(iconPaths[k]||iconPaths.file)+'</svg>';
document.querySelectorAll('[data-icon]').forEach(el=>el.innerHTML=icon(el.dataset.icon));
const steps=[],starts=[];
lessons.forEach((l,chapter)=>{starts[chapter]=steps.length;l.beats.forEach((beat,part)=>steps.push({chapter,part,beat}))});
const KEY='kawani-guide-progress-v1';
let saved={};try{saved=JSON.parse(localStorage.getItem(KEY)||'{}')||{}}catch{}
let pos=Number.isInteger(saved.pos)&&saved.pos>=0&&saved.pos<steps.length?saved.pos:0,lang=saved.lang==='en'?'en':'tl',rate=[.85,1,1.15].includes(saved.rate)?saved.rate:1,voiceId=typeof saved.voice==='string'?saved.voice:'',muted=saved.muted===true,completed=new Set(Array.isArray(saved.completed)?saved.completed.filter(x=>lessons.some(l=>l.id===x)):[]);
let playing=false,finished=false,generation=0,timer=null,utterance=null,voices=[],speech=null,failedAudio=false;
try{speech=window.speechSynthesis||null}catch{}
const hasSpeech=!!(speech&&typeof window.SpeechSynthesisUtterance==='function');
function persist(){try{localStorage.setItem(KEY,JSON.stringify({pos,lang,rate,voice:voiceId,muted,completed:[...completed]}))}catch{}}
function setLinks(){const q=new URLSearchParams(location.search),from=q.get('from');$('return-link').href=from==='profile'?'index.html?view=profile':from==='practice'?'index.html?practice=1&view=profile':'index.html';$('return-link').setAttribute('aria-label',from==='profile'?'Return to your profile':'Back to KAWANI');if(window.KAWANI_GUIDE_PREVIEW){$('return-link').hidden=true;$('practice-top').hidden=true;$('practice-bottom').hidden=true}}
function screen(s){const cls=i=>i===s.active?' active':'',style=i=>' style="--i:'+i+'"';let body='';
 if(s.type==='tiles'){body='<div class="scene-tile-grid">'+s.items.map((x,i)=>'<div class="scene-tile'+cls(i)+'"'+style(i)+'><span class="tile-icon">'+icon(x.icon)+'</span><span>'+esc(x.label)+'</span></div>').join('')+'</div>'}
 else if(s.type==='rows'){body=s.items.map((x,i)=>'<div class="scene-row'+cls(i)+'"'+style(i)+'><span class="row-icon">'+icon(x.icon)+'</span><span class="row-text">'+esc(x.label)+(x.sub?'<small>'+esc(x.sub)+'</small>':'')+'</span>'+(x.tag?'<span class="tag">'+esc(x.tag)+'</span>':'')+'</div>').join('')}
 else if(s.type==='flow'){body='<div class="scene-flow">'+s.items.map((x,i)=>'<div class="flow-step'+cls(i)+'"'+style(i)+'><span class="step-dot">'+icon(i<s.active?'check':i===s.active?'right':'file')+'</span><span>'+esc(x.label)+'</span>'+(x.sub?'<span class="secondary">'+esc(x.sub)+'</span>':'')+'</div>').join('')+'</div>'}
 else if(s.type==='stats'){body='<div class="scene-stats">'+s.items.map((x,i)=>'<div class="stat'+cls(i)+'"'+style(i)+'><small>'+esc(x.label)+'</small><strong>'+esc(x.value)+'</strong></div>').join('')+'</div>'}
 else if(s.type==='card'){body='<div class="scene-card-example"><div class="card-example-info"><h3>Alex Example</h3><p>Administrative Assistant</p><p>Sample Central Elementary School</p><small>Mobile · +63 9XX XXX XXXX</small><small>Email · alex@example.test</small><small>Facebook · Alex Example</small></div><div class="card-example-qr">'+icon('scan')+'<span>Embedded QR illustration</span></div></div>'}
 if(s.button)body+='<div class="scene-button" aria-hidden="true">'+icon('check')+esc(s.button)+'</div>';
 if(s.note)body+='<div class="scene-note">'+esc(s.note)+'</div>';
 return '<div class="scene-head"><span class="scene-icon">'+icon(s.icon)+'</span><span>'+esc(s.title)+'</span></div><div class="scene-body">'+body+'</div>';
}
function updateControls(){
 $('play-label').textContent=playing?'Pause':finished?'Replay guide':'Play';
 $('play').querySelector('[data-icon]').innerHTML=icon(playing?'pause':'play');
 $('play').setAttribute('aria-label',playing?'Pause narration':finished?'Replay guide':'Play narration');
 $('prev').disabled=pos===0;$('next').disabled=pos===steps.length-1;$('next-chapter').disabled=steps[pos].chapter===lessons.length-1;
 $('sound').setAttribute('aria-pressed',String(!muted));$('sound-label').textContent=muted?'Voice off':'Voice on';$('sound').querySelector('[data-icon]').innerHTML=icon(muted?'mute':'volume');
}
function renderChapters(){
 const current=steps[pos].chapter;
 $('chapter-count').textContent=completed.size+' / '+lessons.length+' complete';
 $('chapter-list').innerHTML=lessons.map((l,i)=>'<button type="button" class="chapter-button'+(i===current?' active':'')+'" data-chapter="'+i+'" '+(i===current?'aria-current="step"':'')+'><span class="chapter-icon">'+icon(l.icon)+'</span><span class="chapter-name">'+esc(l.title)+'<span>'+esc(l.role)+' </span></span>'+(completed.has(l.id)?'<span class="chapter-done" aria-label="Completed">'+icon('check')+'</span>':'')+'</button>').join('');
}
function render(){
 const {chapter,beat}=steps[pos],l=lessons[chapter];
 $('current-chapter-text').textContent=l.title;$('lesson-title').textContent=l.title;
 $('lesson-points').innerHTML=l.points.map(p=>'<li>'+icon('check')+'<span>'+esc(p)+'</span></li>').join('');
 $('caption').textContent=beat[lang];$('caption').lang=lang==='tl'?'fil':'en';
 $('scene-kicker').textContent=l.role;$('scene').innerHTML=screen(beat.visual);
 $('timeline').max=String(steps.length-1);$('timeline').value=String(pos);
 $('timeline').setAttribute('aria-valuetext','Step '+(pos+1)+' of '+steps.length+': '+l.title);
 $('progress-text').textContent=(pos+1)+' / '+steps.length;$('percent-text').textContent=Math.round(pos/Math.max(steps.length-1,1)*100)+'%';
 $('host').classList.toggle('celebrate',l.id==='practice');renderChapters();updateControls();persist();
}
function status(s){$('voice-state').textContent=s}
function stopCurrent(){generation++;if(timer!==null){clearTimeout(timer);timer=null}if(hasSpeech){try{speech.cancel()}catch{}}utterance=null;$('host').classList.remove('speaking')}
function duration(text){return Math.max(2800, text.trim().split(/\s+/).length*455/rate+750)}
function finish(expected){
 if(expected!==generation||!playing)return;
 const current=steps[pos];if(current.part===lessons[current.chapter].beats.length-1)completed.add(lessons[current.chapter].id);
 stopCurrent();if(pos>=steps.length-1){playing=false;finished=true;status('Guide complete');render();return}
 pos++;render();playBeat();
}
function schedule(expected,ms){if(timer!==null)clearTimeout(timer);timer=setTimeout(()=>finish(expected),Math.max(100,ms))}
function sortedVoices(){return [...voices].sort((a,b)=>voiceScore(b)-voiceScore(a)||a.name.localeCompare(b.name))}
function voiceScore(v){const language=String(v.lang||'').toLowerCase(),name=String(v.name||'');let n=0;if(lang==='tl'){if(/^(fil|tl)(-|$)/.test(language))n+=120;else if(language==='en-ph')n+=85;else if(/^en/.test(language))n+=35}else{if(language==='en-ph')n+=85;else if(/^en/.test(language))n+=70}if(/natural|enhanced|premium|neural|online/i.test(name))n+=20;if(/female|samantha|aria|jenny|ava|michelle|zira|sonia|karen|victoria|blessica/i.test(name))n+=12;if(v.default)n+=4;return n}
function selectedVoice(){if(voiceId){let x=voices.find(v=>v.voiceURI===voiceId);if(x)return x}return sortedVoices().find(v=>lang==='tl'?/^(fil|tl|en)(-|$)/i.test(v.lang||''):/^en(-|$)/i.test(v.lang||''))||null}
function loadVoices(){try{voices=hasSpeech?speech.getVoices():[]}catch{voices=[]}const sel=$('voice');sel.innerHTML='<option value="">Automatic (best available)</option>'+sortedVoices().map(v=>'<option value="'+esc(v.voiceURI)+'">'+esc(v.name+' — '+v.lang)+'</option>').join('');sel.value=voices.some(v=>v.voiceURI===voiceId)?voiceId:'';if(!hasSpeech){$('voice-note').textContent='Narration is unavailable in this browser. Play will advance with timed captions.';sel.disabled=true}else{$('voice-note').textContent='Choose a device voice you like. Voice quality and Filipino availability vary by browser. Playback uses timed captions if narration is unavailable.'}}
function playBeat(){
 stopCurrent();if(!playing)return;
 const expected=generation,text=steps[pos].beat[lang],ms=duration(text);
 updateControls();status(muted?'Captions only':'Starting narration');
 if(muted||!hasSpeech||failedAudio){status(muted?'Voice muted':'Captions only');schedule(expected,ms);return}
 const began=Date.now();
 try{
  const u=new window.SpeechSynthesisUtterance(text);utterance=u;const choice=selectedVoice();if(choice)u.voice=choice;u.lang=choice?.lang||(lang==='tl'?'fil-PH':'en-PH');u.rate=rate;u.pitch=1.03;u.volume=1;
  u.onstart=()=>{if(expected!==generation||!playing)return;$('host').classList.add('speaking');status('Narrating');schedule(expected,ms*2.4+8000)};
  u.onend=()=>{if(expected!==generation||!playing)return;$('host').classList.remove('speaking');utterance=null;const elapsed=Date.now()-began;if(elapsed<1000){failedAudio=true;status('Captions only');schedule(expected,Math.max(250,ms-elapsed))}else{schedule(expected,400)}};
  u.onerror=()=>{if(expected!==generation||!playing)return;$('host').classList.remove('speaking');utterance=null;failedAudio=true;status('Captions only');schedule(expected,Math.max(900,ms-(Date.now()-began)))};
  timer=setTimeout(()=>{if(expected!==generation||!playing)return;stopCurrent();failedAudio=true;status('Captions only');schedule(generation,ms)},5000);speech.speak(u);
 }catch{failedAudio=true;status('Captions only');schedule(expected,ms)}
}
function pause(){if(!playing)return;playing=false;stopCurrent();status('Paused');updateControls();persist()}
function togglePlay(){if(playing){pause();return}if(finished){pos=0;finished=false;render()}playing=true;failedAudio=false;playBeat()}
function seek(n){const next=Math.min(steps.length-1,Math.max(0,Number(n)||0));stopCurrent();pos=Math.floor(next);finished=false;render();if(playing)playBeat();else status('Ready')}
function refreshPlayback(){failedAudio=false;persist();render();if(playing)playBeat();else status('Ready')}
$('play').addEventListener('click',togglePlay);
$('prev').addEventListener('click',()=>seek(pos-1));$('next').addEventListener('click',()=>seek(pos+1));
$('replay').addEventListener('click',()=>seek(starts[steps[pos].chapter]));
$('next-chapter').addEventListener('click',()=>{const n=steps[pos].chapter+1;if(n<starts.length)seek(starts[n])});
$('timeline').addEventListener('input',e=>seek(Number(e.target.value)));
$('sound').addEventListener('click',()=>{muted=!muted;refreshPlayback()});
$('language').value=lang;$('language').addEventListener('change',e=>{lang=e.target.value==='en'?'en':'tl';voiceId='';loadVoices();refreshPlayback()});
$('rate').value=String(rate);$('rate').addEventListener('change',e=>{rate=[.85,1,1.15].includes(+e.target.value)?+e.target.value:1;refreshPlayback()});
$('voice').addEventListener('change',e=>{voiceId=e.target.value;refreshPlayback()});
$('chapter-list').addEventListener('click',e=>{const btn=e.target.closest('[data-chapter]');if(btn){const n=Number(btn.dataset.chapter);if(Number.isInteger(n)&&n>=0&&n<starts.length)seek(starts[n]);if(window.matchMedia?.('(max-width: 760px)').matches){$('stage').scrollIntoView({block:'start'});$('play').focus({preventScroll:true})}else $('chapter-list').querySelector('[data-chapter="'+n+'"]')?.focus({preventScroll:true})}});
$('voice-settings-button').addEventListener('click',()=>{const panel=$('voice-settings'),show=panel.hidden;panel.hidden=!show;$('voice-settings-button').setAttribute('aria-expanded',String(show))});
if(hasSpeech&&typeof speech.addEventListener==='function')speech.addEventListener('voiceschanged',loadVoices);
else if(hasSpeech)speech.onvoiceschanged=loadVoices;
document.addEventListener('visibilitychange',()=>{if(document.hidden)pause()});
window.addEventListener('pagehide',()=>{playing=false;stopCurrent();persist()});
setLinks();loadVoices();render();status('Ready');
})();
