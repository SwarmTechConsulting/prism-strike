// Step 3: build each hero's armour from the portraits and attach it rigidly to the skeleton.
// Parts are made in a frame built from bone positions at rest, so they follow every animation.
// Usage: node armour.mjs <heroes_dir>   (run after recolor.mjs and rebind.mjs)
import {NodeIO} from '@gltf-transform/core';import {ALL_EXTENSIONS} from '@gltf-transform/extensions';import {prune} from '@gltf-transform/functions';
const io=new NodeIO().registerExtensions(ALL_EXTENSIONS);
const DIR=process.argv[2];
// ---------- small vector / matrix helpers (column-major 4x4, like glTF) ----------
const sub=(a,b)=>a.map((x,i)=>x-b[i]),add=(a,b)=>a.map((x,i)=>x+b[i]),mulS=(a,s)=>a.map(x=>x*s);
const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2],cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const norm=a=>mulS(a,1/(Math.hypot(...a)||1));
const xf=(m,v,w=1)=>[0,1,2].map(r=>m[r]*v[0]+m[4+r]*v[1]+m[8+r]*v[2]+m[12+r]*w);
function inv(m){const [a00,a01,a02,a03,a10,a11,a12,a13,a20,a21,a22,a23,a30,a31,a32,a33]=m;
const b00=a00*a11-a01*a10,b01=a00*a12-a02*a10,b02=a00*a13-a03*a10,b03=a01*a12-a02*a11,b04=a01*a13-a03*a11,b05=a02*a13-a03*a12,b06=a20*a31-a21*a30,b07=a20*a32-a22*a30,b08=a20*a33-a23*a30,b09=a21*a32-a22*a31,b10=a21*a33-a23*a31,b11=a22*a33-a23*a32;
let d=1/(b00*b11-b01*b10+b02*b09+b03*b08-b04*b07+b05*b06);
return [(a11*b11-a12*b10+a13*b09)*d,(a02*b10-a01*b11-a03*b09)*d,(a31*b05-a32*b04+a33*b03)*d,(a22*b04-a21*b05-a23*b03)*d,(a12*b08-a10*b11-a13*b07)*d,(a00*b11-a02*b08+a03*b07)*d,(a32*b02-a30*b05-a33*b01)*d,(a20*b05-a22*b02+a23*b01)*d,(a10*b10-a11*b08+a13*b06)*d,(a01*b08-a00*b10-a03*b06)*d,(a30*b04-a31*b02+a33*b00)*d,(a21*b02-a20*b04-a23*b00)*d,(a11*b07-a10*b09-a12*b06)*d,(a00*b09-a01*b07+a02*b06)*d,(a31*b01-a30*b03-a32*b00)*d,(a20*b03-a21*b01+a22*b00)*d];}
// ---------- shape generators: return triangle lists in a local frame ----------
const sp=(x,e)=>Math.sign(x)*Math.pow(Math.abs(x),e);
// superellipsoid: e1 shapes top/bottom, e2 shapes the sides (1 = round, small = boxy)
function blob(rx,ry,rz,e1=1,e2=1,{seg=16,ring=10,v0=-Math.PI/2,v1=Math.PI/2,u0=-Math.PI,u1=Math.PI}={}){
 const P=(u,v)=>[rx*sp(Math.cos(v),e1)*sp(Math.sin(u),e2),ry*sp(Math.sin(v),e1),rz*sp(Math.cos(v),e1)*sp(Math.cos(u),e2)];
 const t=[];for(let i=0;i<ring;i++)for(let j=0;j<seg;j++){const va=v0+(v1-v0)*i/ring,vb=v0+(v1-v0)*(i+1)/ring,ua=u0+(u1-u0)*j/seg,ub=u0+(u1-u0)*(j+1)/seg;
  const a=P(ua,va),b=P(ub,va),c=P(ub,vb),d=P(ua,vb);t.push([a,b,c],[a,c,d]);}return t;}
function cyl(r0,r1,h,seg=10,caps=true){const t=[];for(let j=0;j<seg;j++){const a=2*Math.PI*j/seg,b=2*Math.PI*(j+1)/seg;
 const p=(r,y,ang)=>[r*Math.sin(ang),y,r*Math.cos(ang)];const A=p(r0,0,a),B=p(r0,0,b),C=p(r1,h,b),D=p(r1,h,a);t.push([A,B,C],[A,C,D]);
 if(caps){t.push([[0,0,0],B,A],[[0,h,0],D,C]);}}return t;}
