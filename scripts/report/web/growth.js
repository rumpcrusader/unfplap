// The growth view: one script shared by the server page and the static dump.
// It reads the JSON data block the shell writes and paints the two stacked charts, the facade and
// directory bars and the per-day table. A bar with a third element is a link into the class map.
const DATA = JSON.parse(document.getElementById('report-data').textContent);
const ROWS = DATA.rows;   // [hash,date,subject,shipped,tests,docs,tooling,
                          //  +ship,-ship,+test,-test,+docs,-docs,+tool,-tool,
                          //  comments,declarations,bodies,preloads]
const N = ROWS.length;
const MAIN = [
  {label:'Tooling', color:'var(--c-tooling)', t:6},
  {label:'Tests',   color:'var(--c-tests)',   t:4},
  {label:'Docs',    color:'var(--c-docs)',    t:5},
  {label:'Shipped', color:'var(--c-shipped)', t:3}
];
const GD = [
  {label:'Comments / blank', color:'var(--c-comments)', t:15},
  {label:'Declarations',     color:'var(--c-decls)',    t:16},
  {label:'Function bodies',  color:'var(--c-bodies)',   t:17},
  {label:'Preloads',         color:'var(--c-preloads)', t:18}
];
const W = 1200, H = 430, M = {l:66, r:24, t:34, b:40};
const PW = W - M.l - M.r, PH = H - M.t - M.b;
const el = (tag, attrs={}, parent) => {
  const n = document.createElementNS('http://www.w3.org/2000/svg', tag);
  for (const k in attrs) n.setAttribute(k, attrs[k]);
  if (parent) parent.appendChild(n);
  return n;
};
const nf = n => Math.round(n).toLocaleString('en-US');
const kf = v => v >= 1000 ? (v/1000 >= 100 ? Math.round(v/1000) + 'k'
              : (v/1000).toFixed(v % 1000 ? 1 : 0) + 'k') : String(Math.round(v));
const MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
const dayLabel = d => MON[+d.slice(5,7)-1] + ' ' + d.slice(8,10);
const total = r => r[3] + r[4] + r[5] + r[6];
const adds = r => r[7] + r[9] + r[11] + r[13];
const rems = r => r[8] + r[10] + r[12] + r[14];
const ESC = {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'};
const esc = s => String(s).replace(/[&<>"']/g, c => ESC[c]);

function niceTicks(max, want=5){
  if (max <= 0) return [0, 1];
  const raw = max/want, mag = Math.pow(10, Math.floor(Math.log10(raw))), n = raw/mag;
  const step = (n <= 1 ? 1 : n <= 2 ? 2 : n <= 2.5 ? 2.5 : n <= 5 ? 5 : 10) * mag;
  const t = [];
  for (let v = 0; ; v += step){ t.push(v); if (v >= max) break; }
  return t;
}

/* One stacked area over commits; `bands` carry the row index they read. */
function stacked(boxId, tipId, bands, extraTip){
  const box = document.getElementById(boxId), tip = document.getElementById(tipId);
  box.textContent = '';
  const sums = ROWS.map(r => bands.reduce((s, b) => s + r[b.t], 0));
  const ticks = niceTicks(Math.max(...sums) || 1);
  const top = ticks[ticks.length-1];
  const X = i => M.l + (N <= 1 ? 0 : i/(N-1))*PW;
  const Y = v => M.t + PH*(1 - v/top);

  const svg = el('svg', {viewBox:`0 0 ${W} ${H}`, role:'img',
    'aria-label':'Lines per commit, stacked'});
  box.appendChild(svg);

  for (const t of ticks){
    const y = Y(t);
    el('line', {x1:M.l, x2:W-M.r, y1:y, y2:y,
      stroke: t === 0 ? 'var(--line)' : '#1d222e', 'stroke-width':1}, svg);
    const lb = el('text', {x:M.l-10, y:y+4, 'text-anchor':'end', 'font-size':11.5,
      fill:'var(--muted)'}, svg);
    lb.textContent = kf(t);
  }

  const dayLabelAt = (x, d, anchor) => {
    const lb = el('text', {x, y:H-12, 'text-anchor':anchor, 'font-size':11,
      fill:'var(--muted)'}, svg);
    lb.textContent = dayLabel(d);
  };
  dayLabelAt(M.l, ROWS[0][1], 'start');
  let lastLabel = M.l + 34;
  for (let i = 1; i < N; i++){
    if (ROWS[i][1] === ROWS[i-1][1]) continue;
    const x = X(i);
    el('line', {x1:x, x2:x, y1:M.t, y2:M.t+PH, stroke:'#1d222e', 'stroke-width':1}, svg);
    if (x - lastLabel > 58 && W - M.r - x >= 70){
      dayLabelAt(x, ROWS[i][1], 'middle'); lastLabel = x;
    }
  }
  if (W - M.r - lastLabel > 46) dayLabelAt(W - M.r, ROWS[N-1][1], 'end');

  let lower = ROWS.map(() => 0);
  const stack = [];
  for (const b of bands){
    const upper = ROWS.map((r, i) => lower[i] + r[b.t]);
    let d = '';
    for (let i = 0; i < N; i++) d += (i ? 'L' : 'M') + X(i).toFixed(1) + ' ' + Y(lower[i]).toFixed(1);
    for (let i = N-1; i >= 0; i--) d += 'L' + X(i).toFixed(1) + ' ' + Y(upper[i]).toFixed(1);
    el('path', {d: d + 'Z', fill:b.color, stroke:b.color, 'stroke-width':1,
      'stroke-linejoin':'round', opacity:.9}, svg);
    stack.push({b, lower, upper});
    lower = upper;
  }

  const last = N-1;
  let lastY = 1e9;
  for (const s of stack){
    const lo = s.lower[last], hi = s.upper[last], mid = (Y(lo) + Y(hi))/2;
    if (hi - lo < top*0.012 || lastY - mid < 12) continue;
    const lb = el('text', {x:W-M.r-10, y:mid + 4, 'text-anchor':'end', 'font-size':12.5,
      'font-weight':650, fill:'#fff'}, svg);
    lb.textContent = s.b.label;
    lastY = mid;
  }
  const tot = el('text', {x:W-M.r, y:M.t-12, 'text-anchor':'end', 'font-size':12.5,
    fill:'var(--text)', 'font-weight':600}, svg);
  tot.textContent = nf(sums[last]) + ' lines total';

  const cross = el('line', {y1:M.t, y2:M.t+PH, stroke:'var(--text)', 'stroke-width':1,
    opacity:0, 'pointer-events':'none'}, svg);
  const grab = el('rect', {x:M.l, y:M.t, width:PW, height:PH, fill:'transparent'}, svg);
  const move = ev => {
    const r = svg.getBoundingClientRect();
    const rel = (ev.clientX - r.left)*(W/r.width);
    let i = Math.round(((rel - M.l)/PW)*(N-1));
    i = Math.max(0, Math.min(N-1, i));
    const x = X(i);
    cross.setAttribute('x1', x); cross.setAttribute('x2', x); cross.setAttribute('opacity', .4);
    const row = ROWS[i];
    let html = `<div class="t1">${dayLabel(row[1])} · commit ${nf(i+1)} of ${nf(N)}</div>`
             + `<div class="t2">${esc(row[0])}</div>`
             + `<div class="t3">${esc(row[2])}</div><table>`;
    for (const b of bands){
      html += `<tr><td class="sw-cell"><span class="sw" style="background:${b.color}"></span></td>`
            + `<td>${b.label}</td><td>${nf(row[b.t])}</td></tr>`;
    }
    html += `<tr class="total"><td></td><td>Total</td><td>${nf(sums[i])}</td></tr>`;
    if (extraTip) html += extraTip(row, i);
    html += '</table>';
    tip.innerHTML = html;
    tip.classList.add('on');
    const figR = box.closest('figure').getBoundingClientRect();
    let left = ev.clientX - figR.left + 16;
    const width = tip.offsetWidth || 240;
    if (left + width > figR.width - 4) left = ev.clientX - figR.left - width - 16;
    tip.style.left = Math.max(4, left) + 'px';
    tip.style.top = Math.max(0, ev.clientY - figR.top - 20) + 'px';
  };
  const leave = () => { tip.classList.remove('on'); cross.setAttribute('opacity', 0); };
  grab.addEventListener('mousemove', move);
  grab.addEventListener('mouseleave', leave);
  grab.addEventListener('touchmove', ev => { if (ev.touches[0]) move(ev.touches[0]); }, {passive:true});
  grab.addEventListener('touchend', leave);
}

/* Horizontal bars: `[name, value, href, kind]`; a `href` turns the row into a map link. */
function bars(svgId, data, color){
  const svg = document.getElementById(svgId);
  svg.textContent = '';
  if (!data.length) return;
  const rowH = 22, left = 210, right = 78, top = 6;
  const height = top + data.length*rowH + 6;
  svg.setAttribute('viewBox', `0 0 ${W} ${height}`);
  const max = data[0][1];
  data.forEach((entry, i) => {
    const y = top + i*rowH;
    const width = Math.max(2, (entry[1]/max)*(W - left - right));
    const g = el('g', {class: entry[2] ? 'bar-row' : ''}, svg);
    if (entry[2]) {
      g.addEventListener('click', () => { window.location.href = entry[2]; });
      el('title', {}, g).textContent = 'open ' + entry[0] + ' in the class map';
    }
    const label = el('text', {x:left-10, y:y+15, 'text-anchor':'end', 'font-size':12,
      fill:'var(--text)'}, g);
    label.textContent = entry[0];
    const fill = entry[3] === 'component' ? 'var(--c-docs)' : color;
    el('rect', {x:left, y:y+4, width, height:14, rx:3, fill}, g);
    const value = el('text', {x:left+width+8, y:y+15, 'font-size':11.5,
      fill:'var(--muted)'}, g);
    value.textContent = nf(entry[1]) + (entry[3] === 'component' ? '  component' : '');
  });
}

function stats(){
  const last = ROWS[N-1];
  const card = (k, v) => `<div class="stat"><div class="k">${k}</div>`
    + `<div class="v">${v}</div></div>`;
  document.getElementById('stats').innerHTML =
      card('Shipped', nf(last[3]))
    + card('Tests', nf(last[4]))
    + card('Docs', nf(last[5]))
    + card('Tooling', nf(last[6]))
    + card('Total', nf(total(last)));
  document.getElementById('asof').textContent = DATA.asof || '';
}

function cell(value, add, remove){
  return `<td><span class="cell"><span class="v">${nf(value)}</span>`
       + `<span class="d"><span class="pos">${add ? '+' + nf(add) : '0'}</span> `
       + `<span class="neg">${remove ? '−' + nf(remove) : '0'}</span></span></span></td>`;
}

function table(){
  const days = [];
  ROWS.forEach(r => {
    const last = days[days.length-1];
    if (last && last.date === r[1]){
      last.commits++; last.row = r;
      last.a = [last.a[0]+r[7], last.a[1]+r[9], last.a[2]+r[11], last.a[3]+r[13]];
      last.r = [last.r[0]+r[8], last.r[1]+r[10], last.r[2]+r[12], last.r[3]+r[14]];
    } else {
      days.push({date:r[1], commits:1, row:r,
                 a:[r[7], r[9], r[11], r[13]], r:[r[8], r[10], r[12], r[14]]});
    }
  });
  const tb = document.querySelector('#daytable tbody');
  tb.innerHTML = '';
  days.slice().reverse().forEach(d => {
    const r = d.row;
    const sumA = d.a[0]+d.a[1]+d.a[2]+d.a[3];
    const sumR = d.r[0]+d.r[1]+d.r[2]+d.r[3];
    const net = sumA - sumR;
    const tr = document.createElement('tr');
    tr.innerHTML = `<td>${d.date}</td><td>${nf(d.commits)}</td>`
      + cell(r[3], d.a[0], d.r[0])
      + cell(r[4], d.a[1], d.r[1])
      + cell(r[5], d.a[2], d.r[2])
      + cell(total(r), sumA, sumR)
      + `<td>${(100*r[3]/(total(r)||1)).toFixed(1)}%</td>`
      + `<td class="${net > 0 ? 'pos' : net < 0 ? 'neg' : ''}">`
      + `${net ? (net > 0 ? '+' : '−') + nf(Math.abs(net)) : '0'}</td>`;
    tb.appendChild(tr);
  });
}

stats();
stacked('chart-main', 'tip-main', MAIN, (row, i) => {
  const delta = total(row) - (i ? total(ROWS[i-1]) : 0);
  return `<tr><td></td><td>Added / removed</td><td>`
    + `<span class="pos">${adds(row) ? '+' + nf(adds(row)) : '0'}</span> / `
    + `<span class="neg">${rems(row) ? '−' + nf(rems(row)) : '0'}</span></td></tr>`
    + `<tr><td></td><td>Net</td><td>${delta ? (delta > 0 ? '+' : '−') + nf(Math.abs(delta)) : '0'}</td></tr>`;
});
stacked('chart-gd', 'tip-gd', GD, null);
bars('chart-facades', DATA.facades, 'var(--c-shipped)');
bars('chart-dirs', DATA.dirs, 'var(--c-decls)');
table();
