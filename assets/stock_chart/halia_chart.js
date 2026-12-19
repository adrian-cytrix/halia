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
  let lines = [];
  let bands = [];
  let tpo = null;
  let lastKey = null;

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
        attributionLogo: true,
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
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') post({ type: 'escape' });
    });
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

  // ---- Render ----------------------------------------------------------

  function clearIndicators() {
    for (const l of lines) chart.removeSeries(l);
    lines = [];
    for (const b of bands) candles.detachPrimitive(b);
    bands = [];
    if (volume) {
      chart.removeSeries(volume.bars);
      if (volume.ma) chart.removeSeries(volume.ma);
      volume = null;
    }
  }

  function render(payload) {
    if (!chart) create();
    const decimals = payload.decimals ?? 2;
    candles.applyOptions({
      priceFormat: { type: 'price', precision: decimals, minMove: Math.pow(10, -decimals) },
    });
    candles.setData(
      payload.bars.map((b) => ({ time: b.t, open: b.o, high: b.h, low: b.l, close: b.c })),
    );

    clearIndicators();
    for (const l of payload.lines || []) {
      const series = chart.addSeries(LWC.LineSeries, {
        color: l.color,
        lineWidth: l.width || 1,
        lineStyle: l.dashed ? LWC.LineStyle.Dashed : LWC.LineStyle.Solid,
        priceLineVisible: false,
        lastValueVisible: false,
        crosshairMarkerVisible: false,
        title: l.title || '',
      });
      series.setData(l.points.map((p) => ({ time: p.t, value: p.v })));
      lines.push(series);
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
      const bars = chart.addSeries(LWC.HistogramSeries, {
        priceScaleId: 'volume',
        priceFormat: { type: 'volume' },
        priceLineVisible: false,
        lastValueVisible: false,
      });
      bars.setData(
        payload.bars.map((b) => ({
          time: b.t,
          value: b.v,
          color: b.c >= b.o ? 'rgba(107,114,128,0.45)' : 'rgba(17,24,39,0.75)',
        })),
      );
      chart.priceScale('volume').applyOptions({ scaleMargins: { top: 0.8, bottom: 0 } });
      let ma = null;
      if (v.ma) {
        ma = chart.addSeries(LWC.LineSeries, {
          priceScaleId: 'volume',
          color: v.ma.color,
          lineWidth: v.ma.width || 1,
          priceLineVisible: false,
          lastValueVisible: false,
          crosshairMarkerVisible: false,
        });
        ma.setData(v.ma.points.map((p) => ({ time: p.t, value: p.v })));
      }
      volume = { bars, ma };
      candles.priceScale().applyOptions({ scaleMargins: { top: 0.08, bottom: 0.24 } });
    } else {
      candles.priceScale().applyOptions({ scaleMargins: { top: 0.08, bottom: 0.08 } });
    }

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

  window.haliaChart = { render };
  post({ type: 'ready' });
})();
