import {cp,rm,writeFile,readFile} from 'node:fs/promises';
const url=process.env.SUPABASE_URL?.trim(),key=process.env.SUPABASE_PUBLISHABLE_KEY?.trim();
if(!!url!==!!key)throw Error('Imposta entrambe le variabili Supabase.');
if(url&&!/^https:\/\/[\w.-]+\.supabase\.co\/?$/.test(url))throw Error('Project URL non valido.');
if(key){let valid=key.startsWith('sb_publishable_');if(key.startsWith('eyJ')){try{valid=JSON.parse(Buffer.from(key.split('.')[1],'base64url')).role==='anon'}catch{}}if(!valid)throw Error('Usa esclusivamente la chiave publishable o anon, MAI la service_role.');}
if(process.env.REQUIRE_CONFIG==='1'&&!url)throw Error('Configura SUPABASE_URL e SUPABASE_PUBLISHABLE_KEY nelle variabili GitHub.');
await rm('dist',{recursive:true,force:true});await cp('site','dist',{recursive:true});
if(url)await writeFile('dist/config.js',`export const config = ${JSON.stringify({url,key})};\n`);
// Ensure offline cache version changes whenever a deploy changes assets.
const sw=await readFile('dist/sw.js','utf8');await writeFile('dist/sw.js',sw.replace('ss-static-v1','ss-static-'+Date.now()));
await writeFile('dist/.nojekyll','');console.log('Build completata: dist/');
