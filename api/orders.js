/* Receives an order from the form. The database adds names, prices, stock and delivery fee; the browser's are never used. */
const{ready,rpc,hashIp,reference,phone,sameSite}=require('./_lib');
const text=(v,min,max)=>{const s=typeof v==='string'?v.replace(/[\u0000-\u001f\u007f]+/g,' ').trim():'';return s.length>=min&&s.length<=max?s:null};
function read(b){if(!b||typeof b!=='object'||b.website||!Array.isArray(b.items)||!b.items.length||b.items.length>20)return null;const c=b.customer||{},n=Object.create(null);
 for(const i of b.items){if(typeof i?.id!=='string'||!/^[a-z0-9-]{1,40}$/.test(i.id)||!Number.isInteger(i.quantity)||i.quantity<1||i.quantity>10)return null;n[i.id]=(n[i.id]||0)+i.quantity;if(n[i.id]>10)return null}
 const o={p_key:text(b.key,8,64),p_name:text(c.name,3,80),p_phone:phone(c.phone),p_city:text(c.city,2,60),p_address:text(c.address,5,200)};if(Object.values(o).includes(null))return null;
 return{...o,p_lang:b.lang==='fr'?'fr':'ar',p_items:Object.entries(n).map(([id,quantity])=>({id,quantity}))}}
/* Optional alert to the owner. It includes the customer's name and city, but no phone or address. */
async function notify(r,name,city){const{TELEGRAM_BOT_TOKEN:t,TELEGRAM_CHAT_ID:c}=process.env;if(!t||!c)return;await fetch(`https://api.telegram.org/bot${t}/sendMessage`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({chat_id:c,text:`طلب جديد ${r.reference}\nالاسم: ${name}\nالمدينة: ${city}\n${r.total} درهم`}),signal:AbortSignal.timeout(2500)}).catch(()=>console.error('alert failed'))}
module.exports=async(req,res)=>{res.setHeader('Cache-Control','no-store');const no=(s,error)=>res.status(s).json({error});
 if(req.method!=='POST'){res.setHeader('Allow','POST');return no(405,'method')}
 if(!sameSite(req))return no(403,'origin');
 if(!String(req.headers['content-type']).startsWith('application/json')||+req.headers['content-length']>20000)return no(415,'type');
 let o;try{o=read(req.body)}catch{}if(!o)return no(400,'invalid');if(!ready())return no(503,'not_configured');
 o.p_ip_hash=hashIp(String(req.headers['x-forwarded-for']||'').split(',')[0].trim()||'unknown');
 for(let i=0;i<4;i++)try{const r=await rpc('place_order',{...o,p_reference:reference()});if(r.created)await notify(r,o.p_name,o.p_city);return res.status(r.created?201:200).json({reference:r.reference,total:r.total,fee:r.fee})}
 catch(e){if(e.code==='23505')continue;if(e.message==='rate_limited'){res.setHeader('Retry-After','3600');return no(429,e.message)}if(e.message==='sold_out')return no(409,e.message);console.error('order not saved:',e.code||'',e.message);return no(502,'unavailable')}
 return no(502,'unavailable')};
