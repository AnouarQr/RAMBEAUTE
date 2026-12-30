const path=require('node:path');
const fs=require('node:fs');
const{parseEnv}=require('node:util');

const root=path.join(__dirname,'..');
const sourceFile=path.join(root,'.env.local'),clientFile=path.join(root,'.env.client.local');
let source,target;
try{
 if(!fs.existsSync(sourceFile))throw Error('Source credentials file is missing. Create .env.local with this project’s SUPABASE_URL and SUPABASE_SECRET_KEY.');
 if(!fs.existsSync(clientFile))throw Error('Client credentials file is missing. Copy .env.client.example to .env.client.local, fill in the client project’s SUPABASE_URL and SUPABASE_SECRET_KEY, then run this command again.');
 process.loadEnvFile(sourceFile);
 source={url:process.env.SUPABASE_URL,key:process.env.SUPABASE_SECRET_KEY};
 const clientEnv=parseEnv(fs.readFileSync(clientFile,'utf8'));
 target={url:clientEnv.SUPABASE_URL,key:clientEnv.SUPABASE_SECRET_KEY};
}catch(e){console.error(e.message);process.exit(1)}
const apply=process.argv.includes('--apply'),confirmAt=process.argv[process.argv.indexOf('--confirm-target')+1];
const normalize=u=>{try{return new URL(u).origin}catch{return''}},host=u=>{try{return new URL(u).host}catch{return'(invalid URL)'}};
if(!source.url||!source.key||!target.url||!target.key)throw Error('Set SUPABASE_URL and SUPABASE_SECRET_KEY in .env.local (source) and .env.client.local (client).');
if(normalize(source.url)===normalize(target.url))throw Error('Source and client URLs are identical; refusing to copy into the same project.');
if(apply&&confirmAt!==host(target.url))throw Error(`For safety, pass --confirm-target ${host(target.url)} to confirm the destination.`);
const headers=project=>({apikey:project.key,Authorization:`Bearer ${project.key}`});
async function request(project,route,options={}){const r=await fetch(project.url+route,{...options,headers:{...headers(project),...options.headers}});if(!r.ok){const detail=(await r.text()).slice(0,300);if(r.status===404&&detail.includes('PGRST205')&&route.includes('/products'))throw Error(`The ${project===source?'source':'client'} project (${host(project.url)}) is missing public.products. Set up that project with supabase/1-schema.sql through supabase/9-cosmetics-electronics-only.sql, then retry.`);if(project===target&&r.status===403&&detail.includes('42501'))throw Error(`The client service role cannot write products. In the CLIENT project's Supabase SQL Editor, run: GRANT INSERT, UPDATE, DELETE ON public.products TO service_role; Then retry the same copy command. Revoke these temporary grants after the transfer.`);throw Error(`Supabase request failed (${r.status}) at ${host(project.url)}: ${detail}`)}return r}
const publicPhoto=(url,base)=>{try{const u=new URL(url);if(u.origin!==normalize(base))return null;const prefix='/storage/v1/object/public/photos/';if(!u.pathname.startsWith(prefix))return null;const key=decodeURIComponent(u.pathname.slice(prefix.length));if(!key||key.includes('..'))throw Error('Unsafe photo path');return{key,url:u.href}}catch(e){if(e.message==='Unsafe photo path')throw e;return null}};
async function copyPhoto(key){const encoded=key.split('/').map(encodeURIComponent).join('/'),from=`${source.url}/storage/v1/object/public/photos/${encoded}`,got=await fetch(from,{headers:headers(source)});if(!got.ok)throw Error(`Could not download a product photo (${got.status}) from the source project.`);const body=Buffer.from(await got.arrayBuffer()),type=got.headers.get('content-type')||'application/octet-stream';await request(target,`/storage/v1/object/photos/${encoded}`,{method:'POST',headers:{'Content-Type':type,'Cache-Control':'public, max-age=31536000','x-upsert':'true'},body});return`${target.url}/storage/v1/object/public/photos/${encoded}`}
async function main(){
 const sourceRows=await(await request(source,'/rest/v1/products?select=*&order=position.asc,created_at.asc')).json();
 const targetRows=await(await request(target,'/rest/v1/products?select=id')).json();
 const targetReviews=await(await request(target,'/rest/v1/reviews?select=product_id')).json();
 if(!Array.isArray(sourceRows)||!sourceRows.length)throw Error('The source project has no products; refusing to replace the client catalog with an empty catalog.');
 const ids=new Set(),photoKeys=new Set();let externalPhotos=0;
 for(const p of sourceRows){
  if(!/^[a-z0-9-]{1,40}$/.test(p.id)||ids.has(p.id))throw Error('Source catalog has an invalid or duplicate product ID.');
  ids.add(p.id);
  if(!Number.isInteger(p.category)||p.category<0||p.category>5)throw Error(`Product ${p.id} has a category outside 0–5. Run the cosmetics/electronics migration on the source first.`);
  if(!Array.isArray(p.photos))throw Error(`Product ${p.id} has invalid photo data.`);
  for(const photo of p.photos){const s=publicPhoto(photo,source.url);if(s){photoKeys.add(s.key);if(/-l\.(?:webp|jpe?g)$/i.test(s.key))photoKeys.add(s.key.replace(/-l\.(webp|jpe?g)$/i,'-s.$1'))}else if(/^https?:\/\//i.test(photo))externalPhotos++}
 }
 if(targetReviews.length)throw Error(`The client project has ${targetReviews.length} review(s) linked to its current catalog. Resolve/export those reviews before replacing products; nothing was changed.`);
 console.log(`Source: ${host(source.url)} — ${sourceRows.length} products`);
 console.log(`Client: ${host(target.url)} — ${targetRows.length} current products`);
 console.log(`Stored photo files to copy: ${photoKeys.size}; external photos left unchanged: ${externalPhotos}`);
 if(!apply){console.log('Dry run only; client data was not changed.');return}
 const moved=new Map();
 for(const key of photoKeys){
  try{moved.set(key,await copyPhoto(key))}
  catch(e){if(/-s\.(?:webp|jpe?g)$/i.test(key)&&/download a product photo \(404\)/.test(e.message))continue;throw e}
 }
 const rows=sourceRows.map(p=>({...p,photos:p.photos.map(photo=>{const s=publicPhoto(photo,source.url);return s?moved.get(s.key)||`${target.url}/storage/v1/object/public/photos/${s.key.split('/').map(encodeURIComponent).join('/')}`:photo})}));
 await request(target,'/rest/v1/products?on_conflict=id',{method:'POST',headers:{'Content-Type':'application/json','Prefer':'resolution=merge-duplicates,return=minimal'},body:JSON.stringify(rows)});
 const keep=[...ids].map(id=>`"${id}"`).join(',');
 await request(target,`/rest/v1/products?id=not.in.(${encodeURIComponent(keep)})`,{method:'DELETE',headers:{Prefer:'return=minimal'}});
 const after=await(await request(target,'/rest/v1/products?select=id')).json();
 if(after.length!==sourceRows.length||after.some(p=>!ids.has(p.id)))throw Error('Post-copy verification failed: client product IDs do not match the source catalog.');
 console.log(`Copied and verified ${after.length} products. Client settings, orders, reviews, and old storage files were left untouched.`);
}
main().catch(e=>{console.error(e.message);process.exitCode=1});
