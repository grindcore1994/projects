import {chromium} from 'playwright'
import path from 'node:path'
import assert from 'node:assert/strict'
const b=await chromium.launch({channel:'chrome'})
try{
const p=await b.newPage({viewport:{width:390,height:844}})
p.on('pageerror',e=>console.log(e.message));p.setDefaultTimeout(4500)
if(!process.argv[2])await p.route('https://local.test/**',r=>r.fulfill({path:path.resolve('public',new URL(r.request().url()).pathname.slice(1)||'index.html')}))
await p.goto(process.argv[2]||'https://local.test/')
const click=a=>p.locator('[data-a="'+a+'"]').first().click()
async function shot(name){await p.evaluate(()=>document.fonts.ready);await p.waitForTimeout(340);await p.screenshot({path:'/private/tmp/inn-'+name+'.png'});assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))}
await shot('mobile');await click('profile');await shot('profile');await click('portrait:4');await p.reload();assert.equal(await p.locator('[data-a=profile] .avatar').evaluate(el=>el.style.backgroundPosition),'0% 100%')
await click('page:3');await shot('rank');await click('page:0');await p.setViewportSize({width:1280,height:940});await shot('desktop')
}finally{await b.close()}
