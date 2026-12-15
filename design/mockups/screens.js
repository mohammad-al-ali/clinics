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

// ---- one field that searches and accepts new text (D69, D70) ----
// The list opens when the field is pressed. Its × hides it, and typing on does not bring it back;
// pressing the field again does.
const esc = (t) => t.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
function combo({ input, list, items, text, extra, showAllWhenEmpty, title, onChange }) {
  let chosen = null, dismissed = false;
  const state = () => ({ chosen, typed: input.value.trim() });
  function mark(label, q) {
    const i = q ? label.indexOf(q) : -1;
    return i < 0 ? esc(label) : esc(label.slice(0, i)) + '<mark>' + esc(q) + '</mark>' + esc(label.slice(i + q.length));
  }
  function render() {
    const q = chosen ? '' : input.value.trim();
    const compact = (t) => t.replace(/\s/g, '');
    const found = q ? items.filter((it) => text(it).includes(q) || (extra && compact(extra(it)).includes(compact(q))))
                    : (showAllWhenEmpty || chosen ? items : []);
    list.innerHTML = `<div class="dd-head"><small>${title}</small><button class="x" aria-label="إخفاء القائمة"><span class="ms">close</span></button></div>`
      + found.map((it) => `<div data-i="${items.indexOf(it)}"><span>${mark(text(it), q)}</span>${extra ? `<small>${esc(extra(it))}</small>` : ''}</div>`).join('');
    list.classList.toggle('open', found.length > 0 && document.activeElement === input && !dismissed);
  }
  function pick(item) { chosen = item; input.value = text(item); list.classList.remove('open'); onChange(state()); }
  function pressed() { dismissed = false; render(); }
  input.addEventListener('input', () => { chosen = null; render(); onChange(state()); });
  input.addEventListener('focus', pressed);
  input.addEventListener('click', pressed);
  input.addEventListener('blur', () => setTimeout(() => list.classList.remove('open'), 120));
  list.addEventListener('mousedown', (e) => {
    e.preventDefault();
    if (e.target.closest('.x')) { dismissed = true; list.classList.remove('open'); return; }
    const row = e.target.closest('[data-i]');
    if (row) pick(items[+row.dataset.i]);
  });
  return { pick, set: (value) => { chosen = null; input.value = value; list.classList.remove('open'); onChange(state()); } };
}
function showHint(el, kind, icon, message) {
  el.className = 'hint' + (kind ? ' show ' + kind : '');
  el.innerHTML = kind ? `<span class="ms">${icon}</span><span>${esc(message)}</span>` : '';
}

