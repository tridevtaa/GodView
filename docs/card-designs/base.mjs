const colors={sea:['#d9f1e8','#34816e'],sky:['#deedff','#3c689a'],clay:['#fbe4d6','#a85a37'],rose:['#ffe2e4','#aa4960'],sun:['#fff0c9','#935d12'],iris:['#eae4fe','#6b5b9a'],leaf:['#e5efd6','#507338'],ash:['#e6ebf2','#435873']};
function art(key){ix++;return '<svg class="scene" viewBox="0 0 200 148" xmlns="http://www.w3.org/2000/svg">'+defs()+scene[key]()+'</svg>'}
let data={},groups=[];
const add=(key,hue,name,empty,num,desc,kind,...params)=>{data[key]={key,hue,name,empty,num,desc,kind,params}};
add('periods','sea','Today’s periods','No periods today','4 periods','Next up · Grade 5A','schedule','Maths','EVS','English','Art');
add('week','sky','Weekly timetable','Timetable not set','21 periods','This week','bars',[4,3,5,4,3,2],['Mon','Tue','Wed','Thu','Fri','Sat'],3);
add('away','sun','Absent today','No absences marked','3 students','Marked absent','people','Aarav M.|4 A','Noor K.|4 A','Diya P.|4 B');
add('absent','leaf','Frequent absences','No frequent absences','2 students','In the past 30 days','track','Kavya S.|6 days','Manav T.|4 days');
add('hw','sky','Homework','Nothing due tomorrow','3 tasks','Due tomorrow','tasks','Maths|4 A','English|4 B','Science|5 A');
add('handed','sea','Submissions','Nothing due this week','24 of 30','Handed in this week','dots',24,30);
const css=`
${[400,500,600,700,800].map(w=>'@font-face{font-family:Montserrat;font-weight:'+w+';src:url("'+face(w)+'")}').join('')}
*{box-sizing:border-box}
body{margin:0;color:#141c26;background:#f5f5f2;font-family:Montserrat,sans-serif;-webkit-font-smoothing:antialiased;font-weight:500;letter-spacing:-.22px;font-variant-numeric:tabular-nums}
article{position:relative;isolation:isolate;overflow:hidden;border-radius:21px;background:white;box-shadow:0 5px 13px -7px #22273912,0 1px 2px #25294109,inset 0 0 0 1px #1e22330c}
.empty{height:135px;display:flex;flex-direction:column;justify-content:center;padding:0 0 0 19px;background:linear-gradient(109deg,#fff 16%,color-mix(in srgb,var(--wash) 16%,white) 49%,var(--wash) 100%);position:relative}
.empty .scene{position:absolute;right:-5px;top:50%;transform:translateY(-50%);height:100%;max-width:49%;overflow:visible}
.eyebrow{font-size:11.6px;line-height:1.25;font-weight:600;letter-spacing:-.17px;color:var(--deep,#647083);margin-bottom:6px}
.empty .eyebrow,.empty strong{width:54%;max-width:54%;position:relative;text-wrap:balance}
.empty strong{font-weight:650;font-size:17px;line-height:1.2;letter-spacing:-.56px}
.phone{background:linear-gradient(#fff 0,#f6f6f3 190px,#f5f5f2);width:430px;height:932px;padding:0 16px;overflow:hidden}
.status{height:48px;padding:15px 25px 0;display:flex;align-items:start;justify-content:space-between;font-size:16px;font-weight:700;letter-spacing:-.35px}
.phoneheader{height:60px;display:flex;align-items:center;justify-content:space-between;padding:0 4px 10px;font-weight:700;font-size:23px;letter-spacing:-.9px}
.phoneheader b{font-size:14px;letter-spacing:-.2px}
.phoneheader span{font-weight:500;color:#647280;font-size:12px;letter-spacing:-.15px}
.monogram{display:grid;place-items:center;border-radius:50%;background:#1e293b;color:white;width:35px;height:35px;font-weight:600}
.phbody{display:grid;gap:10px}
.phone .empty{height:105px;padding-left:20px;border-radius:20px}
.phone .empty strong{font-size:17px;max-width:58%;width:58%;letter-spacing:-.62px}
.phone .empty .eyebrow{font-size:12px;margin-bottom:4px}
.phone .empty .scene{height:112%;right:0}
.dock{padding-top:14px}
.dockrow,.dock nav,.navicon{display:flex;align-items:center;justify-content:space-between}
.dockrow{gap:10px}
.dock nav,.searchbar{background:white;box-shadow:0 6px 18px #21233012,0 1px 4px #20202209,inset 0 0 0 1px #18243410;border-radius:42px}
.searchbar{flex:1;padding:13px 16px;display:flex;align-items:center;gap:10px;height:44px;font-size:14px;color:#747a86}
.plus,.navicon{display:grid;place-items:center}
.plus,.navicon.sel{background:#172233;color:white;border-radius:26px}
.plus{width:44px;height:44px}
.dock nav{margin-top:10px;padding:6px 14px;height:60px}
.navicon{width:58px;height:46px}
`;
const ico=(d,size=21,c='currentColor',w=1.75)=>'<svg width="'+size+'" height="'+size+'" fill="none" viewBox="0 0 24 24">'+l(d,c,w)+'</svg>';
const status='<div class="status"><b>1:28</b><svg width="73" height="18" viewBox="0 0 73 18">'+rep(4,i=>r(1+4*i,11-i*2.5,3,4+i*2.5,1,ink))+l('M24 6Q31 0 38 6M26 9Q31 5 36 9M29 12Q31 10 33 12',ink,2.3)+o(31,14,1,1,ink)+r(46,3,23,12,3,'none','#919191',1)+r(48,5,15,8,1,ink)+r(70,7,1.6,4,.8,gray)+'</svg></div>';
const dock='<div class="dock"><div class="dockrow"><div class="searchbar">'+ico('M17 10a7 7 0 1 1 -14 0a7 7 0 1 1 14 0M15 15L22 22',21,ink)+'Search students and parents</div><div class="plus">'+ico('M12 4V20M4 12H20',22)+'</div></div><nav>'+['M3 10L12 2L21 10V21H15V14H9V21H3Z','M1 9L12 3L23 9L12 15ZM5 12V17L12 21L19 17V12M23 9V16','M2 10L22 2L15 22L10 14L2 10ZM10 14L22 2','M3 3H10V10H3ZM14 3H21V10H14ZM3 14H10V21H3ZM14 14H21V21H14Z'].map((d,i)=>'<div class="navicon '+(i?'':'sel')+'">'+ico(d,24,i?ink:white)+'</div>').join('')+'</nav></div>';
const vars=({hue},extra='')=>'style="--wash:'+colors[hue][0]+';--deep:'+colors[hue][1]+';'+extra+'"';
function empty(k,extra=''){let v=data[k];return '<article class="empty '+k+'" '+vars(v,extra)+'>'+art(k)+'<div class="eyebrow">'+v.name+'</div><strong>'+v.empty+'</strong></article>'}
const mobile=(body,title='Home',name='PS')=>'<div class="phone">'+status+'<div class="phoneheader"><div>'+title+'</div><span style="margin-left:auto;margin-right:13px">Thu, 24 Dec</span><b class="monogram">'+name+'</b></div><div class="phbody">'+body+'</div>'+dock+'</div>';
const phone=()=>mobile(['periods','week','away','absent','hw','handed'].map(k=>empty(k)).join(''));

