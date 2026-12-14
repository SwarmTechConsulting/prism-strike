// Step 1: copy a CC0 Quaternius character per hero, recolour it to the PrismStrike palette,
// and strip meshopt/quantization (Godot 4.7 can't import them).
// Usage: node recolor.mjs <out_dir> [<lowpoly_dir>]
import {NodeIO} from '@gltf-transform/core';import {ALL_EXTENSIONS} from '@gltf-transform/extensions';import {MeshoptDecoder} from 'meshoptimizer';import {prune,dequantize} from '@gltf-transform/functions';
await MeshoptDecoder.ready;const io=new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({'meshopt.decoder':MeshoptDecoder});
const lin=h=>{const v=[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)/255);return v.map(c=>c<=0.04045?c/12.92:Math.pow((c+0.055)/1.055,2.4));};
const PEARL='#e9e6ef',DARK='#2a2c38';
const L=process.argv[3]||'node_modules/@netforge/asset-library-files/library/lowpoly/';
const HEROES={
 bulwark:{src:'adventurer',suit:'#ff6a3d',map:{Green:'suit',LightGreen:'suit',Brown:'pearl',Brown2:'pearl',Grey:'dark',Black:'dark',Gold:'glow'}},
 nova:{src:'adventurer',suit:'#ff3d81',map:{Green:'suit',LightGreen:'pearl',Brown:'pearl',Brown2:'dark',Grey:'dark',Black:'dark',Gold:'glow'},drop:['Backpack']},
 prism:{src:'hooded_adventurer',suit:'#8b5cf6',map:{LightBrown:'pearl',Brown2:'pearl',DarkBrown:'suit',Brown:'dark',Metal:'pearl',White:'pearl',Metal_Dark:'dark',Black:'suit',Gold:'glow'},drop:['Sword']},
 cinder:{src:'monarch',suit:'#ff9d2f',map:{Blue:'suit',Beige:'pearl',Metal:'pearl',Metal_Dark:'dark',DarkBrown:'dark',Gold:'glow'}},
 aegis:{src:'hooded_adventurer',suit:'#0fb98a',map:{LightBrown:'pearl',Brown2:'suit',DarkBrown:'suit',Brown:'dark',Metal:'pearl',White:'pearl',Metal_Dark:'dark',Black:'dark',Gold:'glow'},drop:['Sword']},
 gearwork:{src:'worker',suit:'#eab308',map:{Shirt:'suit',Pants:'dark',Socks:'pearl'}},
};
const out=process.argv[2];
for(const [id,h] of Object.entries(HEROES)){const doc=await io.read(L+h.src+'.glb');const r=doc.getRoot();
 for(const n of r.listNodes()) if((h.drop||[]).includes(n.getName())){n.dispose();}
 for(const m of r.listMaterials()){const k=h.map[m.getName()];if(!k)continue;
  const c=k==='suit'?lin(h.suit):k==='pearl'?lin(PEARL):k==='dark'?lin(DARK):lin(h.suit);
  m.setBaseColorFactor([...c,1]);m.setRoughnessFactor(k==='pearl'?0.35:0.6);m.setMetallicFactor(0);
  if(k==='glow')m.setEmissiveFactor(c);}
 for(const e of r.listExtensionsUsed()) if(e.extensionName==='EXT_meshopt_compression') e.dispose();
 await doc.transform(dequantize(),prune());
 for(const e of r.listExtensionsUsed()) if(e.extensionName==='KHR_mesh_quantization') e.dispose();
 await io.write(`${out}/${id}.glb`,doc);console.log(id);}
