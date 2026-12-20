/* Browser client uses only anon key. Access is authorized by Supabase RLS/RPC. */
const cfg=window.KAWANI_CONFIG||{}, configured=!!(/^https:\/\//.test(cfg.supabaseUrl||'')&&cfg.supabaseAnonKey), root=(cfg.supabaseUrl||'').replace(/\/$/,'');
const StoreKey='kawani-demo-v1', AuthKey='kawani-auth-v1';
const API={session:null,demo:false,
 async call(path,{method='GET',body,auth=true,prefer}={}){if(!configured)throw Error('Cloud is not configured.');
const headers={'apikey':cfg.supabaseAnonKey,'Content-Type':'application/json'};if(auth&&this.session?.access_token){headers.Authorization='Bearer '+this.session.access_token}else if(!cfg.supabaseAnonKey.startsWith('sb_publishable_')){headers.Authorization='Bearer '+cfg.supabaseAnonKey}if(prefer)headers.Prefer=prefer;let res=await fetch(root+path,{method,headers,...(body!==undefined?{body:JSON.stringify(body)}:{})});let txt=await res.text(),data;try{data=txt?JSON.parse(txt):null}catch{data=txt}if(!res.ok)throw Error(data?.msg||data?.message||data?.error_description||data?.error||'Request failed ('+res.status+')');return data},
 async sign(mode,email,password){let path=mode==='register'?'/auth/v1/signup':'/auth/v1/token?grant_type=password';const s=await this.call(path,{method:'POST',auth:false,body:{email,password}});if(s.access_token){this.setSession(s);return s.user}return null},
 setSession(s){this.session=s;localStorage.setItem(AuthKey,JSON.stringify(s))},

 async resume(){if(!configured)return null;let parsed;try{parsed=JSON.parse(localStorage.getItem(AuthKey))}catch{}if(!parsed?.refresh_token)return null;try{const s=await this.call('/auth/v1/token?grant_type=refresh_token',{method:'POST',auth:false,body:{refresh_token:parsed.refresh_token}});this.setSession(s);return s.user}catch{localStorage.removeItem(AuthKey);this.session=null;return null}},
 async refresh(){if(this.demo||!this.session?.refresh_token)return;const s=await this.call('/auth/v1/token?grant_type=refresh_token',{method:'POST',auth:false,body:{refresh_token:this.session.refresh_token}});this.setSession(s)},
 async rpc(name,body={},auth=true){return this.call('/rest/v1/rpc/'+name,{method:'POST',body,auth})},
 async signout(){if(!this.demo&&this.session)try{await this.call('/auth/v1/logout',{method:'POST'})}catch{}localStorage.removeItem(AuthKey);this.session=null;this.demo=false},
 readDemo(){try{return JSON.parse(localStorage.getItem(StoreKey))||{profile:null,records:[],links:[],groups:[],shares:[],comments:[]}}catch{return {profile:null,records:[],links:[],groups:[],shares:[],comments:[]}}},
 writeDemo(s){localStorage.setItem(StoreKey,JSON.stringify(s))},
 async profile(user){if(this.demo)return this.readDemo().profile;const r=await this.call('/rest/v1/k_profiles?select=*&id=eq.'+encodeURIComponent(user.id));return r[0]||null},
 async saveProfile(user,profile){if(this.demo){let s=this.readDemo();s.profile=profile;this.writeDemo(s);return}await this.call('/rest/v1/k_profiles',{method:'POST',body:{id:user.id,data:profile},prefer:'resolution=merge-duplicates,return=minimal'})},
 async records(){if(this.demo)return this.readDemo().records;return await this.rpc('k_list_records')||[]},
 async saveRecord(r){if(this.demo){let s=this.readDemo(),i=s.records.findIndex(x=>x.id===r.id);if(i>=0)s.records[i]=r;else s.records.push(r);this.writeDemo(s);return r}return this.rpc('k_save_record',{p_id:r.id,p_kind:r.kind,p_data:r.data})},
 async removeRecord(id){if(this.demo){let s=this.readDemo();s.records=s.records.filter(r=>r.id!==id);s.comments=s.comments.filter(x=>x.record_id!==id);this.writeDemo(s);return}return this.rpc('k_delete_record',{p_id:id})},
 async comments(id){if(this.demo)return this.readDemo().comments.filter(x=>x.record_id===id);return this.rpc('k_list_comments',{p_id:id})},
 async addComment(id,body){if(this.demo){let s=this.readDemo();s.comments.push({id:uid(),record_id:id,author:'Demo user',body,created_at:now()});this.writeDemo(s);return}return this.rpc('k_comment',{p_id:id,p_body:body})},
 async groups(){if(this.demo)return this.readDemo().groups;return this.rpc('k_groups')},
 async createGroup(name,type){if(this.demo){let s=this.readDemo();s.groups.push({id:uid(),name,type,role:'owner'});this.writeDemo(s);return}return this.rpc('k_create_group',{p_name:name,p_type:type})},
 async inviteGroup(id,email){if(this.demo)throw Error('Inviting colleagues requires a configured cloud account.');return this.rpc('k_invite_group',{p_id:id,p_email:email})},
 async groupMembers(id){if(this.demo)return [];return this.rpc('k_group_members',{p_id:id})},
 async removeMember(id,userId){if(this.demo)return;return this.rpc('k_remove_member',{p_group:id,p_member:userId})},
 async share(id,email,permission,groupId=null){if(this.demo)throw Error('Sharing requires a configured cloud account.');return this.rpc('k_share_record',{p_id:id,p_email:email||null,p_perm:permission,p_group:groupId||null})},
 async shares(id){if(this.demo)return [];return this.rpc('k_record_shares',{p_id:id})},
 async revokeShare(id,shareId){if(this.demo)return;return this.rpc('k_revoke_share',{p_record:id,p_share:shareId})},
 async links(){if(this.demo)return this.readDemo().links;return this.rpc('k_links')},
 async saveLink(l){if(this.demo){let s=this.readDemo();let i=s.links.findIndex(x=>x.id===l.id);if(i>=0)s.links[i]=l;else s.links.push(l);this.writeDemo(s);return l}return this.rpc('k_save_link',{p_id:l.id,p_title:l.title,p_kind:l.kind,p_code:l.code||null,p_config:l.config,p_active:l.active})},
 async linkResults(id){if(this.demo)return [];return this.rpc('k_link_results',{p_id:id})},
 async guestLink(token,code){return this.rpc('k_guest_link',{p_token:token,p_code:code||null},false)},
 async guestSubmit(token,code,payload){return this.rpc('k_guest_submit',{p_token:token,p_code:code||null,p_payload:payload},false)},
 async canImport(){return this.demo?false:await this.rpc('k_can_import')},
 async importFlow(records){return this.rpc('k_import_flow',{p_records:records.map(r=>({id:r.id,kind:r.kind,data:r.data}))})}
};
