#!/usr/bin/env python3
"""Analista: costo completo puesto en Cochabamba, margen y recargo, escenarios, datos que faltan y recomendación.

    python3 analista.py                 # tabla en texto
    python3 analista.py --json          # para el Gerente y la oficina
    python3 analista.py --md            # escribe analisis.md (lo lee el Gerente y el Archivo de la oficina)

Usa los mismos supuestos que comparar.py (pedido de 2 unidades, courier más barato, aduana 0 %, sales tax 7 % del courier A).
- Costo completo por unidad = (precio eBay + envío en EE.UU. + sales tax si va por el courier A + courier) × dólar.
- Margen = (precio de venta − costo) / precio de venta   ·   Recargo = (precio de venta − costo) / costo.
  El precio de venta de referencia es 5 % debajo de la MEDIANA de los precios locales válidos (redondeado a 10 hacia
  abajo; antes era el más barato). Se descartan particulares de Marketplace sin marca/configuración y los 30 % bajo la mediana. Si a ese precio no queda al menos 10 % sobre el costo, no se trae.
- Escenarios: dólar +3 %, courier +20 %, precio local −10 % y los tres juntos (el peor caso).
- Recomendación: "traer" si el margen aguanta el peor caso (≥ 5 %) o deja ≥ Bs 700 por unidad (Santi 01/01/2027), y hay al menos 2 precios locales recientes;
  "esperar" si conviene hoy pero el peor caso lo borra o faltan datos; "no traer" si hoy no conviene.
Nunca inventa: si falta un dato, lo dice en `faltan`.
"""
import json
import math
import os
import re
import statistics
import sys
from datetime import date, datetime
from zoneinfo import ZoneInfo

# la consola de Windows (cp1252) no puede mostrar "−" (U+2212) ni otros signos: se imprime siempre en UTF-8 (29/10)
for _s in (sys.stdout, sys.stderr):
    try:
        _s.reconfigure(encoding="utf-8", errors="replace")
    except (AttributeError, ValueError):
        pass

import comparar as C

DIR = os.path.dirname(os.path.abspath(__file__))
HOY = datetime.now(ZoneInfo("America/La_Paz")).date()  # hora de Bolivia: el Gerente de las 20:00 corre en la nube en UTC, donde ya es mañana (revisión 17/11)
SIN_DATO = ("sin confirmar", "marca sin dato", "marca no indicada", "config no indicada", "configuración no indicada", "ni marca",
            "probablemente", "no dice si")  # anuncio sin marca o sin configuración clara (un estado sin dato pero con marca sí cuenta)


def num(v):
    try:
        return float(str(v).replace(",", "."))
    except (TypeError, ValueError):
        return None


def dias(f):
    try:
        return (HOY - datetime.strptime(f[:10], "%Y-%m-%d").date()).days
    except (TypeError, ValueError):
        return None


def costo_completo(of, peso, cant, tc, tax=C.A_TAX_DEF, courier_x=1.0):
    base = float(of["precio_usd"]) + float(of["envio_usd"] or 0)
    b, kg = C.courier_b(peso, cant)
    a = C.A_USD_UNIDAD + float(of["precio_usd"]) * tax
    envio, via = (a, "A") if a < b else (b, f"B {kg:g} kg")
    return (base + envio * courier_x) * tc, via, {"ebay_usd": round(base, 2), "courier_usd": round(envio * courier_x, 2)}


def es_mayorista(cond):
    """'mayorista' cuenta solo si no está negado ('sin cupón ni mayorista', 'no mayorista')."""
    c = (cond or "").lower()
    for m in re.finditer("mayorista", c):
        antes = c[max(0, m.start() - 25):m.start()]
        if not re.search(r"\b(sin|ni|no)\b[^.;,]*$", antes):
            return True
    return False


