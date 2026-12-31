import {chromium} from 'playwright'
import {normalize,productLink} from './lib/market.js'
import {view,update} from './public/model.js'
import assert from 'node:assert/strict'
import fs from 'node:fs'
const b=await chromium.launch({channel:'chrome'})
try{
const p=await b.newPage({viewport:{width:390,height:844}})
const db={users:[{id:'1',face:0,name:'Тест'}],gifts:[]}
p.setDefaultTimeout(16000)
p.on('pageerror',e=>console.log(e.message))
await p.route('**/tg.js',r=>r.fulfill({contentType:'application/javascript',body:'window.Telegram={WebApp:{initData:"test",ready(){},expand(){}}}'}))
await p.route('**/api/club',r=>{
 let body=r.request().postDataJSON()
 if(body.action==='product'){
 let [shop,id]=productLink(body.url)
 let data=JSON.parse(fs.readFileSync(process.argv[2]+'/'+shop+'.json'))
 assert.equal(String(data.id),id)
 return r.fulfill({json:normalize(data)})
 }
 update(db,'1',body)
 return r.fulfill({json:{...view(db,'1'),room:'test'}})
})
await p.goto(process.argv[3]||'http://127.0.0.1:8435')
for(const [url,price] of [['https://www.ozon.ru/product/kruzhka-steklyannaya-chaynaya-obem-350-ml-686642868/','158'],['https://www.wildberries.ru/catalog/279541009/detail.aspx','581']]){
 await p.click('[data-a=add]')
 await p.fill('[name=url]',url)
 await p.waitForFunction(()=>document.querySelector('.import-preview')?.naturalWidth>0)
 assert.equal(await p.inputValue('[name=price]'),price)
 console.log(await p.inputValue('[name=name]'),price)
 await p.click('form .primary')
 await p.waitForFunction(()=>document.querySelector('.card img.product-photo')?.naturalWidth>0)
 assert(db.gifts[0].photo)
}
console.log('saved',db.gifts.length)
}finally{await b.close()}
