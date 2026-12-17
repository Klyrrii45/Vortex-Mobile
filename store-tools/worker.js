import JSZip from 'jszip'
import forge from 'node-forge'
import signing from 'zsign-wasm/binary/zsign-wasm.min.js'

// One job in an isolated, network-disabled worker. Only the Vortex distribution is accepted.
const APP='Payload/Vortex.app/'
function identity(p12,password,certs){
  let pfx
  try {
    let binary=''
    for(let i=0;i<p12.length;i+=8192) binary+=String.fromCharCode(...p12.subarray(i,i+8192))
    pfx=forge.pkcs12.pkcs12FromAsn1(forge.asn1.fromDer(binary),false,password)
  } catch {throw 'Проверь пароль и файл .p12.'}
  const bags=pfx.safeContents.flatMap(x=>x.safeBags)
  const key=bags.find(b=>b.key?.n)?.key
  if(!key)throw 'В .p12 не найден закрытый ключ RSA.'
  const cert=bags.find(b=>b.cert?.publicKey.n?.equals(key.n))?.cert
  if(!cert)throw 'В .p12 нет сертификата к этому ключу.'
  if(new Date()>cert.validity.notAfter || new Date()<cert.validity.notBefore)throw 'Сертификат ещё не действует или уже истёк.'
  const der=certs.map(s=>forge.util.decode64(s)).find(binary=>{
    try{
      const leaf=forge.pki.certificateFromAsn1(forge.asn1.fromDer(binary))
      return leaf.signature===cert.signature && leaf.publicKey.n.equals(key.n)
    }catch{return false}
  })
  if(!der)throw 'Этот сертификат не входит в выбранный профиль.'
  let valid=false
  try{
    const ca=forge.pki.certificateFromAsn1(forge.asn1.fromDer(forge.util.decode64(appleG3)))
    valid=ca.verify(cert)
  }catch{}
  if(!valid)throw 'Для подписи нужен сертификат Apple WWDR G3. Для другого типа скачай исходный IPA и используй ESign.'
  return {name:cert.subject.getField('CN')?.value || 'Сертификат iOS',der:Uint8Array.from(der,c=>c.charCodeAt(0))}
}
// zsign may return success and write CodeResources even if CMS generation failed.
function checkSignature(bytes,der){
  const v=new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength)
  const le=p=>v.getUint32(p,true),be=p=>v.getUint32(p)
  if(le(0)!==0xfeedfacf || le(4)!==0x0100000c)throw 'Неверная архитектура приложения.'
  let start=0,end=0
  for(let i=0,p=32;i<le(16)&&i<1024;i++,p+=le(p+4)){
    if(le(p)===0x1d){start=le(p+8);end=start+le(p+12);break}
  }
  if(!start||end>bytes.length||be(start)!==0xfade0cc0||start+be(start+4)>end)throw 'В приложении нет блока подписи.'
  for(let i=0;i<be(start+8)&&i<128;i++){
    const item=start+12+i*8
    if(be(item)!==0x10000)continue
    const slot=start+be(item+4),size=be(slot+4)
    if(be(slot)!==0xfade0b01||size<128||slot+size>end)break
    const cms=bytes.subarray(slot+8,slot+size)
    if(cms[0]===0x30 && cms.some((b,i)=>b===der[0] && der.every((x,j)=>cms[i+j]===x)))return
  }
  throw 'Криптографическая подпись не создана. Проверь сертификат.'
}
async function sign({ipa,p12,password,profile,certs}){
  const {name,der}=identity(p12,password,certs)
  const input=await JSZip.loadAsync(ipa)
  const client=await signing.ZsignWasmClient.create({moduleOptions:{print:()=>{},printErr:()=>{}}})
  client.setLogLevel(0)
  const fs=client.mod.FS,base='/work/'
  fs.mkdirTree(base+APP)
  for(const entry of Object.values(input.files)){
    if(entry.dir)continue
    if(!entry.name.startsWith(APP)||entry.name.includes('..'))throw 'Неизвестный формат IPA.'
    fs.writeFile(base+entry.name,await entry.async('uint8array'))
  }
  fs.writeFile('/key.p12',p12)
  fs.writeFile('/cert.der',der)
  fs.writeFile('/profile.mobileprovision',profile)
  client.signBundle('/work',{pkeyFile:'/key.p12',certFile:'/cert.der',provFile:'/profile.mobileprovision',password,forceSign:true})
  checkSignature(fs.readFile(base+APP+'Vortex'),der)
  const zip=new JSZip()
  function collect(dir){
    for(const n of fs.readdir(base+dir)){
      if(n==='.'||n==='..')continue
      const rel=dir+n,abs=base+rel
      if(fs.isDir(fs.stat(abs).mode))collect(rel+'/')
      else zip.file(rel,fs.readFile(abs),{unixPermissions:rel===APP+'Vortex'?0o100755:0o100644})
    }
  }
  collect(APP)
  if(!zip.file(APP+'_CodeSignature/CodeResources')||!zip.file(APP+'embedded.mobileprovision'))
    throw 'Не удалось подписать приложение.'
  const data=await zip.generateAsync({type:'uint8array',platform:'UNIX',compression:'DEFLATE'})
  return {data,name}
}
self.onmessage=async({data})=>{
  try{
    const signed=await sign(data)
    self.postMessage(signed,[signed.data.buffer])
  }catch(e){self.postMessage({error:typeof e==='string'?e:'Ошибка подписи. Проверь сертификат и профиль iOS.'})}
  finally{data.p12.fill(0);data.password='';self.close()}
}