def referencia_local(loc_todos, cond):
    """Los precios de Cochabamba que cuentan para un producto y su condición (la usa también cazador.py)."""
    faltan = []
    # un anuncio cuenta UNA sola vez aunque se haya vuelto a ver en varias rondas (idea 23, Santi 18/11):
    # clave = el link del anuncio (Marketplace /item/) o, si no, tienda + precio; se queda con la fila más reciente
    unicos = {}
    for f in sorted(loc_todos, key=lambda f: f.get("fecha") or ""):
        url = (f.get("url") or "")
        clave = url if "/item/" in url else ((f.get("fuente") or "").strip().lower(), num(f.get("precio_bs")))
        unicos[clave] = f
    loc_todos = [f for f in loc_todos if any(f is g for g in unicos.values())]
    loc = loc_todos
    if cond == "usado":
        # un usado se vende como usado: se compara con usados de Cochabamba; si no hay, con nuevos y nunca se recomienda "traer"
        usados = [f for f in loc_todos if "usad" in (f.get("estado") or "").lower()]
        if usados:
            loc = usados
        else:
            faltan.append("precio local de usados (se comparó con nuevos)")
    # particulares sin marca/configuración (Marketplace): fuera, si quedan al menos 2 precios; luego, atípicos: con 3 o más
    # precios, fuera los que están 30 % o más debajo de la mediana. La referencia local es la MEDIANA, no el más barato.
    sin_dato = [f for f in loc if "marketplace" in (f.get("fuente") or "").lower()
                and any(k in (f.get("estado") or "").lower() for k in SIN_DATO)]
    if sin_dato and len(loc) - len(sin_dato) >= 2:
        loc = [f for f in loc if f not in sin_dato]
        faltan.append(f"{len(sin_dato)} anuncio(s) de particular sin marca o configuración descartado(s)")
    if len(loc) >= 3:
        med = statistics.median(num(f["precio_bs"]) for f in loc)
        atip = [f for f in loc if num(f["precio_bs"]) < 0.7 * med]
        if atip:
            loc = [f for f in loc if f not in atip]
            faltan.append(f"{len(atip)} precio(s) local(es) atípico(s) (30 % bajo la mediana) descartado(s)")
    return loc, faltan


