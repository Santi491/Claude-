#!/usr/bin/env python3
"""Modo auditor (ideas 33 y 36, Santi 01/01/2027): revisa todo lo anotado y señala lo que no cuadra. NUNCA modifica nada.

  python auditor.py          lista para leer (el Gerente la corre a las 20:00)
  python auditor.py --json   lo mismo para la app

Cada hallazgo: gravedad (alta = puede costar plata, media = revisar, baja = ordenar), área, título, detalle y quién lo ve.
Es distinto de verificar.py: aquel mira si un agente entregó bien su trabajo de hoy; este mira si los datos se contradicen.
"""
import csv
import json
import os
import re
import sys
from collections import defaultdict
from datetime import date, datetime
from zoneinfo import ZoneInfo

DIR = os.path.dirname(os.path.abspath(__file__))
ORDEN = {"alta": 0, "media": 1, "baja": 2}
EN_COCHABAMBA = ("en cochabamba", "entregado")


def leer(n):
    try:
        with open(os.path.join(DIR, n), encoding="utf-8-sig", newline="") as f:
            return list(csv.DictReader(f))
    except OSError:
        return []


def num(v):
    try:
        return float(str(v).replace(",", "."))
    except (TypeError, ValueError):
        return None


def dia(s):
    try:
        return date.fromisoformat((s or "")[:10])
    except ValueError:
        return None


def dm(s):
    d = dia(s)
    return d.strftime("%d/%m") if d else "sin fecha"


def bs(n):
    return f"Bs {n:,.0f}".replace(",", ".")


def codigo_pedido(u):
    p = u.rsplit("-", 1)[0]
    return "real-" + p[1:] if re.fullmatch(r"R\d+", p) else p


def ventas(A, V, P, pisos):
    por = {p["id"]: p for p in P}
    valen = [v for v in V if (v.get("estado") or "vendida") in ("vendida", "reservada")]
    compradas, salidas, usadas, vistas = defaultdict(float), defaultdict(float), {}, {}
    for p in P:
        compradas[p["producto"]] += num(p["cantidad"]) or 0
    for v in valen:
        n, pr, prod = num(v.get("cantidad")) or 1, num(v.get("precio_bs")), v["producto"]
        cuando = f"{prod}, {dm(v['fecha'])}"
        salidas[prod] += n
        if not pr:
            A("alta", "Ventas", "Una venta no tiene precio", cuando, "fin")
            continue
        cob = num(v.get("cobrado_bs"))
        if cob is not None and cob > pr * n + 0.01:
            A("alta", "Ventas", "Se cobró más que el precio", f"{cuando}: total {bs(pr * n)}, cobrado {bs(cob)}. ¿Un cobro anotado dos veces?", "fin")
        if (num(v.get("comision_bs")) or 0) >= pr * n * 0.2:
            A("media", "Ventas", "La comisión es muy alta", f"{cuando}: {bs(num(v['comision_bs']))} de {bs(pr * n)}", "fin")
        d = dia(v["fecha"])
        if pisos.get(prod) and pr < pisos[prod] and d and (datetime.now(ZoneInfo("America/La_Paz")).date() - d).days <= 7:
            A("baja", "Ventas", "Se vendió por debajo del piso", f"{cuando}: {bs(pr)}, piso {bs(pisos[prod])}", "gerente")
        p = por.get(v.get("pedido_id"))
        if not p:
            A("media", "Ventas", "Una venta no dice de qué pedido salió", f"{cuando}: sin eso no se sabe su ganancia", "fin")
        elif dia(v["fecha"]) and dia(p["fecha_compra"]) and dia(v["fecha"]) < dia(p["fecha_compra"]):
            A("media", "Ventas", "La venta es anterior a la compra", f"{cuando}: el pedido {p['id']} es del {dm(p['fecha_compra'])}", "fin")
        for u in (v.get("unidades") or "").split():
            if u in usadas:
                A("alta", "Ventas", f"La unidad {u} figura vendida dos veces", f"{usadas[u]} y {cuando}", "fin")
            usadas[u] = cuando
            if p and codigo_pedido(u) != p["id"]:
                A("media", "Ventas", f"La unidad {u} no es de ese pedido", f"{cuando}: la venta dice {p['id']}", "fin")
        k = (v["fecha"], prod, n, pr, v.get("canal"), v.get("pedido_id"))
        if k in vistas:
            A("media", "Ventas", "Hay dos ventas iguales el mismo día", f"{cuando}: {n:g} a {bs(pr)}. ¿Son dos o está repetida?", "fin")
        vistas[k] = 1
    for prod, n in salidas.items():
        if n > compradas[prod]:
            A("alta", "Inventario", "Se vendieron más unidades de las compradas", f"{prod}: {n:g} vendidas o reservadas, {compradas[prod]:g} compradas", "fin")
    return compradas, salidas