const patients = [
  { n: 'نور سالم', p: '0933 000 101' }, { n: 'نور الدين حمزة', p: '0944 210 778' }, { n: 'نورا العلي', p: '0966 123 987' },
  { n: 'عمر عادل', p: '0955 000 303' }, { n: 'ليلى حداد', p: '0933 456 120' }, { n: 'سامر خوري', p: '0988 700 415' },
];
const patientBox = combo({
  input: $('patient'), list: $('patientDd'), title: 'مرضى بأسماء قريبة', items: patients, text: (p) => p.n, extra: (p) => p.p,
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
  input: $('reason'), list: $('reasonDd'), title: 'أسباب الزيارة', items: reasons, text: (r) => r, showAllWhenEmpty: true,
  onChange: ({ chosen, typed }) => {
    if (!chosen && typed && !reasons.includes(typed)) showHint($('reasonHint'), 'new', 'edit', 'سبب جديد: يُحفظ كما كتبته ويُضاف إلى القائمة عند الحجز');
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
// The app's own calendar (D74): Arabic, week from Saturday, numeric month, past days off.
const startOfDay = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
let calView = startOfDay(new Date());
function drawCalendar() {
  const year = calView.getFullYear(), month = calView.getMonth();
  const today = startOfDay(new Date());
  $('calTitle').textContent = `${two(month + 1)} / ${year}`;
  const lead = (new Date(year, month, 1).getDay() + 1) % 7; // Saturday first
  const count = new Date(year, month + 1, 0).getDate();
  let cells = '<i></i>'.repeat(lead);
  for (let d = 1; d <= count; d++) {
    const date = new Date(year, month, d);
    const classes = [date.getTime() === today.getTime() ? 'today' : '', date.getTime() === startOfDay(day).getTime() ? 'on' : ''].join(' ').trim();
    cells += `<button data-day="${d}" class="${classes}"${date < today ? ' disabled' : ''}>${d}</button>`;
  }
  $('calDays').innerHTML = cells;
  $('calPrev').disabled = year === today.getFullYear() && month === today.getMonth();
}
function openCalendar(open) {
  $('cal').hidden = !open;
  if (open) { calView = new Date(day.getFullYear(), day.getMonth(), 1); drawCalendar(); }
}
function chooseDate(date) {
  const offset = Math.round((startOfDay(date) - startOfDay(new Date())) / 86400000);
  setDay(offset === 0 || offset === 1 ? offset : date);
  openCalendar(false);
}
$('days').addEventListener('click', (e) => {
  const b = e.target.closest('button');
  if (!b) return;
  if (b.id === 'calBtn') openCalendar($('cal').hidden); else { setDay(+b.dataset.d); openCalendar(false); }
});
$('calDays').addEventListener('click', (e) => {
  if (e.target.dataset.day) chooseDate(new Date(calView.getFullYear(), calView.getMonth(), +e.target.dataset.day));
});
$('calPrev').addEventListener('click', () => { calView = new Date(calView.getFullYear(), calView.getMonth() - 1, 1); drawCalendar(); });
$('calNext').addEventListener('click', () => { calView = new Date(calView.getFullYear(), calView.getMonth() + 1, 1); drawCalendar(); });
$('calToday').addEventListener('click', () => chooseDate(new Date()));
$('calClose').addEventListener('click', () => openCalendar(false));

// ---- time: a scrolling wheel, like a phone alarm (D73) ----
// Hour 1 to 12, any minute, and morning or evening taken from working hours (6 ص to 5 م) until
// it is changed by hand. Neighbours fade; each step ticks, and vibrates where the device can.
const ROW = 46;
function wheel(el, values, onUser) {
  const n = values.length, loop = n > 2;
  const all = loop ? [...values, ...values, ...values] : values;
  el.innerHTML = all.map((v, i) => `<div data-k="${i}">${v}</div>`).join('');
  let index = -1, settle;
  function paint(i) {
    if (i === index) return false;
    index = i;
    [...el.children].forEach((row, k) => { row.classList.toggle('on', k === i); row.classList.toggle('near', Math.abs(k - i) === 1); });
    return true;
  }
  const nearest = () => Math.max(0, Math.min(all.length - 1, Math.round(el.scrollTop / ROW)));
  const go = (i, smooth) => el.scrollTo({ top: i * ROW, behavior: smooth ? 'smooth' : 'auto' });
  function jump(i) { el.style.scrollSnapType = 'none'; go(i, false); paint(i); requestAnimationFrame(() => { el.style.scrollSnapType = ''; }); }
  el.addEventListener('scroll', () => {
    if (paint(nearest())) {
      el.classList.remove('tick'); void el.offsetWidth; el.classList.add('tick');
      try { navigator.vibrate && navigator.vibrate(6); } catch (e) {}
      onUser(values[index % n]);
    }
    clearTimeout(settle);
    settle = setTimeout(() => { if (loop && (index < n || index >= 2 * n)) jump(n + index % n); }, 180);
  });
  el.addEventListener('click', (e) => { if (e.target.dataset.k !== undefined) go(+e.target.dataset.k, true); });
  // Dragging with a mouse, for trying it on a computer. Touch scrolls natively.
  let drag = null;
  el.addEventListener('pointerdown', (e) => { if (e.pointerType === 'mouse') drag = { y: e.clientY, top: el.scrollTop, moved: false }; });
  window.addEventListener('pointermove', (e) => {
    if (!drag) return;
    if (Math.abs(e.clientY - drag.y) > 3) { drag.moved = true; el.style.scrollSnapType = 'none'; }
    if (drag.moved) el.scrollTop = drag.top - (e.clientY - drag.y);
  });
  window.addEventListener('pointerup', () => {
    if (!drag) return;
    const moved = drag.moved;
    drag = null;
    if (moved) { go(nearest(), true); setTimeout(() => { el.style.scrollSnapType = ''; }, 250); }
  });
  return { set: (value) => jump((loop ? n : 0) + values.indexOf(value)), get: () => values[index % n] };
}
let hour = 10, minute = '00', period = 'ص', periodByHand = false;
const usualPeriod = (h) => (h >= 6 && h <= 11 ? 'ص' : 'م');
const periodWords = { 'ص': 'صباحاً', 'م': 'مساءً' };
function timeNote() {
  $('autoNote').textContent = periodByHand ? 'اخترت الفترة يدوياً.' : 'الفترة تلقائية حسب الدوام (6 صباحاً إلى 5 مساءً).';
  summary();
}
const periodWheel = wheel($('wPeriod'), ['صباحاً', 'مساءً'], (word) => { period = word === 'صباحاً' ? 'ص' : 'م'; periodByHand = true; timeNote(); });
const hourWheel = wheel($('wHour'), Array.from({ length: 12 }, (_, i) => String(i + 1)), (value) => {
  hour = +value;
  if (!periodByHand) { period = usualPeriod(hour); periodWheel.set(periodWords[period]); }
  timeNote();
});
const minuteWheel = wheel($('wMinute'), Array.from({ length: 60 }, (_, i) => two(i)), (value) => { minute = value; timeNote(); });
function paintTime() {
  hourWheel.set(String(hour));
  minuteWheel.set(minute);
  periodWheel.set(periodWords[period]);
  timeNote();
}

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

// ---- booking: a new reason joins the list so it can be chosen next time (D70) ----
$('bookBtn').addEventListener('click', () => {
  const who = $('patient').value.trim();
  const why = $('reason').value.trim();
  if (!who) { showHint($('booked'), 'new', 'info', 'اكتب اسم المريض أولاً.'); return; }
  let message = 'تم الحجز (تجربة).';
  if (why && !reasons.includes(why)) { reasons.unshift(why); message += ` أُضيف «${why}» إلى قائمة الأسباب. اضغط حقل السبب لتراه.`; }
  patientBox.set('');
  reasonBox.set('');
  ['fPatient', 'fDay', 'fTime', 'fReason'].forEach((id) => $(id).classList.remove('ai'));
  $('said').classList.remove('show');
  showHint($('booked'), 'old', 'check_circle', message);
});

// ---- an appointment opens its patient's file (D70) ----
document.querySelectorAll('.row').forEach((row) => {
  if (!row.querySelector('.when') || row.closest('#patientFile')) return;
  row.classList.add('tap');
  row.addEventListener('click', (e) => {
    if (e.target.closest('button')) return;
    const name = row.querySelector(':scope > div b').textContent;
    $('pfName').textContent = name;
    $('pfInitial').textContent = name[0];
    const phone = $('patientFile').querySelector('.phone');
    $('patientFile').scrollIntoView({ behavior: 'smooth', block: 'center' });
    phone.classList.add('flash');
    setTimeout(() => phone.classList.remove('flash'), 1600);
  });
});

// ---- shadows: none, or a soft one under cards only ----
function setShadow(value) {
  document.body.classList.toggle('flat', value === 'flat');
  document.querySelectorAll('.group[data-kind="s"] button').forEach((b) => b.classList.toggle('on', b.dataset.v === value));
  store.set('mock-s', value);
}
document.querySelectorAll('.group[data-kind="s"] button').forEach((b) => b.addEventListener('click', () => setShadow(b.dataset.v)));
setShadow(store.get('mock-s') === 'soft' ? 'soft' : 'flat');
