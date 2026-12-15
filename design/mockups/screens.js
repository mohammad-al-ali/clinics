// Demo behaviour for the mockup page. Not app code.
const $ = (id) => document.getElementById(id);
const store = { get: (k) => { try { return localStorage.getItem(k); } catch (e) { return null; } },
                set: (k, v) => { try { localStorage.setItem(k, v); } catch (e) {} } };

// ---- bottom bar, dates ----
const navItems = [['home', 'الرئيسية'], ['calendar_month', 'المواعيد'], null, ['group', 'المرضى'], ['menu', 'المزيد']];
document.querySelectorAll('.nav').forEach((nav) => {
  nav.innerHTML = navItems.map((item, i) => item
    ? `<a class="${+nav.dataset.on === i ? 'on' : ''}"><span class="ms">${item[0]}</span>${item[1]}</a>`
    : '<button class="fab" aria-label="المساعد الصوتي"><span class="ms">mic</span></button>').join('');
});
const weekdays = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
const two = (n) => String(n).padStart(2, '0');
const numeric = (d) => `${two(d.getDate())}/${two(d.getMonth() + 1)}/${d.getFullYear()}`;
const fullDate = (d) => `${weekdays[d.getDay()]} ${numeric(d)}`;
const plusDays = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return d; };
document.querySelectorAll('[data-today]').forEach((e) => { e.textContent = fullDate(new Date()); });
document.querySelectorAll('[data-tomorrow]').forEach((e) => { e.textContent = 'غداً · ' + fullDate(plusDays(1)); });

// ---- light / dark ----
function setMode(mode) {
  document.body.classList.remove('light', 'dark');
  document.body.classList.add(mode);
  document.querySelectorAll('.group[data-kind="m"] button').forEach((b) => b.classList.toggle('on', b.dataset.v === mode));
  $('modeSeg').innerHTML = ['light', 'dark'].map((m) => {
    const tag = m === mode ? 'b' : 'span';
    return `<${tag} data-v="${m}">${m === 'light' ? 'فاتح' : 'داكن'}</${tag}>`;
  }).join('') + '<span>تلقائي</span>';
  store.set('mock-m', mode);
}
document.querySelectorAll('.group[data-kind="m"] button').forEach((b) => b.addEventListener('click', () => setMode(b.dataset.v)));
$('modeSeg').addEventListener('click', (e) => { if (e.target.dataset.v) setMode(e.target.dataset.v); });
setMode(store.get('mock-m') === 'dark' ? 'dark' : 'light');

// ---- brand colour: presets and wheel ----
const presetHues = [266, 300, 345, 25, 55, 150, 190, 230];
$('presets').innerHTML = presetHues.map((h) => `<button style="--ph:${h}" data-h="${h}" aria-label="لون"></button>`).join('');
const stops = [];
for (let h = 0; h <= 360; h += 20) stops.push(`oklch(.62 .2 ${h})`);
$('wheel').style.background = `conic-gradient(${stops.join(',')})`;
function setHue(h) {
  h = Math.round(((h % 360) + 360) % 360);
  document.body.style.setProperty('--h', h);
  const a = h * Math.PI / 180;
  $('knob').style.left = (66 + 54 * Math.sin(a)) + 'px';
  $('knob').style.top = (66 - 54 * Math.cos(a)) + 'px';
  $('presets').querySelectorAll('button').forEach((b) => b.classList.toggle('on', +b.dataset.h === h));
  store.set('mock-h', h);
}
$('presets').addEventListener('click', (e) => { if (e.target.dataset.h) setHue(+e.target.dataset.h); });
function wheelPick(e) {
  const r = $('wheel').getBoundingClientRect();
  setHue(Math.atan2(e.clientX - (r.left + r.width / 2), -(e.clientY - (r.top + r.height / 2))) * 180 / Math.PI);
}
$('wheel').addEventListener('pointerdown', (e) => { $('wheel').setPointerCapture(e.pointerId); wheelPick(e); });
$('wheel').addEventListener('pointermove', (e) => { if (e.buttons) wheelPick(e); });
setHue(+(store.get('mock-h') ?? 266));

// ---- one field that searches and accepts new text (D69) ----
function combo({ input, list, hint, items, text, extra, showAllWhenEmpty, onChange }) {
  let chosen = null;
  const state = () => ({ chosen, typed: input.value.trim() });
  function mark(label, q) {
    const i = q ? label.indexOf(q) : -1;
    return i < 0 ? label : label.slice(0, i) + '<mark>' + q + '</mark>' + label.slice(i + q.length);
  }
  function render() {
    const q = input.value.trim();
    const found = q ? items.filter((it) => text(it).includes(q) || (extra && extra(it).replace(/\s/g, '').includes(q.replace(/\s/g, ''))))
                    : (showAllWhenEmpty ? items : []);
    list.innerHTML = found.map((it) =>
      `<div data-i="${items.indexOf(it)}"><span>${mark(text(it), q)}</span>${extra ? `<small>${extra(it)}</small>` : ''}</div>`).join('');
    list.classList.toggle('open', found.length > 0 && document.activeElement === input && !chosen);
  }
  function pick(item) { chosen = item; input.value = text(item); list.classList.remove('open'); onChange(state()); }
  input.addEventListener('input', () => { chosen = null; render(); onChange(state()); });
  input.addEventListener('focus', render);
  input.addEventListener('blur', () => setTimeout(() => list.classList.remove('open'), 120));
  list.addEventListener('mousedown', (e) => { const row = e.target.closest('[data-i]'); if (row) { e.preventDefault(); pick(items[+row.dataset.i]); } });
  return { pick, set: (value) => { chosen = null; input.value = value; onChange(state()); } };
}
function showHint(el, kind, icon, message) {
  el.className = 'hint' + (kind ? ' show ' + kind : '');
  el.innerHTML = kind ? `<span class="ms">${icon}</span>${message}` : '';
}

