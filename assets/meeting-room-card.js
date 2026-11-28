(function(){'use strict';
if(document.getElementById('mr-card-style'))return;
var st=document.createElement('style');st.id='mr-card-style';
st.textContent='.mr-card{display:flex;align-items:center;gap:16px;margin:0 0 18px;padding:18px 20px;border:1px solid var(--line,#deddd5);border-radius:18px;background:linear-gradient(135deg,var(--white,#fffefa),#f6f3ee);color:inherit;text-decoration:none;box-shadow:0 8px 24px #20211e0d;transition:transform .2s ease,box-shadow .2s ease,border-color .2s ease}'
+'.mr-card:hover,.mr-card:focus-visible{transform:translateY(-2px);box-shadow:0 14px 30px #20211e18;border-color:var(--red,#a73a2e)}'
+'.mr-ico{flex:none;width:48px;height:48px;border-radius:14px;display:grid;place-items:center;background:var(--red,#a73a2e);color:#fff}'
+'.mr-txt{flex:1;min-width:0}.mr-txt b{display:block;font-size:18px;line-height:1.25}.mr-txt span{display:block;margin-top:2px;font-size:14px;color:var(--muted,#72736c)}'
+'.mr-go{flex:none;padding:9px 16px;border-radius:999px;border:1px solid var(--line,#deddd5);background:#fff;font-weight:600;white-space:nowrap}'
+'.mr-card:hover .mr-go{background:var(--red,#a73a2e);border-color:var(--red,#a73a2e);color:#fff}'
+'@media(max-width:560px){.mr-card{flex-wrap:wrap}.mr-go{width:100%;text-align:center}}';
document.head.appendChild(st);
function make(){var a=document.createElement('a');a.id='meeting-room-card';a.className='mr-card';a.href='connect.html';
 a.innerHTML='<span class="mr-ico" aria-hidden="true"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="14" height="12" rx="3"/><path d="M16 10.5l6-3.5v10l-6-3.5z"/></svg></span>'
 +'<span class="mr-txt"><b>Meeting room &amp; minutes</b><span>Join live meetings, follow the transcript, and find minutes and action points.</span></span><span class="mr-go">Open &#8599;</span>';return a}
function put(){if(document.getElementById('meeting-room-card'))return true;
 var m=document.getElementById('metrics');
 if(m&&m.parentNode){m.parentNode.insertBefore(make(),m);return true}
 var main=document.querySelector('#app main.wrap');
 if(main){var head=main.querySelector('.head');main.insertBefore(make(),head?head.nextSibling:main.firstChild);return true}
 return false}
if(!put()){var n=0,t=setInterval(function(){if(put()||++n>40)clearInterval(t)},250)}
})();