function torus(R,r,seg=24,rs=6){const t=[];const P=(u,v)=>[(R+r*Math.cos(v))*Math.cos(u),r*Math.sin(v),(R+r*Math.cos(v))*Math.sin(u)];
 for(let i=0;i<seg;i++)for(let j=0;j<rs;j++){const ua=2*Math.PI*i/seg,ub=2*Math.PI*(i+1)/seg,va=2*Math.PI*j/rs,vb=2*Math.PI*(j+1)/rs;const a=P(ua,va),b=P(ub,va),c=P(ub,vb),d=P(ua,vb);t.push([a,c,b],[a,d,c]);}return t;}
const box=(x,y,z,round=0.25)=>blob(x,y,z,round,round,{seg:8,ring:6});
// move/rotate a triangle list: rot = [rx,ry,rz] degrees (XYZ), then translate
function T(tris,pos=[0,0,0],rot=[0,0,0]){const [a,b,c]=rot.map(d=>d*Math.PI/180);
 const R=v=>{let [x,y,z]=v;[y,z]=[y*Math.cos(a)-z*Math.sin(a),y*Math.sin(a)+z*Math.cos(a)];[x,z]=[x*Math.cos(b)+z*Math.sin(b),-x*Math.sin(b)+z*Math.cos(b)];[x,y]=[x*Math.cos(c)-y*Math.sin(c),x*Math.sin(c)+y*Math.cos(c)];return [x+pos[0],y+pos[1],z+pos[2]];};
 return tris.map(tr=>tr.map(R));}
