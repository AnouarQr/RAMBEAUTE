/* /sitemap.xml: the product pages, for Google */
const{ready,rpc,siteOf}=require('./_lib');
module.exports=async(req,res)=>{let l=[];try{if(ready())l=(await rpc('catalog',{})).products}catch(e){console.error('sitemap:',e.message);res.statusCode=502;return res.end()}const at=siteOf(req);
 res.statusCode=200;res.setHeader('Content-Type','application/xml; charset=utf-8');res.setHeader('Vercel-CDN-Cache-Control','s-maxage=3600');
 res.end(`<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${['/',...l.flatMap(p=>[`/p/${p.id}`,`/fr/p/${p.id}`])].map(u=>`<url><loc>${at}${u}</loc></url>`).join('')}</urlset>`)};
