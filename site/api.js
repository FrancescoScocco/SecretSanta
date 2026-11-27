import {config} from './config.js';
const base=config.url.replace(/\/$/,'');
const key=config.key;
export const configured = /^https:\/\/[\w.-]+\.supabase\.co$/.test(base) && (key.startsWith('sb_publishable_') || key.startsWith('eyJ'));
const storageKey='secret-santa.session.'+base;
let pending;
function load(){try{return JSON.parse(localStorage.getItem(storageKey)||'null')}catch{return null}}
function save(data){if(!data.access_token||!data.refresh_token) throw Error('Sessione non valida.'); const s={access_token:data.access_token,refresh_token:data.refresh_token,expires_at:data.expires_at||Math.floor(Date.now()/1000)+(data.expires_in||3600)};localStorage.setItem(storageKey,JSON.stringify(s));return s;}
async function request(path,body,token){
 if(!configured) throw Error('Configura prima Supabase seguendo il README.');
 const headers={'Content-Type':'application/json',apikey:key}; if(token)headers.Authorization='Bearer '+token;
 let response; try{response=await fetch(base+path,{method:'POST',headers,body:JSON.stringify(body),cache:'no-store'});}catch{throw Error('Connessione non disponibile. Riprova.');}
 const data=await response.json().catch(()=>null);
 if(!response.ok){const e=Error(data?.message||data?.msg||data?.error_description||'Richiesta non riuscita.');e.status=response.status;throw e;}return data;
}
async function getSession(){let s=load();if(s&&s.expires_at>Date.now()/1000+60)return s;
 if(s){try{return save(await request('/auth/v1/token?grant_type=refresh_token',{refresh_token:s.refresh_token}));}catch(e){if(e.status===400||e.status===401){const newer=load();if(newer&&newer.refresh_token!==s.refresh_token)return newer;throw Error('Sessione scaduta: usa il codice di recupero da un altro browser o azzera la sessione dalle impostazioni.');}throw e;}}
 return save(await request('/auth/v1/signup',{data:{}}));}
export function session(){if(!pending){const work=()=>getSession();pending=(navigator.locks?.request?navigator.locks.request(storageKey,work):work()).finally(()=>pending=null);}return pending;}
export async function rpc(name,args={}){const s=await session();return request('/rest/v1/rpc/ss_'+name,args,s.access_token);}
export function hasSession(){return !!load()}
export function resetSession(){localStorage.removeItem(storageKey)}
