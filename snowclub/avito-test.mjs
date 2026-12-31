import { chromium } from 'playwright'
import {productLink} from './lib/market.js'
import {update,view} from './public/model.js'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const url='https://www.avito.ru/moskva/posuda_i_tovary_dlya_kuhni/kruzhka_keramika_ruchnaya_rabota_s_nadpisyu_7460045708'
for(const host of ['www','m'])assert.deepEqual(productLink(url.replace('www',host)+'?context=123'),['avito','7460045708'])
assert.equal(productLink(url.replace('www.avito.ru','fakeavito.ru')),null)
assert.deepEqual(productLink('https://www.ozon.ru/product/kruzhka-steklyannaya-chaynaya-obem-350-ml-686642868/'),['ozon','686642868'])
assert.deepEqual(productLink('https://www.wildberries.ru/catalog/279541009/detail.aspx'),['wildberries','279541009'])
const result=JSON.parse(fs.readFileSync(process.argv[2]))
const b=await chromium.launch({channel:'chrome'})
try{
const p=await b.newPage({viewport:{width:390,height:844}})
p.setDefaultTimeout(10000)
const db={users:[{id:'1',face:0,name:'Тест'}],gifts:[]}
await p.route('**/tg.js',r=>r.fulfill({contentType:'application/javascript',body:'window.Telegram={WebApp:{initData:"test",ready(){},expand(){}}}'}))
await p.route('**/api/club',r=>{
const body=r.request().postDataJSON()
if(body.action==='product'){assert.equal(body.url,url);return r.fulfill({json:result})}
update(db,'1',body);return r.fulfill({json:{...view(db,'1'),room:'test'}})
})
await p.goto(process.argv[3]||'http://127.0.0.1:8435')
await p.click('[data-a=add]')
await p.fill('[name=url]',url)
await p.waitForFunction(()=>document.querySelector('.import-preview')?.naturalWidth>0)
assert.equal(await p.inputValue('[name=price]'),String(result.price))
assert.equal(await p.inputValue('[name=name]'),result.name)
await p.click('form .primary')
await p.waitForFunction(()=>document.querySelector('.card img.product-photo')?.naturalWidth>0)
assert.equal(db.gifts[0].photo,result.photo)
console.log(await p.locator('.card').first().innerText())
}finally{await b.close()}
