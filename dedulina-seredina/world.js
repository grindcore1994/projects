import * as T from 'three'
import {makeGrandpa} from './grandpa.js'

// The two masses deform independently. The medial surfaces flatten as they meet.
const vertex = `
uniform float side, gap, sway, bounce, spread, phase;
varying vec3 vRest, pos;
void main(){
  vec3 p=position;
  vRest=p;
  float inner = -side*p.x;
  float outer = p.x*side;
  float softness = 1.0 - p.y*p.y*.48;
  float x = side*gap + p.x*(2.92 - .08*p.y)*(1.0-bounce*.085)
            + sway*(1.0-.46*p.y) + side*.16*p.y;
  float y = -1.02 + p.y*2.59*(1.+bounce*.093)
            + outer*.13 + bounce*.29 + p.x*sway*.52;
  float z = p.z*(2.16 - .18*p.y) + .1*softness;
  float deform = 1.0 - spread;
  y += sin(phase+2.6*p.x+1.6*p.y)*.038*deform;
  x += side*(1.-spread)*.09*sin(2.4*p.y+phase)*softness;
  float q = x*side;
  float threshold=-.075-.26*spread;
  float d=q-threshold;
  x=side*(threshold+(d+sqrt(d*d+.16))*.5-.045*(1.-spread));
  vec3 point = vec3(x,y,z);
  pos = point;
  gl_Position=projectionMatrix*modelViewMatrix*vec4(point,1.);
}`
const fragment = `
uniform float side, spread, lightX, lightY;
varying vec3 vRest, pos;
float spot(vec2 center, float radius) {
  return 1.-smoothstep(radius-.004,radius+.004,length(vRest.xy-center));
}
float ellipse(vec2 p,vec2 c, vec2 r){
  vec2 q=(p-c)/r;
  return exp(-dot(q,q));
}
void main(){
  // Analytic sphere gradient avoids angular facets on the broad specular lobe.
  vec3 n=normalize(cross(dFdx(pos),dFdy(pos)));
  vec3 grad=normalize(vec3(vRest.x*.758,vRest.y*.848,vRest.z));
  n=normalize(mix(n,grad,.94*smoothstep(.02,.47,abs(pos.x))));
  vec3 l=normalize(vec3(-.44+.16*lightX,.83+.17*lightY,.84));
  vec3 h=normalize(l+vec3(0,0,1.));
  float lam=dot(n,l);
  vec2 uv=vec2(vRest.x*side,vRest.y);
  float near=exp(-abs(pos.x)*2.1)*(1.-spread);
  float fold=(1.-smoothstep(.0,.27,abs(pos.x)))*(1.-spread);
  vec3 base=mix(vec3(.81,.196,.275),vec3(1.,.55,.48),smoothstep(-.86,.42,lam));
  base=mix(base,vec3(1.,.749,.555),smoothstep(.25,1.05,lam)*.91);
  base+=vec3(.11,.055,.05)*smoothstep(.17,.8,n.z);
  float pink=ellipse(uv,vec2(.38,.01),vec2(.49,.41));
  base=mix(base,vec3(1.,.325,.406),pink*.58);
  float edge = pow(1.-clamp(n.z,0.,1.),1.8);
  base+=vec3(.17,.22,.21)*edge*(1.-near);
  base+=vec3(.06,.046,.069)*pow(max(0.,dot(n,normalize(vec3(.47,-1.,-.12)))),4.);
  vec3 rim=vec3(1.,.78,.53)*pow(1.-clamp(n.z,0.,1.),3.)*max(0.,n.y+.25);
  base+=rim*.72;
  float sheen = max(dot(n,h),.0);
  base+=vec3(.09,.105,.085)*pow(sheen,21.);
  base=mix(base,vec3(1.,.98,.85),pow(sheen,105.)*.38);
  vec2 uv2=vec2(uv.x+.22*uv.y,uv.y-.22*uv.x);
  float gleam=ellipse(uv2,vec2(.555,.577),vec2(.152,.054));
  base+=vec3(.22,.21,.195)*gleam;
  base+=vec3(.32,.23,.21)*ellipse(uv2,vec2(.758,.466),vec2(.035,.033));
  float dots=spot(vec2(side*.54,.078),.019)+spot(vec2(side*.46,.127),.012)+spot(vec2(side*.5,.17),.018);
  base=mix(base,vec3(.78,.20,.205),dots*.5);
  base=mix(base,vec3(.656,.116,.176),near*.86);
  base=mix(base,vec3(.43,.066,.136),fold*.73);
  float underHands=ellipse(pos.xy,vec2(side*(1.88+spread*3.4),1.52),vec2(.53,.315));
  base*=1.-vec3(.22,.48,.42)*underHands;
  gl_FragColor=vec4(base,1.);
}`

