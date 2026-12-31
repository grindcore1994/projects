import {createAvatar} from '@dicebear/core'
import * as style from '@dicebear/notionists'
import {writeFileSync as save} from 'node:fs'
for(let i=0;i<8;i++)save('public/'+i+'.svg',createAvatar(style,{seed:['Oliver','Masha','Alex','Lily','Kira','Nick','Felix','Elena'][i],backgroundColor:[['ffd199','ffc4b9','b3d6ec','e2cef5','ffd98a','a8dbc9','fdaf98','f8cd8a'][i]],scale:115}).toString())
let seed=27,r=()=> (seed=seed*16807%2147483647)/2147483647
const repeat=(n,fn)=>Array.from({length:n},(_,i)=>fn(i)).join('')
function pine(x,y,s,c){return '<g transform="translate('+x+' '+y+') scale('+s+')">'+repeat(4,i=>'<path fill="'+c+'" d="M0 '+(-62-i*19)+'l'+(46-i*7)+' 62q-42 9 -'+(92-i*14)+' 0Z"/><path fill="#dbeafa" d="M0 '+(-62-i*19)+'l'+(38-i*6)+' 52 -24 -14 3 8 -17 -12 -17 13 3 -8 -'+(24-i*6)+' 13Z"/>')+'</g>'}
save('public/winter.svg',`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1080 260">
<defs><linearGradient id="sky" x2="1" y2=".3"><stop stop-color="#102744"/><stop offset="1" stop-color="#315787"/></linearGradient><radialGradient id="moon"><stop stop-color="#ffdf99" stop-opacity=".4"/><stop offset="1" stop-color="#ffd98f" stop-opacity="0"/></radialGradient><filter id="grain"><feTurbulence baseFrequency=".7" numOctaves="3" stitchTiles="stitch"/></filter></defs>
<path fill="url(#sky)" d="M0 0H1080V260H0z"/>
<circle cx="893" cy="82" r="130" fill="url(#moon)"/><circle cx="893" cy="82" r="53" fill="#ffe6ae"/>
${repeat(110,i=>`<circle cx="${r()*1080}" cy="${r()*222}" r="${r()*1.6+.4}" fill="white" opacity="${r()*.7+.2}"/>`)}
<path fill="#587ba9" d="M420 250L690 110 797 162 976 89 1080 150V260H420"/>
${repeat(33,i=>pine(525+i*18,213+r()*23,.34+r()*.58,'#35537b'))}
<path fill="#aac5e7" d="M300 260Q681 164 830 193T1080 171V260"/>
<path fill="#e8f3ff" d="M0 248Q100 232 255 250T633 217T1080 192V260H0"/>
${pine(619,233,1.2,'#173958')+pine(670,221,1.58,'#112c4a')+pine(569,248,.8,'#23496b')}
<g transform="translate(714 82)"><path d="M14 72L70 10 129 70V132H14" fill="#de4632"/><path fill="#922e29" d="M129 70H212V132H129Z"/><path fill="#642b2a" d="M152 0h21v44h-21z"/><path fill="#fff" d="M146 0q14-8 33 0v6h-33Z"/><path fill="#14304c" d="M70 8H162L227 77H125Z"/><path fill="#f4f9ff" d="M-2 72L59 5Q62 0 79 1L165 4 229 68Q217 76 123 66L70 16 7 79Z"/><path fill="#662929" d="M52 131V85Q70 66 88 85V131Z"/>
${[24,95,147,184,59].map((x,i)=>`<path transform="translate(${x} ${i==4?44:85})" fill="#ffda80" stroke="#713025" stroke-width="3" d="M0 0H21V26H0Z M10 0V26 M0 13H21"/>`).join('')}
${repeat(9,i=>`<circle fill="#ffde73" cx="${132+i*10}" cy="${74+5*Math.sin(i*.8)}" r="2.5"/>`)}</g>
<path fill="#fcfdff" d="M470 260Q812 195 935 214T1080 212V260"/>
${pine(1010,211,1.65,'#183659')+pine(952,238,1.1,'#102947')+pine(1083,270,2.1,'#0e263f')}
<path fill="#c6dafa" d="M745 214Q923 213 844 234T947 260H764Q727 247 809 236T745 214"/>
<path filter="url(#grain)" opacity=".09" d="M0 0H1080V260H0z"/>
${repeat(40,i=>`<circle cx="${490+r()*590}" cy="${r()*246}" r="${r()*2.5}" fill="white"/>`)}</svg>`)
