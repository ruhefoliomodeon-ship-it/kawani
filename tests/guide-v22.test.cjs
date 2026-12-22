const vm=require('node:vm'),fs=require('node:fs'),assert=require('node:assert/strict'),path=require('node:path');
const root=path.join(__dirname,'..');
function harness({voice=true,from='profile',preview=false}={}){
 const mem=new Map(),els=new Map(),timers=new Map();let serial=0,current=null,clock=0;
 function element(id){if(!els.has(id)){let events={},attrs={},classes=new Set();els.set(id,{id,innerHTML:'',textContent:'',value:'',hidden:id==='voice-settings',disabled:false,href:'',attrs,events,classes,classList:{add:a=>classes.add(a),remove:a=>classes.delete(a),toggle:(a,v)=>v?classes.add(a):classes.delete(a)},addEventListener:(name,fn)=>events[name]=fn,setAttribute:(k,v)=>attrs[k]=v,querySelector:q=>element(id+q),focus(){},click(){events.click?.({target:this})}})}return els.get(id)}
 const speech={getVoices:()=>[{name:'Example Filipino Female Natural',lang:'fil-PH',voiceURI:'fil'},{name:'Example English Natural',lang:'en-US',voiceURI:'en'}],cancel(){current=null},speak(u){current=u;u.onstart?.()},addEventListener(){}};
 function Utterance(text){this.text=text}
 const fakeDate={now:()=>clock};
 const win={speechSynthesis:voice?speech:undefined,SpeechSynthesisUtterance:voice?Utterance:undefined,KAWANI_GUIDE_PREVIEW:preview,addEventListener(){}};
 const context=vm.createContext({console,window:win,URLSearchParams,location:{search:'?from='+from},document:{getElementById:element,querySelectorAll:()=>[],addEventListener(){},hidden:false},localStorage:{getItem:k=>mem.get(k)||null,setItem:(k,v)=>mem.set(k,v)},Date:fakeDate,setTimeout:(fn,ms)=>{const id=++serial;timers.set(id,{fn,ms});return id},clearTimeout:id=>timers.delete(id)});
 const run=s=>vm.runInContext(s,context);
 for(const f of ['guide-content.js','guide.js'])vm.runInContext(fs.readFileSync(path.join(root,'js',f),'utf8'),context,{filename:f});
 function set(id,v,evt='change'){const el=element(id);el.value=String(v);el.events[evt]({target:el})}
 function tick(){const t=timers.entries().next().value;if(!t)throw Error('Expected timer');timers.delete(t[0]);clock+=t[1].ms;t[1].fn()}
 function endVoice(){if(!current)throw Error('No active narration');clock+=4000;const u=current;u.onend?.();tick()}
 return {win,element,set,tick,endVoice,mem,timers,get utterance(){return current},click:id=>element(id).click(),run};
}
const a=harness();
const lessons=a.win.KAWANI_LESSONS;
const beats=lessons.flatMap(l=>l.beats);
assert.ok(lessons.length>=12);assert.ok(beats.length>=35);
for(const l of lessons){assert.ok(l.title&&l.points.length&&l.beats.length);for(const b of l.beats){assert.ok(b.tl&&b.en&&b.visual.title&&b.visual.type);assert.ok(b.tl.length>20&&b.en.length>20)}}
assert.equal(a.element('return-link').href,'index.html?view=profile');assert.match(a.element('caption').textContent,/Ako si KAWANI/);assert.ok(!a.utterance,'no autoplay');
a.click('play');assert.match(a.utterance.text,/Ako si KAWANI/);assert.equal(a.utterance.voice.voiceURI,'fil');assert.ok(a.element('host').classes.has('speaking'));
let stale=a.utterance;
a.click('play');assert.ok(!a.utterance);assert.equal(a.element('voice-state').textContent,'Paused');let before=a.element('progress-text').textContent;stale.onend();assert.equal(before,a.element('progress-text').textContent);
a.click('play');a.endVoice();assert.match(a.element('progress-text').textContent,/^2 \/ /);
a.set('language','en');assert.match(a.utterance.text,/Every school/);assert.equal(a.utterance.voice.voiceURI,'en');
a.click('sound');assert.ok(!a.utterance);assert.equal(a.element('sound-label').textContent,'Voice off');a.tick();assert.match(a.element('progress-text').textContent,/^3 \/ /);
a.click('play');a.click('next-chapter');assert.equal(a.element('current-chapter-text').textContent,'Create your account');
a.click('replay');assert.equal(a.element('current-chapter-text').textContent,'Create your account');
for(let i=0;i<beats.length;i++){a.set('timeline',i,'input');assert.ok(a.element('scene').innerHTML.includes(beats[i].visual.title.replace(/&/g,'&amp;').replace(/'/g,'&#39;'))||a.element('scene').innerHTML.includes(beats[i].visual.title));assert.ok(a.element('caption').textContent.length>20)}
a.set('timeline',beats.length-1,'input');a.click('play');a.tick();assert.equal(a.element('voice-state').textContent,'Guide complete');assert.equal(a.element('play-label').textContent,'Replay guide');
let b=harness({voice:false,from:'practice'});assert.equal(b.element('return-link').href,'index.html?practice=1&view=profile');assert.equal(b.element('voice').disabled,true);b.click('play');assert.equal(b.element('voice-state').textContent,'Captions only');b.tick();assert.match(b.element('progress-text').textContent,/^2 \/ /);
let c=harness({voice:true,preview:true});assert.ok(c.element('practice-top').hidden&&c.element('return-link').hidden);
console.log('PASS: '+lessons.length+' original chapters, '+beats.length+' bilingual steps; no autoplay; device voice selection; play/pause and stale events; chapter/step navigation; mute and caption fallback; end/replay; preview and profile/practice links.');