function makeCheek(side){
  const u={side:{value:side},gap:{value:2.28},bounce:{value:0},sway:{value:0},spread:{value:0},phase:{value:0},lightX:{value:0},lightY:{value:0}}
  const mat=new T.ShaderMaterial({vertexShader:vertex,fragmentShader:fragment,uniforms:u})
  const mesh=new T.Mesh(new T.SphereGeometry(1,100,72),mat)
  mesh.frustumCulled=false
  return {mesh,u}
}

export function makeWorld(canvas){
  const renderer=new T.WebGLRenderer({canvas,alpha:true,antialias:true,powerPreference:'low-power'})
  renderer.setClearColor(0,0)
  const scene=new T.Scene(), camera=new T.OrthographicCamera(-9,9,5,-5,.1,80)
  camera.position.z=18
  scene.add(new T.HemisphereLight(0xfff7ec,0xffbed3,1.8))
  const key=new T.DirectionalLight(0xfff6e8,2.2);key.position.set(-4,7,5);scene.add(key)
  const rim=new T.DirectionalLight(0xbdeeff,2.8);rim.position.set(3,3,-4);scene.add(rim)
  const head=makeGrandpa()
  scene.add(head.group)
  const ball=new T.SphereGeometry(1,30,22)
  function bead(group,mat,x,y,z,w,h,d){
    const piece=new T.Mesh(ball,mat)
    piece.position.set(x,y,z);piece.scale.set(w,h,d)
    group.add(piece)
    return piece
  }
  const fingerMat=new T.MeshStandardMaterial({color:0xff9a72,roughness:.46})
  const nailMat=new T.MeshStandardMaterial({color:0xffc299,roughness:.41})
  function glove(s){
    const group=new T.Group()
    scene.add(group)
    bead(group,fingerMat,0,.088,-.41,.481,.265,.321)
    for (let i=0;i<3;i++){
      const index=i-1
      const x=index*.285*s
      const y=index*-.044+(i===1?-.033:.018)
      const finger=bead(group,fingerMat,x,y,0,.163,.298-index*.022,.236)
      finger.rotation.z=-s*(.203+index*.081)
      const nail=bead(group,nailMat,x-.019*s,y-.11,.202,.083,.086,.029)
      nail.rotation.z=finger.rotation.z
      nail.rotation.x=.24
    }
    return group
  }
  const parts=[-1,1].map(s=>{
    const cheek=makeCheek(s);scene.add(cheek.mesh)
    const hand=glove(s)
    const sheet=new T.PlaneGeometry(7.5,1.13)
    const material=new T.ShaderMaterial({
      transparent:true,depthWrite:false,
      vertexShader:`varying vec2 v;void main(){v=uv-.5;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}`,
      fragmentShader:`varying vec2 v;void main(){float a=exp(-dot(v,v)*19.);gl_FragColor=vec4(.08,.38,.69,.32*a);}`
    })
    const shadow=new T.Mesh(sheet,material)
    scene.add(shadow)
    return {s,cheek,hand,shadow}
  })
  // Rounded four-point candy stars, inset highlights and edges on real solid geometry.
  const path=new T.Shape()
  path.moveTo(0,1);path.bezierCurveTo(.12,.31,.23,.15,.78,0)
  path.bezierCurveTo(.19,-.16,.11,-.34,0,-1)
  path.bezierCurveTo(-.11,-.34,-.19,-.16,-.78,0)
  path.bezierCurveTo(-.23,.15,-.12,.31,0,1)
  const starGeo=new T.ExtrudeGeometry(path,{depth:.072,bevelSegments:5,bevelThickness:.14,bevelSize:.108,curveSegments:9})
  const starMat=new T.MeshStandardMaterial({color:0xffc528,roughness:.25,metalness:.09})
  const whiteMat=new T.MeshBasicMaterial({color:0xfffee4})
  const stars=[
    [-.355,2.1,.325,.31],[-.387,1.4,.102,.26],[.365,2.48,.139,-.18],[.412,-1.47,.36,-.23],[-.362,-2.36,.129,-.15],[.29,1.35,.105,.36],[-.156,3.54,.084,.23],[.312,-3.02,.101,-.29]
  ].map(([x,y,r,a],i)=>{
    const m=new T.Mesh(starGeo,r>.25?starMat:whiteMat);scene.add(m)
    return {m,x,y,r,a,i}
  })
  let w=0,h=0
  function resize(width,height,u){
    w=width/u;h=height/u
    renderer.setPixelRatio(Math.min(window.devicePixelRatio||1,2,Math.sqrt(2950000/(width*height))))
    renderer.setSize(width,height,false)
    Object.assign(camera,{left:-w/2,right:w/2,top:h/2,bottom:-h/2})
    camera.updateProjectionMatrix()
  }
  function draw(t,x,y,open,wobbles,reduce){
    const o=Math.min(1,Math.max(0,open)), calm=reduce?0:1, tall=h>13
    const bob=Math.sin(t*1.65)*.038*calm
    key.position.set(-4+x*1.2,7+y,5)
    head.group.position.set(x*.112*calm,(tall?2.54:2.22)+bob+.18*open,-1.18)
    head.group.scale.setScalar(tall?1.31:1.074)
    head.update(t,x,y,o,reduce)
    for(const {s,cheek,hand,shadow} of parts){
      const body=wobbles[s===-1?0:1], uniforms=cheek.u
      const gap=2.225+open*3.617
      uniforms.gap.value=gap
      uniforms.sway.value=body.x
      uniforms.bounce.value=body.y+calm*.052*Math.sin(2.75*t+s*.85)
      uniforms.spread.value=o
      uniforms.phase.value=calm*(t*2.3+s*.89)
      uniforms.lightX.value=x
      uniforms.lightY.value=y
      const wide=Math.min(1.14,Math.max(1,w/16.5))
      cheek.mesh.scale.set(wide,tall?1.12:1,1)
      hand.position.set((s*(1.88+3.46*open)+body.x*.46)*wide,
        (1.55+body.y*.49+bob*.82)*(tall?1.12:1),1.19)
      hand.rotation.z=s*(-.023+.07*o)+body.x*.202
      shadow.position.set(gap*s*wide,-3.78*(tall?1.12:1),-3)
    }
    for(const {m,x:px,y:py,r,a,i} of stars){
      const p=1.6*t+i*1.4
      m.position.set(Math.sign(px)*Math.max(Math.abs(px)*Math.min(22,w),i===6?2.36:3.58)+x*r*.42,
        py*(tall?1.47:1)+calm*(.092*Math.sin(p)+y*r*.46),-2.8)
      m.rotation.set(.16,.27+calm*.31*Math.sin(p),a+calm*.21*Math.sin(p+.9))
      m.scale.setScalar(r*(1+calm*.12*Math.sin(p*1.51)))
    }
    renderer.render(scene,camera)
  }
  return {resize,draw}
}
