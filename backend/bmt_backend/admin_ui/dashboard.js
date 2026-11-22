'use strict';

const deskPaths = {
  overview: 'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
  activity: 'M2 13h5l3-8 4 14 3-8h5',
  wallet: 'M4 6l13-3v3 M3 7h18v13H3z M21 12h-6v4h6',
  quality: 'M12 2l8 4v6c0 5-4 8-8 10-4-2-8-5-8-10V6z M8 12l3 3 5-6',
  support: 'M4 13v-2a8 8 0 0116 0v6q0 4-6 4 M4 11h3v6H4z M17 11h3v6h-3z',
  alarm: 'M3 18h18l-3-4v-4a6 6 0 00-12 0v4z M10 21h4',
  flag: 'M5 22V4q4-3 8 0t8 0v10q-4 3-8 0t-8 0',
  report: 'M4 4h16v13H9l-5 4z M12 7v4 M12 14v.1',
  server: 'M3 4h18v6H3z M3 14h18v6H3z M6 7h1 M6 17h1',
  settings: 'M3 7h8 M15 7h6 M3 17h3 M10 17h11 M11 4h4v6h-4z M6 14h4v6H6z',
  search: 'M16 16l5 5 M18 10a8 8 0 11-16 0 8 8 0 0116 0',
  refresh: 'M20 8a9 9 0 10.3 8 M20 3v5h-5',
  lock: 'M5 10h14v11H5z M8 10V7a4 4 0 018 0v3 M12 14v3',
  players: 'M15 21v-2a5 5 0 00-5-5H8a5 5 0 00-5 5v2 M13 7a4 4 0 11-8 0 4 4 0 018 0 M17 4a4 4 0 010 7 M18 15q4 1 4 6',
  arrow: 'M5 12h14 M13 6l6 6-6 6',
  calendar: 'M3 5h18v16H3z M3 10h18 M7 3v5 M17 3v5'
};
function deskIcon(name) {
  return '<svg class="desk-icon" viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"><path d="'+deskPaths[name]+'"/></svg>';
}
function deskLink(target, label, params) {
  return '<a class="desk-link" href="'+esc(scopedHref(target, params))+'">'+esc(label)+deskIcon('arrow')+'</a>';
}
function deskDate(stamp, year=false) {
  return new Date(stamp*1000).toLocaleDateString('en-GB',{day:'numeric',month:'short',...(year?{year:'numeric'}:{}),timeZone:'UTC'});
}
function earningsAmount(row) {
  return new Intl.NumberFormat('en-GB',{style:'currency',currency:row.currency,currencyDisplay:'code',maximumFractionDigits:6}).format(row.amount_micros/1000000);
}
function earningsHistory(data) {
  if(!data.daily_ads.length)return '';
  const currencies=[...new Set(data.daily_ads.map(row=>row.currency))].sort();
  const first=Math.floor(data.since/86400), last=Math.floor((data.until-1)/86400);
  const days=Array.from({length:last-first+1},(_,i)=>first+i);
  const selector=currencies.length>1?'<label>Currency <select id="earnings-currency" aria-label="Earnings chart currency">'+currencies.map(c=>'<option>'+esc(c)+'</option>').join('')+'</select></label>':'';
  const charts=currencies.map((currency,index)=>{
    const rows=data.daily_ads.filter(row=>row.currency===currency);
    const byDay=new Map(rows.map(row=>[row.day,row]));
    const peak=Math.max(...rows.map(row=>Math.abs(row.amount_micros)));
    const signed=rows.some(row=>row.amount_micros<0);
    const bars=days.map(day=>{
      const row=byDay.get(day), caption=deskDate(day*86400)+': '+(row?earningsAmount(row):'No import');
      if(!row)return '<div title="'+esc(caption)+'"><span class="earnings-gap"></span></div>';
      const height=peak?Math.abs(row.amount_micros)/peak*(signed?50:100):0;
      return '<div title="'+esc(caption)+'"><i class="'+(row.amount_micros<0?'debit':'credit')+'" style="height:'+height+'%"></i></div>';
    }).join('');
    const table=days.map(day=>{
      const row=byDay.get(day);
      return [esc(deskDate(day*86400,true)),row?esc(earningsAmount(row)):'No import',row?pNumber(row.entries):'—'];
    });
    const tick=value=>esc(Intl.NumberFormat('en-GB',{maximumFractionDigits:6}).format(value/1000000));
    const scale='<div class="earnings-scale" aria-hidden="true"><span>'+tick(peak)+'</span>'+(signed?'<span>0</span>':'')+'<span>'+(signed?tick(-peak):'0')+'</span></div>';
    return '<div data-earnings-chart="'+esc(currency)+'" '+(index?'hidden':'')+'><div class="earnings-plot">'+scale+'<div class="earnings-bars '+(signed?'signed':'')+'" role="img" aria-label="Daily estimated earnings in '+esc(currency)+'. Dashes indicate missing imports.">'+bars+'</div></div>'+
      '<div class="earnings-axis"><span>'+esc(deskDate(first*86400))+'</span><span>'+esc(currency)+' · '+rows.length+' of '+days.length+' dates imported</span><span>'+esc(deskDate(last*86400))+'</span></div>'+
      '<details><summary>Daily amounts and corrections</summary>'+pTable(['AdMob reporting date','Net estimate','Ledger entries'],table)+'</details></div>';
  }).join('');
  return '<section class="desk-panel earnings-panel"><header><h2>Daily ad earnings</h2>'+selector+'</header><p>AdMob estimates by provider date (Los Angeles). Dashes mark missing imports.</p>'+charts+'</section>';
}
document.addEventListener('change',event=>{
  if(event.target.id==='earnings-currency')document.querySelectorAll('[data-earnings-chart]').forEach(el=>{el.hidden=el.dataset.earningsChart!==event.target.value;});
});
function deskMetric(id, icon, title, note, target, params) {
  return '<a class="desk-metric" href="'+esc(scopedHref(target,params))+'"><div><i>'+deskIcon(icon)+'</i><span>'+title+'</span>'+deskIcon('arrow')+'</div><strong id="desk-'+id+'">…</strong><small id="desk-'+id+'-note">'+note+'</small></a>';
}
function deskPanel(id, title, link, extra='') {
  return '<section class="desk-panel '+extra+'"><header><h2>'+title+'</h2>'+link+'</header><div id="desk-'+id+'"><p class="desk-empty" role="status">Loading…</p></div></section>';
}
function dashboardShell(d, params) {
  const period=deskDate(d.since)+' – '+deskDate(d.until-1,true)+' · UTC';
  return '<header class="console-intro desk-intro"><small>Game operations</small><h1>Studio overview</h1><p>'+esc(period)+'</p></header>'+
    '<div class="desk-metrics">'+
    deskMetric('players','players','Active players','Distinct signed-in players','product',params)+
    deskMetric('starts','flag','Race starts','Reported by game clients','product',params)+
    deskMetric('earnings','wallet','Ad earnings','AdMob estimates','economy',params)+
    deskMetric('alerts','alarm','Active incidents','Open and acknowledged now','alarms',params)+'</div>'+
    '<div class="desk-grid">'+deskPanel('trend','Player activity',deskLink('product','Player report',params))+
    '<section class="desk-ops"><header><h2>Race operations</h2><small>Current snapshot</small></header><div id="desk-pulse" class="desk-pulse">Loading…</div></section></div>'+
    '<div class="desk-queues">'+deskPanel('cases','Player support',deskLink('cases','Case queue',params))+
    deskPanel('incidents','Incident watch',deskLink('alarms','All incidents',params))+'</div>'+
    '<details class="desk-sources"><summary>Reporting sources and freshness</summary><dl>'+
    '<div><dt>Player activity processed through</dt><dd id="desk-activity-source">Loading…</dd></div>'+
    '<div><dt>Latest provider earnings import</dt><dd id="desk-finance-source">Loading…</dd></div>'+
    '<div><dt>Incident monitors</dt><dd id="desk-monitor-source">Loading…</dd></div></dl>'+
    deskLink('studio','Metric definitions and coverage',params)+'</details>';
}

