/* Cargo Brothers · gráficos tocables (Santi 14/12, igual que la app de iPhone).
   Apoyás el dedo (o pasás el mouse) sobre un gráfico, lo movés por las fechas o los puntos y aparece una burbuja
   con los datos en grande que sigue al dedo y queda fija al soltar.
   Cada gráfico se registra con TC.reg(modo, puntos, extra) y pone lo que devuelve dentro de su <svg ...>:
     modo "x":   puntos [{x, t, f}]            → el más cercano en horizontal (fechas, barras); línea vertical
     modo "xy":  puntos [{x, y, t, f}]         → el punto más cercano (nubes de puntos); anillo
     modo "ang": puntos [{a0, a1, t, f}] + extra {cx, cy} → la porción de la dona bajo el dedo
   t = título, f = [[etiqueta, valor, color], ...] (o html = texto ya armado). Coordenadas en unidades del viewBox. */
(function () {
  const REG = {}; let n = 0;
  window.TC = { reg(modo, puntos, extra) { const id = "tc" + (++n); REG[id] = Object.assign({ modo, puntos }, extra || {}); return ` data-tc="${id}"`; } };

  const st = document.createElement("style");
  st.textContent = `
svg[data-tc]{touch-action:pan-y;cursor:crosshair;-webkit-user-select:none;user-select:none}
.tc-burbuja{position:absolute;z-index:6;pointer-events:none;min-width:150px;max-width:270px;background:rgba(16,16,17,.95);color:#ECECEC;border:1px solid rgba(255,255,255,.14);border-radius:12px;padding:9px 12px;box-shadow:0 6px 18px rgba(0,0,0,.45);font:500 12px/1.35 "IBM Plex Sans",system-ui,sans-serif}
.tc-burbuja .tc-t{font-weight:600;color:#A9A9AE;margin-bottom:4px}
.tc-burbuja .tc-f{display:flex;align-items:center;gap:7px;margin-top:2px}
.tc-burbuja .tc-f i{width:8px;height:8px;border-radius:50%;flex:none}
.tc-burbuja .tc-f span{color:#A9A9AE}
.tc-burbuja .tc-f b{margin-left:auto;padding-left:12px;font:700 15px "IBM Plex Mono",ui-monospace,monospace;color:#fff;white-space:nowrap}
.tc-burbuja b{color:#fff}`;
  document.head.appendChild(st);

  const esc = s => String(s ?? "").replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const NS = "http://www.w3.org/2000/svg";
  let activo = null;

  function aSvg(svg, cx, cy) { const p = svg.createSVGPoint(); p.x = cx; p.y = cy; const m = svg.getScreenCTM(); return m ? p.matrixTransform(m.inverse()) : null; }
  function aPantalla(svg, x, y) { const p = svg.createSVGPoint(); p.x = x; p.y = y; return p.matrixTransform(svg.getScreenCTM()); }

  function elegir(r, p) {
    const ps = r.puntos; if (!ps || !ps.length) return -1;
    let mejor = -1, d = Infinity;
    ps.forEach((q, i) => {
      let v;
      if (r.modo === "x") v = Math.abs(q.x - p.x);
      else if (r.modo === "xy") v = Math.hypot(q.x - p.x, q.y - p.y);
      else { let a = Math.atan2(p.y - r.cy, p.x - r.cx); while (a < q.a0) a += 2 * Math.PI; v = a <= q.a1 ? 0 : Infinity; }
      if (v < d) { d = v; mejor = i; }
    });
    return d === Infinity ? -1 : mejor;
  }

  function dibujar(svg, r, i) {
    if (svg.dataset.tcSel === String(i)) return; svg.dataset.tcSel = i;
    const q = r.puntos[i]; svg.querySelectorAll(".tc-mk").forEach(x => x.remove());
    const vb = svg.viewBox.baseVal, g = document.createElementNS(NS, "g"); g.setAttribute("class", "tc-mk"); g.setAttribute("pointer-events", "none");
    if (r.modo === "x") g.innerHTML = `<line x1="${q.x}" x2="${q.x}" y1="${r.y0 ?? vb.y}" y2="${r.y1 ?? vb.y + vb.height}" stroke="#ECECEC" stroke-opacity=".55" stroke-width="1.5"/>`;
    else if (r.modo === "xy") g.innerHTML = `<circle cx="${q.x}" cy="${q.y}" r="${(q.r || 8) + 5}" fill="none" stroke="#ECECEC" stroke-width="2.5"/>`;
    svg.appendChild(g);
    const caja = svg.parentElement; if (getComputedStyle(caja).position === "static") caja.style.position = "relative";
    let b = caja.querySelector(":scope > .tc-burbuja"); if (!b) { b = document.createElement("div"); b.className = "tc-burbuja"; caja.appendChild(b); }
    b.innerHTML = q.html || `${q.t ? `<div class="tc-t">${esc(q.t)}</div>` : ""}${(q.f || []).map(([l, v, c]) => `<div class="tc-f"><i style="background:${c || "#888"}"></i><span>${esc(l)}</span><b>${esc(v)}</b></div>`).join("")}`;
    // a la derecha del dedo si hay lugar; si no, a la izquierda (como en la app)
    const cb = caja.getBoundingClientRect(), sb = svg.getBoundingClientRect();
    const px = r.modo === "ang" ? aPantalla(svg, r.cx, r.cy) : aPantalla(svg, q.x, r.modo === "xy" ? q.y : (r.y0 ?? vb.y));
    const X = px.x - cb.left, w = b.offsetWidth || 180;
    let left = X + 14; if (left + w > cb.width) left = X - w - 14; left = Math.max(0, Math.min(left, cb.width - w));
    let top = (r.modo === "xy" ? px.y - cb.top - 20 : sb.top - cb.top + 4);
    if (r.modo === "ang") { left = sb.right - cb.left + 8; if (left + w > cb.width) left = Math.max(0, sb.left - cb.left); top = sb.top - cb.top; }
    b.style.left = left + "px"; b.style.top = Math.max(0, top) + "px"; b.style.display = "block";
    if (activo && navigator.vibrate) try { navigator.vibrate(4); } catch (_) {}
  }

  function mover(ev, svg) {
    const r = REG[svg.dataset.tc]; if (!r) return;
    const p = aSvg(svg, ev.clientX, ev.clientY); if (!p) return;
    const i = elegir(r, p); if (i >= 0) dibujar(svg, r, i);
  }
  const svgDe = ev => ev.target && ev.target.closest ? ev.target.closest("svg[data-tc]") : null;
  document.addEventListener("pointerdown", ev => { const s = svgDe(ev); activo = s; if (s) mover(ev, s); }, true);
  document.addEventListener("pointermove", ev => {
    if (ev.pointerType === "mouse") { const s = svgDe(ev); if (s) mover(ev, s); return; }
    if (activo) mover(ev, activo);   // con el dedo sigue aunque se salga un poco del gráfico
  }, true);
  const soltar = () => { activo = null; };   // la burbuja queda fija
  document.addEventListener("pointerup", soltar, true);
  document.addEventListener("pointercancel", soltar, true);
})();
