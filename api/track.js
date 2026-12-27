/* Where is my order? The order number and its phone must both match; the answer holds no name, phone or address. */
const{ready,rpc,phone,sameSite}=require('./_lib');
module.exports=async(req,res)=>{res.setHeader('Cache-Control','no-store');const no=(s,error)=>res.status(s).json({error});
 if(req.method!=='POST'){res.setHeader('Allow','POST');return no(405,'method')}if(!sameSite(req))return no(403,'origin');
 if(!String(req.headers['content-type']).startsWith('application/json')||+req.headers['content-length']>1000)return no(415,'type');
 let r,p;try{r=String(req.body.reference||'').toUpperCase().trim();p=phone(req.body.phone)}catch{}
 if(!/^RL-[2-9A-Z]{6}$/.test(r||'')||!p)return no(400,'invalid');if(!ready())return no(503,'not_configured');
 try{const o=await rpc('track_order',{p_reference:r,p_phone:p});return o?res.status(200).json(o):no(404,'not_found')}
 catch(e){console.error('tracking:',e.code||'',e.message);return no(502,'unavailable')}};
