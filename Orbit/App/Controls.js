(()=>{
 if(location.origin!=='https://vortexchat.95-170-96-49.sslip.io')return
 const sheet=document.createElement('style')
 sheet.textContent='#tgNav{visibility:hidden!important;pointer-events:none!important}html body button[data-glass-ios]{opacity:0!important;transition:none!important}html body :is(#sidebar,#contactsPage,#settingsModal,#profileModal){padding-top:env(safe-area-inset-top)!important}'
 document.head.append(sheet)
 const native=window.orbitGlass===true,ids=new WeakMap()
 let last='',seq=0,pressed=null,raf=0
 const icons={voiceBtn:'mic.fill',sendButton:'arrow.up',backBtn:'chevron.left',newChatBtn:'plus',newChatHeaderBtn:'square.and.pencil',fabNewChatBtn:'plus',fxSearchBtn:'magnifyingglass',voiceCallBtn:'phone.fill',videoCallBtn:'video.fill',chatInfoBtn:'info.circle',emojiBtn:'face.smiling',stickerBtn:'face.smiling',attachBtn:'paperclip',declineCallBtn:'phone.down.fill',acceptCallBtn:'phone.fill',endCallBtn:'phone.down.fill'}
 function render(){
  raf=0
  const nav=document.getElementById('tgNav')
  const bar=!!nav?.offsetWidth
  const tab=nav?.querySelector('button.active')?.dataset.nav||'settings'
  const nb=document.getElementById('navBadge')
  const controls=[],live=new Set()
  if(native)for(const b of document.querySelectorAll('button:not(#tgNav button)')){
   if(!b.offsetWidth||controls.length>=60)continue
   const r=b.getBoundingClientRect()
   if(r.width<28||r.height<27||r.height>68||r.top<0||r.bottom>innerHeight||r.left<0||r.right>innerWidth+1)continue
   const symbol=icons[b.id]||(b.matches('.modal-close,.close-btn')?'xmark':'')
   const title=symbol?'':b.textContent.trim()
   if(!symbol&&(!title||b.childElementCount||title.length>32||title.length*7>r.width-4))continue
   if(!b.contains(document.elementFromPoint(r.x+r.width/2,r.y+r.height/2)))continue
   if(!ids.has(b))ids.set(b,++seq)
   live.add(b)
   const kind=/^(declineCall|endCall|settingsDelete)Btn$/.test(b.id)?'danger':b.id==='acceptCallBtn'?'accept':b.matches('#sendButton,[type=submit],.btn-primary,.ob-btn')?'primary':'plain'
   controls.push({key:ids.get(b),x:r.x,y:r.y,w:r.width,h:r.height,title,symbol,kind,disabled:b.disabled,pressed:pressed===b})
  }
  const state=JSON.stringify({bar,tab,badge:nb?.offsetWidth?parseInt(nb.textContent)||0:0,controls,width:innerWidth})
  if(state===last)return
  window.webkit.messageHandlers.vortex.postMessage(state)
  last=state
  document.querySelectorAll('[data-glass-ios]').forEach(b=>{if(!live.has(b))b.removeAttribute('data-glass-ios')})
  for(const b of live)if(!b.hasAttribute('data-glass-ios'))b.setAttribute('data-glass-ios','')
 }
 function update(){if(!raf)raf=requestAnimationFrame(render)}
 window.vcNative=(action,key)=>{if(action==='tab')window.tgNav?.(key);update()}
 new MutationObserver(update).observe(document.body,{childList:true,subtree:true,attributes:true,attributeFilter:['disabled','hidden','class','style']})
 for(const k of ['scroll','resize','transitionend','animationend','focusin','focusout'])addEventListener(k,update,true)
 addEventListener('pointerdown',e=>{pressed=e.target.closest('button');update()},true)
 for(const k of ['pointerup','pointercancel'])addEventListener(k,()=>{pressed=null;update()},true)
 update()
})()