const trendSeries={players:'Active players',starts:'Race starts',accepted:'Accepted results'};
function activityPlot(rows, metric) {
  const values=rows.map(row=>row.coverage_state!=='unobserved'&&Number.isFinite(row[metric])?row[metric]:null);
  if(values.every(value=>value===null))return '<p class="desk-empty">No observed days in this reporting window.</p>';
  const width=660, left=46, right=20, top=15, bottom=154, plot=width-left-right;
  const highest=Math.max(1,...values.filter(v=>v!==null));
  const scale=Math.pow(10,Math.floor(Math.log10(highest)));
  const step=Math.max(1,[.25,.5,1,2,2.5,5,10].map(n=>n*scale).find(n=>n*4>=highest));
  const ceiling=step*Math.ceil(highest/step);
  const x=i=>left+(rows.length===1?.5:i/(rows.length-1))*plot;
  const y=v=>bottom-v/ceiling*(bottom-top);
  let drawing='';
  for(let tick=0;tick<=ceiling;tick+=step){
    const label=tick>=10000?Intl.NumberFormat('en-GB',{notation:'compact'}).format(tick):pNumber(tick);
    drawing+='<line class="trend-grid" x1="'+left+'" x2="'+(width-right)+'" y1="'+y(tick)+'" y2="'+y(tick)+'"/><text x="'+(left-9)+'" y="'+(y(tick)+4)+'" text-anchor="end">'+esc(label)+'</text>';
  }
  let points=[];
  const finish=()=>{
    if(!points.length)return;
    const line=points.map(p=>p.join(',')).join(' ');
    drawing+='<polygon fill="url(#desk-gradient)" points="'+points[0][0]+','+bottom+' '+line+' '+points.at(-1)[0]+','+bottom+'"/><polyline class="trend-line" points="'+line+'"/>';
    points=[];
  };
  values.forEach((v,i)=>{if(v===null)finish();else points.push([x(i),y(v)]);});
  finish();
  const labelEvery=Math.max(1,Math.ceil((rows.length-1)/5));
  rows.forEach((row,i)=>{
    const v=values[i], partial=row.coverage_state==='partial';
    if(v!==null)drawing+='<circle class="trend-point'+(partial?' partial':'')+'" cx="'+x(i)+'" cy="'+y(v)+'" r="'+(rows.length>33?2.5:4.5)+'"><title>'+esc(deskDate(row.day*86400)+' · '+pNumber(v)+' '+trendSeries[metric]+(partial?' · partial day':''))+'</title></circle>';
    if(i===rows.length-1||i%labelEvery===0&&i<rows.length-labelEvery/2)drawing+='<text x="'+x(i)+'" y="181" text-anchor="'+(i===0?'start':i===rows.length-1?'end':'middle')+'">'+esc(deskDate(row.day*86400))+'</text>';
  });
  return '<svg class="desk-chart" viewBox="0 0 660 193" role="img" aria-label="'+trendSeries[metric]+' by UTC day. Exact values in daily evidence."><defs><linearGradient id="desk-gradient" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#ec7747" stop-opacity=".24"/><stop offset="1" stop-color="#ec7747" stop-opacity=".02"/></linearGradient></defs>'+drawing+'</svg>';
}
function activityTrend(data) {
  const rows=data.daily, coverage=data.coverage;
  const partial=rows.filter(row=>row.coverage_state==='partial').length;
  const observed=rows.filter(row=>row.coverage_state!=='unobserved').length;
  const segments=Object.entries(trendSeries).map(([key,label])=>'<button type="button" data-series="'+key+'" aria-pressed="'+(key==='players')+'">'+label+'</button>').join('');
  const cells=rows.map(r=>[esc(deskDate(r.day*86400,true)),...['players','starts','finishes','accepted'].map(k=>pNumber(r[k])),esc(r.coverage_state)]);
  const sourceNote=coverage.collection_enabled===false?'Collection disabled':coverage.pending_events>0?pNumber(coverage.pending_events)+' observations pending':null;
  return '<div class="desk-trend"><div class="desk-switch" role="group" aria-label="Activity measure">'+segments+'</div><div data-daily="'+esc(JSON.stringify(rows.map(({day,players,starts,accepted,coverage_state})=>({day,players,starts,accepted,coverage_state}))))+'">'+activityPlot(rows,'players')+'</div>'+
    '<div class="trend-foot"><span>'+observed+' of '+rows.length+' days observed'+(partial?' · '+partial+' partial':'')+(sourceNote?' · '+sourceNote:'')+'</span><details><summary>Daily evidence</summary>'+
    '<p>Processed through '+esc(date(coverage.processed_through))+'. Latest client observation '+esc(date(coverage.latest_client_at))+'.'+(coverage.collection_enabled===false?' Collection disabled.':'')+'</p>'+
    pTable(['UTC date','Players','Race starts','Observed finishes','Accepted','Coverage'],cells)+'</details></div></div>';
}
document.addEventListener('click',event=>{
  const button=event.target.closest('.desk-switch [data-series]');
  if(!button)return;
  const container=button.closest('.desk-trend'), plot=container.querySelector('[data-daily]');
  container.querySelectorAll('[data-series]').forEach(el=>el.setAttribute('aria-pressed',String(el===button)));
  plot.innerHTML=activityPlot(JSON.parse(plot.dataset.daily),button.dataset.series);
});

