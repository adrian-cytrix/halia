// Halia's stock chart: TradingView Lightweight Charts with Halia's own TPO
// (market profile) plugin. The app computes everything (bars, indicator
// lines, TPO profiles) and calls window.haliaChart.render(payload); this
// file only draws. Payload shape: see lib/presentation/stock_chart_web/.
(function () {
  'use strict';
  const LWC = window.LightweightCharts;

  const ink = '#000000';
  const paper = '#ffffff';

  let chart = null;
  let candles = null;
  // The closes as a line, drawn in the candles' place on the Time chart.
  let closes = null;
  let volume = null;
  let impulse = null;
  let impulseBlocks = null;
  let oscillators = [];
  let markers = null;
  // The bar under the crosshair ('YYYY-MM-DD'), or null off the chart.
  let hoverTime = null;
  let lines = [];
  let bands = [];
  let tpo = null;
  let footprint = null;
  let lastFootprint = null; // the footprint the chart last zoomed in on
  // The latest payload's title and overlay legend, for snapshots.
  let shotInfo = { title: '', legend: [], decimals: 2 };
  let lastKey = null;
  // What the latest payload draws, without its values: while it stays the
  // same, new values go into the series already on the chart.
  let lastShape = null;
  let paneTitles = [];
  let draw = null;
  let nav = null;
  // The first bar of the range the app asked for (null: all of them).
  let openFrom = null;
  let barTimes = [];
  // The bars as the app sent them ({t, o, h, l, c, v}), for the magnet
  // and the measure tools.
  let barData = [];
  let step = 'day';
  // Whether the market trades on weekends too (crypto).
  let tradesDaily = false;
  // Seconds a bar covers when shorter than a day (0 otherwise), how many
  // minutes the app's clock is ahead of UTC, and whether this market has
  // such bars at all.
  let seconds = 0;
  let utcOffset = 0;
  let intraday = false;
  // Whether the closes are drawn as a line instead of candles.
  let asLine = false;

  function post(message) {
    try {
      if (window.chrome && window.chrome.webview) {
        window.chrome.webview.postMessage(message);
      } else if (window.HaliaChannel) {
        window.HaliaChannel.postMessage(JSON.stringify(message));
      }
    } catch (_) {
      // The page works without a host.
    }
  }

  function create() {
    const el = document.getElementById('chart');
    chart = LWC.createChart(el, {
      autoSize: true,
      layout: {
        background: { type: 'solid', color: paper },
        textColor: '#6b7280',
        fontSize: 11,
        fontFamily: 'Geist, "Segoe UI", system-ui, sans-serif',
        // The credit TradingView's licence asks for is the #credit link in
        // the page footer, which opens tradingview.com in the browser.
        attributionLogo: false,
      },
      grid: {
        vertLines: { visible: false },
        horzLines: { color: '#eef0f3' },
      },
      rightPriceScale: { borderVisible: false },
      timeScale: { borderVisible: false, rightOffset: 4 },
      crosshair: { mode: LWC.CrosshairMode.Normal },
      localization: { locale: 'en-PH' },
    });
    candles = chart.addSeries(LWC.CandlestickSeries, {
      upColor: paper,
      downColor: ink,
      borderUpColor: ink,
      borderDownColor: ink,
      wickUpColor: ink,
      wickDownColor: ink,
      priceLineVisible: false,
    });
    closes = chart.addSeries(LWC.AreaSeries, {
      lineColor: '#2962FF',
      topColor: 'rgba(41,98,255,0.18)',
      bottomColor: 'rgba(41,98,255,0)',
      lineWidth: 2,
      priceLineVisible: false,
      visible: false,
    });
    tpo = new TpoPrimitive();
    candles.attachPrimitive(tpo);
    footprint = new FootprintPrimitive();
    candles.attachPrimitive(footprint);
    draw = new Drawings();
    candles.attachPrimitive(draw);
    draw.toolbar(document.getElementById('tools'));
    nav = new NavButtons(document.getElementById('nav'));
    // Clicks are read from the pointer, not subscribeClick: the chart drops a
    // second click that comes within its double-click window, which made
    // quick two-click drawings lose their second point.
    const host = document.getElementById('chart');
    let down = null;
    // Dragging a drawing (cursor tool): its body moves it, an end point
    // reshapes it. The chart's own panning is off for the drag.
    let drag = null;
    const local = (e) => {
      const box = host.getBoundingClientRect();
      return { x: e.clientX - box.left, y: e.clientY - box.top };
    };
    host.addEventListener(
      'pointerdown',
      (e) => {
        down = e.button === 0 ? { x: e.clientX, y: e.clientY } : null;
        // With Shift, or a finished ruler to put away, it is only a click.
        if (!down || draw.tool !== 'cursor' || e.shiftKey || draw.ruler) return;
        const at = local(e);
        drag = draw.grab(at.x, at.y);
        if (!drag) return;
        chart.applyOptions({ handleScroll: false, handleScale: false });
        host.setPointerCapture(e.pointerId);
        e.stopPropagation();
      },
      true,
    );
    host.addEventListener('pointermove', (e) => {
      const at = local(e);
      if (drag) {
        draw.drag(drag, at.x, at.y);
        return;
      }
      if (draw.tool === 'cursor') {
        host.style.cursor = draw.grabbable(at.x, at.y) || '';
      }
    });
    const endDrag = () => {
      if (!drag) return;
      const moved = drag.moved;
      drag = null;
      chart.applyOptions({ handleScroll: true, handleScale: true });
      if (moved) draw.changed();
    };
    host.addEventListener('pointercancel', endDrag);
    // Right-click on a drawing: its options (extend, 50% line, one colour),
    // colours and delete, as on TradingView.
    host.addEventListener('contextmenu', (e) => {
      const at = local(e);
      e.preventDefault();
      draw.openMenu(at.x, at.y, e.clientX, e.clientY);
    });
    // Double-click a drawing for its settings, as on TradingView.
    host.addEventListener('dblclick', (e) => {
      if (draw.tool !== 'cursor' || e.shiftKey) return;
      const at = local(e);
      const id = draw.hit(at.x, at.y);
      if (id) draw.openSettings(id);
    });
    document.addEventListener(
      'pointerdown',
      (e) => {
        if (draw.menu && !draw.menu.contains(e.target)) draw.closeMenu();
      },
      true,
    );
    host.addEventListener('pointerup', endDrag, true);
    host.addEventListener('pointerup', (e) => {
      if (!down || Math.hypot(e.clientX - down.x, e.clientY - down.y) > 4) return;
      down = null;
      const box = host.getBoundingClientRect();
      const point = { x: e.clientX - box.left, y: e.clientY - box.top };
      if (point.x > chart.timeScale().width() || point.y > box.height - chart.timeScale().height()) return;
      draw.click({ point }, e.shiftKey);
    });
    chart.subscribeCrosshairMove((p) => {
      draw.move(p);
      const t = timeKey(p.time);
      if (t !== hoverTime) {
        hoverTime = t;
        // The app shows this bar's values beside the legend.
        post({ type: 'hover', t });
      }
    });
    // The TradingView credit opens in the user's browser, not in the chart.
    const credit = document.getElementById('credit');
    if (credit) {
      credit.addEventListener('click', (e) => {
        e.preventDefault();
        post({ type: 'open', url: credit.href });
      });
    }
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        if (!draw.escape()) post({ type: 'escape' });
        return;
      }
      // Not while typing in the settings dialog, or halfway through a drag.
      if (drag || draw.dialog || /^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName)) return;
      if (e.key === 'Delete' || e.key === 'Backspace') {
        draw.removeSelected();
      } else if ((e.ctrlKey || e.metaKey) && !e.altKey) {
        const key = e.key.toLowerCase();
        if (key === 'z') draw.step(!e.shiftKey);
        else if (key === 'y') draw.step(false);
        else if (key === 'c' && draw.selected) draw.copy(draw.selected);
        else if (key === 'v') draw.paste();
        else return;
        e.preventDefault();
      }
    });
  }

  // ---- Time <-> x for drawings -------------------------------------------

  // Bars shorter than a day have times like 'YYYY-MM-DDTHH:MM' on the user's
  // clock, with ':SS' when they are a second long. The chart library takes
  // those as seconds, and shows them as is.
  function secondsOf(t) {
    return Date.parse(t.length > 16 ? t + 'Z' : t + ':00Z') / 1000;
  }
  function libTime(t) {
    return t.length > 10 ? secondsOf(t) : t;
  }
  function timeText(s) {
    return new Date(s * 1000).toISOString().slice(0, seconds && seconds < 60 ? 19 : 16);
  }
  function addSeconds(t, n) {
    return timeText(secondsOf(t) + n);
  }
  // A drawing's time in the chart's own form: a day starts at midnight UTC
  // on hourly bars, and an hour belongs to its UTC day on daily ones.
  function chartForm(t) {
    if (seconds) return t.length > 10 ? t : addSeconds(t + 'T00:00', utcOffset * 60);
    return t.length > 10 ? addSeconds(t, -utcOffset * 60).slice(0, 10) : t;
  }

  // Dates are 'YYYY-MM-DD'. A drawing point maps to the bar on or before its
  // date (so a daily drawing sits on the right weekly bar), and past the last
  // bar to business days (or weeks) ahead.
  function addDays(t, n) {
    const d = new Date(t + 'T00:00:00Z');
    d.setUTCDate(d.getUTCDate() + n);
    return d.toISOString().slice(0, 10);
  }
  // The next bar's date after [d]: a weekday, a week, a month or a quarter
  // later, by the chart's bar size (shorter ones are
  // counted in seconds, in logicalOf and timeOf).
  function nextBar(d) {
    if (step === 'month' || step === 'quarter') {
      const x = new Date(d + 'T00:00:00Z');
      const months = step === 'month' ? 1 : 3;
      return new Date(Date.UTC(x.getUTCFullYear(), x.getUTCMonth() + months, 1)).toISOString().slice(0, 10);
    }
    if (step === 'week') return addDays(d, 7);
    if (step === 'threeDays') return addDays(d, 3);
    let n = addDays(d, 1);
    if (tradesDaily) return n;
    for (;;) {
      const wd = new Date(n + 'T00:00:00Z').getUTCDay();
      if (wd !== 0 && wd !== 6) return n;
      n = addDays(n, 1);
    }
  }
  // The groups in a drawing's Visibility tab: [name, label].
  function frameNames() {
    const frames = intraday
      ? [['minutes', 'Under 1 hour'], ['hour', '1 and 2 hours'], ['fourHours', '4 to 12 hours']]
      : [];
    frames.push(['day', 'Days'], ['week', 'Weeks'], ['month', 'Months'], ['quarter', '3 months']);
    return frames;
  }
  // The Visibility group of the chart's bar size.
  function frameOf() {
    if (!seconds) return step === 'threeDays' ? 'day' : step;
    if (seconds < 3600) return 'minutes';
    return seconds < 4 * 3600 ? 'hour' : 'fourHours';
  }
  function stepsAfterLast(t) {
    const last = barTimes[barTimes.length - 1];
    let n = 0;
    let d = last;
    while (d < t && n < 2000) {
      d = nextBar(d);
      n++;
    }
    return n;
  }
  function logicalOf(t) {
    if (!barTimes.length) return null;
    t = chartForm(t);
    const last = barTimes.length - 1;
    if (seconds) {
      // Outside the bars by the clock: these charts start a few days (or
      // minutes) back, so most drawings begin before their first bar.
      const at = secondsOf(t);
      const after = at - secondsOf(barTimes[last]);
      if (after > 0) return last + Math.ceil(after / seconds);
      const before = secondsOf(barTimes[0]) - at;
      if (before > 0) return -before / seconds;
    }
    if (t > barTimes[last]) return last + stepsAfterLast(t);
    let lo = 0;
    let hi = last;
    while (lo < hi) {
      const mid = (lo + hi + 1) >> 1;
      if (barTimes[mid] <= t) lo = mid;
      else hi = mid - 1;
    }
    return lo;
  }
  function timeOf(logical) {
    if (!barTimes.length || logical === null) return null;
    const i = Math.round(logical);
    const last = barTimes.length - 1;
    if (seconds && i < 0) return addSeconds(barTimes[0], i * seconds);
    if (i <= 0) return barTimes[0];
    if (i <= last) return barTimes[i];
    if (seconds) return addSeconds(barTimes[last], (i - last) * seconds);
    let d = barTimes[last];
    let n = i - last;
    while (n > 0) {
      d = nextBar(d);
      n--;
    }
    return d;
  }
  function xOf(t) {
    const l = logicalOf(t);
    return l === null ? null : chart.timeScale().logicalToCoordinate(l);
  }

  // ---- Drawing tools -------------------------------------------------------

  const fibLevels = [0, 0.236, 0.382, 0.5, 0.618, 0.786, 1];
  const fibColors = ['#787B86', '#F23645', '#FF9800', '#4CAF50', '#089981', '#00BCD4', '#787B86'];
  // Trend-based Fibonacci extension: levels from the third point, in steps
  // of the first move (A to B), as on TradingView.
  const extLevels = [0, 0.236, 0.382, 0.5, 0.618, 0.786, 1, 1.272, 1.618, 2, 2.618];
  const extColors = [
    '#787B86', '#F23645', '#FF9800', '#4CAF50', '#089981', '#00BCD4', '#787B86',
    '#2962FF', '#9C27B0', '#E91E63', '#F23645',
  ];
  // Colours offered in a drawing's right-click menu.
  const swatches = ['#2962FF', '#F23645', '#089981', '#FF9800', '#9C27B0', '#787B86', '#000000'];
  // Fibonacci levels as TradingView offers them: [{v, on, c}]. The ones
  // that start switched off can be turned on in the settings.
  function defaultFibLevels() {
    return [
      ...fibLevels.map((v, i) => ({ v, on: true, c: fibColors[i] })),
      { v: 1.618, on: false, c: '#2962FF' },
      { v: 2.618, on: false, c: '#F23645' },
      { v: 3.618, on: false, c: '#9C27B0' },
      { v: 4.236, on: false, c: '#E91E63' },
    ];
  }
  function defaultExtLevels() {
    return [
      ...extLevels.map((v, i) => ({ v, on: true, c: extColors[i] })),
      { v: 3.618, on: false, c: '#9C27B0' },
      { v: 4.236, on: false, c: '#E91E63' },
    ];
  }
  function defaultColor(kind) {
    return kind === 'rectangle' ? '#9C27B0' : kind === 'fib' || kind === 'fibExt' ? '#787B86' : '#2962FF';
  }
  // TradingView's measure tools. The ruler is only a look at the chart and is
  // never saved; the ranges are drawings like the others.
  const measures = {
    ruler: 'Measure (Shift + click)',
    priceRange: 'Price range',
    dateRange: 'Date range',
    datePriceRange: 'Date and price range',
  };
  const isRange = (kind) => kind in measures;
  const canvasDashes = { solid: [], dashed: [6, 4], dotted: [1.5, 3] };
  const names = {
    trend: 'Trend line',
    horizontal: 'Horizontal line',
    rectangle: 'Rectangle',
    fib: 'Fib retracement',
    fibExt: 'Trend-based fib extension',
    priceRange: 'Price range',
    dateRange: 'Date range',
    datePriceRange: 'Date and price range',
  };

  // Small DOM helpers for the settings dialog.
  function el(tag, cls, text) {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }
  function row(label, ...controls) {
    const r = el('div', 'row');
    r.appendChild(el('span', 'lbl', label));
    const c = el('div', 'ctl');
    c.append(...controls);
    r.appendChild(c);
    return r;
  }
  function select(options, value, onChange, label) {
    const s = el('select');
    for (const [v, text] of options) {
      const o = el('option', '', text);
      o.value = v;
      s.appendChild(o);
    }
    s.value = value;
    if (label) s.setAttribute('aria-label', label);
    s.addEventListener('change', () => onChange(s.value));
    return s;
  }
  function check(label, value, onChange) {
    const l = el('label', 'check');
    const i = el('input');
    i.type = 'checkbox';
    i.checked = value;
    i.addEventListener('change', () => onChange(i.checked));
    l.append(i, el('span', '', label));
    return l;
  }
  function colour(value, onChange, label) {
    const i = el('input', 'colour');
    i.type = 'color';
    i.value = /^#[0-9a-fA-F]{6}$/.test(value) ? value.toLowerCase() : '#2962ff';
    i.title = label;
    i.setAttribute('aria-label', label);
    i.addEventListener('input', () => onChange(i.value));
    return i;
  }
  // Points each tool takes.
  const clicks = { horizontal: 1, trend: 2, rectangle: 2, fib: 2, fibExt: 3, ruler: 2, priceRange: 2, dateRange: 2, datePriceRange: 2 };
  const icons = {
    cursor: '<path d="M5 3l14 7-6 2-2 6z"/>',
    trend: '<path d="M4 19L20 5"/><circle cx="4" cy="19" r="1.8"/><circle cx="20" cy="5" r="1.8"/>',
    horizontal: '<path d="M3 12h18"/><circle cx="12" cy="12" r="1.8"/>',
    rectangle: '<rect x="4" y="6" width="16" height="12" rx="1"/>',
    fib: '<path d="M3 5h18M3 9.5h18M3 13h18M3 19h18"/>',
    fibExt: '<path d="M3 19l6-12 4 6M13 5h8M13 9h8M13 13h8M13 17h8"/>',
    measure: '<path d="M3 16L16 3l5 5L8 21z"/><path d="M7 12l2 2M10 9l3 3M13 6l2 2"/>',
    camera:
      '<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
    magnet: '<path d="M6 4v8a6 6 0 0 0 12 0V4h-4v8a2 2 0 0 1-4 0V4z"/><path d="M6 8h4M14 8h4"/>',
    lock: '<rect x="5" y="11" width="14" height="9" rx="1.5"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
    unlock: '<rect x="5" y="11" width="14" height="9" rx="1.5"/><path d="M8 11V8a4 4 0 0 1 7.6-1.8"/>',
    undo: '<path d="M9 6L4 11l5 5"/><path d="M4 11h10a5 5 0 0 1 0 10h-3"/>',
    redo: '<path d="M15 6l5 5-5 5"/><path d="M20 11H10a5 5 0 0 0 0 10h3"/>',
    eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/>',
    eyeOff: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/><path d="M4 20L20 4"/>',
    remove: '<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>',
  };
  const titles = {
    cursor: 'Select and move (Esc)',
    trend: 'Trend line',
    horizontal: 'Horizontal line',
    rectangle: 'Rectangle',
    fib: 'Fibonacci retracement',
    fibExt: 'Trend-based Fibonacci extension (3 clicks)',
    measure: 'Measure',
    magnet: 'Magnet: off',
    camera: 'Take a snapshot',
    remove: 'Delete the selected drawing (Del), or all if none is selected',
    lock: 'Lock all drawings',
    hide: 'Hide all drawings',
    undo: 'Undo (Ctrl+Z)',
    redo: 'Redo (Ctrl+Y)',
  };
  const svg = (name) =>
    '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" ' +
    'stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">' + icons[name] + '</svg>';

  const newId = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 6);

  class Drawings {
    constructor() {
      this.items = []; // {id, kind, points: [{t, p}], color, opts, locked, hidden}
      this.tool = 'cursor';
      this.magnet = 'off';
      this.pending = []; // the points clicked so far for a new drawing
      this.hover = null; // where the mouse is, for the preview
      this.selected = null;
      this.ruler = null; // the finished ruler, until the next click
      this.buttons = {};
      // What was drawn before each change, and what an undo took back, as
      // JSON; `saved` is what is drawn now.
      this.undos = [];
      this.redos = [];
      this.saved = '[]';
      this.copied = null; // the last drawing copied, for this chart
      this._views = [{ zOrder: () => 'top', renderer: () => ({ draw: (t) => this.draw(t) }) }];
    }
    attached(p) {
      this.series = p.series;
      this.requestUpdate = p.requestUpdate;
    }
    paneViews() {
      return this._views;
    }
    update() {
      if (this.requestUpdate) this.requestUpdate();
    }

    toolbar(el) {
      for (const name of ['cursor', 'trend', 'horizontal', 'rectangle', 'fib', 'fibExt', 'measure', 'magnet', 'lock', 'hide', 'camera', 'remove']) {
        const b = document.createElement('button');
        b.type = 'button';
        b.title = titles[name];
        b.setAttribute('aria-label', titles[name]);
        b.innerHTML = svg(name === 'hide' ? 'eye' : name);
        b.addEventListener('click', (e) =>
          name === 'remove'
            ? this.removeSelected(true)
            : name === 'magnet'
              ? this.nextMagnet()
              : name === 'lock'
                ? this.lockAll()
                : name === 'hide'
                  ? e.detail < 2 && this.hideAll() // not twice for a double click
                  : name === 'camera'
                    ? this.snapshotMenu(b)
                    : name === 'measure'
                      ? this.measureMenu(b)
                      : this.use(name),
        );
        if (name === 'magnet') el.appendChild(document.createElement('hr'));
        el.appendChild(b);
        this.buttons[name] = b;
      }
      // Undo and redo share a row, so the toolbar stays short.
      const pair = document.createElement('div');
      pair.className = 'pair';
      for (const name of ['undo', 'redo']) {
        const b = document.createElement('button');
        b.type = 'button';
        b.title = titles[name];
        b.setAttribute('aria-label', titles[name]);
        b.innerHTML = svg(name);
        b.addEventListener('click', () => this.step(name === 'undo'));
        pair.appendChild(b);
        this.buttons[name] = b;
      }
      el.insertBefore(pair, this.buttons.magnet);
      this.use('cursor');
      this.setMagnet(this.magnet);
      this.showStates();
    }
    // Locked drawings stay where they are: they can't be moved, reshaped or
    // deleted until they are unlocked. Their look can still be changed.
    get allLocked() {
      return this.items.length > 0 && this.items.every((d) => d.locked);
    }
    // Locks every drawing on this chart, or unlocks them when all are.
    lockAll() {
      if (!this.items.length) return;
      const on = !this.allLocked;
      for (const d of this.items) this.setLocked(d, on);
      this.changed();
    }
    setLocked(d, on) {
      if (on) d.locked = true;
      else delete d.locked;
    }
    // Hides every drawing on this chart. While any is hidden it brings them
    // all back instead, so a drawing hidden on its own is never lost.
    hideAll() {
      if (!this.items.length) return;
      const on = !this.items.some((d) => d.hidden);
      for (const d of this.items) this.setHidden(d, on);
      this.changed();
    }
    setHidden(d, on) {
      if (on) d.hidden = true;
      else delete d.hidden;
      if (on && this.selected === d.id) this.selected = null;
    }
    showStates() {
      this.showLocks();
      this.showHidden();
      if (!this.buttons.undo) return;
      this.buttons.undo.disabled = !this.undos.length;
      this.buttons.redo.disabled = !this.redos.length;
    }
    get hiddenCount() {
      return this.items.filter((d) => d.hidden).length;
    }
    get showLabel() {
      const n = this.hiddenCount;
      return `Show ${n} hidden drawing${n === 1 ? '' : 's'}`;
    }
    // The toolbar's eye: crossed out and lit while a drawing is hidden.
    showHidden() {
      const b = this.buttons.hide;
      if (!b) return;
      const n = this.hiddenCount;
      const label = n ? this.showLabel : titles.hide;
      b.innerHTML = svg(n ? 'eyeOff' : 'eye');
      b.title = label;
      b.setAttribute('aria-label', label);
      b.setAttribute('aria-pressed', String(n > 0));
      b.classList.toggle('on', n > 0);
      b.disabled = !this.items.length;
    }
    // The toolbar's padlock: closed and lit when every drawing is locked.
    showLocks() {
      const b = this.buttons.lock;
      if (!b) return;
      const on = this.allLocked;
      const label = on ? 'Unlock all drawings' : titles.lock;
      b.innerHTML = svg(on ? 'lock' : 'unlock');
      b.title = label;
      b.setAttribute('aria-label', label);
      b.setAttribute('aria-pressed', String(on));
      b.classList.toggle('on', on);
      b.disabled = !this.items.length;
    }
    // Lights up the padlock or the eye when it is why nothing was deleted.
    flash(name, why) {
      const b = this.buttons[name];
      b.classList.add('armed');
      b.title = why;
      clearTimeout(this.flashing);
      this.flashing = setTimeout(() => {
        this.buttons.lock.classList.remove('armed');
        this.buttons.hide.classList.remove('armed');
        this.showStates();
      }, 1500);
    }
    // Magnet, as on TradingView: weak snaps a point to the bar's open, high,
    // low or close when it is within a few pixels, strong always does.
    setMagnet(mode) {
      this.magnet = mode === 'weak' || mode === 'strong' ? mode : 'off';
      const b = this.buttons.magnet;
      if (!b) return;
      const label = { off: 'Magnet: off', weak: 'Magnet: weak', strong: 'Magnet: strong' }[this.magnet];
      b.title = label + ' (click to change)';
      b.setAttribute('aria-label', label);
      b.classList.toggle('on', this.magnet !== 'off');
      b.classList.toggle('strong', this.magnet === 'strong');
    }
    nextMagnet() {
      this.setMagnet({ off: 'weak', weak: 'strong', strong: 'off' }[this.magnet]);
      post({ type: 'magnet', mode: this.magnet });
    }
    // (l, y) moved onto the nearest open, high, low or close of the bar at
    // logical l, by the magnet; the price, or p when it doesn't snap.
    snap(l, y, p) {
      if (this.magnet === 'off' || l === null) return p;
      const bar = barData[Math.round(l)];
      if (!bar) return p;
      let best = p;
      let dist = Infinity;
      for (const v of [bar.o, bar.h, bar.l, bar.c]) {
        const vy = this.series.priceToCoordinate(v);
        if (vy === null) continue;
        const dy = Math.abs(vy - y);
        if (dy < dist) [best, dist] = [v, dy];
      }
      return this.magnet === 'strong' || dist <= 20 ? best : p;
    }
    // The camera's menu: copy the chart as an image, or save it.
    snapshotMenu(button) {
      this.toolMenu(button, 'snapshot', { copy: 'Copy image', download: 'Download image' }, snapshot);
    }
    measureMenu(button) {
      this.toolMenu(button, 'measure', measures, (tool) => this.use(tool));
    }
    // A menu beside a toolbar button: {action: label}.
    toolMenu(button, kind, actions, onPick) {
      const wasOpen = this.menu && this.menu.dataset.kind === kind;
      this.closeMenu();
      if (wasOpen) return;
      const m = document.createElement('div');
      m.className = 'menu';
      m.dataset.kind = kind;
      m.setAttribute('role', 'menu');
      for (const [action, label] of Object.entries(actions)) {
        const b = document.createElement('button');
        b.type = 'button';
        b.setAttribute('role', 'menuitem');
        b.innerHTML = '<span class="tick"></span>' + label;
        b.addEventListener('click', () => {
          this.closeMenu();
          onPick(action);
        });
        m.appendChild(b);
      }
      document.body.appendChild(m);
      const r = button.getBoundingClientRect();
      this.placeMenu(m, r.right + 4, r.top);
    }
    // Shows a menu at (x, y), kept inside the window.
    placeMenu(m, x, y) {
      const r = m.getBoundingClientRect();
      m.style.left = Math.max(4, Math.min(x, window.innerWidth - r.width - 4)) + 'px';
      m.style.top = Math.max(4, Math.min(y, window.innerHeight - r.height - 4)) + 'px';
      this.menu = m;
    }
    use(tool) {
      this.tool = tool;
      this.pending = [];
      this.ruler = null;
      this.closeMenu();
      for (const [name, b] of Object.entries(this.buttons)) {
        // The magnet, the padlock and the eye are lit by their own state.
        if (name === 'cursor' || clicks[name]) b.classList.toggle('on', name === tool);
      }
      this.buttons.measure.classList.toggle('on', isRange(tool));
      document.body.style.cursor = tool === 'cursor' ? '' : 'crosshair';
      this.update();
    }
    escape() {
      if (this.dialog) {
        this.closeSettings(false);
        return true;
      }
      if (this.menu) {
        this.closeMenu();
        return true;
      }
      if (this.pending.length || this.tool !== 'cursor' || this.selected || this.ruler) {
        this.selected = null;
        this.use('cursor');
        return true;
      }
      return false;
    }
    set(items) {
      if (this.dialog) {
        this.dialog.scrim.remove();
        this.dialog = null;
      }
      this.items = Array.isArray(items) ? items : [];
      this.saved = JSON.stringify(this.items);
      this.undos = [];
      this.redos = [];
      this.selected = null;
      this.ruler = null;
      this.showStates();
      this.update();
    }
    changed() {
      const now = JSON.stringify(this.items);
      if (now !== this.saved) {
        this.undos.push(this.saved);
        if (this.undos.length > 100) this.undos.shift();
        this.redos = [];
        this.saved = now;
      }
      this.report();
    }
    // Takes the last change back (undo), or makes it again.
    step(back) {
      this.closeMenu();
      if (back && this.pending.length) {
        // Halfway through a drawing: its last point.
        this.pending.pop();
        this.update();
        return;
      }
      const [from, to] = back ? [this.undos, this.redos] : [this.redos, this.undos];
      if (!from.length) return;
      to.push(this.saved);
      this.saved = from.pop();
      this.items = JSON.parse(this.saved);
      if (!this.items.some((d) => d.id === this.selected && !d.hidden)) this.selected = null;
      this.report();
    }
    copy(id) {
      const d = this.items.find((i) => i.id === id && !i.hidden);
      if (d) this.copied = JSON.stringify(d);
    }
    // Adds a copy of the copied drawing: with its middle at (x, y), or a
    // little below and to the right of the last one.
    paste(x, y) {
      if (!this.copied || !barTimes.length) return;
      const d = JSON.parse(this.copied);
      const scale = chart.timeScale();
      const ls = d.points.map((q) => logicalOf(q.t));
      const ps = d.points.map((q) => q.p);
      const mid = (v) => (Math.min(...v) + Math.max(...v)) / 2;
      let dl = Math.max(1, Math.round(20 / scale.options().barSpacing));
      let dp = 0;
      if (x !== undefined) {
        const l = scale.coordinateToLogical(x);
        const p = this.series.coordinateToPrice(y);
        if (l === null || p === null) return;
        dl = Math.round(l - mid(ls));
        dp = p - mid(ps);
      } else {
        const at = this.series.priceToCoordinate(ps[0]);
        const below = at === null ? null : this.series.coordinateToPrice(at + 20);
        if (below !== null) dp = below - ps[0];
      }
      d.points = d.points.map((q, i) => {
        const t = d.kind === 'horizontal' ? q.t : timeOf(ls[i] + dl);
        return { t: t === null ? q.t : t, p: q.p + dp };
      });
      d.id = newId();
      delete d.locked;
      this.items.push(d);
      this.use('cursor');
      this.selected = d.id;
      this.copied = JSON.stringify(d); // the next one goes below this one
      this.changed();
    }
    // A right-click beside the drawings: what can't be reached by clicking
    // a drawing.
    chartMenu(x, y, clientX, clientY) {
      const actions = [];
      if (this.hiddenCount) actions.push([this.showLabel, () => this.hideAll()]);
      if (this.copied) actions.push(['Paste drawing', () => this.paste(x, y)]);
      if (this.undos.length) actions.push(['Undo', () => this.step(true)]);
      if (this.redos.length) actions.push(['Redo', () => this.step(false)]);
      if (!actions.length) return;
      const m = document.createElement('div');
      m.className = 'menu';
      m.setAttribute('role', 'menu');
      for (const [label, onPick] of actions) m.appendChild(this.menuItem(label, onPick));
      document.body.appendChild(m);
      this.placeMenu(m, clientX, clientY);
    }
    menuItem(label, onPick) {
      const b = document.createElement('button');
      b.type = 'button';
      b.setAttribute('role', 'menuitem');
      b.innerHTML = '<span class="tick"></span>' + label;
      b.addEventListener('click', () => {
        this.closeMenu();
        onPick();
      });
      return b;
    }
    // Tells the app what is drawn now, to be saved.
    report() {
      post({ type: 'drawings', items: this.items });
      this.showStates();
      this.update();
    }
    removeSelected(allIfNone) {
      // Deleting everything leaves out what is locked, or can't be seen.
      const kept = (d) => d.locked || d.hidden;
      if (this.selected ? this.items.some((d) => d.id === this.selected && d.locked) : allIfNone && this.allLocked) {
        this.flash('lock', 'Locked. Right-click the drawing to unlock it.');
      } else if (!this.selected && allIfNone && this.items.length && this.items.every(kept)) {
        this.flash('hide', 'The rest are hidden. Show them to delete them.');
      } else if (this.selected) {
        this.items = this.items.filter((d) => d.id !== this.selected);
        this.selected = null;
        this.changed();
      } else if (allIfNone && this.items.length) {
        // Nothing selected: a second press within 3 s deletes them all
        // (but the kept ones).
        const b = this.buttons.remove;
        if (this.armed) {
          clearTimeout(this.armed);
          this.armed = null;
          b.classList.remove('armed');
          b.title = titles.remove;
          this.items = this.items.filter(kept);
          this.changed();
        } else {
          b.classList.add('armed');
          b.title = this.items.some(kept)
            ? 'Press again to delete every drawing on this chart that is not locked or hidden'
            : 'Press again to delete every drawing on this chart';
          this.armed = setTimeout(() => {
            this.armed = null;
            b.classList.remove('armed');
            b.title = titles.remove;
          }, 3000);
        }
      }
    }

    pointAt(param) {
      if (!param || !param.point) return null;
      const l = chart.timeScale().coordinateToLogical(param.point.x);
      const t = timeOf(l);
      const p = this.series.coordinateToPrice(param.point.y);
      if (t === null || p === null) return null;
      return { t, p: this.snap(l, param.point.y, p) };
    }
    move(param) {
      this.hover = this.tool === 'cursor' ? null : this.pointAt(param);
      if (this.pending.length) this.update();
    }
    click(param, shift) {
      // Shift and a click start the ruler, as on TradingView.
      if (shift && this.tool === 'cursor') this.use('ruler');
      // The next click puts a finished ruler away.
      if (this.ruler) {
        this.ruler = null;
        this.update();
        return;
      }
      if (this.tool === 'cursor') {
        this.selected = param && param.point ? this.hit(param.point.x, param.point.y) : null;
        this.update();
        return;
      }
      const at = this.pointAt(param);
      if (!at) return;
      this.pending.push(at);
      if (this.pending.length < (clicks[this.tool] || 2)) {
        this.update();
        return;
      }
      if (this.tool === 'ruler') {
        const points = this.pending;
        this.use('cursor');
        this.ruler = { id: '_ruler', kind: 'ruler', points };
        this.update();
        return;
      }
      const id = newId();
      const color = defaultColor(this.tool);
      this.items.push({ id, kind: this.tool, points: this.pending, color });
      this.pending = [];
      this.selected = id;
      this.use('cursor');
      this.changed();
    }

    // The end point of a drawing near (x, y): {id, index}, or null.
    handleAt(x, y) {
      const mid = chart.timeScale().width() / 2;
      for (let i = this.items.length - 1; i >= 0; i--) {
        const d = this.items[i];
        if (d.locked) continue;
        const g = this.shown(d) && this.geo(d);
        if (!g) continue;
        for (let k = 0; k < g.length; k++) {
          const hx = d.kind === 'horizontal' ? mid : g[k].x;
          if (Math.hypot(x - hx, y - g[k].y) < 7) return { id: d.id, index: k };
        }
      }
      return null;
    }
    // The CSS cursor for (x, y) with the cursor tool: a drawing can be
    // moved, an end point resized. A locked one can only be selected.
    grabbable(x, y) {
      if (this.handleAt(x, y)) return 'grab';
      const id = this.hit(x, y);
      if (!id) return null;
      return this.items.find((d) => d.id === id).locked ? 'pointer' : 'move';
    }
    // Starts a drag at (x, y), or returns null when nothing is there or it
    // is locked (the chart then pans).
    grab(x, y) {
      const handle = this.handleAt(x, y);
      const id = handle ? handle.id : this.hit(x, y);
      if (!id) return null;
      const d = this.items.find((i) => i.id === id);
      const l = chart.timeScale().coordinateToLogical(x);
      const p = this.series.coordinateToPrice(y);
      if (!d || d.locked || l === null || p === null) return null;
      this.selected = id;
      this.update();
      return {
        d,
        index: handle ? handle.index : -1,
        l,
        p,
        orig: d.points.map((q) => ({ t: q.t, p: q.p })),
        moved: false,
      };
    }
    drag(g, x, y) {
      const l = chart.timeScale().coordinateToLogical(x);
      const p = this.series.coordinateToPrice(y);
      if (l === null || p === null) return;
      if (g.index >= 0) {
        // One end point follows the pointer (a horizontal line keeps its day).
        const t = g.d.kind === 'horizontal' ? g.orig[g.index].t : timeOf(l);
        if (t === null) return;
        g.d.points[g.index] = { t, p: this.snap(l, y, p) };
      } else {
        // The whole drawing moves by whole bars and the price change.
        const dl = Math.round(l - g.l);
        const dp = p - g.p;
        g.d.points = g.orig.map((q) => {
          const t = g.d.kind === 'horizontal' ? q.t : timeOf(logicalOf(q.t) + dl);
          return { t: t === null ? q.t : t, p: q.p + dp };
        });
      }
      g.moved = true;
      this.update();
    }

    // Screen geometry of a drawing, or null when it's off the chart.
    geo(d) {
      const pts = d.points.map((q) => ({ x: xOf(q.t), y: this.series.priceToCoordinate(q.p) }));
      if (pts.some((q) => q.x === null || q.y === null)) return null;
      return pts;
    }
    hit(x, y) {
      const near = (ax, ay, bx, by) => {
        const dx = bx - ax;
        const dy = by - ay;
        const len = dx * dx + dy * dy;
        const k = len ? Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / len)) : 0;
        return Math.hypot(x - (ax + k * dx), y - (ay + k * dy)) < 6;
      };
      for (let i = this.items.length - 1; i >= 0; i--) {
        const d = this.items[i];
        const g = this.shown(d) && this.geo(d);
        if (!g) continue;
        if (d.kind === 'horizontal') {
          if (Math.abs(y - g[0].y) < 6) return d.id;
          continue;
        }
        if (d.kind === 'trend') {
          const [a, b] = this.trendEnds(d, g);
          if (near(a.x, a.y, b.x, b.y)) return d.id;
          continue;
        }
        if (d.kind === 'fibExt') {
          if (near(g[0].x, g[0].y, g[1].x, g[1].y) || near(g[1].x, g[1].y, g[2].x, g[2].y)) return d.id;
        }
        const [l0, r0] =
          d.kind === 'fibExt' ? this.extSpan(g) : [Math.min(g[0].x, g[1].x), Math.max(g[0].x, g[1].x)];
        const [l, r] = this.span(d, l0, r0);
        if (d.kind === 'rectangle' || isRange(d.kind)) {
          const t = Math.min(g[0].y, g[1].y);
          const b = Math.max(g[0].y, g[1].y);
          if (x >= l - 4 && x <= r + 4 && y >= t - 4 && y <= b + 4) return d.id;
          continue;
        }
        if (d.kind === 'fib' && near(g[0].x, g[0].y, g[1].x, g[1].y)) return d.id;
        if (x >= l - 60 && x <= r + 60) {
          for (const lv of this.levelsOf(d)) {
            if (!lv.on) continue;
            const y2 = this.series.priceToCoordinate(this.fibPrice(d, lv.v));
            if (y2 !== null && Math.abs(y - y2) < 5) return d.id;
          }
        }
      }
      return null;
    }

    // A trend line's ends on screen, run out to the chart's edges when it
    // is extended left or right.
    trendEnds(d, g) {
      let a = g[0];
      let b = g[1];
      const o = d.opts || {};
      const dx = b.x - a.x;
      if (dx === 0 || (!o.extendLeft && !o.extendRight)) return [a, b];
      const slope = (b.y - a.y) / dx;
      const at = (x) => ({ x, y: a.y + slope * (x - a.x) });
      const w = chart.timeScale().width();
      // "Left" and "right" are on the screen, whichever end was drawn first.
      const [lo, hi] = a.x < b.x ? [a, b] : [b, a];
      return [o.extendLeft ? at(0) : lo, o.extendRight ? at(w) : hi];
    }
    // A Fibonacci extension's level: C + (B - A) * level.
    extPrice(d, lv) {
      const [a, b, c] = d.points;
      return c.p + (b.p - a.p) * lv;
    }
    // Where an extension's level lines run: from C, as wide as A to B.
    extSpan(g) {
      const l = g[2].x;
      return [l, l + Math.max(40, Math.abs(g[1].x - g[0].x))];
    }

    // ---- Right-click menu --------------------------------------------
    closeMenu() {
      if (this.menu) {
        this.menu.remove();
        this.menu = null;
      }
    }
    // Opens the menu of the drawing at (x, y) in the chart, or the chart's
    // own menu when there is none.
    openMenu(x, y, clientX, clientY) {
      this.closeMenu();
      const id = this.hit(x, y);
      const d = id && this.items.find((i) => i.id === id);
      if (!d) {
        this.chartMenu(x, y, clientX, clientY);
        return;
      }
      this.selected = id;
      this.update();
      const m = document.createElement('div');
      m.className = 'menu';
      m.setAttribute('role', 'menu');
      const settings = document.createElement('button');
      settings.type = 'button';
      settings.setAttribute('role', 'menuitem');
      settings.innerHTML = '<span class="tick">⚙</span>Settings…';
      settings.addEventListener('click', () => this.openSettings(id));
      m.appendChild(settings);
      const item = (label, on, onPick) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.setAttribute('role', 'menuitemcheckbox');
        b.setAttribute('aria-checked', String(on));
        b.innerHTML = '<span class="tick">' + (on ? '✓' : '') + '</span>' + label;
        b.addEventListener('click', () => {
          onPick(!on);
          this.closeMenu();
          this.changed();
        });
        m.appendChild(b);
      };
      const toggle = (key, label) =>
        item(label, !!(d.opts && d.opts[key]), (on) => {
          d.opts = Object.assign({}, d.opts, { [key]: on });
          if (!on) delete d.opts[key];
        });
      if (d.kind === 'trend') {
        toggle('extendLeft', 'Extend left');
        toggle('extendRight', 'Extend right');
      } else if (d.kind === 'rectangle') {
        toggle('middle', 'Show 50% line');
        if (d.opts && d.opts.middle) {
          item('Show 50% label', this.st(d).label !== false, (on) => {
            d.style = Object.assign({}, d.style, { label: on });
            if (on) delete d.style.label;
          });
        }
        toggle('extendLeft', 'Extend left');
        toggle('extendRight', 'Extend right');
      } else if (d.kind === 'fib' || d.kind === 'fibExt') {
        toggle('oneColor', 'One colour for all levels');
      }
      const row = document.createElement('div');
      row.className = 'swatches';
      for (const c of swatches) {
        const b = document.createElement('button');
        b.type = 'button';
        b.title = c;
        b.setAttribute('aria-label', 'Colour ' + c);
        b.style.background = c;
        if (c.toLowerCase() === (d.color || '').toLowerCase()) b.classList.add('on');
        b.addEventListener('click', () => {
          d.color = c;
          this.closeMenu();
          this.changed();
        });
        row.appendChild(b);
      }
      m.appendChild(row);
      const lock = document.createElement('button');
      lock.type = 'button';
      lock.setAttribute('role', 'menuitemcheckbox');
      lock.setAttribute('aria-checked', String(!!d.locked));
      lock.innerHTML = '<span class="tick">' + (d.locked ? '✓' : '') + '</span>Locked';
      lock.addEventListener('click', () => {
        this.setLocked(d, !d.locked);
        this.closeMenu();
        this.changed();
      });
      m.appendChild(lock);
      m.appendChild(
        this.menuItem('Hide', () => {
          this.setHidden(d, true);
          this.changed();
        }),
      );
      if (this.hiddenCount) m.appendChild(this.menuItem(this.showLabel, () => this.hideAll()));
      m.appendChild(this.menuItem('Copy', () => this.copy(id)));
      m.appendChild(
        this.menuItem('Duplicate', () => {
          this.copy(id);
          this.paste();
        }),
      );
      const del = document.createElement('button');
      del.type = 'button';
      del.disabled = !!d.locked;
      if (d.locked) del.title = 'Unlock it first';
      del.setAttribute('role', 'menuitem');
      del.className = 'danger';
      del.innerHTML = '<span class="tick"></span>Delete';
      del.addEventListener('click', () => {
        this.closeMenu();
        this.removeSelected();
      });
      m.appendChild(del);
      document.body.appendChild(m);
      // Keep it inside the window.
      this.placeMenu(m, clientX, clientY);
    }

    // ---- Settings dialog (TradingView's: Style, Text, Coordinates,
    // Visibility; Defaults, Cancel, Ok). Changes show on the chart as they
    // are made; Cancel puts the drawing back.
    openSettings(id) {
      this.closeMenu();
      this.closeSettings(false);
      const d = this.items.find((i) => i.id === id);
      if (!d) return;
      this.selected = id;
      const before = JSON.parse(JSON.stringify(d));
      const tabs = ['Style'];
      if (d.kind === 'trend' || d.kind === 'horizontal' || d.kind === 'rectangle') tabs.push('Text');
      tabs.push('Coordinates', 'Visibility');
      let tab = 0;

      const scrim = el('div', 'scrim');
      const box = el('div', 'dlg');
      box.setAttribute('role', 'dialog');
      box.setAttribute('aria-modal', 'true');
      box.setAttribute('aria-label', names[d.kind] + ' settings');
      scrim.appendChild(box);
      const head = el('header');
      head.appendChild(el('h2', '', names[d.kind]));
      const x = el('button', 'x', '×');
      x.type = 'button';
      x.title = 'Close';
      x.setAttribute('aria-label', 'Close');
      head.appendChild(x);
      box.appendChild(head);
      const nav = el('nav', 'tabs');
      nav.setAttribute('role', 'tablist');
      box.appendChild(nav);
      const body = el('div', 'body');
      box.appendChild(body);
      const foot = el('footer');
      const defaults = el('button', 'ghost', 'Defaults');
      const note = el('span', 'note');
      const cancel = el('button', '', 'Cancel');
      const ok = el('button', 'primary', 'Ok');
      for (const b of [defaults, cancel, ok]) b.type = 'button';
      foot.append(defaults, note, cancel, ok);
      box.appendChild(foot);

      const style = (k, v, dflt) => {
        const s = Object.assign({}, d.style);
        if (v === dflt || v === undefined) delete s[k];
        else s[k] = v;
        if (Object.keys(s).length) d.style = s;
        else delete d.style;
        changedLook();
      };
      const opt = (k, v) => {
        const o = Object.assign({}, d.opts);
        if (v) o[k] = true;
        else delete o[k];
        if (Object.keys(o).length) d.opts = o;
        else delete d.opts;
        changedLook();
      };
      const changedLook = () => {
        const hidden = (this.st(d).hideOn || []).length === frameNames().length;
        ok.disabled = hidden;
        note.textContent = hidden ? 'Show it on at least one timeframe.' : '';
        this.update();
      };
      const extendSelect = () =>
        select(
          [
            ['none', "Don't extend"],
            ['left', 'Extend left'],
            ['right', 'Extend right'],
            ['both', 'Extend both'],
          ],
          (() => {
            const o = d.opts || {};
            return o.extendLeft && o.extendRight ? 'both' : o.extendLeft ? 'left' : o.extendRight ? 'right' : 'none';
          })(),
          (v) => {
            opt('extendLeft', v === 'left' || v === 'both');
            opt('extendRight', v === 'right' || v === 'both');
          },
          'Extend',
        );
      const lineControls = (label) => [
        colour(d.color, (v) => {
          d.color = v;
          changedLook();
        }, label + ' colour'),
        select(
          [1, 2, 3, 4].map((w) => [String(w), w + 'px']),
          String(this.st(d).width || 1),
          (v) => style('width', parseInt(v, 10), 1),
          label + ' width',
        ),
        select(
          [['solid', 'Solid'], ['dashed', 'Dashed'], ['dotted', 'Dotted']],
          this.st(d).dash || 'solid',
          (v) => style('dash', v, 'solid'),
          label + ' style',
        ),
      ];

      const pages = {
        Style: () => {
          const s = this.st(d);
          if (d.kind === 'trend') {
            body.append(row('Line', ...lineControls('Line')), row('Extend', extendSelect()));
          } else if (d.kind === 'horizontal') {
            body.append(
              row('Line', ...lineControls('Line')),
              row('', check('Price label', s.label !== false, (v) => style('label', v, true))),
            );
          } else if (d.kind === 'rectangle') {
            const alpha = el('input');
            alpha.type = 'range';
            alpha.min = '0';
            alpha.max = '100';
            alpha.value = String(s.fillAlpha === undefined ? 12 : s.fillAlpha);
            alpha.setAttribute('aria-label', 'Background opacity');
            const pct = el('span', 'pct', alpha.value + '%');
            alpha.addEventListener('input', () => {
              pct.textContent = alpha.value + '%';
              style('fillAlpha', parseInt(alpha.value, 10), 12);
            });
            body.append(
              row('Border', ...lineControls('Border')),
              row(
                '',
                check('Background', s.fillOn !== false, (v) => style('fillOn', v, true)),
                colour(s.fill || d.color, (v) => style('fill', v), 'Background colour'),
                alpha,
                pct,
              ),
              row(
                '',
                check('Middle line (50%)', !!(d.opts && d.opts.middle), (v) => opt('middle', v)),
                check('Label', s.label !== false, (v) => style('label', v, true)),
              ),
              row('Extend', extendSelect()),
            );
          } else if (isRange(d.kind)) {
            body.append(
              row('Line', ...lineControls('Line')),
              row(
                '',
                check('Background', s.fillOn !== false, (v) => style('fillOn', v, true)),
                colour(s.fill || d.color, (v) => style('fill', v), 'Background colour'),
              ),
              row('', check('Label', s.label !== false, (v) => style('label', v, true))),
            );
          } else {
            body.append(
              row(
                '',
                check('Trend line', s.trendline !== false, (v) => style('trendline', v, true)),
                colour(s.trendColor || d.color, (v) => style('trendColor', v), 'Trend line colour'),
                select(
                  [['solid', 'Solid'], ['dashed', 'Dashed'], ['dotted', 'Dotted']],
                  s.trendDash || 'dashed',
                  (v) => style('trendDash', v, 'dashed'),
                  'Trend line style',
                ),
              ),
              row(
                'Levels line',
                select(
                  [1, 2, 3, 4].map((w) => [String(w), w + 'px']),
                  String(s.width || 1),
                  (v) => style('width', parseInt(v, 10), 1),
                  'Levels line width',
                ),
                select(
                  [['solid', 'Solid'], ['dashed', 'Dashed'], ['dotted', 'Dotted']],
                  s.dash || 'solid',
                  (v) => style('dash', v, 'solid'),
                  'Levels line style',
                ),
              ),
              row('Extend', extendSelect()),
              row('', check('Prices', s.labels !== false, (v) => style('labels', v, true))),
              row(
                '',
                check('One colour for all levels', !!(d.opts && d.opts.oneColor), (v) => opt('oneColor', v)),
                colour(d.color, (v) => {
                  d.color = v;
                  changedLook();
                }, 'Levels colour'),
              ),
            );
            const grid = el('div', 'levels');
            const levels = this.levelsOf(d).map((lv) => Object.assign({}, lv));
            const save = () => style('levels', levels.map((lv) => Object.assign({}, lv)));
            levels.forEach((lv, i) => {
              const cell = el('div', 'level');
              const on = el('input');
              on.type = 'checkbox';
              on.checked = lv.on;
              on.setAttribute('aria-label', 'Show level ' + (i + 1));
              const v = el('input');
              v.type = 'number';
              v.step = '0.001';
              v.value = String(lv.v);
              v.disabled = !lv.on;
              v.setAttribute('aria-label', 'Level ' + (i + 1));
              const c = colour(lv.c, (val) => {
                lv.c = val;
                save();
              }, 'Level ' + (i + 1) + ' colour');
              c.disabled = !lv.on;
              on.addEventListener('change', () => {
                lv.on = on.checked;
                v.disabled = c.disabled = !lv.on;
                save();
              });
              v.addEventListener('input', () => {
                const n = parseFloat(v.value);
                if (!Number.isFinite(n) || Math.abs(n) > 100) return;
                lv.v = n;
                save();
              });
              cell.append(on, v, c);
              grid.appendChild(cell);
            });
            body.appendChild(grid);
          }
        },
        Text: () => {
          const s = this.st(d);
          const size = select(
            [10, 11, 12, 14, 16, 20, 24, 28, 32, 40].map((n) => [String(n), String(n)]),
            String(s.fontSize || 12),
            (v) => style('fontSize', parseInt(v, 10), 12),
            'Font size',
          );
          const flag = (key, label, cls) => {
            const b = el('button', 'flag ' + cls, label);
            b.type = 'button';
            b.setAttribute('aria-pressed', String(!!s[key]));
            b.setAttribute('aria-label', key === 'bold' ? 'Bold' : 'Italic');
            b.addEventListener('click', () => {
              const v = b.getAttribute('aria-pressed') !== 'true';
              b.setAttribute('aria-pressed', String(v));
              style(key, v, false);
            });
            return b;
          };
          const area = el('textarea');
          area.rows = 4;
          area.maxLength = 500;
          area.placeholder = 'Add text';
          area.value = s.text || '';
          area.setAttribute('aria-label', 'Text');
          area.addEventListener('input', () => style('text', area.value, ''));
          body.append(
            row(
              '',
              colour(s.textColor || d.color, (v) => style('textColor', v), 'Text colour'),
              size,
              flag('bold', 'B', 'b'),
              flag('italic', 'I', 'i'),
            ),
            area,
            row(
              'Text alignment',
              select(
                [['top', 'Top'], ['middle', 'Middle'], ['bottom', 'Bottom']],
                s.vAlign || (d.kind === 'rectangle' ? 'top' : 'bottom'),
                (v) => style('vAlign', v),
                'Vertical alignment',
              ),
              select(
                [['left', 'Left'], ['center', 'Center'], ['right', 'Right']],
                s.hAlign || (d.kind === 'rectangle' ? 'left' : 'center'),
                (v) => style('hAlign', v),
                'Horizontal alignment',
              ),
            ),
          );
        },
        Coordinates: () => {
          if (d.locked) body.appendChild(el('p', 'note', 'Locked. Unlock it from its right-click menu to move it.'));
          const decimals = (tpo && tpo.style.decimals) || 2;
          d.points.forEach((q, i) => {
            const label = d.kind === 'fibExt' ? ['A', 'B', 'C'][i] : '#' + (i + 1);
            const price = el('input');
            price.type = 'number';
            price.step = 'any';
            price.value = q.p.toFixed(Math.max(decimals, 2));
            price.setAttribute('aria-label', 'Price ' + label);
            price.addEventListener('input', () => {
              const n = parseFloat(price.value);
              if (!Number.isFinite(n)) return;
              d.points[i] = { t: d.points[i].t, p: n };
              changedLook();
            });
            price.disabled = !!d.locked;
            const parts = [price];
            if (d.kind !== 'horizontal') {
              const day = el('input');
              // To the minute (or second) when drawn on shorter bars.
              day.type = q.t.length > 10 ? 'datetime-local' : 'date';
              if (q.t.length > 16) day.step = '1';
              day.value = q.t;
              day.disabled = !!d.locked;
              day.setAttribute('aria-label', 'Date ' + label);
              day.addEventListener('change', () => {
                if (!/^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2})?)?$/.test(day.value)) return;
                d.points[i] = { t: day.value, p: d.points[i].p };
                changedLook();
              });
              parts.push(day);
            }
            body.appendChild(row(d.kind === 'horizontal' ? 'Price' : label, ...parts));
          });
        },
        Visibility: () => {
          const frames = frameNames();
          for (const [key, label] of frames) {
            body.appendChild(
              row(
                '',
                check(label, !(this.st(d).hideOn || []).includes(key), (v) => {
                  const hide = new Set(this.st(d).hideOn || []);
                  if (v) hide.delete(key);
                  else hide.add(key);
                  style('hideOn', hide.size ? frames.map((f) => f[0]).filter((f) => hide.has(f)) : undefined);
                }),
              ),
            );
          }
        },
      };
      const show = (i) => {
        tab = i;
        nav.textContent = '';
        tabs.forEach((name, k) => {
          const b = el('button', k === i ? 'on' : '', name);
          b.type = 'button';
          b.setAttribute('role', 'tab');
          b.setAttribute('aria-selected', String(k === i));
          b.addEventListener('click', () => show(k));
          nav.appendChild(b);
        });
        body.textContent = '';
        pages[tabs[i]]();
      };
      defaults.addEventListener('click', () => {
        delete d.style;
        delete d.opts;
        d.color = defaultColor(d.kind);
        changedLook();
        show(tab);
      });
      const close = (keep) => this.closeSettings(keep);
      x.addEventListener('click', () => close(false));
      cancel.addEventListener('click', () => close(false));
      ok.addEventListener('click', () => close(true));
      scrim.addEventListener('pointerdown', (e) => {
        if (e.target === scrim) close(false);
      });
      this.dialog = { scrim, d, before };
      document.body.appendChild(scrim);
      show(0);
      changedLook();
      box.querySelector('nav button').focus();
    }
    // Closes the dialog: keep saves the changes, otherwise the drawing goes
    // back to how it was.
    closeSettings(keep) {
      const dlg = this.dialog;
      if (!dlg) return;
      this.dialog = null;
      dlg.scrim.remove();
      if (keep) {
        this.changed();
        return;
      }
      for (const k of Object.keys(dlg.d)) delete dlg.d[k];
      Object.assign(dlg.d, dlg.before);
      this.update();
    }

    // ---- Look: the settings dialog's values, with TradingView's defaults --
    st(d) {
      return d.style || {};
    }
    // Not hidden, by the eye or on this timeframe (Visibility tab)?
    shown(d) {
      if (d.hidden) return false;
      const h = this.st(d).hideOn;
      return !(Array.isArray(h) && h.includes(frameOf()));
    }
    // A Fibonacci drawing's levels: [{v, on, c}].
    levelsOf(d) {
      const s = this.st(d);
      if (Array.isArray(s.levels) && s.levels.length) return s.levels;
      return d.kind === 'fibExt' ? defaultExtLevels() : defaultFibLevels();
    }
    fibPrice(d, v) {
      if (d.kind === 'fibExt') return this.extPrice(d, v);
      // 0 at the second click, 1 at the first, as on TradingView.
      const p0 = d.points[0].p;
      const p1 = d.points[1].p;
      return p1 + (p0 - p1) * v;
    }
    // Where a rectangle's or Fibonacci drawing's lines run, after Extend.
    span(d, l, r) {
      const o = d.opts || {};
      return [o.extendLeft ? 0 : l, o.extendRight ? chart.timeScale().width() : r];
    }
    lineLook(ctx, d, on) {
      const s = this.st(d);
      const w = s.width || 1;
      ctx.lineWidth = (w === 1 ? 1.4 : w) + (on ? 0.6 : 0);
      ctx.setLineDash(d.id === '_preview' ? [4, 3] : canvasDashes[s.dash] || []);
    }
    font(s) {
      return (
        (s.italic ? 'italic ' : '') +
        (s.bold ? 'bold ' : '') +
        (s.fontSize || 12) +
        'px Geist, "Segoe UI", sans-serif'
      );
    }
    // The Text tab's text on a line from a to b (above, on or below it) or
    // inside a box.
    text(ctx, d, a, b, box) {
      const s = this.st(d);
      if (!s.text) return;
      const lines = String(s.text).split('\n');
      const size = s.fontSize || 12;
      const lh = Math.round(size * 1.25);
      const h = s.hAlign || (box ? 'left' : 'center');
      const v = s.vAlign || (box ? 'top' : 'bottom');
      ctx.save();
      ctx.setLineDash([]);
      ctx.font = this.font(s);
      ctx.fillStyle = s.textColor || d.color;
      ctx.textAlign = h;
      if (box) {
        const x = h === 'left' ? box.l + 6 : h === 'right' ? box.r - 6 : (box.l + box.r) / 2;
        const total = lh * lines.length;
        let y = v === 'top' ? box.t + 4 : v === 'bottom' ? box.b - 4 - total : (box.t + box.b - total) / 2;
        ctx.textBaseline = 'top';
        for (const line of lines) {
          ctx.fillText(line, x, y);
          y += lh;
        }
      } else {
        const ang = Math.atan2(b.y - a.y, b.x - a.x);
        const k = h === 'left' ? 0 : h === 'right' ? 1 : 0.5;
        ctx.translate(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k);
        ctx.rotate(ang);
        const pad = h === 'left' ? 6 : h === 'right' ? -6 : 0;
        const total = lh * lines.length;
        // "Top" is above the line, "bottom" below it, as on TradingView.
        let y = v === 'top' ? -4 - total : v === 'bottom' ? 4 : -total / 2;
        ctx.textBaseline = 'top';
        for (const line of lines) {
          ctx.fillText(line, pad, y);
          y += lh;
        }
      }
      ctx.restore();
    }

    // What a range from point a to b covers, as lines of its label.
    measured(d, decimals) {
      const [a, b] = d.points;
      const out = [];
      const sign = (n) => (n > 0 ? '+' : n < 0 ? '−' : '');
      if (d.kind !== 'dateRange') {
        const by = b.p - a.p;
        const pct = a.p ? ` (${sign(by)}${Math.abs((by / a.p) * 100).toFixed(2)}%)` : '';
        out.push(sign(by) + Math.abs(by).toFixed(decimals) + pct);
      }
      if (d.kind !== 'priceRange') {
        const [i, j] = [a, b].map((q) => Math.round(logicalOf(q.t)));
        const n = j - i;
        const [s, e] = [a, b].map((q) => {
          const t = chartForm(q.t);
          return secondsOf(t.length > 10 ? t : t + 'T00:00');
        });
        const bars = Math.abs(n) === 1 ? ' bar' : ' bars';
        out.push(sign(n) + Math.abs(n) + bars + ', ' + sign(e - s) + this.duration(Math.abs(e - s)));
        // Every bar it touches, both ends included.
        let volume = 0;
        for (let k = Math.max(0, Math.min(i, j)); k <= Math.min(barData.length - 1, Math.max(i, j)); k++) {
          volume += barData[k].v || 0;
        }
        if (volume > 0) out.push('Vol ' + this.compact(volume));
      }
      return out;
    }
    // 100800 as "1d 4h".
    duration(s) {
      const parts = [];
      for (const [size, unit] of [[86400, 'd'], [3600, 'h'], [60, 'm'], [1, 's']]) {
        const n = Math.floor(s / size);
        s -= n * size;
        if (n) parts.push(n + unit);
      }
      return parts.join(' ') || '0' + (seconds ? 'm' : 'd');
    }
    // 1250000 as "1.25M".
    compact(v) {
      for (const [size, unit] of [[1e9, 'B'], [1e6, 'M'], [1e3, 'K']]) {
        if (v >= size) return (v / size).toFixed(2) + unit;
      }
      return Number.isInteger(v) || v >= 100 ? v.toFixed(0) : v.toPrecision(3);
    }
    // A range or the ruler: the box, its arrows and the label.
    drawRange(ctx, d, g, decimals, width, height) {
      const s = this.st(d);
      const [a, b] = g;
      const l = Math.min(a.x, b.x);
      const r = Math.max(a.x, b.x);
      const t = Math.min(a.y, b.y);
      const m = Math.max(a.y, b.y);
      // The ruler is blue going up and red going down, as on TradingView.
      const color = d.kind === 'ruler' ? (b.y > a.y ? '#F23645' : '#2962FF') : d.color;
      ctx.strokeStyle = color;
      if (s.fillOn !== false) {
        ctx.fillStyle = s.fill || color;
        ctx.globalAlpha = 0.14;
        ctx.fillRect(l, t, r - l, m - t);
        ctx.globalAlpha = 1;
      }
      const line = (x1, y1, x2, y2) => {
        ctx.beginPath();
        ctx.moveTo(x1, y1);
        ctx.lineTo(x2, y2);
        ctx.stroke();
      };
      const arrow = (x1, y1, x2, y2) => {
        line(x1, y1, x2, y2);
        const len = Math.hypot(x2 - x1, y2 - y1);
        if (len < 8) return;
        const [ux, uy] = [(x2 - x1) / len, (y2 - y1) / len];
        const dash = ctx.getLineDash();
        ctx.setLineDash([]);
        line(x2 - 6 * ux - 4 * uy, y2 - 6 * uy + 4 * ux, x2, y2);
        line(x2 - 6 * ux + 4 * uy, y2 - 6 * uy - 4 * ux, x2, y2);
        ctx.setLineDash(dash);
      };
      if (d.kind === 'priceRange') {
        line(l, t, r, t);
        line(l, m, r, m);
      } else if (d.kind === 'dateRange') {
        line(l, t, l, m);
        line(r, t, r, m);
      }
      if (d.kind !== 'dateRange') arrow((l + r) / 2, a.y, (l + r) / 2, b.y);
      if (d.kind !== 'priceRange') arrow(a.x, (t + m) / 2, b.x, (t + m) / 2);
      if (s.label === false) return;
      // Past the end point: above when it goes up, below when down, and
      // always inside the pane.
      const text = this.measured(d, decimals);
      ctx.font = '12px Geist, "Segoe UI", sans-serif';
      const w = Math.max(...text.map((q) => ctx.measureText(q).width)) + 16;
      const h = text.length * 16 + 8;
      const x = Math.max(4, Math.min(width - w - 4, (l + r) / 2 - w / 2));
      const y = Math.max(4, Math.min(height - h - 4, b.y <= a.y ? t - h - 6 : m + 6));
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.roundRect(x, y, w, h, 4);
      ctx.fill();
      ctx.fillStyle = '#ffffff';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      text.forEach((q, i) => ctx.fillText(q, x + w / 2, y + 12 + i * 16));
    }

    draw(target) {
      const decimals = (tpo && tpo.style.decimals) || 2;
      const all = this.items.filter((d) => this.shown(d));
      if (this.ruler) all.push(this.ruler);
      if (this.pending.length && this.hover) {
        const pts = [...this.pending, this.hover];
        // A two-point preview of an extension draws its first leg.
        const kind = this.tool === 'fibExt' && pts.length < 3 ? 'trend' : this.tool;
        all.push({ id: '_preview', kind, points: pts, color: '#2962FF' });
      }
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        const small = '11px Geist, "Segoe UI", sans-serif';
        for (const d of all) {
          const g = this.geo(d);
          if (!g) continue;
          const s = this.st(d);
          const o = d.opts || {};
          const on = d.id === this.selected || d.id === '_preview';
          ctx.strokeStyle = d.color;
          ctx.fillStyle = d.color;
          this.lineLook(ctx, d, on);
          if (isRange(d.kind)) {
            ctx.setLineDash(canvasDashes[s.dash] || []);
            this.drawRange(ctx, d, g, decimals, mediaSize.width, mediaSize.height);
          } else if (d.kind === 'horizontal') {
            ctx.beginPath();
            ctx.moveTo(0, g[0].y);
            ctx.lineTo(mediaSize.width, g[0].y);
            ctx.stroke();
            let left = 0;
            if (s.label !== false) {
              ctx.font = small;
              ctx.textAlign = 'left';
              ctx.textBaseline = 'bottom';
              const label = d.points[0].p.toFixed(decimals);
              ctx.fillText(label, 6, g[0].y - 2);
              left = ctx.measureText(label).width + 8;
            }
            this.text(ctx, d, { x: left, y: g[0].y }, { x: mediaSize.width, y: g[0].y });
          } else if (d.kind === 'trend') {
            const [a, b] = this.trendEnds(d, g);
            ctx.beginPath();
            ctx.moveTo(a.x, a.y);
            ctx.lineTo(b.x, b.y);
            ctx.stroke();
            // The text goes along the drawn part, not the extension.
            const [p, q] = g[0].x <= g[1].x ? [g[0], g[1]] : [g[1], g[0]];
            this.text(ctx, d, p, q);
          } else if (d.kind === 'rectangle') {
            const [l, r] = this.span(d, Math.min(g[0].x, g[1].x), Math.max(g[0].x, g[1].x));
            const t = Math.min(g[0].y, g[1].y);
            const w = r - l;
            const h = Math.abs(g[1].y - g[0].y);
            if (s.fillOn !== false) {
              ctx.fillStyle = s.fill || d.color;
              ctx.globalAlpha = (s.fillAlpha === undefined ? 12 : s.fillAlpha) / 100;
              ctx.fillRect(l, t, w, h);
              ctx.globalAlpha = 1;
              ctx.fillStyle = d.color;
            }
            ctx.strokeRect(l, t, w, h);
            if (o.middle) {
              // The 50% line, with its price unless the label is hidden.
              const mid = (d.points[0].p + d.points[1].p) / 2;
              const y = this.series.priceToCoordinate(mid);
              if (y !== null) {
                ctx.setLineDash([4, 3]);
                ctx.beginPath();
                ctx.moveTo(l, y);
                ctx.lineTo(l + w, y);
                ctx.stroke();
                ctx.setLineDash([]);
                if (s.label !== false) {
                  ctx.font = small;
                  // Inside the box, at its right end, so it never runs off
                  // the chart.
                  ctx.textAlign = 'right';
                  ctx.textBaseline = 'bottom';
                  ctx.fillText('50% (' + mid.toFixed(decimals) + ')', l + w - 4, y - 2);
                }
              }
            }
            this.text(ctx, d, null, null, { l, r, t, b: t + h });
          } else if (d.kind === 'fib' || (d.kind === 'fibExt' && g.length === 3)) {
            const ext = d.kind === 'fibExt';
            const [l0, r0] = ext
              ? this.extSpan(g)
              : [Math.min(g[0].x, g[1].x), Math.max(g[0].x, g[1].x)];
            const [l, r] = this.span(d, l0, r0);
            // Labels where they stay in view: a retracement's on the right,
            // an extension's on the left (as on TradingView), and the
            // other side when that one runs to the chart's edge.
            let lx;
            let align;
            if (ext ? !o.extendLeft : o.extendRight) {
              [lx, align] = [l - 4, 'right'];
              if (l - 4 < 30) [lx, align] = [l + 4, 'left'];
            } else {
              [lx, align] = [r + 4, 'left'];
              if (o.extendRight) [lx, align] = [r - 4, 'right'];
            }
            ctx.font = small;
            ctx.textBaseline = 'middle';
            for (const lv of this.levelsOf(d)) {
              if (!lv.on) continue;
              const price = this.fibPrice(d, lv.v);
              const y = this.series.priceToCoordinate(price);
              if (y === null) continue;
              const c = o.oneColor ? d.color : lv.c;
              ctx.strokeStyle = c;
              ctx.fillStyle = c;
              ctx.beginPath();
              ctx.moveTo(l, y);
              ctx.lineTo(r, y);
              ctx.stroke();
              if (s.labels !== false) {
                ctx.textAlign = align;
                ctx.fillText(lv.v + ' (' + price.toFixed(decimals) + ')', lx, y);
              }
            }
            if (s.trendline !== false) {
              // The trend line: A to B (and B to C on an extension).
              ctx.strokeStyle = s.trendColor || d.color;
              ctx.lineWidth = on ? 1.6 : 1;
              ctx.setLineDash(canvasDashes[s.trendDash || 'dashed'] || []);
              ctx.beginPath();
              ctx.moveTo(g[0].x, g[0].y);
              for (let k = 1; k < g.length; k++) ctx.lineTo(g[k].x, g[k].y);
              ctx.stroke();
            }
          }
          if (on && d.id !== '_preview') {
            ctx.setLineDash([]);
            for (const q of g) {
              // Filled in when it is locked, as nothing there can be dragged.
              ctx.fillStyle = d.locked ? d.color : paper;
              ctx.strokeStyle = d.color;
              ctx.lineWidth = 1.4;
              ctx.beginPath();
              ctx.arc(d.kind === 'horizontal' ? mediaSize.width / 2 : q.x, q.y, 4, 0, Math.PI * 2);
              ctx.fill();
              ctx.stroke();
            }
          }
        }
        ctx.setLineDash([]);
      });
    }
  }

  // ---- Bands (Bollinger fill, Ichimoku cloud) -------------------------

  // The first and last of n points, oldest first, to draw on a pane [width]
  // wide: the ones on it and one more on each side. xAt gives a point's x,
  // or null after the chart's last bar.
  function onScreen(n, xAt, width) {
    const firstPast = (edge) => {
      let lo = 0;
      let hi = n;
      while (lo < hi) {
        const mid = (lo + hi) >> 1;
        const x = xAt(mid);
        if (x === null || x > edge) hi = mid;
        else lo = mid + 1;
      }
      return lo;
    };
    return [Math.max(0, firstPast(0) - 1), Math.min(n - 1, firstPast(width))];
  }

  class BandPrimitive {
    constructor(upper, lower, colorUp, colorDown) {
      this.set(upper, lower);
      this.colorUp = colorUp;
      this.colorDown = colorDown || colorUp;
      this._views = [{ zOrder: () => 'bottom', renderer: () => this }];
    }
    // Both lines as [{time, value}]; kept where both have a value.
    set(upper, lower) {
      const low = new Map(lower.map((p) => [p.time, p.value]));
      this.points = upper
        .filter((p) => low.has(p.time))
        .map((p) => ({ time: p.time, upper: p.value, lower: low.get(p.time) }));
    }
    attached(p) {
      this.chart = p.chart;
      this.series = p.series;
    }
    paneViews() {
      return this._views;
    }
    draw(target) {
      const ts = this.chart.timeScale();
      const s = this.series;
      const all = this.points;
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        const [from, to] = onScreen(all.length, (i) => ts.timeToCoordinate(all[i].time), mediaSize.width);
        const pts = [];
        for (let i = from; i <= to; i++) {
          const p = all[i];
          const x = ts.timeToCoordinate(p.time);
          const yu = s.priceToCoordinate(p.upper);
          const yl = s.priceToCoordinate(p.lower);
          if (x === null || yu === null || yl === null) continue;
          pts.push({ x, yu, yl, up: p.upper >= p.lower });
        }
        for (let i = 1; i < pts.length; i++) {
          const a = pts[i - 1];
          const b = pts[i];
          ctx.fillStyle = b.up ? this.colorUp : this.colorDown;
          ctx.beginPath();
          ctx.moveTo(a.x, a.yu);
          ctx.lineTo(b.x, b.yu);
          ctx.lineTo(b.x, b.yl);
          ctx.lineTo(a.x, a.yl);
          ctx.closePath();
          ctx.fill();
        }
      });
    }
  }

  // The fill between an oscillator's upper and lower bands (RSI 70 to 30).
  class LevelFill {
    constructor(upper, lower, color) {
      this.upper = upper;
      this.lower = lower;
      this.color = color;
      this._views = [{ zOrder: () => 'bottom', renderer: () => this }];
    }
    attached(p) {
      this.series = p.series;
    }
    paneViews() {
      return this._views;
    }
    draw(target) {
      const a = this.series.priceToCoordinate(this.upper);
      const b = this.series.priceToCoordinate(this.lower);
      if (a === null || b === null) return;
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        ctx.fillStyle = this.color;
        ctx.fillRect(0, Math.min(a, b), mediaSize.width, Math.abs(b - a));
      });
    }
  }

  // ---- Plots (one line, histogram, area or dots of an indicator) --------

  const dashes = { solid: 0, dotted: 1, dashed: 2 }; // LWC.LineStyle

  // An rgba() colour with another alpha.
  function fade(color, alpha) {
    const m = /rgba?\((\d+),\s*(\d+),\s*(\d+)/.exec(color || '');
    return m ? `rgba(${m[1]},${m[2]},${m[3]},${alpha})` : color;
  }

  function plotData(s) {
    return s.points.map((p) =>
      // Areas have no colour of their own per point.
      p.color && s.type !== 'area'
        ? { time: libTime(p.t), value: p.v, color: p.color }
        : { time: libTime(p.t), value: p.v },
    );
  }

  // One plot, styled as the user set it in the indicator's Style tab:
  // {type, color, width, dash, priceLine, labels, points}.
  function addPlot(s, paneIndex, extra) {
    const common = Object.assign(
      {
        priceLineVisible: !!s.priceLine,
        priceLineColor: s.color,
        lastValueVisible: s.labels !== false && s.type !== 'circles',
      },
      extra || {},
    );
    const lineStyle = dashes[s.dash] ?? 0;
    let series;
    if (s.type === 'histogram' || s.type === 'columns') {
      series = chart.addSeries(LWC.HistogramSeries, Object.assign(common, { color: s.color }), paneIndex);
    } else if (s.type === 'area') {
      series = chart.addSeries(
        LWC.AreaSeries,
        Object.assign(
          {
            lineColor: s.color,
            topColor: fade(s.color, 0.28),
            bottomColor: fade(s.color, 0.02),
            lineWidth: s.width || 1,
            lineStyle,
          },
          common,
        ),
        paneIndex,
      );
    } else {
      const circles = s.type === 'circles';
      series = chart.addSeries(
        LWC.LineSeries,
        Object.assign(
          {
            color: s.color,
            lineWidth: s.width || 1,
            lineStyle,
            lineType: s.type === 'step' ? LWC.LineType.WithSteps : LWC.LineType.Simple,
            lineVisible: !circles,
            pointMarkersVisible: circles,
            pointMarkersRadius: circles ? s.width || 1.5 : undefined,
            crosshairMarkerVisible: !circles,
          },
          common,
        ),
        paneIndex,
      );
    }
    series.setData(plotData(s));
    return series;
  }

  // ---- Ichimoku Impulse (4-block matrix) -------------------------------

  // Height of the matrix's own pane, under the candles and volume.
  const impulsePane = 78;

  class ImpulsePrimitive {
    constructor(data) {
      this.set(data);
      this._views = [{ zOrder: () => 'top', renderer: () => this }];
    }
    // {up, flat, down, labels, rows: [{t, r: [5]}]}
    set(data) {
      this.data = data;
      this.times = data.rows.map((r) => libTime(r.t));
    }
    attached(p) {
      this.chart = p.chart;
    }
    paneViews() {
      return this._views;
    }
    draw(target) {
      const d = this.data;
      const ts = this.chart.timeScale();
      const spacing = ts.options().barSpacing;
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        const top = 2;
        const n = (d.labels || []).length || 5;
        const rowH = (mediaSize.height - 4) / n;
        const w = Math.max(1, spacing * 0.8);
        const gap = rowH > 6 ? 1.5 : 0.5;
        const xAt = (i) => ts.timeToCoordinate(this.times[i]);
        const [from, to] = onScreen(d.rows.length, xAt, mediaSize.width);
        for (let i = from; i <= to; i++) {
          const bar = d.rows[i];
          const x = xAt(i);
          if (x === null || x < -w || x > mediaSize.width + w) continue;
          for (let r = 0; r < n; r++) {
            const v = bar.r[r];
            if (v === null || v === undefined) continue;
            ctx.fillStyle = v > 0 ? d.up : v < 0 ? d.down : d.flat;
            ctx.fillRect(x - w / 2, top + r * rowH + gap / 2, w, rowH - gap);
          }
        }
        // Row names on the right, over the empty space after the last bar,
        // when the user has them on.
        if (!d.showLabels) return;
        const size = Math.min(11, Math.max(8, rowH * 0.7));
        ctx.font = `500 ${size}px Geist, "Segoe UI", sans-serif`;
        ctx.textAlign = 'right';
        ctx.textBaseline = 'middle';
        for (let r = 0; r < n; r++) {
          const label = (d.labels || [])[r];
          if (!label) continue;
          const y = top + r * rowH + rowH / 2;
          const tw = ctx.measureText(label).width;
          ctx.fillStyle = 'rgba(255,255,255,0.85)';
          ctx.fillRect(mediaSize.width - tw - 8, y - size / 2 - 1, tw + 6, size + 2);
          ctx.fillStyle = '#6b7280';
          ctx.fillText(label, mediaSize.width - 4, y);
        }
      });
    }
  }

  // ---- TPO (market profile) --------------------------------------------

  class TpoPrimitive {
    constructor() {
      this.profiles = [];
      this.style = {};
      this._views = [
        { zOrder: () => 'bottom', renderer: () => ({ draw: (t) => this.drawUnder(t) }) },
        { zOrder: () => 'top', renderer: () => ({ draw: (t) => this.drawOver(t) }) },
      ];
      this._axis = [];
    }
    attached(p) {
      this.chart = p.chart;
      this.series = p.series;
      this.requestUpdate = p.requestUpdate;
    }
    set(profiles, style) {
      this.profiles = profiles || [];
      this.style = style || {};
      const last = this.profiles[this.profiles.length - 1];
      const s = this.style;
      const axis = [];
      if (last && s.priceLabels !== false) {
        const add = (price, color, name) =>
          axis.push({
            coordinate: () => this.series.priceToCoordinate(price) ?? -100,
            text: () => name + ' ' + price.toFixed(s.decimals ?? 2),
            textColor: () => paper,
            backColor: () => color,
            visible: () => true,
            tickVisible: () => true,
          });
        if (s.showVa !== false) add(last.vah, s.vahColor, 'VAH');
        if (s.showPoc !== false) add(last.poc, s.pocLineColor, 'POC');
        if (s.showVa !== false) add(last.val, s.valColor, 'VAL');
      }
      this._axis = axis;
      if (this.requestUpdate) this.requestUpdate();
    }
    paneViews() {
      return this.profiles.length ? this._views : [];
    }
    priceAxisViews() {
      return this._axis;
    }
    autoscaleInfo() {
      return null;
    }

    // Left and right edges of a profile's period on the chart.
    span(p) {
      const ts = this.chart.timeScale();
      const half = ts.options().barSpacing / 2;
      const a = ts.timeToCoordinate(libTime(p.from));
      const b = ts.timeToCoordinate(libTime(p.to));
      if (a === null || b === null) return null;
      return { left: a - half, right: b + half };
    }

    drawUnder(target) {
      const s = this.style;
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        for (const p of this.profiles) {
          const sp = this.span(p);
          if (!sp) continue;
          const right = Math.min(sp.right, mediaSize.width);
          const y = (v) => this.series.priceToCoordinate(v);
          if (s.showVa !== false) {
            const top = y(p.vah + p.rowSize / 2);
            const bottom = y(p.val - p.rowSize / 2);
            if (top !== null && bottom !== null && s.vaFill) {
              ctx.fillStyle = s.vaFill;
              ctx.fillRect(sp.left, top, right - sp.left, bottom - top);
            }
          }
          const level = (price, color, show) => {
            if (!show) return;
            const at = y(price);
            if (at === null) return;
            ctx.strokeStyle = color;
            ctx.lineWidth = s.lineWidth || 1;
            ctx.beginPath();
            ctx.moveTo(sp.left, Math.round(at) + 0.5);
            ctx.lineTo(right, Math.round(at) + 0.5);
            ctx.stroke();
          };
          level(p.vah, s.vahColor, s.showVa !== false);
          level(p.poc, s.pocLineColor, s.showPoc !== false);
          level(p.val, s.valColor, s.showVa !== false);
        }
      });
    }

    drawOver(target) {
      const s = this.style;
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        for (const p of this.profiles) {
          const sp = this.span(p);
          if (!sp || sp.right < 0 || sp.left > mediaSize.width) continue;
          const y = (v) => this.series.priceToCoordinate(v);
          const widest = p.rows.reduce((m, r) => Math.max(m, r[1].length), 1);
          const y0 = y(0);
          const y1 = y(p.rowSize);
          const rowH = y0 !== null && y1 !== null ? Math.abs(y0 - y1) : 8;
          const room = (sp.right - sp.left) * (s.width ?? 0.85);
          const cellW = Math.min(Math.max(rowH, 10), room / widest);
          const fontSize = Math.min(cellW, rowH) * 0.72;
          ctx.globalAlpha = s.opacity ?? 0.9;
          for (let r = 0; r < p.rows.length; r++) {
            const [low, letters] = p.rows[r];
            const top = y(low + p.rowSize);
            if (top === null) continue;
            const color =
              r === p.pocIndex
                ? s.pocColor
                : r >= p.vaLow && r <= p.vaHigh
                  ? s.insideColor
                  : s.outsideColor;
            // Letters too small to read are drawn as bars instead.
            if (s.mode === 'histogram' || (s.mode === 'letters' && fontSize < 6)) {
              ctx.fillStyle = color;
              ctx.fillRect(sp.left, top, letters.length * cellW, Math.max(1, rowH - 1));
              continue;
            }
            // Blocks too small for their letter: the row in one go, since an
            // hourly profile has a thousand of them.
            if (s.mode !== 'letters' && fontSize < 6) {
              const width = letters.length * cellW;
              ctx.fillStyle = color;
              ctx.fillRect(sp.left, top, width, rowH);
              ctx.strokeStyle = paper;
              ctx.lineWidth = cellW < 4 ? 0.3 : 0.6;
              ctx.beginPath();
              ctx.rect(sp.left, top, width, rowH);
              for (let j = 1; j < letters.length; j++) {
                ctx.moveTo(sp.left + j * cellW, top);
                ctx.lineTo(sp.left + j * cellW, top + rowH);
              }
              ctx.stroke();
              continue;
            }
            for (let j = 0; j < letters.length; j++) {
              const x = sp.left + j * cellW;
              if (s.mode === 'letters') {
                ctx.fillStyle = color;
                ctx.font = `600 ${fontSize}px Geist, "Segoe UI", sans-serif`;
                ctx.textAlign = 'center';
                ctx.textBaseline = 'middle';
                ctx.fillText(letters[j], x + cellW / 2, top + rowH / 2);
                continue;
              }
              ctx.fillStyle = color;
              ctx.fillRect(x, top, cellW, rowH);
              ctx.strokeStyle = paper;
              ctx.lineWidth = cellW < 4 ? 0.3 : 0.6;
              ctx.strokeRect(x, top, cellW, rowH);
              if (fontSize >= 6 && s.blockLetters !== false) {
                ctx.fillStyle = paper;
                ctx.font = `600 ${fontSize}px Geist, "Segoe UI", sans-serif`;
                ctx.textAlign = 'center';
                ctx.textBaseline = 'middle';
                ctx.fillText(letters[j], x + cellW / 2, top + rowH / 2);
              }
            }
          }
          ctx.globalAlpha = 1;
        }
      });
    }
  }

  // ---- Footprint (volume by price in each candle) ------------------------

  // 1250000 as "1.25M", in at most four digits.
  function shortVolume(v) {
    const a = Math.abs(v);
    for (const [size, unit] of [[1e9, 'B'], [1e6, 'M'], [1e3, 'K']]) {
      if (a >= size) return digits(v / size) + unit;
    }
    return digits(v);
  }
  function digits(v) {
    const a = Math.abs(v);
    if (a === 0) return '0';
    if (a >= 100) return v.toFixed(0);
    if (a >= 10) return v.toFixed(1);
    return a >= 0.01 ? v.toFixed(2) : a >= 0.0001 ? v.toFixed(4) : '~0';
  }

  // Each candle's selling (left) and buying (right) at every price, from
  // the app: {rowSize, buyColor, sellColor, poc, bars: [{t, first, s, b,
  // poc, si, bi, delta, vol}]}. Row i starts at (first + i) * rowSize.
  class FootprintPrimitive {
    constructor() {
      this.data = null;
      this.byTime = new Map();
      this._views = [{ zOrder: () => 'top', renderer: () => ({ draw: (t) => this.draw(t) }) }];
    }
    attached(p) {
      this.chart = p.chart;
      this.series = p.series;
      this.requestUpdate = p.requestUpdate;
    }
    set(data) {
      this.data = data;
      this.byTime = new Map(((data && data.bars) || []).map((b) => [b.t, b]));
      if (this.requestUpdate) this.requestUpdate();
    }
    paneViews() {
      return this.data ? this._views : [];
    }
    autoscaleInfo() {
      return null;
    }

    // The latest candles, each wide enough to read.
    zoomIn() {
      const width = this.chart.timeScale().width() || 600;
      const last = barTimes.length - 1;
      const shown = Math.max(3, width / 96);
      this.chart.timeScale().setVisibleLogicalRange({ from: last + 1.6 - shown, to: last + 0.6 });
    }

    draw(target) {
      const range = this.chart.timeScale().getVisibleLogicalRange();
      if (!range) return;
      const spacing = this.chart.timeScale().options().barSpacing;
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        if (spacing < 28) {
          this.hint(ctx, mediaSize);
          return;
        }
        const to = Math.min(barTimes.length - 1, Math.ceil(range.to));
        for (let i = Math.max(0, Math.floor(range.from)); i <= to; i++) {
          const b = this.byTime.get(barTimes[i]);
          if (b) this.bar(ctx, b, barData[i], this.chart.timeScale().logicalToCoordinate(i), spacing);
        }
      });
    }

    hint(ctx, size) {
      const text = 'Zoom in to see the footprint';
      ctx.font = '12px Geist, "Segoe UI", sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      const w = ctx.measureText(text).width + 20;
      const x = size.width / 2;
      const y = size.height * 0.7;
      ctx.fillStyle = 'rgba(17,24,39,0.78)';
      ctx.beginPath();
      ctx.roundRect(x - w / 2, y - 12, w, 24, 12);
      ctx.fill();
      ctx.fillStyle = paper;
      ctx.fillText(text, x, y);
    }

    bar(ctx, b, candle, x, spacing) {
      const d = this.data;
      const y = (p) => this.series.priceToCoordinate(p);
      const rows = b.s.length;
      const top = y((b.first + rows) * d.rowSize);
      const bottom = y(b.first * d.rowSize);
      if (x === null || top === null || bottom === null) return;
      const rowH = (bottom - top) / rows;
      const width = spacing * 0.94;
      const left = x - width / 2;
      // The candle moves to a strip on the left, so the numbers are clear.
      const strip = Math.min(10, Math.max(6, width * 0.14));
      const cells = left + strip + 2;
      const half = (left + width - cells) / 2;
      const high = y(candle.h);
      const low = y(candle.l);
      ctx.fillStyle = paper;
      const from = Math.min(top, high) - 1;
      ctx.fillRect(left, from, width, Math.max(bottom, low) + 1 - from);

      // Drawn as the chart's own candles are: black wicks, and a body that is
      // white when it closed up and black when it closed down.
      const body = Math.round(strip * 0.8) | 1; // odd, so the wick is sharp
      const bodyLeft = Math.round(left + (strip - body) / 2);
      const mid = bodyLeft + body / 2;
      const open = y(candle.o);
      const close = y(candle.c);
      const bodyTop = Math.min(open, close);
      const bodyHeight = Math.max(1, Math.abs(open - close));
      ctx.fillStyle = ink;
      ctx.fillRect(mid - 0.5, high, 1, low - high);
      ctx.fillRect(bodyLeft, bodyTop, body, bodyHeight);
      if (candle.c >= candle.o && bodyHeight > 2) {
        ctx.fillStyle = paper;
        ctx.fillRect(bodyLeft + 1, bodyTop + 1, body - 2, bodyHeight - 2);
      }

      let most = 0;
      for (let i = 0; i < rows; i++) most = Math.max(most, b.s[i], b.b[i]);
      const gap = rowH >= 4 ? 0.5 : 0;
      const side = (values, x0, tint) => {
        ctx.fillStyle = tint;
        for (let i = 0; i < rows; i++) {
          if (!values[i]) continue;
          ctx.globalAlpha = 0.08 + 0.5 * (values[i] / most);
          ctx.fillRect(x0 + gap, bottom - (i + 1) * rowH + gap, half - 2 * gap, rowH - 2 * gap);
        }
        ctx.globalAlpha = 1;
      };
      side(b.s, cells, d.sellColor);
      side(b.b, cells + half, d.buyColor);

      // Numbers, where they can be read.
      const size = Math.min(11, rowH * 0.85);
      ctx.textBaseline = 'middle';
      ctx.textAlign = 'center';
      if (size >= 7 && half >= 20) {
        const write = (values, x0, marked) => {
          for (let i = 0; i < rows; i++) {
            if (!values[i]) continue;
            ctx.font = `${marked.includes(i) ? '700' : '400'} ${size}px Geist, "Segoe UI", sans-serif`;
            ctx.fillStyle = marked.includes(i) ? ink : 'rgba(17,24,39,0.72)';
            ctx.fillText(shortVolume(values[i]), x0 + half / 2, bottom - (i + 0.5) * rowH, half - 2);
          }
        };
        write(b.s, cells, b.si);
        write(b.b, cells + half, b.bi);
      }
      // Imbalances have a line on their side too, for when the numbers are
      // too small.
      const edge = (marked, at, tint) => {
        ctx.fillStyle = tint;
        for (const i of marked) ctx.fillRect(at, bottom - (i + 1) * rowH + gap, 2, rowH - 2 * gap);
      };
      edge(b.si, cells, d.sellColor);
      edge(b.bi, cells + 2 * half - 2, d.buyColor);
      if (d.poc) {
        ctx.strokeStyle = ink;
        ctx.lineWidth = 1;
        ctx.strokeRect(cells + 0.5, bottom - (b.poc + 1) * rowH + 0.5, 2 * half - 1, Math.max(1, rowH - 1));
      }

      // Under it: buying less selling, and the volume.
      if (width < 44) return;
      const under = Math.max(bottom, low) + 10;
      const label = (text, at, tint, weight) => {
        ctx.font = `${weight} 11px Geist, "Segoe UI", sans-serif`;
        ctx.lineWidth = 3;
        ctx.strokeStyle = paper;
        ctx.strokeText(text, x, at, width);
        ctx.fillStyle = tint;
        ctx.fillText(text, x, at, width);
      };
      label('Δ ' + (b.delta > 0 ? '+' : '') + shortVolume(b.delta), under, b.delta < 0 ? d.sellColor : d.buyColor, '600');
      label(shortVolume(b.vol), under + 13, '#6b7280', '400');
    }
  }

  // A crosshair time in the format the bars are sent in.
  function timeKey(t) {
    if (t === undefined || t === null) return null;
    if (typeof t === 'string') return t;
    if (typeof t === 'object') {
      const pad = (n) => String(n).padStart(2, '0');
      return `${t.year}-${pad(t.month)}-${pad(t.day)}`;
    }
    return timeText(t);
  }

  // ---- Oscillators (MACD, RSI, ...) -------------------------------------

  // Height of each oscillator's own pane.
  const oscillatorPane = 110;

  // The oscillator's name at the top left of its pane, then its values at
  // the bar under the crosshair (the latest bar otherwise), as on
  // TradingView.
  class PaneTitle {
    constructor(pane, precision) {
      this.precision = precision;
      this._views = [{ zOrder: () => 'top', renderer: () => this }];
      this.set(pane);
    }
    set(pane) {
      this.text = pane.title || '';
      // Each series' values by time, with its colour; dots are left out.
      this.series = pane.series
        .filter((s) => s.type !== 'circles' && s.points.length)
        .map((s) => ({
          color: s.color,
          byTime: new Map(s.points.map((p) => [p.t, p])),
          last: s.points[s.points.length - 1],
        }));
    }
    paneViews() {
      return this._views;
    }
    draw(target) {
      target.useMediaCoordinateSpace(({ context: ctx }) => {
        ctx.font = '11px Geist, "Segoe UI", sans-serif';
        ctx.textAlign = 'left';
        ctx.textBaseline = 'top';
        ctx.fillStyle = 'rgba(55,65,81,0.85)';
        ctx.fillText(this.text, 6, 4);
        let x = 6 + ctx.measureText(this.text).width + 8;
        for (const s of this.series) {
          const p = hoverTime ? s.byTime.get(hoverTime) : s.last;
          if (!p) continue;
          const v = p.v.toFixed(this.precision);
          ctx.fillStyle = p.color || s.color || '#374151';
          ctx.fillText(v, x, 4);
          x += ctx.measureText(v).width + 8;
        }
      });
    }
  }

  function addOscillator(pane, index, decimals) {
    const levels = pane.levels || [];
    const autoscale = (original) => {
      const r = original();
      if (!r || !r.priceRange) return r;
      let lo = r.priceRange.minValue;
      let hi = r.priceRange.maxValue;
      for (const v of levels) {
        lo = Math.min(lo, v);
        hi = Math.max(hi, v);
      }
      if (pane.min !== undefined) lo = pane.min;
      if (pane.max !== undefined) hi = pane.max;
      return Object.assign({}, r, { priceRange: { minValue: lo, maxValue: hi } });
    };
    const precision = decimals ?? 2;
    const priceFormat = { type: 'price', precision, minMove: Math.pow(10, -precision) };
    let first = null;
    for (const s of pane.series) {
      const series = addPlot(s, index, { priceFormat, autoscaleInfoProvider: autoscale });
      oscillators.push(series);
      if (!first) first = series;
    }
    if (!first) return;
    for (const l of pane.lines || []) {
      first.createPriceLine({
        price: l.v,
        color: l.color,
        lineWidth: Math.max(1, Math.round(l.width || 1)),
        lineStyle: dashes[l.dash] ?? 2,
        axisLabelVisible: pane.labels !== false,
      });
    }
    if (pane.fill) first.attachPrimitive(new LevelFill(pane.fill.upper, pane.fill.lower, pane.fill.color));
    const title = new PaneTitle(pane, precision);
    first.attachPrimitive(title);
    paneTitles.push(title);
  }

  // ---- Render ----------------------------------------------------------

  function clearIndicators() {
    for (const l of lines) chart.removeSeries(l);
    lines = [];
    for (const b of bands) candles.detachPrimitive(b);
    bands = [];
    if (impulse) {
      chart.removeSeries(impulse);
      impulse = null;
    }
    for (const o of oscillators) chart.removeSeries(o);
    oscillators = [];
    paneTitles = [];
    while (chart.panes().length > 1) chart.removePane(1);
    if (volume) {
      if (volume.bars) chart.removeSeries(volume.bars);
      if (volume.ma) chart.removeSeries(volume.ma);
      volume = null;
    }
  }

  // The range the app opened the chart on.
  function showOpeningRange() {
    if (openFrom && barTimes.length) {
      chart.timeScale().setVisibleRange({
        from: libTime(openFrom),
        to: libTime(barTimes[barTimes.length - 1]),
      });
    } else {
      chart.timeScale().fitContent();
    }
  }

  // ---- Navigation buttons ------------------------------------------------

  // How close to the bottom of the price pane the mouse has to be for the
  // buttons to show, in pixels (at most the lower half of a short pane).
  const navZone = 110;
  const navSize = 32;
  const navMargin = 12; // under the buttons
  const navStepMs = 160;
  const navIcons = {
    left: '<path d="M14.5 6l-6 6 6 6"/>',
    out: '<circle cx="12" cy="12" r="8"/><path d="M8.5 12h7"/>',
    reset:
      '<g transform="translate(2.4 2.4) scale(0.8)"><path d="M21 12a9 9 0 1 1-9-9c2.5 0 4.9 1 6.7 2.7L21 8"/>' +
      '<path d="M21 3v5h-5"/></g>',
    in: '<circle cx="12" cy="12" r="8"/><path d="M8.5 12h7M12 8.5v7"/>',
    right: '<path d="M9.5 6l6 6-6 6"/>',
  };
  const navTitles = {
    left: 'Scroll left',
    out: 'Zoom out',
    reset: 'Reset the chart',
    in: 'Zoom in',
    right: 'Scroll right',
  };

  // Scroll, zoom and reset buttons over the bottom of the price pane, shown
  // only while the mouse is near them, as on TradingView. Holding a scroll
  // or zoom button repeats it.
  class NavButtons {
    constructor(el) {
      this.el = el;
      this.frame = null; // the animation under way
      this.held = null; // the action of the button held down
      for (const name of ['left', 'out', 'reset', 'in', 'right']) {
        const b = document.createElement('button');
        b.type = 'button';
        b.title = navTitles[name];
        b.setAttribute('aria-label', navTitles[name]);
        b.innerHTML =
          '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" ' +
          'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' + navIcons[name] + '</svg>';
        b.addEventListener('pointerdown', (e) => {
          if (e.button !== 0) return;
          b.setPointerCapture(e.pointerId);
          this.held = name;
          this.run(name);
        });
        for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) {
          b.addEventListener(type, () => (this.held = null));
        }
        // From the keyboard (a mouse click has already run on press).
        b.addEventListener('click', (e) => {
          if (e.detail === 0) this.run(name);
        });
        b.addEventListener('contextmenu', (e) => e.preventDefault());
        el.appendChild(b);
      }
      // The wheel keeps zooming the chart with the mouse over a button.
      el.addEventListener(
        'wheel',
        (e) => {
          e.preventDefault();
          const under = document.elementsFromPoint(e.clientX, e.clientY).find((n) => !el.contains(n));
          if (under) under.dispatchEvent(new WheelEvent('wheel', e));
        },
        { passive: false },
      );
      document.addEventListener('pointermove', (e) => this.track(e));
      document.documentElement.addEventListener('pointerleave', () => this.hide());
    }
    // Shows or hides the buttons for the mouse at event e.
    track(e) {
      if (this.held) return;
      const box = document.getElementById('chart').getBoundingClientRect();
      const width = chart.timeScale().width();
      const height = chart.panes()[0].getHeight();
      const x = e.clientX - box.left;
      const y = e.clientY - box.top;
      const near =
        e.pointerType !== 'touch' &&
        // Out of the way while panning, dragging or drawing.
        e.buttons === 0 &&
        draw.tool === 'cursor' &&
        !draw.menu &&
        !draw.dialog &&
        x >= 0 &&
        x <= width &&
        y <= height &&
        y >= height - Math.min(navZone, height / 2);
      if (!near) {
        this.hide();
        return;
      }
      this.el.style.left = box.left + width / 2 + 'px';
      this.el.style.top = box.top + height - navMargin - navSize + 'px';
      this.el.classList.add('show');
    }
    hide() {
      if (!this.held) this.el.classList.remove('show');
    }
    // The mouse left the chart, whatever was held down.
    leave() {
      this.held = null;
      this.hide();
    }
    stop() {
      if (this.frame) cancelAnimationFrame(this.frame);
      this.frame = null;
    }
    run(name) {
      this.stop();
      if (name === 'reset') {
        candles.priceScale().applyOptions({ autoScale: true });
        showOpeningRange();
        return;
      }
      const from = chart.timeScale().getVisibleLogicalRange();
      if (!from) return;
      const to = this.target(name, from);
      const start = performance.now();
      const tick = (now) => {
        const k = Math.min(1, Math.max(0, (now - start) / navStepMs));
        chart.timeScale().setVisibleLogicalRange({
          from: from.from + (to.from - from.from) * k,
          to: from.to + (to.to - from.to) * k,
        });
        this.frame = k < 1 ? requestAnimationFrame(tick) : null;
        if (k === 1 && this.held === name) this.run(name);
      };
      this.frame = requestAnimationFrame(tick);
    }
    // The bars to show after one press.
    target(name, r) {
      const size = r.to - r.from;
      if (name === 'left' || name === 'right') {
        const by = size * 0.15 * (name === 'left' ? -1 : 1);
        return { from: r.from + by, to: r.to + by };
      }
      // Zooming keeps the right edge, so the latest bar stays in view.
      const most = Math.max(size, barTimes.length + 10);
      const next = name === 'in' ? Math.max(Math.min(size, 5), size * 0.8) : Math.min(most, size * 1.25);
      return { from: r.to - next, to: r.to };
    }
  }

  function volumeData(bars, color) {
    return bars.map((b) => ({
      time: libTime(b.t),
      value: b.v,
      color: color || (b.c >= b.o ? 'rgba(107,114,128,0.45)' : 'rgba(17,24,39,0.75)'),
    }));
  }

  function bandData(points) {
    return points.map((p) => ({ time: libTime(p.t), value: p.v }));
  }

  // The panes with something to draw.
  function filledPanes(payload) {
    return (payload.panes || []).filter((p) => p.series && p.series.some((s) => s.points.length));
  }

  function shapeOf(payload) {
    const plot = (s) => s && Object.assign({}, s, { points: s.points.length > 0 });
    return JSON.stringify([
      payload.key,
      payload.step,
      payload.decimals,
      (payload.lines || []).map(plot),
      (payload.bands || []).map((b) => [b.color, b.colorDown]),
      payload.volume && Object.assign({}, payload.volume, { ma: plot(payload.volume.ma) }),
      payload.impulse && Object.assign({}, payload.impulse, { rows: 0 }),
      filledPanes(payload).map((p) => Object.assign({}, p, { series: p.series.map(plot) })),
    ]);
  }

  // New values for what is already on the chart, so live prices keep the
  // panes' heights and never flicker.
  function refresh(payload) {
    (payload.lines || []).forEach((l, i) => lines[i].setData(plotData(l)));
    (payload.bands || []).forEach((b, i) => {
      bands[i].set(bandData(b.upper), bandData(b.lower));
    });
    if (volume) {
      if (volume.bars) volume.bars.setData(volumeData(payload.bars, payload.volume.color));
      if (volume.ma) volume.ma.setData(plotData(payload.volume.ma));
    }
    if (impulse) {
      impulse.setData(payload.impulse.rows.map((r) => ({ time: libTime(r.t), value: 0 })));
      impulseBlocks.set(payload.impulse);
    }
    let n = 0;
    filledPanes(payload).forEach((p, i) => {
      for (const s of p.series) oscillators[n++].setData(plotData(s));
      paneTitles[i].set(p);
    });
  }

  // The last candle as it is now, between two renders.
  // It can come with newer ones (1-second candles), which are added.
  function tick(news) {
    if (!chart || !barTimes.length) return;
    for (const b of news) {
      const last = barTimes.length - 1;
      if (b.t < barTimes[last]) continue;
      const at = b.t === barTimes[last] ? last : last + 1;
      barTimes[at] = b.t;
      barData[at] = priceBar(b);
      candles.update(candleData(barData[at]));
      if (asLine) closes.update({ time: libTime(b.t), value: b.c });
      if (volume && volume.bars) volume.bars.update(volumeData([b], volume.color)[0]);
    }
  }

  // The bar the chart draws, and drawings snap to: all close on a line.
  function priceBar(b) {
    return asLine ? { t: b.t, o: b.c, h: b.c, l: b.c, c: b.c, v: b.v } : b;
  }
  function candleData(b) {
    return { time: libTime(b.t), open: b.o, high: b.h, low: b.l, close: b.c };
  }

  function render(payload) {
    if (!chart) create();
    const decimals = payload.decimals ?? 2;
    barTimes = payload.bars.map((b) => b.t);
    shotInfo = {
      title: payload.title || '',
      legend: Array.isArray(payload.legend) ? payload.legend : [],
      decimals: payload.decimals ?? 2,
    };
    step = payload.step || (payload.weekly ? 'week' : 'day');
    tradesDaily = !!payload.tradesDaily;
    seconds = payload.seconds || 0;
    utcOffset = payload.utcOffset || 0;
    intraday = !!payload.intraday;
    asLine = !!payload.line;
    barData = payload.bars.map(priceBar);
    chart.timeScale().applyOptions({ timeVisible: seconds > 0, secondsVisible: seconds > 0 && seconds < 60 });
    const priceFormat = { type: 'price', precision: decimals, minMove: Math.pow(10, -decimals) };
    // On the Time chart the candles stay, unseen: they carry the price
    // scale, the TPO and the drawings.
    const line = asLine ? 'rgba(0,0,0,0)' : ink;
    candles.applyOptions({
      priceFormat,
      upColor: asLine ? line : paper,
      downColor: line,
      borderUpColor: line,
      borderDownColor: line,
      wickUpColor: line,
      wickDownColor: line,
      lastValueVisible: !asLine,
    });
    candles.setData(barData.map(candleData));
    closes.applyOptions({ priceFormat, visible: asLine });
    closes.setData(asLine ? barData.map((b) => ({ time: libTime(b.t), value: b.c })) : []);

    const shape = shapeOf(payload);
    if (shape === lastShape) refresh(payload);
    else build(payload, decimals);
    lastShape = shape;

    // Candlestick patterns, as markers on the candles.
    const marks = (payload.markers || []).map((m) => ({
      time: libTime(m.t),
      position: m.position,
      shape: m.shape,
      color: m.color,
      text: m.text || '',
    }));
    if (!markers) markers = LWC.createSeriesMarkers(candles, marks);
    else markers.setMarkers(marks);

    tpo.set(payload.profiles || [], Object.assign({ decimals }, payload.tpo || {}));
    footprint.set(payload.footprint || null);

    // Keep the user's zoom unless the range or symbol changed.
    const key = payload.key || '';
    openFrom = payload.from || null;
    if (key !== lastKey) {
      lastKey = key;
      nav.stop();
      showOpeningRange();
    }
    // A footprint needs room for its numbers, so the chart opens on the
    // latest candles when one is turned on or its timeframe changes.
    const fp = payload.footprint ? payload.footprint.key : null;
    if (fp && fp !== lastFootprint) footprint.zoomIn();
    lastFootprint = fp;
    post({ type: 'rendered', bars: payload.bars.length });
  }

  // Draws the payload's indicators from nothing.
  function build(payload, decimals) {
    clearIndicators();
    for (const l of payload.lines || []) {
      const d = l.decimals ?? decimals;
      lines.push(
        addPlot(l, 0, {
          priceFormat: { type: 'price', precision: d, minMove: Math.pow(10, -d) },
          crosshairMarkerVisible: false,
        }),
      );
    }
    for (const b of payload.bands || []) {
      const band = new BandPrimitive(
        bandData(b.upper),
        bandData(b.lower),
        b.color,
        b.colorDown,
      );
      candles.attachPrimitive(band);
      bands.push(band);
    }
    if (payload.volume) {
      const v = payload.volume;
      let bars = null;
      if (v.bars !== false) {
        bars = chart.addSeries(LWC.HistogramSeries, {
          priceScaleId: 'volume',
          priceFormat: { type: 'volume' },
          priceLineVisible: false,
          lastValueVisible: false,
        });
        bars.setData(volumeData(payload.bars, v.color));
      }
      const ma = v.ma
        ? addPlot(v.ma, 0, {
            priceScaleId: 'volume',
            priceFormat: { type: 'volume' },
            lastValueVisible: false,
            crosshairMarkerVisible: false,
          })
        : null;
      if (bars || ma) chart.priceScale('volume').applyOptions({ scaleMargins: { top: 0.8, bottom: 0 } });
      volume = { bars, ma, color: v.color };
    }
    candles.priceScale().applyOptions({
      scaleMargins: { top: 0.08, bottom: payload.volume ? 0.24 : 0.08 },
    });
    if (payload.impulse) {
      // Its own pane below, like a TradingView indicator that isn't an
      // overlay. The series is only an anchor for the blocks: no line, no
      // price labels.
      impulse = chart.addSeries(
        LWC.LineSeries,
        {
          color: 'rgba(0,0,0,0)',
          lineVisible: false,
          priceLineVisible: false,
          lastValueVisible: false,
          crosshairMarkerVisible: false,
          priceFormat: { type: 'custom', formatter: () => '', minMove: 1 },
        },
        1,
      );
      impulse.setData(payload.impulse.rows.map((r) => ({ time: libTime(r.t), value: 0 })));
      impulseBlocks = new ImpulsePrimitive(payload.impulse);
      impulse.attachPrimitive(impulseBlocks);
      chart.panes()[1].setHeight(impulsePane);
    }
    let paneIndex = payload.impulse ? 2 : 1;
    for (const p of filledPanes(payload)) {
      addOscillator(p, paneIndex, p.decimals);
      paneIndex++;
    }
    // Heights once every pane exists: setting one while adding the next
    // gets redistributed.
    // Sizes by stretch factor (pixels here), so each pane keeps its own
    // height and the candles get the rest.
    const panes = chart.panes();
    if (panes.length > 1) {
      let used = 0;
      for (let i = 1; i < panes.length; i++) {
        const h = payload.impulse && i === 1 ? impulsePane : oscillatorPane;
        panes[i].setStretchFactor(h);
        used += h;
      }
      const total = document.getElementById('chart').clientHeight || 600;
      panes[0].setStretchFactor(Math.max(total * 0.4, total - used));
    }
  }

  // Drawings for this stock, from the app (saved on the device). Changes go
  // back as {type: 'drawings', items}.
  function setDrawings(items) {
    if (!chart) create();
    draw.set(items);
  }

  // The drawing tools' magnet mode ('off', 'weak' or 'strong'), saved by
  // the app; the page's button reports changes as {type: 'magnet', mode}.
  function setMagnet(mode) {
    if (!chart) create();
    draw.setMagnet(mode);
  }

  // A PNG of the chart as it is on screen (every pane, the TPO and the
  // drawings), under a header with the stock, timeframe, the bar's prices
  // and the overlays, as TradingView's snapshot. The app copies or saves
  // it: {type: 'snapshot', action, png: base64}.
  function snapshot(action) {
    if (!chart) return;
    // No selection handles in the picture.
    const selected = draw ? draw.selected : null;
    if (draw) draw.selected = null;
    // The top layer holds the drawings, the TPO and the pane titles; the
    // crosshair stays out.
    const shot = chart.takeScreenshot(true, false);
    if (draw) draw.selected = selected;
    const host = document.getElementById('chart');
    const scale = shot.width / Math.max(1, host.clientWidth);
    const head = Math.round(46 * scale);
    const foot = Math.round(18 * scale);
    const out = document.createElement('canvas');
    out.width = shot.width;
    out.height = shot.height + head + foot;
    const ctx = out.getContext('2d');
    ctx.fillStyle = paper;
    ctx.fillRect(0, 0, out.width, out.height);
    ctx.scale(scale, scale);
    const font = (size, weight) => (weight || '') + ' ' + size + 'px Geist, "Segoe UI", system-ui, sans-serif';
    let x = 10;
    const word = (text, color, size, weight, y) => {
      ctx.font = font(size, weight);
      ctx.fillStyle = color;
      ctx.fillText(text, x, y);
      x += ctx.measureText(text).width + 10;
    };
    ctx.textBaseline = 'alphabetic';
    word(shotInfo.title || 'Chart', '#111827', 14, '600', 19);
    const bar = barData[barData.length - 1];
    if (bar) {
      const d = shotInfo.decimals;
      word(bar.t.replace('T', ' '), '#6b7280', 12, '', 19);
      for (const [k, v] of [['O', bar.o], ['H', bar.h], ['L', bar.l], ['C', bar.c]]) {
        word(k + ' ' + v.toFixed(d), '#374151', 12, '', 19);
      }
    }
    x = 10;
    for (const item of shotInfo.legend) word(item.text, item.color || '#374151', 11, '', 37);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.drawImage(shot, 0, head);
    ctx.scale(scale, scale);
    ctx.font = font(10, '');
    ctx.fillStyle = '#9ca3af';
    ctx.textAlign = 'right';
    ctx.fillText('Halia · Charts by TradingView', out.width / scale - 8, out.height / scale - 5);
    const png = out.toDataURL('image/png').split(',')[1];
    post({ type: 'snapshot', action, png });
  }

  // The mouse left the chart: the app says so, as its WebView doesn't.
  function pointerLeft() {
    if (nav) nav.leave();
  }

  window.haliaChart = { render, tick, setDrawings, setMagnet, snapshot, pointerLeft };
  post({ type: 'ready' });
})();
