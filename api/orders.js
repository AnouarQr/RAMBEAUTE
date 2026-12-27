/* Receives an order from the form. Names and prices come from products.js, never from the browser. */
const P=require('../public/products.js'),{ready,rpc,hashIp,reference}=require('./_lib');
const text=(v,min,max)=>{const s=typeof v==='string'?v.replace(/[\u0000-\u001f\u007f]+/g,' ').trim():'';return s.length>=min&&s.length<=max?s:null};
function phone(v){if(typeof v!=='string'||v.length>30)return null;const m=v.replace(/[٠-٩]/g,d=>d.charCodeAt(0)-1632).replace(/[^\d+]/g,'').match(/^(?:\+212|00212|212|0)0?([5-7]\d{8})$/);return m?'0'+m[1]:null}
function read(b){if(!b||typeof b!=='object'||b.website||!Array.isArray(b.items)||!b.items.length||b.items.length>20)return null;const c=b.customer||{},n={};
 for(const i of b.items){if(typeof i?.id!=='string'||!Object.hasOwn(P,i.id)||!Number.isInteger(i.quantity)||i.quantity<1||i.quantity>10)return null;n[i.id]=(n[i.id]||0)+i.quantity;if(n[i.id]>10)return null}
 const o={p_key:text(b.key,8,64),p_name:text(c.name,3,80),p_phone:phone(c.phone),p_city:text(c.city,2,60),p_address:text(c.address,5,200)};if(Object.values(o).includes(null))return null;
 const items=Object.entries(n).map(([id,quantity])=>({id,name_ar:P[id][0],name_fr:P[id][1],price:P[id][2],quantity}));
 return{...o,p_lang:b.lang==='fr'?'fr':'ar',p_items:items,p_total:items.reduce((s,i)=>s+i.price*i.quantity,0)}}
/* Optional alert to the owner. It holds no name, phone or address. */
async function notify(r,city){const{TELEGRAM_BOT_TOKEN:t,TELEGRAM_CHAT_ID:c}=process.env;if(!t||!c)return;await fetch(`https://api.telegram.org/bot${t}/sendMessage`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({chat_id:c,text:`طلب جديد ${r.reference}\n${r.total} درهم – ${city}`}),signal:AbortSignal.timeout(2500)}).catch(()=>console.error('alert failed'))}
module.exports=async(req,res)=>{res.setHeader('Cache-Control','no-store');const no=(s,error)=>res.status(s).json({error});
 if(req.method!=='POST'){res.setHeader('Allow','POST');return no(405,'method')}
 const from=req.headers.origin;if(from){let h='';try{h=new URL(from).host}catch{}if(h!==req.headers.host)return no(403,'origin')}
 if(!String(req.headers['content-type']).startsWith('application/json')||+req.headers['content-length']>20000)return no(415,'type');
 let o;try{o=read(req.body)}catch{}if(!o)return no(400,'invalid');if(!ready())return no(503,'not_configured');
 o.p_ip_hash=hashIp(String(req.headers['x-forwarded-for']||'').split(',')[0].trim()||'unknown');
 for(let i=0;i<4;i++)try{const r=await rpc('create_order',{...o,p_reference:reference()});if(r.created)await notify(r,o.p_city);return res.status(r.created?201:200).json({reference:r.reference,total:r.total})}
 catch(e){if(e.code==='23505')continue;if(e.message==='rate_limited')return no(429,'rate_limited');console.error('order not saved:',e.code||'',e.message);return no(502,'unavailable')}
 return no(502,'unavailable')};