def analizar():
    vig, ee, pcb = C.leer("vigilar.csv"), C.leer("precios-eeuu.csv"), C.leer("precios-cochabamba.csv")
    fx = [f for f in C.leer("tipo-cambio.csv") if num(f.get("usado"))]
    tc = num(fx[-1]["usado"]) if fx else None
    out = []
    for v in vig:
        prod, peso = v["producto"], num(v.get("peso_g_con_caja")) or 350
        loc_todos = [f for f in C.locales(pcb, prod) if num(f.get("precio_bs")) and "viejo" not in f.get("estado", "")
                     and "agotado" not in f.get("estado", "") and not es_mayorista(f.get("condiciones"))]
        for cond in ("nuevo", "usado"):
            of = C.oferta(ee, prod, cond)
            loc, faltan = referencia_local(loc_todos, cond)
            recientes = [f for f in loc if dias(f["fecha"]) is not None and dias(f["fecha"]) <= 14]
            tiendas = {(f.get("fuente") or "").split("(")[0].strip().lower() for f in recientes}
            if not tc:
                faltan.append("dólar del día")
            if not of:
                faltan.append(f"precio de eBay {cond}")
            elif dias(of["fecha"]) is None or dias(of["fecha"]) > 2:
                faltan.append(f"eBay {cond} viejo ({of['fecha']})")
            if not loc:
                faltan.append("precio local")
            elif len(tiendas) < 2:
                faltan.append("precios recientes (14 días) de al menos 2 tiendas distintas")
            fila = {"producto": prod, "condicion": cond, "faltan": faltan}
            if of and tc and loc:
                costo, via, partes = costo_completo(of, peso, 2, tc)
                mejor = statistics.median(num(f["precio_bs"]) for f in loc)  # referencia local = mediana de los válidos
                # precio de mercado: 5 % debajo de la mediana local; si no deja ni 10 % sobre el costo, no se trae
                real = C.venta_real(prod) if cond == "nuevo" else None
                venta = C.precio_venta(mejor, real)
                g = venta - costo
                esc = {}
                for nombre, (dx, cx, lx) in {"dólar +3 %": (1.03, 1, 1), "courier +20 %": (1, 1.2, 1),
                                             "local −10 %": (1, 1, 0.9), "peor caso": (1.03, 1.2, 0.9)}.items():
                    c2, _, _ = costo_completo(of, peso, 2, tc * dx, courier_x=cx)
                    v2 = C.precio_venta(mejor, real, lx)
                    esc[nombre] = round((v2 - c2) / v2 * 100, 1) if v2 else None
                margen = g / venta
                grande = g >= C.GANANCIA_GRANDE   # Santi 01/01: no solo el porcentaje, también la plata que deja cada unidad
                if not grande and (g / costo < 0.10 or margen < C.JUSTO):
                    rec, por = "no traer", f"margen {margen:.0%} con el precio sugerido"
                elif (grande or (esc["peor caso"] or -1) >= 5) and len(tiendas) >= 2 and not any("viejo" in x or "usados" in x for x in faltan):
                    rec, por = "traer", (f"aguanta el peor caso ({esc['peor caso']} %)" if (esc["peor caso"] or -1) >= 5 else
                                         f"deja Bs {C.bs(round(g))} por unidad; ojo, el peor caso es {esc['peor caso']} %")
                else:
                    rec, por = "esperar", ("el peor caso lo deja en " + f"{esc['peor caso']} %" if (esc["peor caso"] or -1) < 5 and not grande
                                           else "faltan datos: " + ", ".join(faltan))
                # idea 2 (Santi 12/11): un usado sin usados en Cochabamba no está "en espera": no hay con qué compararlo
                if rec == "esperar" and cond == "usado" and any("precio local de usados" in x for x in faltan):
                    rec, por = "sin datos", "sin oferta local de usados: en Cochabamba no hay usados para comparar"
                fila |= {"ebay_usd": partes["ebay_usd"], "courier_usd": partes["courier_usd"], "via": via, "tc": tc,
                         "costo_bs": round(costo), "mejor_local_bs": round(mejor), "precios_locales": len(loc),
                         "precio_sugerido_bs": venta, "venta_real_bs": real, "ganancia_bs": round(g), "margen_pct": round(margen * 100, 1),
                         "recargo_pct": round(g / costo * 100, 1), "escenarios_margen_pct": esc,
                         "recomendacion": rec, "por_que": por, "link_ebay": of.get("link", "")}
            else:
                fila |= {"recomendacion": "sin datos", "por_que": "faltan: " + ", ".join(faltan)}
            out.append(fila)
    orden = {"traer": 0, "esperar": 1, "no traer": 2, "sin datos": 3}
    out.sort(key=lambda f: (orden[f["recomendacion"]], -(f.get("ganancia_bs") or -99999)))
    return {"fecha": HOY.isoformat(), "tc": tc, "supuestos": "pedido de 2 u, courier más barato, aduana 0 %, tax A 7 %, "
            "precio de venta = 5 % debajo de la mediana local, o nuestro precio real de venta de los últimos 90 días si es menor (si no deja 10 % sobre el costo ni Bs 700 por unidad: no traer); orden: ganancia por unidad", "productos": out}


def texto(a):
    L = [f"Analista · {a['fecha']} · dólar {a['tc']} · {a['supuestos']}", ""]
    for f in a["productos"]:
        if f["recomendacion"] == "sin datos":
            L.append(f"- {f['producto']} ({f['condicion']}): sin datos ({', '.join(f['faltan'])})")
            continue
        e = f["escenarios_margen_pct"]
        L.append(f"- {f['producto']} ({f['condicion']}): {f['recomendacion'].upper()} · costo Bs {f['costo_bs']:,} ({f['via']}) · "
                 f"venta sugerida Bs {f['precio_sugerido_bs']:,} · ganancia Bs {f['ganancia_bs']:,}/u · margen {f['margen_pct']} % / recargo {f['recargo_pct']} % · "
                 f"peor caso {e['peor caso']} % · {f['por_que']}".replace(",", "."))
    return "\n".join(L)