function deskQueue(items, target, params, empty) {
  if(!items.length)return '<p class="desk-empty">'+esc(empty)+'</p>';
  const isCase=target==='cases';
  return '<ul class="desk-list">'+items.map(row=>{
    const state=isCase?row.priority:row.severity;
    const meta=isCase?row.status:row.state;
    return '<li><a href="'+esc(scopedHref(target+'/'+encodeURIComponent(row.id),params))+'"><span><b>'+esc(row.title)+'</b><small>'+esc(meta)+' · '+esc(date(isCase?row.updated_at:row.last_seen_at))+'</small></span><em class="desk-tag '+esc(state)+'">'+esc(state)+'</em>'+deskIcon('arrow')+'</a></li>';
  }).join('')+'</ul>';
}
async function loadDashboard(d, params, ticket) {
  const query=new URLSearchParams({since:d.since,until:d.until});
  const set=(id,html)=>{document.getElementById('desk-'+id).innerHTML=html;};
  const unavailable=ids=>ids.forEach(id=>set(id,'Unavailable'));
  async function read(path, show, failed) {
    try{
      const data=await api(path);
      if(ticket===generation)show(data);
    }catch(error){
      if(ticket===generation&&error.name!=='AbortError')failed(error);
    }
  }
  const retryNote='<p class="desk-empty">Source unavailable. Use Refresh to retry.</p>';
  await Promise.all([
    read('analysis/behaviour?view=activity&'+query,data=>{
      set('players',data.coverage.available?pNumber(data.active_players):'Unavailable');
      set('starts',data.coverage.available?pNumber(data.counters.race_started):'Unavailable');
      set('trend',activityTrend(data));
      set('activity-source',data.coverage.processed_through?esc(date(data.coverage.processed_through)):'No watermark recorded');
    },()=>{unavailable(['players','starts','activity-source']);set('trend',retryNote);}),
    read('finance?'+query,data=>{
      const ads=data.money.filter(r=>r.provider==='admob'&&r.kind==='ad_earnings'&&r.basis==='estimated').sort((a,b)=>a.currency.localeCompare(b.currency));
      set('earnings',ads.length?ads.map(r=>'<span>'+esc(earningsAmount(r))+'</span>').join(''):'—');
      set('earnings-note',ads.length?'Estimated · provider reporting dates':'No AdMob entries in this window');
      set('finance-source',data.sources.latest_import_at?esc(date(data.sources.latest_import_at)):'No import recorded');
    },()=>{unavailable(['earnings','finance-source']);set('earnings-note','Finance source unavailable');}),
    read('incidents?limit=4',data=>{
      set('alerts',pNumber((data.counts.open||0)+(data.counts.acknowledged||0)));
      const current=data.sources.filter(s=>!s.stale&&!s.unknown_signals).length;
      const complete=current>0&&current===data.sources.length;
      const note=complete?'':'<p class="console-note">Monitor coverage is incomplete.</p>';
      set('incidents',deskQueue(data.items,'alarms',params,'No retained incidents awaiting closure.')+note);
      set('monitor-source',data.sources.length?current+' of '+data.sources.length+' sources current with known signals':'No monitor has reported');
    },()=>{unavailable(['alerts','monitor-source']);set('incidents',retryNote);}),
    read('cases?limit=4',data=>set('cases',deskQueue(data.items,'cases',params,'No support cases have been opened.')),()=>set('cases',retryNote)),
    read('overview?'+query,data=>{
      const pulse='races?state=verified&time_field=finished_at&since='+data.pulse_since+'&until='+(data.pulse_until+1);
      set('pulse','<div><a href="'+esc(scopedHref('system/jobs',params))+'"><strong>'+pNumber(data.pending)+'</strong><span>Queued jobs</span></a>'+
        '<a href="'+esc(scopedHref(pulse,params))+'"><strong>'+pNumber(data.states.verified||0)+'</strong><span>Verified in 5 min</span></a></div>'+deskLink('system','Service health',params));
    },()=>set('pulse',retryNote))
  ]);
}
