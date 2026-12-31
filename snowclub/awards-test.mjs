import {chromium} from 'playwright'
import assert from 'node:assert/strict'
const b=await chromium.launch({channel:'chrome'})
try{
const p=await b.newPage({viewport:{width:390,height:844}})
p.setDefaultTimeout(5000)
p.on('pageerror',e=>console.log(e.message))
await p.goto(process.argv[2]||'http://127.0.0.1:8435')
const click=a=>p.locator('[data-a="'+a+'"]').first().click()
for(let i=2;i<=20;i++){
await click('add');await p.fill('[name=name]','Подарок '+i);await p.fill('[name=price]','500');await p.click('form .primary')
if([3,5,10,20].includes(i)){
console.log(i,await p.innerText('.reward h2'));await click('close')
}
if(i===5){await click('page:3');await p.screenshot({path:'/private/tmp/ranks.png'});await click('prize:2');await click('close')}
}
await p.reload();await click('page:3');assert.equal(await p.locator('.prize.won').count(),4)
await click('rules');await click('close')
await click('page:0');await click('gift:x0');await click('take:x0');await click('page:2');await click('gift:x0');await click('buy:x0');await click('okbuy:x0');console.log(await p.innerText('.reward'));await click('collection');assert.equal(await p.locator('.prize.won').count(),6)
}finally{await b.close()}