def md(a):
    L = [f"# Análisis del Analista ({a['fecha']})", "", f"Dólar {a['tc']} · {a['supuestos']}.",
         "Margen = ganancia / precio de venta · Recargo = ganancia / costo. Escenarios: margen si el dólar sube 3 %, el courier cobra 20 % más, "
         "el precio local baja 10 % o todo junto.", "",
         "| Producto | Cond. | Costo Bs/u | Venta sugerida | Ganancia Bs/u | Margen | Recargo | Dólar +3 % | Courier +20 % | Local −10 % | Peor caso | Recomendación | Falta |",
         "|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for f in a["productos"]:
        if f["recomendacion"] == "sin datos":
            L.append(f"| {f['producto']} | {f['condicion']} | — | — | — | — | — | — | — | — | — | sin datos | {', '.join(f['faltan'])} |")
            continue
        e = f["escenarios_margen_pct"]
        L.append(f"| {f['producto']} | {f['condicion']} | {C.bs(f['costo_bs'])} | {C.bs(f['precio_sugerido_bs'])} | {C.bs(f['ganancia_bs'])} | {f['margen_pct']} % | "
                 f"{f['recargo_pct']} % | {e['dólar +3 %']} % | {e['courier +20 %']} % | {e['local −10 %']} % | {e['peor caso']} % | "
                 f"**{f['recomendacion']}** ({f['por_que']}) | {', '.join(f['faltan']) or '—'} |")
    return "\n".join(L) + "\n"


def vendidas_por_pedido():
    """Unidades vendidas de cada pedido según ventas.csv (02/12: los 7700X vendidos seguían en 'Stock real' porque el pedido
    queda 'entregado'; lo vendido se resta acá, sin tocar pedidos.csv)."""
    v = {}
    for r in C.leer("ventas.csv"):
        if (r.get("estado") or "").lower() == "vendida" and r.get("pedido_id"):
            v[r["pedido_id"]] = v.get(r["pedido_id"], 0) + (num(r.get("cantidad")) or 0)
    return v


def stock_real(a):
    """Sección de stock real: lo comprado en pedidos.csv (costo por unidad todo incluido) contra el precio local de hoy."""
    EXCL = ("vendido", "cancelad", "devuelto", "perdido")
    vendidas = vendidas_por_pedido()
    grupos = {}
    for r in C.leer("pedidos.csv"):
        cant, usd, tcp = num(r.get("cantidad")), num(r.get("precio_usd")), num(r.get("tc")) or a["tc"]
        if not cant or usd is None or not tcp or any(x in (r.get("estado") or "").lower() for x in EXCL):
            continue
        cant -= vendidas.get(r.get("id"), 0)
        if cant <= 0:
            continue
        g = grupos.setdefault(r["producto"], {"u": 0, "bs": 0.0, "ids": []})
        g["u"] += cant
        g["bs"] += cant * (usd + (num(r.get("envio_usd")) or 0)) * tcp
        g["ids"].append(r["id"])
    if not grupos:
        return ""
    L = ["", "## Stock real (pedidos.csv)", "",
         "Costo = lo pagado por unidad con todo incluido (precio + envío × dólar de la compra). Rápido = 10 % de recargo sobre el costo; "
         "sugerido = 5 % bajo la mediana local; de tienda = la mediana local. Nada se ofrece a nadie sin que Santi lo diga.", ""]
    for prod, g in grupos.items():
        costo = g["bs"] / g["u"]
        ref = next((f for f in a["productos"] if f["producto"] == prod and f["condicion"] == "nuevo" and f.get("mejor_local_bs")), None)
        L.append(f"**{prod}: {g['u']:g} u, costo Bs {C.bs(round(costo))} c/u** ({', '.join(g['ids'])}) · "
                 + (f"mediana local Bs {C.bs(ref['mejor_local_bs'])} ({ref['precios_locales']} precios, dólar {a['tc']})" if ref
                    else "sin precio local válido: no se calcula precio de venta"))
        if not ref:   # 02/12: sin precio local (la RTX 4060 usada) se muestra al menos el precio publicado por Santi
            pubs = [num(r.get("precio_bs")) for r in C.leer("publicaciones.csv")
                    if r.get("producto") == prod and r.get("accion") not in ("borrador", "vendida", "eliminada") and num(r.get("precio_bs"))]
            if pubs:
                pv = pubs[-1]
                L.append(f"Precio publicado (publicaciones.csv): Bs {C.bs(pv)} · margen {(pv - costo) / pv * 100:.1f} % · "
                         f"ganancia Bs {C.bs(round((pv - costo) * g['u']))}")
        if ref:
            L += ["", "| Precio | Bs/u | Margen | Ganancia por lote |", "|---|---|---|---|"]
            for nom, pv in (("Rápido (mínimo del cálculo: 10 % de recargo)", math.ceil(costo * 1.10)),
                            ("Sugerido (5 % bajo la mediana)", ref["precio_sugerido_bs"]), ("Tope (de tienda: la mediana)", ref["mejor_local_bs"])):
                L.append(f"| {nom} | {C.bs(pv)} | {(pv - costo) / pv * 100:.1f} % | Bs {C.bs(round((pv - costo) * g['u']))} |")
        L.append("")
    return "\n".join(L)


def segundo_pedido(a):
    """Los 3 mejores candidatos nuevos para el segundo pedido (sin el 7700X, que ya es el primero), por ganancia por unidad (Santi 01/01)."""
    c = [f for f in a["productos"] if f["condicion"] == "nuevo" and f["recomendacion"] in ("traer", "esperar")
         and not f["producto"].startswith("Ryzen 7 7700X") and ((f["escenarios_margen_pct"]["peor caso"] or -1) >= 5 or f["ganancia_bs"] >= C.GANANCIA_GRANDE)]
    c.sort(key=lambda f: -f["ganancia_bs"])
    L = ["", "## Segundo pedido: 3 mejores candidatos (ana-2, ana-4)", "",
         "Solo nuevos, sin el 7700X (ya comprado), ordenados por ganancia por unidad. La decisión es de Santi; nada se compra ni se ofrece.", "",
         "| # | Producto | Costo Bs/u | Plata para 2 u (Bs / USD) | Venta sugerida | Ganancia/u | Margen | Peor caso | Estado |", "|---|---|---|---|---|---|---|---|---|"]
    for i, f in enumerate(c[:3], 1):
        est = "traer" if f["recomendacion"] == "traer" else "esperar: " + ", ".join(f["faltan"] or [f["por_que"]])
        L.append(f"| {i} | {f['producto']} | {C.bs(f['costo_bs'])} | {C.bs(f['costo_bs'] * 2)} / {round(f['costo_bs'] * 2 / a['tc'])} | {C.bs(f['precio_sugerido_bs'])} | {C.bs(f['ganancia_bs'])} | "
                 f"{f['margen_pct']} % | {f['escenarios_margen_pct']['peor caso']} % | {est} |")
    L.append("")
    L.append("Plata = costo por unidad × 2 (pedido por defecto; con 4 u el courier B baja el costo por unidad). "
             "Ojo con el SSD NVMe 2TB: compara siempre la misma gama (el más barato de eBay puede ser Gen3 o sin marca y los locales Gen4 "
             "de marca); mira qué anuncio y qué precios locales usa la tabla de hoy y no lo des por firme sin decidir cuál se compara.")
    return "\n".join(L) + "\n"


PISO_SANTI_7700X = 3000   # piso que fijó Santi el 25/11


def precio_final_7700x(a):
    """ana-3: precio final de venta del 7700X (stock real): piso, sugerido y escalera de bajadas por días."""
    EXCL = ("vendido", "cancelad", "devuelto", "perdido")
    vendidas = vendidas_por_pedido()
    u = bs = 0.0
    for r in C.leer("pedidos.csv"):
        cant, usd, tcp = num(r.get("cantidad")), num(r.get("precio_usd")), num(r.get("tc")) or a["tc"]
        if r.get("producto") != "Ryzen 7 7700X" or not cant or usd is None or not tcp or any(x in (r.get("estado") or "").lower() for x in EXCL):
            continue
        cant -= vendidas.get(r.get("id"), 0)
        if cant <= 0:
            continue
        u += cant
        bs += cant * (usd + (num(r.get("envio_usd")) or 0)) * tcp
    ref = next((f for f in a["productos"] if f["producto"] == "Ryzen 7 7700X" and f["condicion"] == "nuevo" and f.get("mejor_local_bs")), None)
    if not u or not ref:
        return ""
    costo = bs / u
    minimo = math.ceil(costo * 1.10 / 10) * 10   # referencia del cálculo (10 % de recargo)
    piso = max(minimo, PISO_SANTI_7700X)
    # precio que fijó Santi: la última fila de publicaciones.csv publicada con precio (sin ella, el sugerido del script)
    pubs = [num(r.get("precio_bs")) for r in C.leer("publicaciones.csv")
            if r.get("producto") == "Ryzen 7 7700X" and r.get("accion") != "borrador" and num(r.get("precio_bs"))]
    sug = int(pubs[-1]) if pubs else ref["precio_sugerido_bs"]
    escalera = [("Días 0 a 6 (publicar)", sug), ("Días 7 a 13: si no hubo mensajes", sug - 100),
                ("Días 14 a 20: igualar al suelto más barato de Marketplace", sug - 200), ("Días 21 a 27", sug - 300), ("Día 28: piso de Santi, no bajar más", piso)]
    L = ["", "## Precio final de venta del Ryzen 7 7700X (ana-3)", "",
         f"{u:g} u, costo Bs {C.bs(round(costo))} c/u (pedidos.csv, todo incluido). Mediana local Bs {C.bs(ref['mejor_local_bs'])} "
         f"({ref['precios_locales']} precios distintos, un anuncio cuenta una vez). El script sugiere Bs {C.bs(ref['precio_sugerido_bs'])} (5 % bajo la mediana); "
         f"{'el precio publicado es' if pubs else 'el sugerido para publicar es'} Bs {C.bs(sug)}. **Piso de Santi: Bs {C.bs(piso)}** (margen {(piso - costo) / piso * 100:.1f} %): por debajo no se vende. "
         f"El mínimo del cálculo (10 % de recargo) sería Bs {C.bs(minimo)}: no es el piso. La escalera es una sugerencia; la decisión del precio es de Santi.", "",
         "| Cuándo | Precio Bs/u | Margen | Ganancia por lote |", "|---|---|---|---|"]
    for nom, pv in escalera:
        L.append(f"| {nom} | {C.bs(pv)} | {(pv - costo) / pv * 100:.1f} % | Bs {C.bs(round((pv - costo) * u))} |")
    return "\n".join(L) + "\n"


def main():
    a = analizar()
    if "--md" in sys.argv:
        open(os.path.join(DIR, "analisis.md"), "w", encoding="utf-8").write(md(a) + stock_real(a) + precio_final_7700x(a) + segundo_pedido(a))
        print("analisis.md escrito")
    print(json.dumps(a, ensure_ascii=False, indent=1) if "--json" in sys.argv else texto(a))


if __name__ == "__main__":
    main()