const patients = [
  { n: 'نور سالم', p: '0933 000 101' }, { n: 'نور الدين حمزة', p: '0944 210 778' }, { n: 'نورا العلي', p: '0966 123 987' },
  { n: 'عمر عادل', p: '0955 000 303' }, { n: 'ليلى حداد', p: '0933 456 120' }, { n: 'سامر خوري', p: '0988 700 415' },
];
const patientBox = combo({
  input: $('patient'), list: $('patientDd'), hint: $('patientHint'), items: patients, text: (p) => p.n, extra: (p) => p.p,
  onChange: ({ chosen, typed }) => {
    if (chosen) showHint($('patientHint'), 'old', 'check_circle', 'مريض سابق · ' + chosen.p);
    else if (typed) showHint($('patientHint'), 'new', 'person_add', 'مريض جديد: سيُحفظ بهذا الاسم');
    else showHint($('patientHint'));
    $('fPhone').style.display = !chosen && typed ? '' : 'none';
    summary();
  },
});
const reasons = ['فحص', 'تنظيف وتلميع', 'حشوة', 'حشوة مؤقتة', 'قلع', 'معالجة عصب', 'تركيبات', 'تقويم', 'تبييض', 'زراعة', 'ألم طارئ', 'متابعة'];
const reasonBox = combo({
  input: $('reason'), list: $('reasonDd'), hint: $('reasonHint'), items: reasons, text: (r) => r, showAllWhenEmpty: true,
  onChange: ({ chosen, typed }) => {
    if (!chosen && typed && !reasons.includes(typed)) showHint($('reasonHint'), 'new', 'edit', 'سبب جديد: سيُحفظ كما كتبته');
    else showHint($('reasonHint'));
    summary();
  },
});

// ---- day ----
let day = new Date();
function setDay(offsetOrDate) {
  const custom = offsetOrDate instanceof Date;
  day = custom ? offsetOrDate : plusDays(offsetOrDate);
  $('days').querySelectorAll('button[data-d]').forEach((b) => b.classList.toggle('on', !custom && +b.dataset.d === offsetOrDate));
  $('calBtn').classList.toggle('on', custom);
  $('calLabel').textContent = custom ? fullDate(day) : 'تاريخ آخر';
  summary();
}
$('days').addEventListener('click', (e) => {
  const b = e.target.closest('button');
  if (!b) return;
  if (b.id === 'calBtn') { if ($('cal').showPicker) $('cal').showPicker(); else $('cal').click(); } else setDay(+b.dataset.d);
});
$('cal').addEventListener('change', () => { if ($('cal').value) setDay(new Date($('cal').value + 'T00:00')); });

// ---- time: 1 to 12, morning or evening from working hours 6 ص to 5 م unless changed by hand ----
let hour = 10, minute = '00', period = 'ص', periodByHand = false;
$('hours').innerHTML = Array.from({ length: 12 }, (_, i) => `<button data-h="${i + 1}">${i + 1}</button>`).join('');
const usualPeriod = (h) => (h >= 6 && h <= 11 ? 'ص' : 'م');
function paintTime() {
  $('hours').querySelectorAll('button').forEach((b) => b.classList.toggle('on', +b.dataset.h === hour));
  $('mins').querySelectorAll('button').forEach((b) => b.classList.toggle('on', b.dataset.m === minute));
  $('ampm').querySelectorAll('button').forEach((b) => b.classList.toggle('on', b.dataset.p === period));
  $('autoNote').textContent = periodByHand ? 'اخترت الفترة يدوياً.' : 'الفترة تلقائية حسب الدوام (6 صباحاً إلى 5 مساءً).';
  summary();
}
$('hours').addEventListener('click', (e) => {
  if (!e.target.dataset.h) return;
  hour = +e.target.dataset.h;
  if (!periodByHand) period = usualPeriod(hour);
  paintTime();
});
$('mins').addEventListener('click', (e) => { if (e.target.dataset.m) { minute = e.target.dataset.m; paintTime(); } });
$('ampm').addEventListener('click', (e) => { if (e.target.dataset.p) { period = e.target.dataset.p; periodByHand = true; paintTime(); } });

function summary() {
  const who = $('patient').value.trim();
  const why = $('reason').value.trim();
  $('sum').textContent = [who, fullDate(day), `${two(hour)}:${minute} ${period}`, why].filter(Boolean).join(' · ');
}
paintTime();
setDay(0);

// ---- voice fill (simulated) ----
$('voiceBtn').addEventListener('click', () => {
  $('said').textContent = '«موعد لنور سالم غداً الساعة عشرة لحشوة»';
  $('said').classList.add('show');
  patientBox.pick(patients[0]);
  setDay(1);
  hour = 10; minute = '00'; periodByHand = false; period = usualPeriod(hour);
  paintTime();
  reasonBox.pick('حشوة');
  ['fPatient', 'fDay', 'fTime', 'fReason'].forEach((id) => $(id).classList.add('ai'));
});
