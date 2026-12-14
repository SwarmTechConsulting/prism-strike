// Step 1: copy a CC0 Quaternius base body per hero, recolour it to the hero's suit colour,
// and strip meshopt/quantization (Godot 4.7 can't import them).
// Usage: node recolor.mjs <out_dir> [<lowpoly_dir>]
import {NodeIO} from '@gltf-transform/core';import {ALL_EXTENSIONS} from '@gltf-transform/extensions';import {MeshoptDecoder} from 'meshoptimizer';import {prune,dequantize} from '@gltf-transform/functions';
await MeshoptDecoder.ready;const io=new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({'meshopt.decoder':MeshoptDecoder});
const lin=h=>{const v=[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)/255);return v.map(c=>c<=0.04045?c/12.92:Math.pow((c+0.055)/1.055,2.4));};
const PEARL='#e9e6ef',DARK='#2a2c38';
const L=process.argv[3]||'node_modules/@netforge/asset-library-files/library/lowpoly/';
const MALE={src:'adventurer',map:{Green:'suit',LightGreen:'suit',Brown:'suit',Brown2:'suit',Grey:'dark',Black:'dark',Gold:'glow'},drop:['Backpack']};
const FEMALE={src:'hooded_adventurer',map:{LightBrown:'suit',Brown2:'dark',DarkBrown:'dark',Brown:'dark',Metal:'pearl',White:'pearl',Metal_Dark:'dark',Black:'suit',Gold:'glow'},drop:['Sword']};
const HEROES={
 bulwark:{...MALE,suit:'#e0602c'}, nova:{...FEMALE,suit:'#d23a62'}, prism:{...FEMALE,suit:'#6c44c8'},
 cinder:{...MALE,suit:'#d8701f'}, aegis:{...FEMALE,suit:'#13805e'}, gearwork:{...MALE,suit:'#c99520'},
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
