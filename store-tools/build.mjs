import fs from 'node:fs'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('.',import.meta.url)))
const modules='node_modules/',site='../docs/'
const read=p=>fs.readFileSync(p,'utf8')
fs.mkdirSync(site+'assets',{recursive:true})
const icons=['search','settings','badge-check','circle-user-round','arrow-left','shopping-bag','shield-check','file-badge','key-round','chevron-right','download','arrow-down-to-line','x','refresh-cw','message-circle','hard-drive','trash-2','file-key','file-check','eye','eye-off','info','lock-keyhole','check','link','external-link','smartphone','package-check','moon','circle-help','chevron-down','palette','cloud-download','arrow-up-right','circle-check','share','chevron-left','file-down','circle-alert','archive','badge','globe','languages']
fs.writeFileSync(site+'assets/symbols.svg','<svg xmlns="http://www.w3.org/2000/svg">'+icons.map(id=>{
 const raw=read(modules+'lucide-static/icons/'+id+'.svg')
 return '<symbol id="'+id+'" viewBox="0 0 24 24">'+raw.slice(raw.indexOf('>',raw.indexOf('<svg'))+1,raw.lastIndexOf('</svg>'))+'</symbol>'
}).join('')+'</svg>')
for(const id of ['latin','cyrillic'])fs.copyFileSync(modules+'@fontsource-variable/nunito/files/nunito-'+id+'-wght-normal.woff2',site+'assets/'+id+'.woff2')
// Public Apple intermediate, pinned here so signing never has to request it.
const ca=Buffer.from(await (await fetch('https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer')).arrayBuffer())
if(createHash('sha256').update(ca).digest('hex')!=='dcf21878c77f4198e4b4614f03d696d89c66c66008d4244e1b99161aac91601f')throw Error('Unexpected public Apple CA')
const code=[
  'const appleG3="'+ca.toString('base64')+'"',
  'self.window=self;',
  read(modules+'jszip/dist/jszip.min.js'),
  read(modules+'node-forge/dist/forge.min.js'),
  'const signing=(()=>{const module={exports:{}},exports=module.exports,require=undefined,__dirname="",__filename="";',
  read(modules+'zsign-wasm/binary/zsign-wasm.min.js'),
  'return module.exports})()',
  read('worker.js').replace(/^import .*$/gm,'')
].join('\n;\n')
const sha=s=>createHash('sha256').update(s).digest('base64')
// Isolate key material behind an opaque origin, with no network access or storage.
const bootstrap=`
const source=atob(document.querySelector('#worker').textContent)
const url=URL.createObjectURL(new Blob([Uint8Array.from(source,x=>x.charCodeAt(0))],{type:'text/javascript'}))
const worker=new Worker(url)
function finish(result){parent.postMessage(result,'*');worker.terminate();URL.revokeObjectURL(url)}
worker.onerror=()=>finish({error:'Браузер заблокировал подпись. Открой магазин в Safari.'})
worker.onmessage=e=>finish(e.data)
window.addEventListener('message',e=>{
 if(e.source!==parent)return
 worker.postMessage(e.data,[e.data.p12.buffer,e.data.ipa.buffer,e.data.profile.buffer])
},{once:true})
`
fs.writeFileSync(site+'assets/signer.html',`<!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'sha256-${sha(bootstrap)}' 'wasm-unsafe-eval'; worker-src blob:; connect-src 'none'; base-uri 'none'; form-action 'none'"><script type="application/octet-stream" id="worker">${Buffer.from(code).toString('base64')}</script><script>${bootstrap}</script>`)
const licenses=['zsign-wasm/LICENSE','node-forge/LICENSE','jszip/LICENSE.markdown','lucide-static/LICENSE','@fontsource-variable/nunito/LICENSE','pako/LICENSE','lie/license.md','immediate/LICENSE.txt','setimmediate/LICENSE.txt','readable-stream/LICENSE','core-util-is/LICENSE','isarray/README.md','inherits/LICENSE','safe-buffer/LICENSE','string_decoder/LICENSE','util-deprecate/LICENSE','process-nextick-args/license.md']
fs.writeFileSync(site+'assets/licenses.txt',licenses.filter(f=>fs.existsSync(modules+f)).map(f=>f+'\n'+read(modules+f)).join('\n\n'))
for(const [file,hash] of Object.entries({'Vortex-iOS-unsigned.ipa':'16f77b760634aef3032f4a5e88608dfdd8aaaf118af62237e368475c33ecef03','Vortex-Android.apk':'8f7b1b5a18c647a120060bde464c8362c610f84e846e4e2e1664bef8c0044b21'})){
 const data=fs.readFileSync('../../'+file)
 if(createHash('sha256').update(data).digest('hex')!==hash)throw Error('Release hash mismatch')
 fs.writeFileSync(site+'assets/'+file,data)
}
