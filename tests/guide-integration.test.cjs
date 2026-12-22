const vm=require('node:vm'),fs=require('node:fs'),assert=require('node:assert/strict'),crypto=require('node:crypto'),path=require('node:path');
const root=path.join(__dirname,'..');
function make(search=''){
 const mem=new Map(),els=new Map(),node=k=>{if(!els.has(k))els.set(k,{innerHTML:'',textContent:'',open:false,hidden:false,classList:{add(){},remove(){}},showModal(){this.open=true},close(){this.open=false}});return els.get(k)};
 const loc={href:'https://sample.test/index.html'+search,search,hash:'',pathname:'/index.html',assign:url=>{loc.assigned=url}};
 const ctx=vm.createContext({console,crypto:crypto.webcrypto,structuredClone,Date,Intl,URL,URLSearchParams,TextEncoder,window:{KAWANI_CONFIG:{},scrollTo(){}},location:loc,history:{replaceState(){}},localStorage:{getItem:k=>mem.get(k)||null,setItem:(k,v)=>mem.set(k,v),removeItem:k=>mem.delete(k)},document:{querySelector:node,addEventListener(){}},setTimeout:()=>0,clearTimeout(){},setInterval(){},confirm:()=>true});
 for(const f of ['icons.js','model.js','v2-model.js','backend.js','v2.js','app.js'])vm.runInContext(fs.readFileSync(path.join(root,'js',f),'utf8'),ctx,{filename:f});
 return {node,mem,loc,run:s=>vm.runInContext(s,ctx)}
}
(async()=>{
 const a=make();await new Promise(r=>setImmediate(r));assert.match(a.node('#app').innerHTML,/guide.html\?from=login/);assert.match(a.node('#app').innerHTML,/Watch Guided Demo/);assert.doesNotMatch(a.node('#app').innerHTML,/Explore demo/);
 const b=make('?practice=1');await new Promise(r=>setImmediate(r));assert.equal(b.run('API.demo'),true);assert.match(b.node('#app').innerHTML,/Set up your workspace/);
 b.mem.set('kawani-auth-v1','{"refresh_token":"placeholder-test"}');await b.run(`(async()=>{profile={...DEFAULT_PROFILE,name:'Sample',school:'Sample School',district:'Sample District'};await API.saveProfile(user,profile);route('profile')})()`);assert.match(b.node('#app').innerHTML,/guide.html\?from=practice/);assert.match(b.node('#app').innerHTML,/Exit practice/);await b.run("dispatch('signout',{dataset:{}})");assert.equal(b.mem.get('kawani-auth-v1'),'{"refresh_token":"placeholder-test"}');assert.equal(b.loc.assigned,'index.html');
 await a.run(`(async()=>{API.demo=true;await startDemo();profile={...DEFAULT_PROFILE,name:'Sample',school:'Sample School',district:'Sample District'};API.demo=false;route('profile')})()`);assert.match(a.node('#app').innerHTML,/guide.html\?from=profile/);assert.match(a.node('#app').innerHTML,/Guided Demo/);
 console.log('PASS: login opens guide; practice deep link opens separate local demo; Profile guide link handles cloud/practice; exit practice preserves saved cloud token.');
})().catch(e=>{console.error(e);process.exitCode=1});
