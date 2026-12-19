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
  let volume = null;
  let impulse = null;
  let oscillators = [];
  let markers = null;
  // The bar under the crosshair ('YYYY-MM-DD'), or null off the chart.
  let hoverTime = null;
  let lines = [];
  let bands = [];
  let tpo = null;
  let lastKey = null;
  let draw = null;
  let barTimes = [];
  let step = 'day';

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
    tpo = new TpoPrimitive();
    candles.attachPrimitive(tpo);
    draw = new Drawings();
    candles.attachPrimitive(draw);
    draw.toolbar(document.getElementById('tools'));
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
        if (!down || draw.tool !== 'cursor') return;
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
    host.addEventListener('pointerup', endDrag, true);
    host.addEventListener('pointerup', (e) => {
      if (!down || Math.hypot(e.clientX - down.x, e.clientY - down.y) > 4) return;
      down = null;
      const box = host.getBoundingClientRect();
      const point = { x: e.clientX - box.left, y: e.clientY - box.top };
      if (point.x > chart.timeScale().width() || point.y > box.height - chart.timeScale().height()) return;
      draw.click({ point });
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
      } else if (e.key === 'Delete' || e.key === 'Backspace') {
        draw.removeSelected();
      }
    });
  }

  // ---- Time <-> x for drawings -------------------------------------------

  // Dates are 'YYYY-MM-DD'. A drawing point maps to the bar on or before its
  // date (so a daily drawing sits on the right weekly bar), and past the last
  // bar to business days (or weeks) ahead.
  function addDays(t, n) {
    const d = new Date(t + 'T00:00:00Z');
    d.setUTCDate(d.getUTCDate() + n);
    return d.toISOString().slice(0, 10);
  }
  // The next bar's date after [d]: a weekday, a week, a month or a quarter
  // later, by the chart's bar size.
  function nextBar(d) {
    if (step === 'month' || step === 'quarter') {
      const x = new Date(d + 'T00:00:00Z');
      const months = step === 'month' ? 1 : 3;
      return new Date(Date.UTC(x.getUTCFullYear(), x.getUTCMonth() + months, 1)).toISOString().slice(0, 10);
    }
    if (step === 'week') return addDays(d, 7);
    let n = addDays(d, 1);
    for (;;) {
      const wd = new Date(n + 'T00:00:00Z').getUTCDay();
      if (wd !== 0 && wd !== 6) return n;
      n = addDays(n, 1);
    }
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
    const last = barTimes.length - 1;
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
    if (i <= 0) return barTimes[0];
    if (i <= last) return barTimes[i];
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
  const icons = {
    cursor: '<path d="M5 3l14 7-6 2-2 6z"/>',
    trend: '<path d="M4 19L20 5"/><circle cx="4" cy="19" r="1.8"/><circle cx="20" cy="5" r="1.8"/>',
    horizontal: '<path d="M3 12h18"/><circle cx="12" cy="12" r="1.8"/>',
    rectangle: '<rect x="4" y="6" width="16" height="12" rx="1"/>',
    fib: '<path d="M3 5h18M3 9.5h18M3 13h18M3 19h18"/>',
    remove: '<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>',
  };
  const titles = {
    cursor: 'Select and move (Esc)',
    trend: 'Trend line',
    horizontal: 'Horizontal line',
    rectangle: 'Rectangle',
    fib: 'Fibonacci retracement',
    remove: 'Delete the selected drawing (Del), or all if none is selected',
  };

  class Drawings {
    constructor() {
      this.items = []; // {id, kind, points: [{t, p}], color}
      this.tool = 'cursor';
      this.pending = null; // first point of a two-click drawing
      this.hover = null; // where the mouse is, for the preview
      this.selected = null;
      this.buttons = {};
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
      for (const name of ['cursor', 'trend', 'horizontal', 'rectangle', 'fib', 'remove']) {
        const b = document.createElement('button');
        b.type = 'button';
        b.title = titles[name];
        b.setAttribute('aria-label', titles[name]);
        b.innerHTML =
          '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" ' +
          'stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">' + icons[name] + '</svg>';
        b.addEventListener('click', () => (name === 'remove' ? this.removeSelected(true) : this.use(name)));
        if (name === 'remove') el.appendChild(document.createElement('hr'));
        el.appendChild(b);
        this.buttons[name] = b;
      }
      this.use('cursor');
    }
    use(tool) {
      this.tool = tool;
      this.pending = null;
      for (const [name, b] of Object.entries(this.buttons)) b.classList.toggle('on', name === tool);
      document.body.style.cursor = tool === 'cursor' ? '' : 'crosshair';
      this.update();
    }
    escape() {
      if (this.pending || this.tool !== 'cursor' || this.selected) {
        this.selected = null;
        this.use('cursor');
        return true;
      }
      return false;
    }
    set(items) {
      this.items = Array.isArray(items) ? items : [];
      this.selected = null;
      this.update();
    }
    changed() {
      post({ type: 'drawings', items: this.items });
      this.update();
    }
    removeSelected(allIfNone) {
      if (this.selected) {
        this.items = this.items.filter((d) => d.id !== this.selected);
        this.selected = null;
        this.changed();
      } else if (allIfNone && this.items.length) {
        // Nothing selected: a second press within 3 s deletes them all.
        const b = this.buttons.remove;
        if (this.armed) {
          clearTimeout(this.armed);
          this.armed = null;
          b.classList.remove('armed');
          b.title = titles.remove;
          this.items = [];
          this.changed();
        } else {
          b.classList.add('armed');
          b.title = 'Press again to delete every drawing on this chart';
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
      const t = timeOf(chart.timeScale().coordinateToLogical(param.point.x));
      const p = this.series.coordinateToPrice(param.point.y);
      if (t === null || p === null) return null;
      return { t, p };
    }
    move(param) {
      this.hover = this.tool === 'cursor' ? null : this.pointAt(param);
      if (this.pending) this.update();
    }
    click(param) {
      if (this.tool === 'cursor') {
        this.selected = param && param.point ? this.hit(param.point.x, param.point.y) : null;
        this.update();
        return;
      }
      const at = this.pointAt(param);
      if (!at) return;
      const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
      if (this.tool === 'horizontal') {
        this.items.push({ id, kind: 'horizontal', points: [at], color: '#2962FF' });
      } else if (!this.pending) {
        this.pending = at;
        return;
      } else {
        const color = this.tool === 'rectangle' ? '#9C27B0' : this.tool === 'fib' ? '#787B86' : '#2962FF';
        this.items.push({ id, kind: this.tool, points: [this.pending, at], color });
        this.pending = null;
      }
      this.selected = id;
      this.use('cursor');
      this.changed();
    }

    // The end point of a drawing near (x, y): {id, index}, or null.
    handleAt(x, y) {
      const mid = chart.timeScale().width() / 2;
      for (let i = this.items.length - 1; i >= 0; i--) {
        const d = this.items[i];
        const g = this.geo(d);
        if (!g) continue;
        for (let k = 0; k < g.length; k++) {
          const hx = d.kind === 'horizontal' ? mid : g[k].x;
          if (Math.hypot(x - hx, y - g[k].y) < 7) return { id: d.id, index: k };
        }
      }
      return null;
    }
    // The CSS cursor for (x, y) with the cursor tool: a drawing can be
    // moved, an end point resized.
    grabbable(x, y) {
      if (this.handleAt(x, y)) return 'grab';
      return this.hit(x, y) ? 'move' : null;
    }
    // Starts a drag at (x, y), or returns null when nothing is there.
    grab(x, y) {
      const handle = this.handleAt(x, y);
      const id = handle ? handle.id : this.hit(x, y);
      if (!id) return null;
      const d = this.items.find((i) => i.id === id);
      const l = chart.timeScale().coordinateToLogical(x);
      const p = this.series.coordinateToPrice(y);
      if (!d || l === null || p === null) return null;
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
        g.d.points[g.index] = { t, p };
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
        const g = this.geo(d);
        if (!g) continue;
        if (d.kind === 'horizontal' && Math.abs(y - g[0].y) < 6) return d.id;
        if (d.kind === 'trend' && near(g[0].x, g[0].y, g[1].x, g[1].y)) return d.id;
        const l = Math.min(g[0].x, g[1].x);
        const r = Math.max(g[0].x, g[1].x);
        const t = Math.min(g[0].y, g[1].y);
        const b = Math.max(g[0].y, g[1].y);
        if (d.kind === 'rectangle' && x >= l - 4 && x <= r + 4 && y >= t - 4 && y <= b + 4) return d.id;
        if (d.kind === 'fib' && x >= l && x <= r + 60) {
          for (const lv of fibLevels) {
            if (Math.abs(y - (g[0].y + (g[1].y - g[0].y) * lv)) < 5) return d.id;
          }
        }
      }
      return null;
    }

    draw(target) {
      const decimals = (tpo && tpo.style.decimals) || 2;
      const all = this.items.slice();
      if (this.pending && this.hover) {
        all.push({ id: '_preview', kind: this.tool, points: [this.pending, this.hover], color: '#2962FF' });
      }
      target.useMediaCoordinateSpace(({ context: ctx, mediaSize }) => {
        for (const d of all) {
          const g = this.geo(d);
          if (!g) continue;
          const on = d.id === this.selected || d.id === '_preview';
          ctx.strokeStyle = d.color;
          ctx.fillStyle = d.color;
          ctx.lineWidth = on ? 2 : 1.4;
          ctx.setLineDash(d.id === '_preview' ? [4, 3] : []);
          if (d.kind === 'horizontal') {
            ctx.beginPath();
            ctx.moveTo(0, g[0].y);
            ctx.lineTo(mediaSize.width, g[0].y);
            ctx.stroke();
            ctx.font = '11px Geist, "Segoe UI", sans-serif';
            ctx.textAlign = 'left';
            ctx.textBaseline = 'bottom';
            ctx.fillText(d.points[0].p.toFixed(decimals), 6, g[0].y - 2);
          } else if (d.kind === 'trend') {
            ctx.beginPath();
            ctx.moveTo(g[0].x, g[0].y);
            ctx.lineTo(g[1].x, g[1].y);
            ctx.stroke();
          } else if (d.kind === 'rectangle') {
            const l = Math.min(g[0].x, g[1].x);
            const t = Math.min(g[0].y, g[1].y);
            const w = Math.abs(g[1].x - g[0].x);
            const h = Math.abs(g[1].y - g[0].y);
            ctx.globalAlpha = 0.12;
            ctx.fillRect(l, t, w, h);
            ctx.globalAlpha = 1;
            ctx.strokeRect(l, t, w, h);
          } else if (d.kind === 'fib') {
            const l = Math.min(g[0].x, g[1].x);
            const r = Math.max(g[0].x, g[1].x);
            const p0 = d.points[0].p;
            const p1 = d.points[1].p;
            ctx.font = '11px Geist, "Segoe UI", sans-serif';
            ctx.textAlign = 'left';
            ctx.textBaseline = 'middle';
            fibLevels.forEach((lv, i) => {
              // 0 at the second click, 1 at the first, as on TradingView.
              const price = p1 + (p0 - p1) * lv;
              const y = this.series.priceToCoordinate(price);
              if (y === null) return;
              ctx.strokeStyle = fibColors[i];
              ctx.fillStyle = fibColors[i];
              ctx.beginPath();
              ctx.moveTo(l, y);
              ctx.lineTo(r, y);
              ctx.stroke();
              ctx.fillText(lv + ' (' + price.toFixed(decimals) + ')', r + 4, y);
            });
            ctx.strokeStyle = d.color;
            ctx.setLineDash([3, 3]);
            ctx.beginPath();
            ctx.moveTo(g[0].x, g[0].y);
            ctx.lineTo(g[1].x, g[1].y);
            ctx.stroke();
          }
          if (on && d.id !== '_preview') {
            ctx.setLineDash([]);
            for (const q of g) {
              ctx.fillStyle = paper;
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

  class BandPrimitive {
    constructor(upper, lower, colorUp, colorDown) {
      this.upper = upper; // [{time, value}]
      this.lower = lower;
      this.colorUp = colorUp;
      this.colorDown = colorDown || colorUp;
      this._views = [{ zOrder: () => 'bottom', renderer: () => this }];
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
      const lower = new Map(this.lower.map((p) => [p.time, p.value]));
      const pts = [];
      for (const p of this.upper) {
        if (!lower.has(p.time)) continue;
        const x = ts.timeToCoordinate(p.time);
        const yu = s.priceToCoordinate(p.value);
        const yl = s.priceToCoordinate(lower.get(p.time));
        if (x === null || yu === null || yl === null) continue;
        pts.push({ x, yu, yl, up: p.value >= lower.get(p.time) });
      }
      if (pts.length < 2) return;
      target.useMediaCoordinateSpace(({ context: ctx }) => {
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
    let data = s.points.map((p) =>
      p.color ? { time: p.t, value: p.v, color: p.color } : { time: p.t, value: p.v },
    );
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
      data = s.points.map((p) => ({ time: p.t, value: p.v }));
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
    series.setData(data);
    return series;
  }

  // ---- Ichimoku Impulse (4-block matrix) -------------------------------

  // Height of the matrix's own pane, under the candles and volume.
  const impulsePane = 78;

  class ImpulsePrimitive {
    constructor(data) {
      this.data = data; // {up, flat, down, labels, rows: [{t, r: [4]}]}
      this._views = [{ zOrder: () => 'top', renderer: () => this }];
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
        for (const bar of d.rows) {
          const x = ts.timeToCoordinate(bar.t);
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
      const a = ts.timeToCoordinate(p.from);
      const b = ts.timeToCoordinate(p.to);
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
      target.useMediaCoordinateSpace(({ context: ctx }) => {
        for (const p of this.profiles) {
          const sp = this.span(p);
          if (!sp) continue;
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
            if (s.mode === 'histogram') {
              ctx.fillStyle = color;
              ctx.fillRect(sp.left, top, letters.length * cellW, Math.max(1, rowH - 1));
              continue;
            }
            for (let j = 0; j < letters.length; j++) {
              const x = sp.left + j * cellW;
              if (s.mode === 'letters') {
                if (fontSize < 6) continue;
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

  // A crosshair time as 'YYYY-MM-DD' (the format the bars are sent in).
  function timeKey(t) {
    if (t === undefined || t === null) return null;
    if (typeof t === 'string') return t;
    if (typeof t === 'object') {
      const pad = (n) => String(n).padStart(2, '0');
      return `${t.year}-${pad(t.month)}-${pad(t.day)}`;
    }
    const d = new Date(t * 1000);
    return d.toISOString().slice(0, 10);
  }

  // ---- Oscillators (MACD, RSI, ...) -------------------------------------

  // Height of each oscillator's own pane.
  const oscillatorPane = 110;

  // The oscillator's name at the top left of its pane, then its values at
  // the bar under the crosshair (the latest bar otherwise), as on
  // TradingView.
  class PaneTitle {
    constructor(pane, precision) {
      this.text = pane.title || '';
      this.precision = precision;
      // Each series' values by time, with its colour; dots are left out.
      this.series = pane.series
        .filter((s) => s.type !== 'circles' && s.points.length)
        .map((s) => ({
          color: s.color,
          byTime: new Map(s.points.map((p) => [p.t, p])),
          last: s.points[s.points.length - 1],
        }));
      this._views = [{ zOrder: () => 'top', renderer: () => this }];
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
    first.attachPrimitive(new PaneTitle(pane, precision));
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
    while (chart.panes().length > 1) chart.removePane(1);
    if (volume) {
      if (volume.bars) chart.removeSeries(volume.bars);
      if (volume.ma) chart.removeSeries(volume.ma);
      volume = null;
    }
  }

  function render(payload) {
    if (!chart) create();
    const decimals = payload.decimals ?? 2;
    barTimes = payload.bars.map((b) => b.t);
    step = payload.step || (payload.weekly ? 'week' : 'day');
    candles.applyOptions({
      priceFormat: { type: 'price', precision: decimals, minMove: Math.pow(10, -decimals) },
    });
    candles.setData(
      payload.bars.map((b) => ({ time: b.t, open: b.o, high: b.h, low: b.l, close: b.c })),
    );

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
        b.upper.map((p) => ({ time: p.t, value: p.v })),
        b.lower.map((p) => ({ time: p.t, value: p.v })),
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
        bars.setData(
          payload.bars.map((b) => ({
            time: b.t,
            value: b.v,
            color: v.color || (b.c >= b.o ? 'rgba(107,114,128,0.45)' : 'rgba(17,24,39,0.75)'),
          })),
        );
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
      volume = { bars, ma };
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
      impulse.setData(payload.impulse.rows.map((r) => ({ time: r.t, value: 0 })));
      impulse.attachPrimitive(new ImpulsePrimitive(payload.impulse));
      chart.panes()[1].setHeight(impulsePane);
    }
    let paneIndex = payload.impulse ? 2 : 1;
    for (const p of payload.panes || []) {
      if (!p.series || !p.series.some((s) => s.points.length)) continue;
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

    // Candlestick patterns, as markers on the candles.
    const marks = (payload.markers || []).map((m) => ({
      time: m.t,
      position: m.position,
      shape: m.shape,
      color: m.color,
      text: m.text || '',
    }));
    if (!markers) markers = LWC.createSeriesMarkers(candles, marks);
    else markers.setMarkers(marks);

    tpo.set(payload.profiles || [], Object.assign({ decimals }, payload.tpo || {}));

    // Keep the user's zoom unless the range or symbol changed.
    const key = payload.key || '';
    if (key !== lastKey) {
      lastKey = key;
      if (payload.from) {
        chart.timeScale().setVisibleRange({ from: payload.from, to: payload.bars[payload.bars.length - 1].t });
      } else {
        chart.timeScale().fitContent();
      }
    }
    post({ type: 'rendered', bars: payload.bars.length });
  }

  // Drawings for this stock, from the app (saved on the device). Changes go
  // back as {type: 'drawings', items}.
  function setDrawings(items) {
    if (!chart) create();
    draw.set(items);
  }

  window.haliaChart = { render, setDrawings };
  post({ type: 'ready' });
})();
