const crypto=require('node:crypto');
const URL_=()=>(process.env.SUPABASE_URL||'').replace(/\/+$/,''),SECRET=()=>process.env.SUPABASE_SECRET_KEY||'';
const ready=()=>Boolean(URL_()&&SECRET()&&process.env.SUPABASE_PUBLISHABLE_KEY);
/* New sb_secret_ keys go in the apikey header only; the older keys need both headers. */
async function rpc(name,args){const k=SECRET(),h={'Content-Type':'application/json',apikey:k};if(!k.startsWith('sb_'))h.Authorization=`Bearer ${k}`;
 const r=await fetch(`${URL_()}/rest/v1/rpc/${name}`,{method:'POST',headers:h,body:JSON.stringify(args),signal:AbortSignal.timeout(8000)});const b=await r.json().catch(()=>null);
 if(!r.ok)throw Object.assign(new Error(b?.message||`database ${r.status}`),{code:b?.code});return b}
const hashIp=ip=>crypto.createHmac('sha256',SECRET()).update(ip).digest('hex').slice(0,32);
const AB='23456789ABCDEFGHJKMNPQRSTVWXYZ',reference=()=>'RL-'+Array.from({length:6},()=>AB[crypto.randomInt(AB.length)]).join('');
function phone(v){if(typeof v!=='string'||v.length>30)return null;const m=v.replace(/[٠-٩]/g,d=>d.charCodeAt(0)-1632).replace(/[^\d+]/g,'').match(/^(?:\+212|00212|212|0)0?([5-7]\d{8})$/);return m?'0'+m[1]:null}
const sameSite=req=>{const from=req.headers.origin;if(!from)return true;try{return new URL(from).host===req.headers.host}catch{return false}};
/* The address the visitor used, for full links. Anything odd falls back to the main one. */
const siteOf=req=>{const h=String(req.headers['x-forwarded-host']||req.headers.host||'');return/^(127\.0\.0\.1|localhost)(:\d+)?$/.test(h)?'http://'+h:'https://'+(/^[a-z0-9.-]+\.[a-z]{2,}$/i.test(h)?h:'ramluxe.vercel.app')};
/* One database read serves everyone for five seconds, even if somebody keeps changing the address to avoid the host's cache. */
let kept=null,keptAt=0;const HOLD=()=>process.env.VERCEL?5000:0;
function catalog(){if(kept&&Date.now()-keptAt<HOLD())return kept;keptAt=Date.now();const p=kept=rpc('catalog',{});p.catch(()=>{if(kept===p)kept=null});return p}
/* Changes when the product's main photo changes */
const photoKey=p=>crypto.createHash('sha1').update(p.photos[0]||'').digest('hex').slice(0,8);
module.exports={catalog,photoKey,siteOf,URL_,ready,rpc,hashIp,reference,phone,sameSite};
