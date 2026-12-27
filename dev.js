/* Runs the site on this computer the way the host does: npm run dev */
const http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const ROOT=path.join(__dirname,'public'),TYPE={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.webp':'image/webp','.png':'image/png','.woff2':'font/woff2'};
const HEAD=require('./vercel.json').headers[0].headers.filter(h=>h.key!=='Strict-Transport-Security'),API={'/api/orders':'./api/orders.js','/api/config':'./api/config.js','/api/catalog':'./api/catalog.js','/api/track':'./api/track.js'};
function start(port=3000){return new Promise(ok=>{const s=http.createServer(async(req,res)=>{const p=decodeURIComponent(req.url.split('?')[0]);
 for(const h of HEAD)res.setHeader(h.key,h.key.startsWith('Content-S')?h.value.replaceAll('https://*.supabase.co','https://*.supabase.co '+(process.env.SUPABASE_URL||'')):h.value);
 if(API[p]){let raw='';for await(const c of req){raw+=c;if(raw.length>1e5)break}Object.defineProperty(req,'body',{get:()=>JSON.parse(raw)});res.status=c=>(res.statusCode=c,res);res.json=o=>{res.setHeader('Content-Type','application/json');res.end(JSON.stringify(o))};try{await require(API[p])(req,res)}catch(e){console.error(e);res.statusCode=500;res.end()}return}
 let f=path.join(ROOT,p);if(!f.startsWith(ROOT)){res.statusCode=403;return res.end()}if(fs.existsSync(f)&&fs.statSync(f).isDirectory())f=path.join(f,'index.html');
 if(!fs.existsSync(f)){res.statusCode=404;return res.end('Not found')}res.setHeader('Content-Type',TYPE[path.extname(f)]||'application/octet-stream');fs.createReadStream(f).pipe(res)});s.listen(port,'127.0.0.1',()=>ok(s))})}
module.exports=start;
if(require.main===module){try{process.loadEnvFile('.env.local')}catch{console.log('No .env.local yet: orders cannot be saved.')}start(+process.env.PORT||3000).then(s=>console.log(`Shop:   http://127.0.0.1:${s.address().port}\nOrders: http://127.0.0.1:${s.address().port}/admin`))}
