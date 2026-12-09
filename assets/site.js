(function(){
var d=document,rm=matchMedia('(prefers-reduced-motion:reduce)').matches;
/* mobile menu */
var nv=d.querySelector('nav'),mb=d.querySelector('.menu');
if(mb)mb.addEventListener('click',function(){var o=nv.classList.toggle('open');mb.setAttribute('aria-expanded',o)});if(nv)nv.querySelectorAll('a').forEach(function(a){a.addEventListener('click',function(){if(nv.classList.contains('open')){nv.classList.remove('open');if(mb)mb.setAttribute('aria-expanded','false')}})});
d.addEventListener('keydown',function(e){if(e.key==='Escape'&&nv&&nv.classList.contains('open')){nv.classList.remove('open');mb.setAttribute('aria-expanded','false')}});
/* scroll reveal */
if('IntersectionObserver' in window&&!rm){
var sel='.head,.cols>div,.ev li,.card,.about p,.post,.tile,.faq details,.form,.two>div,.ticks li,.ty>*,.sp-lead,.sp-facts,.sp-collage figure,.sp-trio figure,.mv-item,.stats>div,.split>*,.groups>div,.why li,.reports>div,.partners>div,.sub-grid>*,.lede';
var els=[].slice.call(d.querySelectorAll('main '+sel.split(',').join(',main ')));
var io=new IntersectionObserver(function(en){en.forEach(function(x){if(x.isIntersecting){x.target.classList.add('in');io.unobserve(x.target)}})},{threshold:.12,rootMargin:'0px 0px -6% 0px'});
var strip=matchMedia('(max-width:640px)').matches;
els.forEach(function(el,i){if(strip&&el.parentNode.classList.contains('gallery'))return;var sib=[].indexOf.call(el.parentNode.children,el);el.classList.add('rv');el.style.setProperty('--d',Math.min(sib,6)*.08+'s');io.observe(el)});
/* hero plan draws itself */
d.querySelectorAll('.plan *').forEach(function(el,i){el.setAttribute('pathLength','1');el.style.setProperty('--d',(i*.06)+'s')});
/* gentle parallax on the plan */
var p=d.querySelector('.plan');
if(p&&!matchMedia("(max-width:860px)").matches){var t=false;addEventListener('scroll',function(){if(t)return;t=true;requestAnimationFrame(function(){p.style.transform='translateY('+Math.min(scrollY,700)*.18+'px)';t=false})},{passive:true})}
}
/* forms: send to Formspree (emails the committee); fall back to mailto */
d.querySelectorAll('form[data-next]').forEach(function(f){
var msg=f.querySelector('.form-msg'),btn=f.querySelector('button[type=submit]');
function show(t,err){msg.hidden=false;msg.className='form-msg'+(err?' error':'');msg.innerHTML=t;msg.scrollIntoView({block:'nearest',behavior:'smooth'})}
f.addEventListener('submit',function(e){
e.preventDefault();
if(f.dataset.busy==='1')return;
var fd=new FormData(f);
f.dataset.busy='1';btn.disabled=true;var label=btn.textContent;btn.textContent='Sending...';
fetch(f.action,{method:'POST',body:fd,headers:{'Accept':'application/json'}})
.then(function(r){return r.json().catch(function(){return {}}).then(function(j){
/* only treat as success when Formspree confirms it saved the submission */
if(!r.ok||j.error||j.errors)throw 0;
var next=f.dataset.next;
if(f.dataset.passName!==undefined)next+='?ok=1&n='+encodeURIComponent((f.elements.name.value||'').trim());
location.href=next})})
.catch(function(){f.dataset.busy='0';
var to=f.dataset.mailto,subj=(f.dataset.prefix||'')+(f.elements[f.dataset.subject]?f.elements[f.dataset.subject].value:'')+' - '+f.elements.name.value;
var lines=[];fd.forEach(function(v,k){if(k[0]!=='_'&&k!=='form')lines.push(k+': '+v)});
var href='mailto:'+to+'?subject='+encodeURIComponent(subj)+'&body='+encodeURIComponent(lines.join('\n'));
show((f.dataset.errmsg||'We could not send this automatically.')+' Please check your connection and press the button to try again, or <a href="'+href+'">send it by email instead</a>.',true);
btn.disabled=false;btn.textContent=label;});
});});
/* gallery lightbox */
var g=d.querySelector('.gallery');
if(g){var lb=d.createElement('div');lb.className='lb';lb.setAttribute('role','dialog');lb.setAttribute('aria-label','Photo');lb.innerHTML='<div></div>';d.body.appendChild(lb);
g.addEventListener('click',function(e){var t=e.target.closest('.tile');if(!t)return;var c=t.querySelector('img,.ph-img').cloneNode(true);lb.firstChild.innerHTML='';lb.firstChild.appendChild(c);var p=d.createElement('p');p.textContent=t.querySelector('figcaption').textContent;lb.firstChild.appendChild(p);lb.classList.add('open')});
lb.addEventListener('click',function(){lb.classList.remove('open')});
d.addEventListener('keydown',function(e){if(e.key==='Escape')lb.classList.remove('open')});}
})();
/* v2: energy upgrade */
(function(){
var d=document,fine=matchMedia('(hover:hover) and (pointer:fine)').matches,rm=matchMedia('(prefers-reduced-motion:reduce)').matches;
d.querySelectorAll('.navbar li').forEach(function(l,i){l.style.setProperty('--i',i)});
d.querySelectorAll('.ev li>b:first-child').forEach(function(b){if(/TBC/i.test(b.textContent))b.classList.add('tbc')});
if(rm)return;
var pg=d.createElement('div');pg.className='pg';pg.setAttribute('aria-hidden','true');d.body.appendChild(pg);
var tk=false;function up(){tk=false;var h=d.documentElement.scrollHeight-innerHeight;pg.style.transform='scaleX('+(h>0?Math.min(scrollY/h,1):0)+')'}
addEventListener('scroll',function(){if(!tk){tk=true;requestAnimationFrame(up)}},{passive:true});up();
var hero=d.querySelector('.hero');
if(hero){
var hb=hero.querySelector('.hero-body');
if(hb){var s=d.createElement('a');s.className='scroll';s.href='#main';s.innerHTML='<i aria-hidden="true"></i>Scroll';hb.appendChild(s)}
if(fine){var r=0;
hero.addEventListener('pointermove',function(e){if(r)return;r=requestAnimationFrame(function(){r=0;var b=hero.getBoundingClientRect();hero.style.setProperty('--sx',e.clientX-b.left+'px');hero.style.setProperty('--sy',e.clientY-b.top+'px');hero.classList.add('lit')})});
hero.addEventListener('pointerleave',function(){hero.classList.remove('lit')})}}
})();
/* social links: edit here. An empty URL shows the name as plain text until you add the link. */
(function(){
var S=[['Instagram','@asa_tuk','https://www.instagram.com/asa_tuk/'],['Facebook','ASA TUK',''],['TikTok','@asa_tuk','https://www.tiktok.com/@asa_tuk'],['LinkedIn','ASA TUK',''],['X','@asa_tuk','https://x.com/asa_tuk'],['YouTube','ASA TUK',''],['WhatsApp','','']];
function build(cls,withHandle){
var w=document.createElement('div');w.className='soc '+cls;
var l=document.createElement('b');l.textContent='Follow us';w.appendChild(l);
S.forEach(function(s){
var t=s[0]+(withHandle&&s[1]?' '+s[1]:'');
var e;
if(s[2]){e=document.createElement('a');e.href=s[2];e.target='_blank';e.rel='noopener noreferrer';e.setAttribute('aria-label',s[0]+(s[1]?', '+s[1]:'')+' (opens in a new tab)')}
else e=document.createElement('span');
e.textContent=t;w.appendChild(e)});
return w}
/* Admin Portal navigation is provided by the page template only. */
var c=document.querySelector('#cf');
if(c){var col=c.parentNode.firstElementChild;if(col)col.appendChild(build('soc-c',true))}
})();
/* header: Discover dropdown + expandable search */
(function(){var d=document,nv=d.querySelector('nav[aria-label="Main"]');if(!nv)return;
var desk=matchMedia('(min-width:1024px)'),hov=matchMedia('(hover:hover)'),t;
function set(el,o){el.classList.toggle('open',o);var b=el.querySelector('.nv-dd-btn');if(b)b.setAttribute('aria-expanded',o)}
var dds=[].slice.call(nv.querySelectorAll('.nv-dd'));
dds.forEach(function(el){var b=el.querySelector('.nv-dd-btn'),m=el.querySelector('.nv-dd-menu'),links=[].slice.call(m.querySelectorAll('a'));
 b.addEventListener('click',function(e){e.stopPropagation();var hoverMode=desk.matches&&hov.matches;set(el,hoverMode?true:!el.classList.contains('open'))});
 el.addEventListener('mouseenter',function(){if(desk.matches&&hov.matches){clearTimeout(t);set(el,true)}});
 el.addEventListener('mouseleave',function(){if(desk.matches&&hov.matches){t=setTimeout(function(){set(el,false)},180)}});
 el.addEventListener('focusout',function(e){if(!el.contains(e.relatedTarget))set(el,false)});
 el.addEventListener('keydown',function(e){var i=links.indexOf(d.activeElement);
  if(e.key==='Escape'){set(el,false);b.focus()}
  else if(e.key==='ArrowDown'){e.preventDefault();set(el,true);(links[i+1]||links[0]).focus()}
  else if(e.key==='ArrowUp'&&i>-1){e.preventDefault();(links[i-1]||b).focus()}});
 links.forEach(function(a){a.addEventListener('click',function(){set(el,false)})})});
d.addEventListener('click',function(e){dds.forEach(function(el){if(!el.contains(e.target))set(el,false)})});
var s=nv.querySelector('.srch'),sb=s&&s.querySelector('.srch-btn'),q=d.getElementById('q');
if(s&&sb&&q){function so(o){s.classList.toggle('open',o);sb.setAttribute('aria-expanded',o);if(o)q.focus();else{q.blur();var r=d.getElementById('res');if(r)r.className=''}}
 sb.addEventListener('click',function(e){e.stopPropagation();so(!s.classList.contains('open'))});
 q.addEventListener('focus',function(){s.classList.add('open');sb.setAttribute('aria-expanded','true')});
 d.addEventListener('click',function(e){if(desk.matches&&!s.contains(e.target)&&!q.value)so(false)});
 d.addEventListener('keydown',function(e){if(e.key==='Escape'&&desk.matches&&s.classList.contains('open')){so(false);sb.focus()}else if(e.key==='/'&&!/input|textarea|select/i.test((e.target.tagName||''))&&desk.matches){e.preventDefault();so(true)}})}
})();
/* header: rotating emoji beside the Online Shop link */
(function(){var d=document,els=[].slice.call(d.querySelectorAll('.nv-emo'));if(!els.length)return;
var E=['😎','😊','😉','😁','🤩','😏','🥳','😜','😌','🙃','😇','🤗','😍','😶‍🌫️','🧐','🤓','🤭','🤫','🐰','🐻','🐻‍❄️','🐨','🐩','🐕','🐈','🐤','🐥','👀','👣','😣'];
var last=-1,timer;try{var v=parseInt(sessionStorage.getItem('nvEmo'),10);if(!isNaN(v))last=v}catch(e){}
function pick(){var i;do{i=Math.floor(Math.random()*E.length)}while(i===last&&E.length>1);last=i;try{sessionStorage.setItem('nvEmo',String(i))}catch(e){}return E[i]}
function swap(first){var g=pick();els.forEach(function(n){if(first){n.textContent=g;n.classList.add('in');return}
 n.classList.remove('in');n.classList.add('out');setTimeout(function(){n.textContent=g;n.classList.remove('out');void n.offsetWidth;n.classList.add('in')},180)})}
function tick(){clearTimeout(timer);timer=setTimeout(function(){if(!d.hidden)swap(false);tick()},2000+Math.random()*1000)}
swap(true);tick();
d.addEventListener('visibilitychange',function(){if(!d.hidden){swap(false);tick()}});
addEventListener('pageshow',function(e){if(e.persisted){swap(false);tick()}});
})();

/* Warm the Skills Academy before it is opened: start fetching on hover/touch of any link to it. */
(function(){var done=false;function warm(e){var a=e.target.closest&&e.target.closest('a[href$="skills-academy.html"]');if(!a||done)return;done=true;['skills-academy.html','assets/academy.css','assets/academy.js'].forEach(function(u){var l=document.createElement('link');l.rel='prefetch';l.href=u;document.head.appendChild(l)})}
document.addEventListener('pointerover',warm,{passive:true});document.addEventListener('touchstart',warm,{passive:true})})();
