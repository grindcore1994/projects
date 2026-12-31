import {chromium} from 'playwright'
const b=await chromium.launch({channel:'chrome',headless:true})
try{
const p=await b.newPage({viewport:{width:390,height:844}})
p.on('pageerror',e=>console.log(e.message))
await p.goto(process.argv[2]||'http://127.0.0.1:8435')
p.setDefaultTimeout(4000)
await p.waitForSelector('.card')
await p.screenshot({path:'/private/tmp/snowmobile.png'})
const click=a=>p.locator('[data-a="'+a+'"]').first().click()
await click('budget');await p.fill('dialog input','100');await p.selectOption('dialog select','90');await p.click('form .primary');console.log(await p.locator('.price').allTextContents())
await click('gift:x0');await click('take:x0');await click('page:2');await click('gift:x0');await click('buy:x0');await click('okbuy:x0');console.log(await p.locator('dialog').innerText());await click('close')
await click('add');await p.fill('[name=name]','Шарф');await p.click('#estimate button');console.log('estimate',await p.inputValue('[name=price]'));await p.fill('[name=name]','Проверка');await p.fill('[name=price]','4500');await p.click('form .primary');console.log(await p.locator('h3').allTextContents())
await p.setViewportSize({width:1280,height:900});await click('page:0');await p.screenshot({path:'/private/tmp/snowdesktop.png'})
}finally{await b.close()}
