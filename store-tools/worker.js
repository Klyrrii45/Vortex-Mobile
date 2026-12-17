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
  const der=forge.asn1.toDer(forge.pki.certificateToAsn1(cert)).getBytes()
  if(!certs.includes(forge.util.encode64(der)))throw 'Этот сертификат не входит в выбранный профиль.'
  return cert.subject.getField('CN')?.value || 'Сертификат iOS'
}
async function sign({ipa,p12,password,profile,certs}){
  const name=identity(p12,password,certs)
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
  fs.writeFile('/profile.mobileprovision',profile)
  client.signBundle('/work',{pkeyFile:'/key.p12',provFile:'/profile.mobileprovision',password,forceSign:true})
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
