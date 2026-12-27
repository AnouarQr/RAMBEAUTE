/* GET: approved reviews of a product. POST: a new one, only with the number and phone of a delivered order; the owner approves it first. */
const{ready,rpc,phone,sameSite}=require('./_lib');
const text=(v,min,max)=>{const s=typeof v==='string'?v.replace(/[\u0000-\u001f\u007f]+/g,' ').trim():'';return s.length>=min&&s.length<=max?s:null},ID=/^[a-z0-9-]{1,40}$/;
module.exports=async(req,res)=>{res.setHeader('Cache-Control','no-store');const no=(s,error)=>res.status(s).json({error});
 if(req.method==='GET'){const p=String(req.query?.product||'');if(!ID.test(p))return no(400,'invalid');if(!ready())return no(503,'not_configured');
  try{const l=await rpc('product_reviews',{p_product:p});res.setHeader('Cache-Control','no-cache');res.setHeader('Vercel-CDN-Cache-Control','s-maxage=30, stale-while-revalidate=300');return res.status(200).json(l)}catch(e){console.error('reviews:',e.code||'',e.message);return no(502,'unavailable')}}
 if(req.method!=='POST'){res.setHeader('Allow','GET, POST');return no(405,'method')}if(!sameSite(req))return no(403,'origin');
 if(!String(req.headers['content-type']).startsWith('application/json')||+req.headers['content-length']>5000)return no(415,'type');
 let a;try{const b=req.body,r=String(b.reference||'').toUpperCase();a={p_reference:/^RL-[2-9A-Z]{6}$/.test(r)?r:null,p_phone:phone(b.phone),p_product:ID.test(b.product)?b.product:null,p_rating:[1,2,3,4,5].includes(b.rating)?b.rating:null,p_name:text(b.name,2,30),p_body:text(b.text??'',0,500)}}catch{}
 if(!a||Object.values(a).includes(null))return no(400,'invalid');if(!ready())return no(503,'not_configured');
 try{const s=await rpc('add_review',a);return s==='saved'?res.status(201).json({ok:true}):no(s==='not_found'?404:409,s)}catch(e){console.error('review not saved:',e.code||'',e.message);return no(502,'unavailable')}};
