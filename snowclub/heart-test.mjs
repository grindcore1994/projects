import {chromium} from 'playwright'
import assert from 'node:assert/strict'
import path from 'node:path'
const b=await chromium.launch({channel:'chrome'})
try{
for(const width of [390,1280]){
const p=await b.newPage({viewport:{width,height:844},hasTouch:true})
p.setDefaultTimeout(4000)
p.on('pageerror',e=>console.log(e.message))
if(!process.argv[2])await p.route('https://local.test/**',r=>r.fulfill({path:path.resolve('public',new URL(r.request().url()).pathname.slice(1)||'index.html')}))
await p.goto(process.argv[2]||'https://local.test/')
const h=p.locator('.card [data-a="heart:x0"]'),dlg=p.locator('dialog'),detail=p.locator('dialog .heart')
await h.tap();await p.waitForSelector('.card [data-a="heart:x0"].taken')
assert.equal(await dlg.isVisible(),false)
await p.reload();await p.waitForSelector('.card [data-a="heart:x0"].taken')
await h.tap();await p.waitForSelector('.card [data-a="heart:x0"]:not(.taken)')
assert.equal(await dlg.isVisible(),false)
await p.locator('[data-a="gift:x0"] .pic').first().tap()
await detail.waitFor()
const x=await p.locator('dialog .close').boundingBox(),y=await detail.boundingBox()
assert(y.x+y.width<x.x)
await detail.tap();await p.waitForSelector('.card [data-a="heart:x0"].taken')
await p.locator('[data-a="gift:x0"]').tap()
await p.locator('dialog .close').tap()
assert.equal(await h.getAttribute('aria-pressed'),'true')
await p.locator('[data-a="gift:x0"]').tap()
await detail.tap();await p.waitForSelector('.card [data-a="heart:x0"]:not(.taken)')
assert(await p.locator('[data-a="heart:x2"]').isDisabled())
assert(await p.locator('[data-a="heart:x6"]').isDisabled())
console.log(width,'OK');await p.close()
}
}finally{await b.close()}
