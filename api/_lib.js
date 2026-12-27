const crypto=require('node:crypto');
const URL_=()=>(process.env.SUPABASE_URL||'').replace(/\/+$/,''),SECRET=()=>process.env.SUPABASE_SECRET_KEY||'';
const ready=()=>Boolean(URL_()&&SECRET()&&process.env.SUPABASE_PUBLISHABLE_KEY);
/* New sb_secret_ keys go in the apikey header only; the older keys need both headers. */
async function rpc(name,args){const k=SECRET(),h={'Content-Type':'application/json',apikey:k};if(!k.startsWith('sb_'))h.Authorization=`Bearer ${k}`;
 const r=await fetch(`${URL_()}/rest/v1/rpc/${name}`,{method:'POST',headers:h,body:JSON.stringify(args),signal:AbortSignal.timeout(8000)});const b=await r.json().catch(()=>null);
 if(!r.ok)throw Object.assign(new Error(b?.message||`database ${r.status}`),{code:b?.code});return b}
const hashIp=ip=>crypto.createHmac('sha256',SECRET()).update(ip).digest('hex').slice(0,32);
const AB='23456789ABCDEFGHJKMNPQRSTVWXYZ',reference=()=>'RL-'+Array.from({length:6},()=>AB[crypto.randomInt(AB.length)]).join('');
module.exports={URL_,ready,rpc,hashIp,reference};
