// Draws every Home card picture into the website and the app:
//   cat draw.mjs export.mjs > all.mjs && node all.mjs <repo folder> [only these, by name]
scene.coming=()=>shade()+turn(cal(55,28,97,85,'red','',''),-12)+turn(star(103,80,2.6),-12)+pot(151,121,.93)+star(45,43);
const root=process.argv[2];
const browser=await chromium.launch({channel:'chrome',headless:true});
const pg=await browser.newPage({viewport:{width:528,height:404}});
const {default:sharp}=await import(process.env.SHARP);
let total=0;
const only=process.argv.slice(3), keys=Object.keys(scene).filter(k=>!only.length||only.includes(k));
for(const k of keys){ix++;
 await pg.setContent('<style>body{margin:0;background:transparent}</style><svg width="528" height="404" viewBox="-10 -10 220 168.33" xmlns="http://www.w3.org/2000/svg">'+defs()+scene[k]()+'</svg>');
 const png=await pg.screenshot({omitBackground:true});
 const webp=await sharp(png).webp({quality:86,alphaQuality:90,effort:6}).toBuffer();total+=webp.length;
 write(root+'/frontend/public/cards/'+k+'.webp',webp);write(root+'/mobile/assets/cards/'+k+'.webp',webp);
}
await browser.close();console.log(keys.length,'pictures',Math.round(total/1024)+'KB');
