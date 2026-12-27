/* Following an order, as a customer and as the owner: node tests/track.test.js */
const{chromium}=require('playwright-core'),path=require('path');
(async()=>{const{db,U}=await require('./fake.js')();let bad=0;const ok=(n,v,x='')=>{if(!v)bad++;console.log(v?'PASS':'FAIL',n,v?'':JSON.stringify(x))},errs=[];
const shot=(p,n)=>process.env.SHOTS?p.screenshot({path:path.join(process.env.SHOTS,n+'.png'),fullPage:true}):0;
const b=await chromium.launch({channel:'chrome'}),phone={viewport:{width:375,height:760},hasTouch:true,isMobile:true,reducedMotion:'reduce'};
const c=await b.newContext(phone),p=await c.newPage();p.on('pageerror',e=>errs.push(e.message));
await p.goto(U+'/#ar/p/w1');await p.waitForSelector('.info');await p.click('.info [data-now]');await p.waitForSelector('dialog[open] form');
const F='dialog[open] form ';await p.fill(F+'[name=name]','سلمى');await p.fill(F+'[name=phone]','0612345678');await p.selectOption(F+'[name=city]',{index:1});await p.fill(F+'[name=addr]','حي السلام، رقم 7');
await p.click('dialog[open] form .b.k');await p.waitForSelector('.ok a[href*="track/"]').catch(()=>{});const href=await p.getAttribute('.ok a[href*="track/"]','href').catch(()=>null);ok('thank-you screen offers tracking',/track\/RL-\w{6}$/.test(href||''),href);if(!href)throw Error('no tracking link')
const ref=href.split('/').pop(),{rows:[o]}=await db.query('select id from public.orders where reference=$1',[ref]);
await p.click('.ok a[href*="track/"]');await p.waitForSelector('#tl .tc');ok('opens straight on the order, sheet closed',(await p.textContent('.tc')).includes(ref)&&!await p.$('dialog[open]')&&await p.isHidden('#tf'));
/* owner */
const oc=await b.newContext({viewport:{width:1300,height:900},reducedMotion:'reduce'}),a=await oc.newPage();a.on('pageerror',e=>errs.push('panel '+e.message));a.on('dialog',d=>d.accept());await a.goto(U+'/admin');await a.fill('[name=email]','owner@test.ma');await a.fill('[name=pass]','right-pass');await a.click('.k');await a.waitForSelector('.cols div');await a.evaluate(()=>location.hash='orders');await a.waitForSelector('.o');await a.click('.o summary');
ok('no place box before it leaves',!await a.$('.plc'));
const next=async s=>{await a.locator('.o [data-to]').first().click();await a.waitForTimeout(500);if(!await a.$('.o[open]'))await a.click('.o summary');const{rows:[r]}=await db.query('select status from public.orders where id=$1',[o.id]);return r.status===s};
ok('owner confirms',await next('confirmed'));ok('owner ships',await next('shipped'));await a.waitForSelector('.plc input');
for(const v of['الدار البيضاء','وصل إلى فاس <img src=x onerror=alert(1)>']){await a.fill('.plc input',v);await a.click('[data-place]');await a.waitForFunction(x=>document.querySelector('.tr').textContent.includes(x),v)}
await shot(a,'t-panel');const wa=await a.getAttribute('.o[open] a[href*="wa.me"]','href');ok('WhatsApp message carries the tracking link',decodeURIComponent(wa).includes('/#ar/track/'+ref),wa);
/* customer again */
await p.reload();await p.waitForSelector('#tl .tc');ok('customer sees where it is',(await p.textContent('.tc')).includes('وصل إلى فاس'));ok('owner text stays harmless',!await p.$('#tl img[src=x]'));
await a.click('[data-unplace]');await a.waitForFunction(()=>!document.querySelector('.tr').textContent.includes('فاس'));await p.reload();await p.waitForSelector('#tl .tc');ok('a removed place disappears',!(await p.textContent('#tl')).includes('فاس'));
await a.fill('.plc input','وصل إلى فاس');await a.click('[data-place]');await a.waitForFunction(()=>document.querySelector('.tr').textContent.includes('فاس'));await p.reload();await p.waitForSelector('#tl .tc');await shot(p,'t-ar');
const wide=()=>p.evaluate(()=>document.documentElement.scrollWidth-innerWidth);let w=[];for(const x of[320,375,768,1366]){await p.setViewportSize({width:x,height:760});await p.waitForTimeout(80);w.push(await wide())}ok('fits every width',w.every(x=>x<=0),w);await shot(p,'t-wide');await p.setViewportSize({width:375,height:760});
await p.goto(U+'/#fr/track');await p.waitForSelector('#tl .tc');ok('French, last order remembered',(await p.textContent('.tc')).includes('En route'));
await db.query("update public.orders set status='delivered' where id=$1",[o.id]);await db.query("insert into public.order_events(order_id,status) values($1,'delivered')",[o.id]);await p.reload();await p.waitForSelector('#tl .tc');ok('delivered',(await p.textContent('.tc h2')).includes('Livrée'));await shot(p,'t-fr');
await db.query("update public.orders set status='cancelled' where id=$1",[o.id]);await p.reload();await p.waitForSelector('#tl .tc');ok('cancelled shows no road',!await p.$('.tb')&&(await p.textContent('.tc h2')).includes('annulée'));
/* someone else's phone */
const q=await(await b.newContext(phone)).newPage();q.on('pageerror',e=>errs.push(e.message));await q.goto(U+'/#ar/track/'+ref);await q.waitForSelector('#tf');ok('the link alone shows nothing',!await q.$('.tc')&&await q.inputValue('#tf [name=r]')===ref);await shot(q,'t-form');
await q.fill('#tf [name=p]','0699999999');await q.click('#tf .b');await q.waitForFunction(()=>document.querySelector('#tf .fail').textContent);ok('wrong phone refused',!await q.$('.tc'));
await q.fill('#tf [name=r]',ref.slice(3).toLowerCase());await q.fill('#tf [name=p]','+212612345678');await q.click('#tf .b');await q.waitForSelector('.tc');ok('number without RL and +212 phone work',true);
await q.click('[data-other]');ok('can look up another',await q.isVisible('#tf')&&!await q.$('.tc'));await q.route('**/api/track',r=>r.abort());await q.fill('#tf [name=r]',ref);await q.click('#tf .b');await q.waitForFunction(()=>document.querySelector('#tf .fail').textContent);ok('no connection: says so, form kept',await q.inputValue('#tf [name=r]')===ref);
ok('no page errors',!errs.length,errs);console.log(bad?bad+' FAILED':'ALL PASSED');await b.close();process.exit(bad?1:0)})().catch(e=>{console.log('STOPPED',e.message.slice(0,500));process.exit(1)})
