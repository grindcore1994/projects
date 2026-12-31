import {chromium} from 'playwright'
import assert from 'node:assert/strict'
import handler from './api/price.js'
for(const html of ['<meta content="1 290.00" itemprop="price">','<script type="application/ld+json">{"@type":"Product","offers":{"price":"1290.00","priceCurrency":"RUB"}}</script>']){
const old=global.fetch; global.fetch=async()=>new Response(html)
await handler({query:{url:'https://www.ozon.ru/product/test/'}},{setHeader(){},json(j){assert.equal(j.price,1290)}})
global.fetch=old
}
const browser=await chromium.launch({channel:'chrome'})
try{
const p=await browser.newPage({viewport:{width:390,height:844}})
p.setDefaultTimeout(14000)
await p.goto(process.argv[2]||'http://127.0.0.1:8435')
await p.click('[data-a=add]')
await p.fill('input[name=url]','https://www.ozon.ru/product/kruzhka-steklyannaya-chaynaya-obem-350-ml-686642868/')
await p.waitForSelector('details[open]');console.log(await p.innerText('#hint'))
await p.fill('textarea','Стеклянная кружка 350 мл\n1 290 ₽')
assert.equal(await p.inputValue('[name=price]'),'1290')
await p.fill('textarea','Кружка\n1 190 ₽ с картой\n1 390 ₽ без карты')
assert.equal(await p.inputValue('[name=price]'),'')
await p.click('.choices button:last-child')
assert.equal(await p.inputValue('[name=price]'),'1390')
console.log('price checks passed')
}finally{await browser.close()}
