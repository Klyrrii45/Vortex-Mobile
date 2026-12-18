'use strict'
const $=q=>document.querySelector(q)
const version='1.5.0'
const apps={
 ios:{version,os:'iPhone',system:'iOS 16+',format:'IPA',size:'1996 КБ',file:'Vortex-iOS-unsigned.ipa',hash:'16f77b760634aef3032f4a5e88608dfdd8aaaf118af62237e368475c33ecef03',desc:'IPA для ESign. Уведомления — через Safari.'},
 android:{version,os:'Android',system:'Android 8+',format:'APK',size:'983 КБ',file:'Vortex-Android.apk',hash:'8f7b1b5a18c647a120060bde464c8362c610f84e846e4e2e1664bef8c0044b21',desc:'Звонки и уведомления при закрытом приложении.'}
}
const prefs={get(k){try{return localStorage.getItem('vxStore.'+k)}catch{}},set(k,v){try{localStorage.setItem('vxStore.'+k,v)}catch{}}}
const esc=s=>String(s).replace(/[&<>"']/g,k=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[k])
const icon=n=>'<svg aria-hidden="true"><use href="assets/symbols.svg#'+n+'"/></svg>'
const art=k=>'<div class="art '+k+'"><svg viewBox="0 0 80 80" aria-hidden="true"><path d="M7 16h18l19 39-8 16zM40 43l14-27h19L48 65z"/><path class="spark" d="M40 4Q41 16 53 17Q41 18 40 30Q39 18 27 17Q39 16 40 4"/></svg></div>'
const btn=(a,t,i)=>'<button data-op="'+a+'" aria-label="'+t+'" title="'+t+'">'+icon(i)+'</button>'
const row=(a,t,s,i,r=icon('chevron-right'))=>'<button class="row" data-op="'+a+'"><span class="circle">'+icon(i)+'</span><span class="copy">'+t+'<small>'+s+'</small></span>'+r+'</button>'
const toggle=(a,t,s,i,on)=>row(a,t,s,i,'<span class="switch '+(on?'on':'')+'"></span>').replace('class="row"','class="row" role="switch" aria-checked="'+!!on+'"')
const badge='<svg aria-label="Релиз Vortex" viewBox="0 0 24 24"><path d="M9 2Q12 -1 15 2L17 4Q21 3 21 7L22 10Q25 12 22 15L20 17Q21 21 17 21L15 22Q12 25 9 22L7 20Q3 21 3 17L2 15Q-1 12 2 9L4 7Q3 3 7 3Z"/><path d="m8 12 3 3 5-6"/></svg>'
let page='store',detail='ios',busy=false,toastTimer,outputURL='',job,selected=false
function toast(text){$('#toast').textContent=text;$('#toast').hidden=false;clearTimeout(toastTimer);toastTimer=setTimeout(()=>$('#toast').hidden=true,3500)}
function theme(){
 const light=prefs.get('light')==='true'
 document.documentElement.classList.toggle('light',light)
 $('meta[name=theme-color]').content=light?'#e7f2fe':'#101a2a'
}
function nav(target){
 if(busy)return toast('Дождись завершения подписи')
 page=target
 $('nav').hidden=page!=='store'
 if(page!=='certificate'){$('#password').value='';$('#password').type='password'}
 document.querySelectorAll('main').forEach(m=>m.hidden=m.id!==page)
 const titles={settings:'Настройки',certificate:'Сертификат',downloads:'Загрузки',details:'Приложение'}
 $('#head').innerHTML=page==='store'?'<img src="assets/bag.svg" alt=""><h1>Vortex Store</h1><div class="tools">'+btn('search','Поиск','search')+btn('downloads','Загрузки','arrow-down-to-line')+btn('settings','Настройки','settings')+'</div>':btn('store','В магазин','arrow-left')+'<h1>'+titles[page]+'</h1>'
 $('nav').innerHTML=[['store','Магазин','shopping-bag'],['certificate','Подпись','badge-check'],['settings','Настройки','settings']].map(([key,title,svg])=>'<button data-op="'+key+'" class="'+(key===page||key==='store'&&['details','downloads'].includes(page)?'active':'')+'" aria-label="'+title+'">'+icon(svg)+'<span>'+title+'</span></button>').join('')
 if(page==='settings')settings()
 if(page==='downloads')downloads()
 if(page==='details')details()
 if(page==='certificate')refreshPicker()
 if(page==='store'&& !$('#searchbar').hidden){$('#searchbar').hidden=true;$('#searchbar input').value='';catalog()}
 scrollTo(0,0)
}
function catalog(){
 const query=$('#searchbar input').value.trim().toLowerCase()
 $('#catalog').innerHTML=Object.entries(apps).filter(([k,a])=>('vortex chat '+k+' '+a.os+' '+a.desc+' '+a.format+' '+a.system+' '+(k==='ios'?'айфон айос':'андроид')).toLowerCase().includes(query)).map(([k,a])=>
 '<article class="card"><button data-op="info-'+k+'" aria-label="Подробнее о Vortex Chat для '+a.os+'">'+art(k)+'</button><div><button class="name" data-op="info-'+k+'">Vortex Chat '+badge+'</button><small>'+a.system+' · '+a.size+'</small><p class="summary">'+a.desc+'</p><div class="meta"><span class="tag">'+a.version+'</span><button class="download" data-op="'+(k==='ios'?'info-ios':'save-android')+'">'+icon('download')+'Скачать '+a.format+'</button></div></div></article>').join('')
 $('#empty').hidden=!!$('#catalog').children.length
 $('#support').innerHTML='<button class="banner" data-op="certificate"><span class="circle">'+icon('shield-check')+'</span><span>Сертификат iOS<small>Добавить файлы и подписать Vortex на устройстве</small></span>'+icon('chevron-right')+'</button>'
}
function details(){
 const a=apps[detail]
 $('#details').innerHTML='<div class="hero">'+art(detail)+'<div><div class="name">Vortex Chat '+badge+'</div><small>'+a.system+' · '+a.version+' · '+a.size+'</small></div></div><div class="panel">'+
 (detail==='ios'?row('certificate','Подписать IPA','Выбрать .p12 и .mobileprovision','badge-check'):'')+
 row('save-'+detail,'Скачать '+a.format,detail==='ios'?'Без подписи, для ESign':'Подписанный файл для Android','download')+
 (detail==='ios'?row('alerts','Уведомления на iPhone','Установить через Safari на экран «Домой»','globe'):'')+
 row('web','Открыть веб-версию','Вход с тем же аккаунтом','globe')+'</div><h3>Как установить</h3><div class="privacy"><p>'+
 (detail==='ios'?'Для подписи на этом устройстве выбери свой сертификат и профиль iOS. Готовый IPA сохрани в «Файлы». Для установки открой его в совместимом установщике. Если сертификат уже есть в ESign, скачай исходный IPA, импортируй его в ESign и выбери подпись.':'Открой скачанный APK на телефоне и подтверди установку. В настройках Vortex открой «Уведомления и звонки» и включи доставку.')+
 '</p></div><h3>Версия '+a.version+'</h3><div class="panel">'+row('release','Релиз на GitHub','Klyrrii45 / Vortex-Mobile','external-link')+'</div>'
}
function settings(){
 const light=prefs.get('light')==='true'
 $('#settings').innerHTML='<h3>Внешний вид</h3><div class="panel">'+toggle('theme','Светлая тема',light?'Включена':'Тёмное оформление','moon',light)+'</div><h3>Подпись</h3><div class="panel">'+
 row('certificate','Сертификат',outputURL?'IPA готов к скачиванию':selected?'Файлы выбраны':'Не выбран','badge-check')+'</div><h3>Обновления</h3><div class="panel">'+
 toggle('updates','Проверять обновления','При открытии и во время работы магазина','refresh-cw',prefs.get('updates')!=='false')+
 row('check','Проверить сейчас','Версия в каталоге · '+version,'refresh-cw')+'</div><h3>Хранилище</h3><div class="panel">'+
 row('downloads','Загрузки','История на этом устройстве','hard-drive')+row('erase','Очистить историю','Скачанные файлы останутся на устройстве','trash-2')+'</div><h3>О магазине</h3><div class="panel">'+row('release','Vortex Mobile','Исходный код и релизы','external-link')+row('licenses','Лицензии','Шрифты, иконки и библиотеки','info')+'</div>'
}
function downloads(){
 const items=Object.entries({...apps,signed:{format:'IPA с подписью'}}).map(([k,a])=>[k,a,Number(prefs.get(k))]).filter(v=>v[2]).sort((a,b)=>b[2]-a[2])
 $('#downloads').innerHTML='<div class="panel">'+(items.map(([k,a,t])=>row(k==='signed'?'certificate':'save-'+k,'Vortex Chat · '+a.format,new Date(t).toLocaleString('ru-RU'),'file-down')).join('')||row('store','Загрузок пока нет','Выбрать приложение','shopping-bag'))+'</div><p class="note">Здесь отмечены запросы на скачивание. Файлы ищи в папке «Загрузки» на устройстве.</p>'
}
function pick(id,t,ext,i){
 return row(id,t,ext,i).replace('<button','<label').replace('data-op="'+id+'"','for="'+id+'"').replace('<small>','<small id="name-'+id+'">').replace('</button>','<input type="file" id="'+id+'"></label>')
}
$('#picker').innerHTML=pick('p12','Сертификат','.p12 или .pfx','file-key')+pick('profile','Профиль iOS','.mobileprovision','file-badge')
function refreshPicker(){
 const a=$('#p12').files[0],b=$('#profile').files[0]
 selected=!!(a||b)
 $('#name-p12').textContent=a?.name||'.p12 или .pfx'
 $('#name-profile').textContent=b?.name||'.mobileprovision'
 $('.secret button').innerHTML=icon($('#password').type==='text'?'eye-off':'eye')
}
function resetResult(){
 if(outputURL)URL.revokeObjectURL(outputURL)
 outputURL=''
 $('#result').replaceChildren()
 $('[data-op=sign]').hidden=false
}
function resetFields(){
 for(const id of ['#p12','#profile','#password'])$(id).value=''
 $('#password').type='password'
 clearMatch()
 refreshPicker()
}
for(const el of [$('#p12'),$('#profile'),$('#password')])el.oninput=()=>{resetResult();refreshPicker()}
const originalID='chat.vortex.mobile'
let selection=0
function clearMatch(){
 selection++
 $('#bundle').textContent=originalID
 $('#match').replaceChildren()
 $('#match').hidden=true
}
function checkProfileFile(b){
 if(!/\.mobileprovision$/i.test(b.name)||!b.size||b.size>2097152)throw 'Нужен профиль .mobileprovision до 2 МБ.'
}
function planIdentifier(id){
 const split=id?.indexOf('.')??-1
 if(split<1)throw 'В профиле не найден App ID для iOS. Выбери другой файл .mobileprovision.'
 const prefix=id.slice(0,split),pattern=id.slice(split+1)
 const wildcard=pattern==='*'||pattern.endsWith('.*')
 const base=wildcard?pattern.slice(0,-1):pattern
 const bundleId=wildcard?(originalID.startsWith(base)?originalID:base+'vortexchat'):pattern
 if(!/^[A-Za-z0-9]{10}$/.test(prefix)||bundleId.length>255||
    !/^[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)*$/.test(bundleId)||/^com\.apple(?:\.|$)/i.test(bundleId))
   throw 'Недопустимый App ID. Нужен профиль для Vortex или совместимый профиль с *.'
 return {prefix,pattern,bundleId,confirm:!wildcard&&bundleId!==originalID}
}
function parseProfile(bytes){
 const content=new TextDecoder().decode(bytes)
 const start=content.indexOf('<plist'),end=content.indexOf('</plist>',start)
 if(start<0||end<0)throw 'Выбери файл профиля .mobileprovision.'
 const xml=new DOMParser().parseFromString(content.slice(start,end+8),'application/xml')
 function field(dict,name){return [...dict?.children||[]].find(n=>n.tagName==='key'&&n.textContent===name)?.nextElementSibling}
 const root=xml.querySelector('plist > dict')
 const expiry=Date.parse(field(root,'ExpirationDate')?.textContent)
 if(!Number.isFinite(expiry))throw 'Не удалось прочитать профиль.'
 if(expiry<=Date.now())throw 'Срок действия профиля истёк.'
 const entitlements=field(root,'Entitlements')
 const plan=planIdentifier(field(entitlements,'application-identifier')?.textContent.trim())
 const values=k=>[...field(root,k)?.children||[]].map(n=>n.textContent.trim())
 const prefixes=values('ApplicationIdentifierPrefix')
 const teams=values('TeamIdentifier')
 const team=field(entitlements,'com.apple.developer.team-identifier')?.textContent.trim()||''
 if(prefixes.length&&!prefixes.includes(plan.prefix)||!teams.length||team&&!teams.includes(team))
   throw 'В профиле не совпадают данные разработчика. Выбери другой профиль iOS.'
 if(values('Platform').length&&!values('Platform').includes('iOS'))throw 'Этот профиль предназначен для другой платформы. Выбери профиль iOS.'
 if(!field(root,'ProvisionedDevices')?.children.length && field(root,'ProvisionsAllDevices')?.tagName!=='true')throw 'Профиль не разрешает прямую установку на iPhone.'
 const certs=[...field(root,'DeveloperCertificates')?.children||[]].map(n=>n.textContent.replace(/\s/g,''))
 if(!certs.length)throw 'В профиле нет сертификатов.'
 return {expiry,certs,plan:{...plan,team}}
}
async function previewProfile(){
 clearMatch()
 resetResult()
 refreshPicker()
 const file=$('#profile').files[0],ticket=selection,box=$('#match')
 if(!file)return
 box.hidden=false
 box.textContent='Проверяем профиль…'
 try{
  checkProfileFile(file)
  const {plan,expiry}=parseProfile(new Uint8Array(await file.arrayBuffer()))
  if(selection!==ticket)return
  const {confirm,bundleId,pattern}=plan
  const changed=bundleId!==originalID
  $('#bundle').textContent=changed?'Исходный ID · '+originalID:originalID
  const title=confirm?'В профиле указан другой ID':changed?'Подобран ID для Vortex':'ID соответствует профилю'
  box.innerHTML='<div class="match-title">'+icon(confirm?'info':'circle-check')+title+'</div>'+
   '<strong>'+esc(bundleId)+'</strong><small>Профиль до '+new Date(expiry).toLocaleDateString('ru-RU')+'</small>'+
   (confirm?'<p>Этот профиль разрешает только один ID. Если он принадлежит другому приложению, выбери другой профиль, чтобы не заменить его.</p>'+
    '<label><input id="approve-id" type="checkbox">Этот ID выделен для моей сборки Vortex</label>':
    changed?'<p>Профиль '+esc(pattern)+' разрешает этот ID. Изменится только скачиваемая копия. Она установится отдельно от версии с исходным ID.</p>':'')
  if(confirm){
   $('#approve-id').dataset.id=bundleId
   $('#approve-id').onchange=resetResult
  }
 }catch(e){
  if(selection===ticket)box.innerHTML='<p class="error">'+esc(typeof e==='string'?e:'Не удалось прочитать профиль.')+'</p>'
 }
}
$('#profile').addEventListener('change',previewProfile)
async function getIPA(){
 const r=await fetch('assets/'+apps.ios.file+'?v=150',{cache:'no-store'})
 if(!r.ok)throw 'Не удалось загрузить Vortex.'
 const data=await r.arrayBuffer()
 const hex=[...new Uint8Array(await crypto.subtle.digest('SHA-256',data))].map(n=>n.toString(16).padStart(2,'0')).join('')
 if(hex!==apps.ios.hash)throw 'Контрольная сумма IPA не совпадает. Обнови магазин.'
 return new Uint8Array(data)
}
function localSign(data){
 return new Promise((resolve,reject)=>{
  const frame=document.createElement('iframe')
  frame.hidden=true;frame.setAttribute('sandbox','allow-scripts')
  const timer=setTimeout(()=>finish({error:'Время ожидания истекло. Попробуй ещё раз.'}),60000)
  function finish(msg){
    clearTimeout(timer);window.removeEventListener('message',receive);frame.remove();job=null
    if(msg.error)reject(msg.error);else resolve(msg)
  }
  function receive(e){if(e.source===frame.contentWindow && e.origin==='null')finish(e.data)}
  window.addEventListener('message',receive)
  job=()=>finish({error:'Подпись отменена.'})
  frame.onload=()=>frame.contentWindow?.postMessage(data,'*',[data.ipa.buffer,data.profile.buffer,data.p12.buffer])
  frame.src='assets/signer.html?v=profile2'
  document.body.append(frame)
 })
}
async function sign(){
 if(busy)return
 resetResult()
 const a=$('#p12').files[0],b=$('#profile').files[0],button=$('[data-op=sign]')
 const controls=Array.from($('#certificate').querySelectorAll('button,input'))
 try{
  if(!a||!b)throw 'Выбери сертификат и профиль iOS.'
  if(!/\.(p12|pfx)$/i.test(a.name)||!a.size||a.size>524288)throw 'Нужен файл .p12 или .pfx размером до 512 КБ.'
  checkProfileFile(b)
  busy=true;controls.forEach(c=>c.disabled=true);button.textContent='Подписываем…'
  const profile=new Uint8Array(await b.arrayBuffer())
  const {expiry,certs,plan}=parseProfile(profile)
  const approval=$('#approve-id')
  if(plan.confirm&&(!approval?.checked||approval.dataset.id!==plan.bundleId))
   throw 'Подтверди, что этот ID выделен для Vortex, или выбери другой профиль.'
  const ipa=await getIPA()
  const p12=new Uint8Array(await a.arrayBuffer())
  const password=$('#password').value
  $('#password').value=''
  const signed=await localSign({ipa,profile,p12,password,certs,plan})
  if(signed.bundleId!==plan.bundleId)throw 'Не удалось подтвердить ID готового IPA. Обнови страницу.'
  resetFields()
  if(!(signed.data instanceof Uint8Array)||!signed.data.length)throw 'Не удалось получить IPA.'
  outputURL=URL.createObjectURL(new Blob([signed.data],{type:'application/octet-stream'}))
  $('#result').innerHTML='<div class="privacy"><strong>IPA подписан</strong><p>'+esc(signed.name)+'<br>'+esc(signed.bundleId)+'<br>Профиль до '+new Date(expiry).toLocaleDateString('ru-RU')+'</p><p>Окончательную проверку сертификата и устройства выполняет iOS.</p></div><a class="primary" data-op="signed" download="Vortex-1.5.0.ipa" href="'+outputURL+'">Скачать подписанный IPA</a>'
  button.hidden=true
 }catch(e){$('#result').innerHTML='<p class="error">'+esc(typeof e==='string'?e:'Не удалось подписать IPA. Проверь подключение и файлы.')+'</p>'}
 finally{busy=false;controls.forEach(c=>c.disabled=false);button.textContent='Подписать IPA'}
}
function save(k){
 const a=document.createElement('a')
 a.download=apps[k].file
 a.href='assets/'+a.download+'?v=150'
 document.body.append(a);a.click();a.remove()
 prefs.set(k,Date.now())
}
let nextVersion=''
async function check(silent){
 try{
  const response=await fetch('version.json',{cache:'no-store',signal:AbortSignal.timeout(7000)})
  if(!response.ok)throw Error()
  const info=await response.json()
  if(typeof info.version!=='string'||!/^\d{1,6}\.\d{1,6}\.\d{1,6}$/.test(info.version))throw Error()
  const parts=version.split('.').map(Number),latest=info.version.split('.').map(Number)
  const first=latest.findIndex((part,i)=>part!==parts[i])
  nextVersion=first>=0&&latest[first]>parts[first]?info.version:''
  $('#updateStore').hidden=!nextVersion
  if(nextVersion)$('#updateStore').textContent='Обновить · Vortex Store '+nextVersion
  if(!silent){
   if(nextVersion)nav('store')
   else toast('У тебя последняя версия каталога')
  }
 }catch{if(!silent)toast('Не удалось проверить обновления')}
}
document.addEventListener('click',e=>{
 const button=e.target.closest('[data-op]')
 if(!button)return
 const op=button.dataset.op
 if(['store','settings','certificate','downloads'].includes(op))return nav(op)
 if(op.startsWith('info-')){detail=op.slice(5);return nav('details')}
 if(op.startsWith('save-'))return save(op.slice(5))
 switch(op){
 case 'search':
  $('#searchbar').hidden=!$('#searchbar').hidden
  $('#searchbar input').value='';catalog()
  if(!$('#searchbar').hidden)$('#searchbar input').focus()
  break
 case 'sign':sign();break
 case 'eye':{
  const el=$('#password')
  el.type=el.type==='text'?'password':'text'
  button.setAttribute('aria-label',el.type==='text'?'Скрыть пароль':'Показать пароль');refreshPicker();break
 }
 case 'signed':prefs.set('signed',Date.now());break
 case 'clear':resetFields();resetResult();toast('Данные подписи очищены');break
 case 'erase':for(const id of ['signed','ios','android'])prefs.set(id,'');toast('История очищена');break
 case 'theme':prefs.set('light',prefs.get('light')!=='true');theme();settings();break
 case 'updates':prefs.set('updates',prefs.get('updates')==='false');settings();checkVisible();break
 case 'refresh':
  if(busy||selected||outputURL)return toast('Сначала сохрани IPA и очисти данные подписи')
  if(nextVersion)location.replace('?v='+nextVersion.replaceAll('.',''))
  break
 case 'check':check(false);break
 case 'web':location.href='https://95.170.96.49/';break
 case 'alerts':location.href='https://95.170.96.49/#alerts';break
 case 'release':location.href='https://github.com/Klyrrii45/Vortex-Mobile/releases';break
 case 'licenses':location.href='assets/licenses.txt';break
 }
})
window.addEventListener('pagehide',()=>{job?.();resetFields();resetResult()})
$('#searchbar input').oninput=catalog
theme();catalog()
const updateTarget=location.hash.slice(1).match(/^update-(ios|android)$/)
if(updateTarget)detail=updateTarget[1]
nav(updateTarget?'details':location.hash==='#certificate'?'certificate':'store')
function checkVisible(){
 if(!document.hidden&&prefs.get('updates')!=='false')check(true)
}
checkVisible()
document.addEventListener('visibilitychange',checkVisible)
setInterval(checkVisible,180000)
