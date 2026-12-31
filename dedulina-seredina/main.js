import {makeWorld} from './world.js'
const select=q=>document.getElementById(q)
const stage=select('stage'), play=select('play'), question=select('question'),
      reward=select('reward'), hint=select('hint'), canvas=select('toy'),
      status=select('announcement'), backup=Array.from(document.querySelectorAll('.bun'))
const reduce=matchMedia('(prefers-reduced-motion: reduce)')
let touch=matchMedia('(pointer:coarse)').matches
let world=null
try {world=makeWorld(canvas)} catch {stage.classList.add('no-webgl')}
canvas.addEventListener('webglcontextlost',event=>{
  event.preventDefault()
  stage.classList.add('no-webgl')
  world=null
})
canvas.addEventListener('webglcontextrestored',()=>{
  try {world=makeWorld(canvas);resize();stage.classList.remove('no-webgl')}catch{}
})
let width,height,unit,target=0,open=0,speed=0,aimX=0,aimY=0,x=0,y=0,last=0,
    previous=null,down=null,held=false,ignoreCenter=false,found=false,raf=0,clock=0
const wobbles=[-1,1].map(s=>({s,x:0,y:0,vx:0,vy:0}))
const clamp=(v,l=0,h=1)=>Math.max(l,Math.min(v,h))
const ramp=v=>(v=clamp(v),v*v*(3-2*v))
function resize(){
  width=stage.clientWidth;height=stage.clientHeight
  unit=Math.min(.1075*width,.0935*height)
  world?.resize(width,height,unit)
  updateText(true)
  wake()
}
function updateText(force=false){
  if(!force && found===(open>.72))return
  found=open>.72
  hint.textContent=found?(touch||held?'Нажми ещё раз':'Отведи курсор'):(touch?'Нажми на середину':'Веди курсор к центру')
  stage.classList.toggle('found',found)
  reward.setAttribute('aria-hidden',!found)
  play.setAttribute('aria-expanded',found)
  play.setAttribute('aria-label',found?'Сдвинуть булочки':'Где у деда середина? Раздвинуть булочки')
  status.textContent=found?'Дедулина середина':''
}
function push(dx,dy,burst=0){
  if(reduce.matches)return
  for(const a of wobbles){
    const force=1+.64*a.s*aimX
    a.vx=clamp(a.vx+force*(dx*2.7+a.s*burst),-7,7)
    a.vy=clamp(a.vy+force*(dy*5.2+dx*a.s*2.5+burst*(.8+.38*a.s)),-11,11)
  }
}
function track(e){
  const px=e.clientX-width/2,py=e.clientY-height/2
  aimX=clamp(2*px/width,-1,1);aimY=clamp(-2*py/height,-1,1)
  if(previous){
    push(clamp((e.clientX-previous.x)/unit,-1,1),clamp((previous.y-e.clientY)/unit,-1,1))
  }
  previous={x:e.clientX,y:e.clientY}
  const dist=Math.hypot(px/unit,py/(unit*1.52))
  if(dist>2.42)ignoreCenter=false
  if(!held)target=ignoreCenter?0:1-ramp((dist-.72)/2.15)
  wake()
}
function toggle(value){
  held=value;target=value?1:0;ignoreCenter=!value
  push(0,0,value?5:-4.8);updateText(true);wake()
}
play.addEventListener('pointerdown',e=>{
  if(!e.isPrimary || e.button!==0)return
  touch=e.pointerType!=='mouse'
  down={id:e.pointerId,x:e.clientX,y:e.clientY,was:held,drag:false}
  play.setPointerCapture(e.pointerId)
  updateText(true)
  push(0,0,3.8)
  track(e)
})
play.addEventListener('pointermove',e=>{
  if(!e.isPrimary)return
  if(down&&Math.hypot(e.clientX-down.x,e.clientY-down.y)>9){
    down.drag=true
    held=false;ignoreCenter=false
  }
  if(e.pointerType==='mouse'&&touch){touch=false;updateText(true)}
  if(e.pointerType==='mouse'||down)track(e)
})
play.addEventListener('pointerup',e=>{
  if(!down||down.id!==e.pointerId)return
  if(!down.drag)toggle(!down.was)
  else if(touch)toggle(target>.39||Math.abs(e.clientX-down.x)>unit*1.7)
  down=null
  if(touch){aimX=0;aimY=0;previous=null}
})
function leave(){
  if(!held)target=0
  previous=null
  down=null
  aimX=aimY=0
  ignoreCenter=false
  wake()
}
play.addEventListener('pointercancel',leave)
play.addEventListener('pointerleave',e=>{if(e.pointerType==='mouse'&&!down)leave()})
play.addEventListener('click',e=>{if(e.detail===0)toggle(!held)})
window.addEventListener('keydown',e=>{
  if(e.repeat)return
  if(e.key==='Escape'||e.key==='ArrowLeft')toggle(false)
  if(e.key==='ArrowRight')toggle(true)
  if((e.key===' '||e.key==='Enter')&&e.target!==play){e.preventDefault();toggle(!held)}
})
window.addEventListener('blur',leave)
window.addEventListener('resize',resize)
reduce.addEventListener('change',()=>wake())
document.addEventListener('visibilitychange',()=>{
  if(document.hidden){cancelAnimationFrame(raf);raf=0;last=0}else wake()
})
function wake(){if(!raf&&!document.hidden)raf=requestAnimationFrame(frame)}
function frame(now){
  raf=0
  let dt=last?clamp((now-last)/1000,0,.048):.016
  last=now
  if(!reduce.matches){
    clock+=dt
    const steps=Math.ceil(dt*120)||1
    dt/=steps
    for(let i=0;i<steps;i++){
      const acc=(target-open)*217-speed*21
      speed+=acc*dt
      open=clamp(open+speed*dt,-.04,1.055)
      x+=(aimX-x)*dt*10;y+=(aimY-y)*dt*10
      for(const a of wobbles){
        a.vx+=(-(164+a.s*23)*a.x-8.6*a.vx+.13*a.s*acc)*dt
        a.vy+=(-(207-a.s*27)*a.y-8.2*a.vy-.2*acc)*dt
        a.x=clamp(a.x+a.vx*dt,-.42,.42)
        a.y=clamp(a.y+a.vy*dt,-.77,.77)
      }
    }
  }else{
    open=target>.42?1:0;speed=0;x=y=0
    for(const a of wobbles)a.x=a.y=a.vx=a.vy=0
  }
  const fade=ramp((open-.19)/.58)
  reward.style.opacity=fade
  question.style.opacity=1-ramp((open-.04)/.76)
  if(world)world.draw(clock,x,y,open,wobbles,reduce.matches)
  else for(let i=0;i<2;i++){
    const a=wobbles[i]
    backup[i].style.transform='translate(-50%,-50%) translate('+((a.s*(2.27+open*3.59)+a.x)*unit)+'px,'+((1-.18*a.y)*unit)+'px) scaleY('+(1+a.y*.12)+')'
  }
  updateText()
  if(!reduce.matches)wake()
}
resize()
