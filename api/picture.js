/* /p/<id>/photo.jpg: the product's main photo as a wide JPEG with the logo, for link previews.
   The photo sits in the middle because some apps cut the picture to a square. */
const fs=require('node:fs/promises'),path=require('node:path'),{ready,catalog,photoKey,URL_}=require('./_lib');
const ROOT=path.join(__dirname,'../public'),W=1200,H=630,S=540;
async function photo(p){if(/^img\/[\w-]+\.(webp|png|jpg)$/.test(p||''))return fs.readFile(path.join(ROOT,p));
 if(p?.startsWith(URL_()+'/storage/v1/object/public/photos/')){const r=await fetch(p,{signal:AbortSignal.timeout(8000)});if(r.ok)return Buffer.from(await r.arrayBuffer())}return fs.readFile(path.join(ROOT,'img/wide-beauty.webp'))}
module.exports=async(req,res)=>{const end=c=>{res.statusCode=c;res.setHeader('Cache-Control','no-store');res.end()};if(!ready())return end(503);
 try{const p=(await catalog()).products.find(x=>x.id===String(req.query?.id||''));if(!p)return end(404);
  /* The picture is made only at its one right address, so it cannot be ordered again and again. */
  if(req.query.v!==photoKey(p)||Object.keys(req.query).some(k=>k!=='id'&&k!=='v')){res.setHeader('Location',`/p/${p.id}/photo.jpg?v=${photoKey(p)}`);return end(302)}
  const sharp=require('sharp'),side=(W-S)/2;
  const cut=await sharp(await photo(p.photos[0]),{limitInputPixels:4e7}).rotate().resize(S,S,{fit:'cover'}).flatten({background:'#F1F4F7'}).png().toBuffer();
  const back=await sharp(await sharp(cut).extend({left:side,right:side,extendWith:'copy'}).png().toBuffer()).blur(22).png().toBuffer();
  /* The photo fades into its own stretched edges, so no line shows. */
  const fade=Buffer.from(`<svg width="${S}" height="${S}"><linearGradient id="g"><stop offset="0" stop-opacity="0"/><stop offset=".14"/><stop offset=".86"/><stop offset="1" stop-opacity="0"/></linearGradient><rect width="${S}" height="${S}" fill="url(#g)"/></svg>`),soft=await sharp(cut).ensureAlpha().composite([{input:fade,blend:'dest-in'}]).png().toBuffer();
  const logo=await sharp(await fs.readFile(path.join(ROOT,'img/brand-light.webp'))).resize(300).png().toBuffer(),h=(await sharp(logo).metadata()).height;
  const jpg=await sharp({create:{width:W,height:H,channels:3,background:'#111C2D'}}).composite([{input:back,left:0,top:0},{input:soft,left:side,top:0},{input:logo,left:(W-300)/2,top:S+Math.round((H-S-h)/2)}]).jpeg({quality:84,mozjpeg:true}).toBuffer();
  res.statusCode=200;res.setHeader('Content-Type','image/jpeg');res.setHeader('Cache-Control','public, max-age=86400');res.setHeader('Vercel-CDN-Cache-Control','s-maxage=2592000');res.end(jpg)}
 catch(e){console.error('picture:',e.message);end(502)}};
