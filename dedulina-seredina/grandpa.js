import * as THREE from 'three'

// All dimensions are local to the toy's head. It can be moved as a single unit.
export function makeGrandpa() {
  const group = new THREE.Group()
  const face = new THREE.Group()
  group.add(face)
  const V = THREE.Vector3
  const sphere = new THREE.SphereGeometry(1, 32, 24)
  const mat = (color, roughness=.48, metalness=0) =>
    new THREE.MeshStandardMaterial({ color, roughness, metalness })
  const peach = mat(0xff9970)
  const ear = mat(0xe65b50)
  const blush = mat(0xff826e, .46)
  const berry = mat(0xfb6959, .34)
  const glasses = mat(0x301f38, .32, .14)
  const gold = mat(0xfaa04b, .35, .32)
  const ivory = mat(0xfffbef, .45)
  const iris = mat(0x643239,.44)
  const pupil = mat(0x20172e, .33)
  const gleam = new THREE.MeshBasicMaterial({ color: 0xfffef9 })
  const lip = mat(0xa6363d)
  const mouth = mat(0x48162d)
  const tongue = mat(0xfd6480)
  const add = (par,geo,material,x,y,z) => {
    const m = new THREE.Mesh(geo,material)
    m.position.set(x,y,z)
    par.add(m)
    return m
  }
  const ball = (par,material,x,y,z,w,h,d) => {
    const m = add(par,sphere,material,x,y,z)
    m.scale.set(w,h,d)
    return m
  }
  function line(par,material,points,r) {
    const spline = new THREE.CatmullRomCurve3(points.map(p => new V(...p)))
    return add(par,new THREE.TubeGeometry(spline, 22, r, 9, false),material,0,0,0)
  }
  // The head has a warm falloff under the chin and along the temple.
  const skinGeo=new THREE.SphereGeometry(1,56,40)
  const skinColors = []
  for(let i=0;i<skinGeo.attributes.position.count;i++) {
    const y=skinGeo.attributes.position.getY(i)
    const col=new THREE.Color(0xe65a49).lerp(new THREE.Color(0xffb781),Math.min(1,.57+.55*y))
    skinColors.push(col.r,col.g,col.b)
  }
  skinGeo.setAttribute('color',new THREE.Float32BufferAttribute(skinColors,3))
  add(face,skinGeo,new THREE.MeshStandardMaterial({vertexColors:true,roughness:.43}),0,.015,0).scale.set(1.351,1.395,1.08)

  // Faint, continuous skin folds, one high central arc and a shorter arc above.
  const crease=mat(0xe9a071,.63)
  const ridge=mat(0xffc48a,.63)
  for(const [base,span,sag] of [[.796,.598,.047],[.952,.466,.033]]) {
    for(const offset of [0,-.021]){
      const points=[]
      for(let i=0;i<17;i++){
        const f=i/8-1
        const x=f*span
        const y=base+sag*f*f+offset+.007*Math.sin(f*4)
        const z=1.08*Math.sqrt(1-(x/1.351)**2-((y-.015)/1.395)**2)
        points.push([x,y,z+.004-.013*f**6])
      }
      line(face,offset?ridge:crease,points,offset?.009:.0135)
    }
  }
  const eyes=[]
  const frames = new THREE.TorusGeometry(.476,.055,12,56)
  const smile = new THREE.Group()
  face.add(smile)
  smile.position.set(0,-.853,.87)
  ball(smile,lip,0,-.032,-.026,.407,.275,.104)
  ball(smile,mouth,0,0,0,.389,.262,.111)
  ball(smile,tongue,0,-.143,.073,.234,.098,.047)
  for(const s of [-1,1]) {
    ball(face,peach,1.365*s,-.255,.14,.347,.402,.285).rotation.z=-s*.25
    ball(face,ear,1.423*s,-.25,.354,.175,.226,.078).rotation.z=-s*.25
    ball(face,blush,1.35*s,-.34,.414,.088,.117,.057)
    ball(face,blush,.85*s,-.415,.677,.407,.339,.244).rotation.y=s*.50
    const white = ball(face,ivory,s*.528,.055,.948,.391,.399,.24)
    const eye = new THREE.Group()
    face.add(eye)
    eye.position.set(.49*s,.054,1.155)
    ball(eye,iris,0,0,0,.185,.217,.078)
    ball(eye,pupil,0,.016,.027,.154,.181,.078)
    ball(eye,gleam,-.055,.084,.10,.051,.056,.021)
    ball(eye,gleam,.054,-.032,.103,.02,.02,.013)
    eyes.push({white,eye,s})
    add(face,frames,glasses,s*.57,.035,1.229)
    ball(face,gold,s*1.058,.061,1.223,.075,.069,.061)
    line(face,glasses,[[s*1.045,.066,1.211],[s*1.257,.122,.778],[s*1.37,.124,.312]],.043)
  }
  line(face,glasses,[[-.151,.018,1.226],[0,.093,1.273],[.151,.018,1.226]],.049)
  ball(face,berry,0,-.248,1.339,.49,.43,.473)
  ball(face,mat(0xffbc99),-.129,-.09,1.763,.082,.043,.018).rotation.z=.34
  function update(t,x,y,open,reduce) {
    const k=reduce?0:1, o=Math.min(1,Math.max(0,open))
    const phase=(t+1.6)%4.7
    const blink=1-k*.965*Math.max(0,1-Math.abs(phase-.112)/.106,1-Math.abs(phase-3.056)/.084)
    face.rotation.set(-y*.10*k-.087*o*k,x*.17*k,(-x*.048+.036*Math.sin(t*1.43)-o*.056)*k)
    for(const {white,eye,s} of eyes) {
      eye.position.x=.49*s+x*.15
      eye.position.y=.054+y*.125-o*.058
      eye.scale.y=blink
      white.scale.y=.399*blink
    }
    smile.scale.set(1-.39*o,.72+.42*o,1)
  }
  return {group,update}
}