def pedidos(A, P, hoy):
    pausa = {x["pedido_id"] for x in leer("pausas.csv") if not x.get("hasta")}
    eventos = defaultdict(list)
    for s in leer("seguimiento.csv"):
        eventos[s["id"]].append(s)
    vistas = {}
    for p in P:
        est, nombre = (p.get("estado") or "").lower(), f"{p['cantidad']} × {p['producto']} ({p['id']})"
        act = dia(p.get("actualizado"))
        if est not in EN_COCHABAMBA and p["id"] not in pausa and act and (hoy - act).days > 7:
            A("media", "Pedidos", "Un pedido lleva más de una semana sin novedades", f"{nombre}: última revisión el {dm(p['actualizado'])}", "pedidos")
        r = dia(p.get("reclamo_hasta"))
        notas = p.get("notas") or ""
        probado = notas.rfind("Probado: está bien") > notas.rfind("Sin probar todavía")   # lo marca Santi en la app
        if r and 0 <= (r - hoy).days <= 10 and est != "entregado" and not probado:
            n = (r - hoy).days
            A("alta", "Pedidos", "El plazo para reclamarle a eBay se acaba", f"{nombre}: " + (f"quedan {n} días" if n > 1 else "queda 1 día" if n else "es hoy")
              + f" (hasta el {r:%d/%m}) y todavía no lo probaste", "santi")
        if (p.get("incidencia") or "").strip():
            A("media", "Pedidos", "Un pedido tiene un problema abierto", f"{nombre}: {p['incidencia'][:140]}", "pedidos")
        if est in EN_COCHABAMBA and (p.get("courier") or "").strip() and not any("cochabamba" in (e.get("lugar") or "").lower() for e in eventos[p["id"]]):
            A("media", "Pedidos", "El pedido dice que llegó, pero el rastreo no", f"{nombre}: falta el movimiento en Cochabamba", "pedidos")
        k = (p["fecha_compra"], p["producto"], p["cantidad"], p["precio_usd"], p.get("guia"))
        if k in vistas and p.get("guia"):
            A("media", "Pedidos", "Hay dos compras iguales el mismo día", f"{vistas[k]} y {p['id']}: {p['producto']}", "pedidos")
        vistas[k] = p["id"]


def anuncios(A, P, compradas, salidas):
    ult = {}
    for x in leer("publicaciones.csv"):
        if "ofertas de la semana" not in ((x.get("producto") or "") + (x.get("titulo") or "")).lower():
            ult[x["producto"]] = x
    llegaron = {p["producto"] for p in P if (p.get("estado") or "").lower() in EN_COCHABAMBA}
    for prod, x in ult.items():
        activo = x["accion"] in ("publicada", "renovada", "editada")
        if activo and prod in compradas and salidas[prod] >= compradas[prod]:
            A("alta", "Anuncios", "Un anuncio sigue activo y ya no hay stock", prod, "mkt")
    for prod in llegaron:
        if salidas[prod] < compradas[prod] and ult.get(prod, {}).get("accion") not in ("publicada", "renovada", "editada"):
            A("media", "Anuncios", "Hay stock en Cochabamba sin anuncio activo", prod, "mkt")


