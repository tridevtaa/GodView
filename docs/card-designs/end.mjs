const browser=await chromium.launch({channel:'chrome',headless:true});
const pg=await browser.newPage({viewport:{width:1450,height:990},deviceScaleFactor:2});pg.on('pageerror',e=>console.log('ERROR',String(e).slice(0,100)));
async function capture(name,body,width,styles='',scale=2){
 const page=width===430||scale!==2?await browser.newPage({viewport:{width,height:932},deviceScaleFactor:scale}):pg;
 await page.setContent('<!doctype html><meta charset="utf-8"><style>'+css+styles+'</style><main style="width:'+width+'px">'+body+'</main>');
 await page.evaluate(async()=>{await document.fonts.ready;await Promise.all([...document.images].map(i=>i.decode()))});
 const bad=await page.evaluate(()=>[...document.querySelectorAll('article,.label,.barlabel,.rows,.eyebrow,article span,article b,article strong,.phbody,.phone,.labelpair, .number')].filter(el=>(el.clientWidth>0 && el.scrollWidth>el.clientWidth+2)||(el.clientHeight>0 && el.scrollHeight>el.clientHeight+2)).map(el=>[el.className,el.innerText.slice(0,27),el.scrollWidth-el.clientWidth,el.scrollHeight-el.clientHeight]));
 if(bad.length)console.log(name,JSON.stringify(bad).slice(0,380));
 await page.locator('main').screenshot({path:'png/'+name+'.png',animations:'disabled'});
 if(page!==pg)await page.close();
}
try{
await capture('01-Teacher-Home',phone(),430,'',3);
if(typeof render==='function')await render();
}finally{await browser.close()}