// ---------- palette ----------
const lin=h=>{const v=[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)/255);return v.map(c=>c<=0.04045?c/12.92:Math.pow((c+0.055)/1.055,2.4));};
const PEARL='#ecebf2',TRIM='#3a3d4c',GUN='#4b4f5e',GLOVE='#2c2e38';
// ---------- heroes ----------
// Each part: [bone, frameTo(bone), material, tris]. Frame: origin at bone, +Y toward frameTo bone (or world up),
// +Z toward the character's front. Units are metres.
const PARTS={
 helmet:(o)=>[
  ['Head',null,'pearl',T(blob(.125*o.hs,.14*o.hs,.135*o.hs,.75,.85),[0,.11,.01])],
  ['Head',null,'visor',T(blob(.118*o.hs,o.visorH||.04,.075,.35,.9,{u0:-1.25,u1:1.25,seg:14,ring:4}),[0,.115,.075*o.hs])],
  ['Neck',null,'trim',T(cyl(.075,.07,.11,10),[0,-.04,0])]],
 torso:(o)=>[
  ['Chest',null,'pearl',T(blob(.19*o.bulk,.13,.135*o.bulk,.45,.45),[0,.02,.02])],
  ['Chest',null,'pearl',T(blob(.11*o.bulk,.035,.09,.4,.4),[0,.145,0])],
  ['Torso',null,'trim',T(blob(.155*o.bulk,.09,.12*o.bulk,.5,.5),[0,0,.0])],
  ['Abdomen',null,'pearl',T(blob(.14*o.bulk,.06,.115*o.bulk,.45,.5),[0,.02,.015])],
  ['Hips',null,'trim',T(torus(.135*o.bulk,.022,20,5),[0,-.03,.0],[0,0,0])],
  ...(o.core?[['Chest',null,'glow',T(cyl(.03,.03,.02,8),[0,.03,.13*o.bulk+.005],[90,0,0])]]:[]),
 ],
 limbs:(o)=>['L','R'].flatMap(s=>[
  ['UpperArm.'+s,'LowerArm.'+s,'pearl',T(blob(.085*o.pad,.07*o.pad,.085*o.pad,.6,.8,{v0:-.3}),[0,.02,0])],
  ['LowerArm.'+s,'Wrist.'+s,'pearl',T(blob(.05*o.bulk,.09,.05*o.bulk,.5,.7),[0,.13,0])],
  ['Wrist.'+s,'Middle2.'+s,'trim',T(blob(.045,.05,.035,.6,.6),[0,.05,0])],
  ['UpperLeg.'+s,'LowerLeg.'+s,'pearl',T(blob(.075*o.bulk,.13,.07*o.bulk,.5,.7),[0,.2,.02])],
  ['LowerLeg.'+s,'Foot.'+s,'pearl',T(blob(.062*o.bulk,.15,.065*o.bulk,.5,.7),[0,.2,.01])],
  ['LowerLeg.'+s,'Foot.'+s,'trim',T(blob(.05,.04,.05,.5,.5),[0,.01,.035])],
  ['Foot.'+s,null,'pearl',T(blob(.065,.06,.12,.4,.5),[0,.045,.06])],
 ]),
};
// guns: built along +Z (barrel) with the grip at the origin, attached to the hand
const GUNS={
 shotgun:()=>[...T(box(.05,.06,.22),[0,.05,.12]),...T(cyl(.03,.03,.22,10),[0,.07,.3],[90,0,0]),...T(box(.025,.06,.03),[0,0,.0],[15,0,0]),...T(box(.04,.05,.1),[0,.04,-.12])],
 smg:()=>[...T(box(.03,.045,.13),[0,.04,.08]),...T(cyl(.014,.014,.12,8),[0,.05,.2],[90,0,0]),...T(box(.02,.05,.025),[0,0,0],[15,0,0]),...T(box(.018,.06,.02),[0,-.01,.1])],
 rail:()=>[...T(box(.035,.05,.36),[0,.05,.16]),...T(cyl(.016,.016,.38,8),[0,.06,.5],[90,0,0]),...T(cyl(.025,.025,.14,8),[0,.11,.12],[90,0,0]),...T(box(.02,.055,.025),[0,0,0],[15,0,0]),...T(box(.03,.05,.12),[0,.04,-.16])],
 pistol:()=>[...T(box(.028,.04,.11),[0,.05,.06]),...T(box(.022,.055,.025),[0,0,0],[15,0,0])],
 rivet:()=>[...T(box(.05,.07,.16),[0,.05,.08]),...T(cyl(.035,.03,.12,10),[0,.06,.22],[90,0,0]),...T(box(.025,.06,.03),[0,0,0],[15,0,0]),...T(cyl(.04,.04,.05,10),[0,.13,.05],[0,0,90])],
 lance:()=>[...T(cyl(.014,.014,1.4,8),[0,-.55,0]),...T(cyl(.03,0,.22,6),[0,.85,0])],
};
const GLOWS={rail:()=>T(box(.008,.008,.34),[0,.10,.18]),lance:()=>T(cyl(.032,0,.24,6),[0,.85,0]),shotgun:()=>T(box(.052,.008,.1),[0,.1,.1]),smg:()=>T(box(.032,.006,.06),[0,.08,.08]),pistol:()=>T(box(.03,.006,.05),[0,.085,.05]),rivet:()=>T(cyl(.02,.02,.02,8),[0,.15,.05],[0,0,90])};
const HEROES={
 bulwark:{base:'male',suit:'#e0602c',visor:'#ffb020',o:{hs:1.08,bulk:1.18,pad:1.45,core:true},guns:{R:'shotgun'}},
 nova:{base:'female',suit:'#d23a62',visor:'#ffc2dc',o:{hs:1,bulk:.95,pad:1,visorH:.05},guns:{R:'smg',L:'smg'},extra:'ring'},
 prism:{base:'female',suit:'#6c44c8',visor:'#6ff3ff',o:{hs:1,bulk:1,pad:1.1},guns:{R:'rail'},extra:'halo_cape'},
 cinder:{base:'male',suit:'#d8701f',visor:'#ff3d3d',o:{hs:1,bulk:1.05,pad:1.15,core:true},guns:{R:'lance'},extra:'hood'},
 aegis:{base:'female',suit:'#13805e',visor:'#d8ff3d',o:{hs:1,bulk:.95,pad:1.05},guns:{R:'pistol'},extra:'shield'},
 gearwork:{base:'male',suit:'#c99520',visor:'#5fe6ff',o:{hs:1.05,bulk:1.12,pad:1.2},guns:{R:'rivet'},extra:'goggles'},
};
const EXTRAS={
 ring:(h)=>[['Hips',null,'glow',T(torus(.34,.008,40,4),[0,.02,0],[0,0,-14])]],
 halo_cape:(h)=>[['Head',null,'glow',T(torus(.12,.009,32,4),[0,.34,-.02],[0,0,0])],
   ['Chest',null,'suit',T(blob(.18,.4,.02,.3,.6),[0,-.24,-.13],[-8,0,0])],
   ['Chest',null,'pearl',T(blob(.21,.04,.05,.4,.5),[0,.13,-.12])]],
 hood:(h)=>[['Head',null,'suit',T(blob(.165,.18,.17,.8,.9,{u0:-2.5,u1:2.5,seg:18}),[0,.1,-.03])],
   ['Chest',null,'suit',T(blob(.24,.1,.17,.5,.7),[0,.14,-.02])]],
 shield:(h)=>[['Chest',null,'pearl',T(cyl(.24,.24,.03,20),[0,.02,-.2],[90,0,0])],
   ['Chest',null,'glow',T(box(.035,.12,.012,.2),[0,.02,-.235])],['Chest',null,'glow',T(box(.12,.035,.012,.2),[0,.02,-.235])]],
 goggles:(h)=>[['Head',null,'visor',T(cyl(.035,.035,.03,10),[.05,.12,.12],[90,0,0])],['Head',null,'visor',T(cyl(.035,.035,.03,10),[-.05,.12,.12],[90,0,0])],
   ['Chest',null,'trim',T(box(.07,.16,.02,.3),[.09,.0,.15],[0,0,-30])],['Chest',null,'trim',T(box(.07,.16,.02,.3),[-.09,.0,.15],[0,0,30])],
   ['Chest',null,'suit',T(blob(.2,.08,.16,.6,.7),[0,.16,0])]],
};
for(const [id,h] of Object.entries(HEROES)){
 const file=`${DIR}/${id}.glb`;const doc=await io.read(file);const r=doc.getRoot();const buf=r.listBuffers()[0];
 const J={};for(const n of r.listNodes())J[n.getName()]=n;
 // drop the head (the helmet replaces it) and leftovers
 for(const n of r.listNodes())if(/_Head$/.test(n.getName())||n.getName()==='Backpack')n.dispose();
 // skin / gloves read as undersuit
 for(const m of r.listMaterials())if(/^Skin$/.test(m.getName()))m.setBaseColorFactor([...lin(GLOVE),1]).setRoughnessFactor(.7);
 const mats={pearl:[PEARL,.28,0],trim:[TRIM,.55,.2],suit:[h.suit,.6,0],glow:[h.visor,.3,0,true],visor:[h.visor,.15,0,true],gun:[GUN,.45,.4]};
 const M={};for(const [k,[c,rough,metal,em]] of Object.entries(mats)){const m=doc.createMaterial('PS_'+k).setBaseColorFactor([...lin(c),1]).setRoughnessFactor(rough).setMetallicFactor(metal);if(em)m.setEmissiveFactor(lin(c)).setExtension;M[k]=m;}
 let parts=[...PARTS.helmet(h.o),...PARTS.torso(h.o),...PARTS.limbs(h.o)];
 for(const [side,g] of Object.entries(h.guns)){// Quaternius gun poses point the index finger along the barrel: barrel -> fingers (+Y), gun top -> back of the hand.
  const sg=side==='R'?1:-1;
  const fit=g==='lance'?(tris=>T(tris,[0,.07,0])):(tris=>tris.map(tr=>tr.map(v=>[sg*v[1],v[2]+.05,sg*v[0]])));
  parts.push(['Wrist.'+side,'Middle2.'+side,'gun',fit(GUNS[g]())]);parts.push(['Wrist.'+side,'Middle2.'+side,'glow',fit(GLOWS[g]())]);}
 if(h.extra)parts.push(...EXTRAS[h.extra](h));
 // group triangles per (bone, material)
 const groups=new Map();
 for(const [bone,to,mat,tris] of parts){const b=J[bone];if(!b)throw new Error(id+': no bone '+bone);
  const o=b.getWorldTranslation();let y=[0,1,0];if(to&&J[to])y=norm(sub(J[to].getWorldTranslation(),o));
  let z=sub([0,0,1],mulS(y,dot([0,0,1],y)));if(Math.hypot(...z)<1e-3)z=[0,0,1];z=norm(z);const x=cross(y,z);
  const F=[...x,0,...y,0,...z,0,...o,1];const L=inv(b.getWorldMatrix());
  const key=bone+'|'+mat;if(!groups.has(key))groups.set(key,{bone:b,mat,pos:[],nrm:[]});const g=groups.get(key);
  for(const tr of tris){const w=tr.map(v=>xf(L,xf(F,v)));let n=cross(sub(w[1],w[0]),sub(w[2],w[0]));if(Math.hypot(...n)<1e-12)continue;n=norm(n);
   for(const v of w){g.pos.push(...v);g.nrm.push(...n);}}}
 for(const g of groups.values()){
  const prim=doc.createPrimitive().setAttribute('POSITION',doc.createAccessor().setType('VEC3').setArray(new Float32Array(g.pos)).setBuffer(buf))
   .setAttribute('NORMAL',doc.createAccessor().setType('VEC3').setArray(new Float32Array(g.nrm)).setBuffer(buf)).setMaterial(M[g.mat]);
  const node=doc.createNode('Armour_'+g.bone.getName()+'_'+g.mat).setMesh(doc.createMesh('Armour_'+g.mat).addPrimitive(prim));g.bone.addChild(node);}
 // make the gun-ready idle the default idle
 for(const a of r.listAnimations()){const n=a.getName();if(/\|Idle$/.test(n))a.setName(n.replace(/Idle$/,'Relaxed'));}
 for(const a of r.listAnimations()){const n=a.getName();if(/\|Idle_Gun$/.test(n))a.setName(n.replace(/Idle_Gun$/,'Idle'));}
 await doc.transform(prune());await io.write(file,doc);console.log('armoured',id,groups.size,'parts');}
