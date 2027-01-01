import { generateKeyPairSync, createVerify } from 'node:crypto'
const { handle } = await import(new URL(process.argv[2].replace(/\/?$/, '/') + 'handler.ts', 'file://' + process.cwd() + '/'))
const { privateKey, publicKey } = generateKeyPairSync('rsa',{modulusLength:2048})
const acct=JSON.stringify({project_id:'demo',client_email:'x@demo',private_key:privateKey.export({type:'pkcs8',format:'pem'})})
let removed=[], sent=[], logins=0, bad=0; const ok=(n,c,v)=>{console.log(c?'PASS':'FAIL',n,c?'':JSON.stringify(v)); if(!c)bad++}
globalThis.fetch=async(u,o)=>{ if(String(u).includes('oauth2')){logins++; const [h,p,s]=o.body.get('assertion').split('.'); const v=createVerify('RSA-SHA256').update(h+'.'+p).verify(publicKey,Buffer.from(s,'base64url')); return Response.json(v?{access_token:'AT',expires_in:3600}:{}, {status:v?200:401})}
  const m=JSON.parse(o.body).message; sent.push(m); if(m.token==='gone')return new Response('{"error":{"details":[{"errorCode":"UNREGISTERED"}]}}',{status:404}); if(m.token==='bad')return new Response('oops',{status:500}); return Response.json({name:'ok'})}
console.error=()=>{}
const store={notification:async id=>id==='n1'?{id,user_id:'u',type:'rent',title:'T',body:'B',data:{amount:5}}:null,deviceTokens:async()=>['a','gone','bad'],removeDeviceTokens:async t=>{removed=t}}
const cfg={secret:'s3',serviceAccount:acct}, req=(h={},b={notification_id:'n1'},m='POST')=>new Request('http://x',{method:m,headers:h,body:m==='POST'?JSON.stringify(b):undefined})
ok('GET refused',(await handle(req({},{},'GET'),cfg,store)).status===405)
ok('no secret refused',(await handle(req(),cfg,store)).status===401); ok('wrong secret refused',(await handle(req({'x-push-secret':'nope'}),cfg,store)).status===401)
ok('not set up',(await handle(req({'x-push-secret':'s3'}),{},store)).status===503); ok('unknown id',(await handle(req({'x-push-secret':'s3'},{notification_id:'zz'}),cfg,store)).status===404); ok('bad body',(await handle(req({'x-push-secret':'s3'},{}),cfg,store)).status===400)
ok('nothing sent so far',sent.length===0)
const r=await (await handle(req({'x-push-secret':'s3'}),cfg,store)).json(); ok('counts',r.sent===1&&r.gone===1&&r.failed===1,r); ok('dead phone removed',removed.join()==='gone',removed); ok('text values only',sent[0].data.amount==='5'&&sent[0].data.type==='rent',sent[0])
await handle(req({'x-push-secret':'s3'}),cfg,store); ok('signed in to Google once',logins===1,logins)
console.log(bad?'FAILED':'ALL PASSED'); process.exit(bad?1:0)