def contradicciones(A, hoy):
    """Dos agentes (o dos canales) dicen cosas distintas de lo mismo."""
    vig = {v["producto"] for v in leer("vigilar.csv")}
    por = defaultdict(dict)
    for f in leer("precios-cochabamba.csv"):
        d, est = dia(f["fecha"]), (f.get("estado") or "").lower()
        todo = est + " " + (f.get("condiciones") or "").lower()
        if f["producto"] not in vig or not d or (hoy - d).days > 7 or "marketplace" in f["fuente"].lower():
            continue
        if re.search(r"otra marca|otro modelo|otra ciudad|usado|mayor|docena|por cantidad|cup[oó]n|oferta|combo|kit de|sin confirmar", todo):
            continue
        m = re.match(r"([^(]+)\(([^);]+)", f["fuente"])
        if not m:
            continue
        canal = "WhatsApp" if "whatsapp" in m.group(2).lower() else "web" if "web" in m.group(2).lower() else "catálogo" if re.search("cat[aá]logo|lista", m.group(2).lower()) else m.group(2).strip()
        tienda = re.split(r" · | - ", m.group(1))[0].strip()
        por[(tienda, f["producto"])][canal] = (num(f.get("precio_bs")), "agotado" in est or not num(f.get("precio_bs")), f["fecha"])
    for (t, prod), cs in por.items():
        con = {c: x for c, x in cs.items() if not x[1]}
        if len(con) > 1:
            a, b = min(con.items(), key=lambda x: x[1][0]), max(con.items(), key=lambda x: x[1][0])
            if b[1][0] > a[1][0] * 1.05:
                A("media", "Contradicciones", f"{t} tiene dos precios", f"{prod}: {bs(a[1][0])} por {a[0]} ({dm(a[1][2])}) y {bs(b[1][0])} por {b[0]} ({dm(b[1][2])}). ¿Cuál vale?", "ana")
        elif con and len(cs) > 1:
            c, x = next(iter(con.items()))
            o = next(k for k in cs if k != c)
            A("media", "Contradicciones", f"{t}: un canal dice que hay y otro que no", f"{prod}: {bs(x[0])} por {c}, sin stock por {o}", "wa")
    serie = defaultdict(dict)
    for f in leer("precios-eeuu.csv"):
        if f.get("tipo") == "real" and f["condicion"] == "nuevo" and f["producto"] in vig and num(f["precio_usd"]):
            serie[f["producto"]][f["fecha"]] = num(f["precio_usd"]) + (num(f.get("envio_usd")) or 0)
    for prod, s in serie.items():
        fs = sorted(s)
        if len(fs) > 7 and (hoy - dia(fs[-1])).days <= 1:
            antes = sorted(s[x] for x in fs[-8:-1])[3]
            c = s[fs[-1]] / antes - 1
            if abs(c) >= 0.25:
                A("media", "Contradicciones", "El precio de eBay cambió demasiado", f"{prod}: USD {s[fs[-1]]:.0f} contra USD {antes:.0f} de la semana ({c:+.0%}). Puede ser otra variante", "ebay")


def orden(A, hoy):
    tc = [f for f in leer("tipo-cambio.csv") if f.get("usado")]
    if tc:
        u = max(tc, key=lambda f: f["fecha"])
        if (hoy - dia(u["fecha"])).days > 2:
            A("alta", "Datos", "El dólar de los cálculos está viejo", f"es del {dm(u['fecha'])}", "nube")
        if num(u.get("usdt_compra")) and abs(num(u["usdt_compra"]) / num(u["usado"]) - 1) > 0.005:
            A("media", "Datos", "Los cálculos no usan el USDT", f"usan {u['usado']} y el USDT está en {u['usdt_compra']}", "nube")
    v = [t for t in leer("plan.csv") if t.get("estado") == "aprobado" and dia(t.get("plazo") or t.get("fecha_para")) and (hoy - dia(t.get("plazo") or t["fecha_para"])).days > 3]
    if v:
        A("baja", "Equipo", f"{len(v)} tareas aprobadas pasaron su plazo" if len(v) > 1 else "Una tarea aprobada pasó su plazo", "; ".join(f"{t['id']} ({t['agente']})" for t in v[:5]) + ("…" if len(v) > 5 else ""), "gerente")
    n = [x for x in leer("necesidades.csv") if x.get("estado") == "abierta" and dia(x.get("fecha")) and (hoy - dia(x["fecha"])).days > 14]
    if n:
        A("baja", "Equipo", f"{len(n)} pedidos del equipo llevan más de 2 semanas abiertos" if len(n) > 1 else "Un pedido del equipo lleva más de 2 semanas abierto", "Están en Equipo → Decidir", "santi")


def revisar(pisos=None):
    """Lista de hallazgos, del más grave al más leve."""
    hoy, out = datetime.now(ZoneInfo("America/La_Paz")).date(), []

    def A(gravedad, area, titulo, detalle, quien):
        out.append({"gravedad": gravedad, "area": area, "titulo": titulo, "detalle": detalle, "quien": quien})
    if pisos is None:
        import app_datos
        pisos = {k: v.get("piso") for k, v in app_datos.PISOS.items()}
    P = [p for p in leer("pedidos.csv") if p["id"].startswith("real-") and (p.get("estado") or "").lower() != "cancelado"]
    compradas, salidas = ventas(A, leer("ventas.csv"), P, pisos)
    pedidos(A, P, hoy)
    anuncios(A, P, compradas, salidas)
    contradicciones(A, hoy)
    orden(A, hoy)
    return sorted(out, key=lambda x: (ORDEN[x["gravedad"]], x["area"]))


if __name__ == "__main__":
    r = revisar()
    if "--json" in sys.argv:
        print(json.dumps(r, ensure_ascii=False, indent=1))
    else:
        print("Auditor: " + (f"{len(r)} cosas que no cuadran (no se cambió nada)" if r else "todo cuadra"))
        for x in r:
            print(f"- {x['gravedad'].upper():5} {x['area']}: {x['titulo']} — {x['detalle']} [{x['quien']}]")
