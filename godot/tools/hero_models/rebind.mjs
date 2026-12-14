// Step 2: flatten the armature node (Quaternius exports a 100x scaled, rotated armature) into the bones
// and rebind skins to the rest pose, so Godot's mesh bounds match what is drawn.
// Usage: node rebind.mjs <file.glb>...
// Rebind skinned meshes to their rest pose so vertex data is in world metres.
// After this, each skinned mesh node has an identity transform and its AABB matches what is drawn.
import {NodeIO} from '@gltf-transform/core';import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
const io=new NodeIO().registerExtensions(ALL_EXTENSIONS);
const mul=(a,b)=>{const o=new Array(16).fill(0);for(let c=0;c<4;c++)for(let r=0;r<4;r++){let s=0;for(let k=0;k<4;k++)s+=a[k*4+r]*b[c*4+k];o[c*4+r]=s;}return o;};
function inv(m){const [a00,a01,a02,a03,a10,a11,a12,a13,a20,a21,a22,a23,a30,a31,a32,a33]=m;
const b00=a00*a11-a01*a10,b01=a00*a12-a02*a10,b02=a00*a13-a03*a10,b03=a01*a12-a02*a11,b04=a01*a13-a03*a11,b05=a02*a13-a03*a12,b06=a20*a31-a21*a30,b07=a20*a32-a22*a30,b08=a20*a33-a23*a30,b09=a21*a32-a22*a31,b10=a21*a33-a23*a31,b11=a22*a33-a23*a32;
let d=b00*b11-b01*b10+b02*b09+b03*b08-b04*b07+b05*b06;d=1/d;
return [(a11*b11-a12*b10+a13*b09)*d,(a02*b10-a01*b11-a03*b09)*d,(a31*b05-a32*b04+a33*b03)*d,(a22*b04-a21*b05-a23*b03)*d,(a12*b08-a10*b11-a13*b07)*d,(a00*b11-a02*b08+a03*b07)*d,(a32*b02-a30*b05-a33*b01)*d,(a20*b05-a22*b02+a23*b01)*d,(a10*b10-a11*b08+a13*b06)*d,(a01*b08-a00*b10-a03*b06)*d,(a30*b04-a31*b02+a33*b00)*d,(a21*b02-a20*b04-a23*b00)*d,(a11*b07-a10*b09-a12*b06)*d,(a00*b09-a01*b07+a02*b06)*d,(a31*b01-a30*b03-a32*b00)*d,(a20*b03-a21*b01+a22*b00)*d];}
const xp=(m,v,w)=>[0,1,2].map(r=>m[r]*v[0]+m[4+r]*v[1]+m[8+r]*v[2]+m[12+r]*w);
for(const f of process.argv.slice(2)){const doc=await io.read(f);const r=doc.getRoot();
 const done=new Set();
 const preJ=new Map();
 for(const node of r.listNodes()){const skin=node.getSkin();if(!skin||!node.getMesh())continue;const ibm=skin.getInverseBindMatrices();
  preJ.set(node,skin.listJoints().map((j,i)=>mul(j.getWorldMatrix(),Array.from(ibm.getElement(i,new Array(16))))));}
 // 1) Push uniform scale on armature nodes down into joint translations, so no node above the bones is scaled.
 const jointSet=new Set(r.listSkins().flatMap(k=>k.listJoints()));
 const desc=n=>[n,...n.listChildren().flatMap(desc)];
 const qmul=(a,b)=>[a[3]*b[0]+a[0]*b[3]+a[1]*b[2]-a[2]*b[1],a[3]*b[1]-a[0]*b[2]+a[1]*b[3]+a[2]*b[0],a[3]*b[2]+a[0]*b[1]-a[1]*b[0]+a[2]*b[3],a[3]*b[3]-a[0]*b[0]-a[1]*b[1]-a[2]*b[2]];
 const qrot=(q,v)=>{const p=qmul(qmul(q,[v[0],v[1],v[2],0]),[-q[0],-q[1],-q[2],q[3]]);return [p[0],p[1],p[2]];};
 const doneAcc=new Set();
 const mapOut=(ch,fn,size)=>{const out=ch.getSampler().getOutput();if(doneAcc.has(out))return;doneAcc.add(out);const arr=out.getArray().slice();
   for(let i=0;i<arr.length;i+=size){const v=fn(Array.from(arr.slice(i,i+size)));for(let k=0;k<size;k++)arr[i+k]=v[k];}out.setArray(arr);};
 // Flatten every armature node (a non-joint ancestor of joints) to identity: fold its rotation and uniform scale into the joints below.
 for(const a of r.listNodes()){ if(jointSet.has(a)||a.getMesh())continue;
  const kids=a.listChildren().filter(c=>jointSet.has(c)); if(!kids.length)continue;
  const s=a.getScale()[0], qa=a.getRotation(), ta=a.getTranslation();
  const all=desc(a).slice(1).filter(n=>!n.getSkin());
  for(const n of all){ if(kids.includes(n))continue; n.setTranslation(n.getTranslation().map(x=>x*s)); }
  for(const k of kids){ const t=k.getTranslation(); const nt=qrot(qa,t.map(x=>x*s)); k.setTranslation([nt[0]+ta[0],nt[1]+ta[1],nt[2]+ta[2]]); k.setRotation(qmul(qa,k.getRotation())); }
  for(const anim of r.listAnimations())for(const ch of anim.listChannels()){const n=ch.getTargetNode();if(!all.includes(n))continue;const path=ch.getTargetPath();
   if(kids.includes(n)){ if(path==='translation')mapOut(ch,t=>{const nt=qrot(qa,t.map(x=>x*s));return [nt[0]+ta[0],nt[1]+ta[1],nt[2]+ta[2]];},3); else if(path==='rotation')mapOut(ch,q=>qmul(qa,q),4); }
   else if(path==='translation') mapOut(ch,t=>t.map(x=>x*s),3);}
  a.setScale([1,1,1]).setRotation([0,0,0,1]).setTranslation([0,0,0]); console.log('flattened',a.getName(),s);}
 for(const node of r.listNodes()){const skin=node.getSkin(),mesh=node.getMesh();if(!skin||!mesh)continue;
  const joints=skin.listJoints();const ibmAcc=skin.getInverseBindMatrices();
  const J=preJ.get(node);
  for(const prim of mesh.listPrimitives()){
   const P=prim.getAttribute('POSITION'),N=prim.getAttribute('NORMAL'),JA=prim.getAttribute('JOINTS_0'),WA=prim.getAttribute('WEIGHTS_0');
   for(const acc of [P,N]){if(!acc||done.has(acc))continue;done.add(acc);
    const isN=acc===N;
    for(let i=0;i<acc.getCount();i++){const v=acc.getElement(i,[0,0,0]);const j=JA.getElement(i,[0,0,0,0]),w=WA.getElement(i,[0,0,0,0]);
     const o=[0,0,0];for(let k=0;k<4;k++){if(!w[k])continue;const t=xp(J[j[k]],v,isN?0:1);for(let c=0;c<3;c++)o[c]+=w[k]*t[c];}
     if(isN){const l=Math.hypot(...o)||1;o.forEach((x,c)=>o[c]=x/l);}
     acc.setElement(i,o);}}
   // morph targets ignored (none expected)
  }
  // new IBM = inverse(joint world at rest)
  const arr=new Float32Array(joints.length*16);joints.forEach((j,i)=>arr.set(inv(j.getWorldMatrix()),i*16));
  const newIbm=doc.createAccessor().setType('MAT4').setArray(arr).setBuffer(r.listBuffers()[0]);skin.setInverseBindMatrices(newIbm);
  node.setTranslation([0,0,0]).setRotation([0,0,0,1]).setScale([1,1,1]);
 }
 // tolerate shared skins: compute once already handled per node (skins re-set identically)
 await io.write(f,doc);console.log('rebound',f);}
