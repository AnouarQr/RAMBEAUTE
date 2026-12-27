/* Products, delivery cities and settings for the shop. Cached for a few seconds so many visitors cost one database read. */
const{ready,rpc}=require('./_lib');
module.exports=async(req,res)=>{if(!['GET','HEAD'].includes(req.method)){res.setHeader('Allow','GET');return res.status(405).json({error:'method'})}
 if(!ready()){res.setHeader('Cache-Control','no-store');return res.status(503).json({error:'not_configured'})}
 try{const c=await rpc('catalog',{});res.setHeader('Cache-Control','no-cache');res.setHeader('Vercel-CDN-Cache-Control','s-maxage=10, stale-while-revalidate=30, stale-if-error=86400');res.status(200).json(c)}
 catch(e){console.error('catalog:',e.code||'',e.message);res.setHeader('Cache-Control','no-store');res.status(502).json({error:'unavailable'})}};
