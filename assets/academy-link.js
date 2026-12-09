(function(){'use strict';
var cfg=window.ASATUK_SUPABASE;if(!cfg||!window.ASATUKAuth||!window.supabase)return;
var db=window.ASATUKAuth.getClient(cfg),done=false;
function place(){if(document.getElementById('academy-mgmt-card'))return;
 var a=document.createElement('a');a.id='academy-mgmt-card';a.className='mr-card';a.href='academy-workspace.html';
 a.innerHTML='<span class="mr-ico" aria-hidden="true" style="background:#0f766e"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 10L12 5 2 10l10 5 10-5z"/><path d="M6 12v5c3 2 9 2 12 0v-5"/></svg></span><span class="mr-txt"><b>Skills Academy Management</b><span>Instructor applications, academic reviews, course approvals, bookings and finance.</span></span><span class="mr-go">Open &#8599;</span>';
 var m=document.getElementById('metrics'),main=document.querySelector('#app main.wrap'),room=document.getElementById('meeting-room-card');
 if(room&&room.parentNode)room.parentNode.insertBefore(a,room.nextSibling);else if(m&&m.parentNode)m.parentNode.insertBefore(a,m);else if(main){var h=main.querySelector('.head');main.insertBefore(a,h?h.nextSibling:main.firstChild)}}
function check(){if(done)return;var gate=document.getElementById('dashboard')||document.getElementById('app');if(!gate||gate.hidden)return;db.auth.getSession().then(function(r){if(!r.data||!r.data.session)return;done=true;return db.rpc('academy_my_access').then(function(x){var d=x.data;if(d&&(d.admin||d.oversight||(d.team||[]).length||(d.sg||[]).length||(d.fin||[]).length)){var n=0,t=setInterval(function(){place();if(document.getElementById('academy-mgmt-card')||++n>40)clearInterval(t)},250)}})}).catch(function(){done=false})}
check();setInterval(function(){if(!done&&!document.hidden)check()},4000);
})();
