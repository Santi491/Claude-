#!/usr/bin/env python3
"""Tabla de comparación: costo puesto en Cochabamba (eBay + courier) contra precios locales.

Lee vigilar.csv, precios-eeuu.csv y precios-cochabamba.csv y escribe comparacion.md.
Mismos supuestos que la oficina de agentes (artefacto "Importación Cochabamba").

    python3 comparar.py                          # dólar del día de tipo-cambio.csv
    python3 comparar.py --tc 11.88 --aduana 10
"""
import argparse
import csv
import math
import os
import re
from datetime import date, datetime
from zoneinfo import ZoneInfo

DIR = os.path.dirname(os.path.abspath(__file__))
CAJA_EXTERIOR_G = 300           # caja exterior + relleno del courier B
B_USD_KG, B_MIN_KG, B_PASO_KG = 32, 1.0, 0.5
A_USD_UNIDAD = 10
A_TAX_DEF = 0.07                # sales tax del courier A (pendiente de confirmar)
CONVIENE, JUSTO = 0.15, 0.05     # margen sobre el mejor precio local
GANANCIA_GRANDE = 700            # Bs por unidad: desde acá un producto entra aunque el porcentaje sea bajo (Santi 01/01/2027; lo cambia él)


def leer(nombre):
    with open(os.path.join(DIR, nombre), encoding="utf-8") as f:
        return list(csv.DictReader(f))


def courier_b(peso_g, cant):
    kg = max(B_MIN_KG, math.ceil((peso_g * cant + CAJA_EXTERIOR_G) / 1000 / B_PASO_KG - 1e-9) * B_PASO_KG)
    return kg * B_USD_KG / cant, kg


def costo(oferta, peso_g, cant, tc, tax, aduana):
    """Costo puesto por unidad en Bs con el courier más barato."""
    base = float(oferta["precio_usd"]) + float(oferta["envio_usd"] or 0)
    b, kg = courier_b(peso_g, cant)
    a = A_USD_UNIDAD + float(oferta["precio_usd"]) * tax
    envio, via = (a, "A") if a < b else (b, f"B {kg:g} kg")
    return (base + envio + base * aduana) * tc, via


def bs(n):
    return f"{n:,.0f}".replace(",", ".")


def oferta(filas, producto, condicion):
    """La oferta real más reciente de eBay; 'min' elige la más barata entre nuevo y usado."""
    # solo anuncios activos (real o estimado); los "vendido" (ventas completadas, Rastreador eBay) son referencia aparte
    cand = [f for f in filas if f["producto"] == producto and f["precio_usd"] and f.get("tipo") in ("real", "estimado")]
    ult = {}
    for f in sorted(cand, key=lambda f: (f["fecha"], f["tipo"] == "real")):
        ult[f["condicion"]] = f
    # Santi, 10/11: solo cuenta lo que se vio en la última búsqueda de eBay. Si el producto no apareció ese día
    # (se vendió o se agotó), no hay oferta: nada de precios de días anteriores.
    ult = {c: f for c, f in ult.items() if f["fecha"] >= ultima_busqueda(filas, c)}
    if condicion == "min":
        return min(ult.values(), key=lambda f: float(f["precio_usd"]) + float(f["envio_usd"] or 0), default=None)
    return ult.get(condicion)


def ultima_busqueda(filas, condicion):
    """Día de la última búsqueda de eBay de esa condición (cualquier producto)."""
    return max((f["fecha"] for f in filas if f["condicion"] == condicion and f.get("tipo") in ("real", "estimado", "agotado")), default="")


def ultimo_visto(filas, producto, condicion):
    """Último día en que hubo un anuncio de ese producto (para decir "sin oferta hoy, visto el …")."""
    return max((f["fecha"] for f in filas if f["producto"] == producto and f["condicion"] == condicion
                and f.get("tipo") in ("real", "estimado", "agotado")), default="")


def ultimo_link(filas, producto, condicion):
    """Link del último anuncio que se vio (el que se vendió o se agotó): la oficina lo abre al tocar "sin oferta hoy"."""
    fs = [f for f in filas if f["producto"] == producto and f["condicion"] == condicion and f.get("link")
          and f.get("tipo") in ("real", "estimado", "agotado")]
    return max(fs, key=lambda f: (f["fecha"], f.get("tipo") == "agotado"), default={}).get("link", "")


_HASTA = re.compile(r"(?:hasta|vence|v[aá]lid[oa] hasta)\s+(?:el\s+)?(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?|hasta\s+(?:el\s+)?(\d{4})-(\d{2})-(\d{2})", re.I)


def vencida(f, hoy=None):
    """True si la oferta dice hasta cuándo vale y ese día ya pasó (en `vigencia` o `condiciones`; 02/12: las ofertas
    Black Friday de Cyrex "hasta el 29/11" seguían bajando la mediana)."""
    hoy = hoy or datetime.now(ZoneInfo("America/La_Paz")).date()
    m = _HASTA.search(" ".join((f.get("vigencia") or "", f.get("condiciones") or "")))
    if not m:
        return False
    try:
        if m.group(4):
            fin = date(int(m.group(4)), int(m.group(5)), int(m.group(6)))
        else:
            anio = int(m.group(3)) if m.group(3) else int((f.get("fecha") or str(hoy))[:4])
            anio += 2000 if anio < 100 else 0
            fin = date(anio, int(m.group(2)), int(m.group(1)))
            if f.get("fecha") and fin.isoformat() < f["fecha"][:10]:   # "hasta el 05/01" visto en diciembre
                fin = date(anio + 1, fin.month, fin.day)
    except ValueError:
        return False
    return fin < hoy


def locales(filas, producto):
    """Precios de Cochabamba que cuentan (sin otras ciudades, anuncios de otro modelo ni ofertas vencidas)."""
    return [f for f in filas if f["producto"] == producto and "no cuenta" not in f["estado"]
            and not any(c in f["fuente"] for c in ("La Paz", "Santa Cruz")) and not vencida(f)]


def venta_real(producto, dias=90):
    """A cuánto vendimos de verdad este producto (mediana por unidad de los últimos 90 días) o None si no lo vendimos.
    Santi 01/01/2027: los avisos usan nuestro precio real, no solo lo que piden las tiendas (el kit salió en 5.850 con una mediana de 7.460)."""
    hoy, p = datetime.now(ZoneInfo("America/La_Paz")).date(), []
    for v in (leer("ventas.csv") if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "ventas.csv")) else []):
        if v.get("producto") != producto or not (v.get("estado") or "vendida").lower().startswith("vendid"):
            continue
        try:
            if (hoy - date.fromisoformat(v["fecha"][:10])).days <= dias:
                p += [float(str(v["precio_bs"]).replace(",", "."))] * max(1, int(float(v.get("cantidad") or 1)))
        except (TypeError, ValueError):
            continue
    p.sort()
    return None if not p else p[len(p) // 2] if len(p) % 2 else (p[len(p) // 2 - 1] + p[len(p) // 2]) / 2


def cambio_local(filas, producto, hoy=None, dias=14):
    """Cómo se movió el precio de Cochabamba: {"pct", "tiendas", "antes", "ahora", "detalle"} o None si no alcanza.
    Compara cada tienda CONSIGO MISMA (su último precio de las 2 últimas semanas contra el que tenía en las 6 anteriores), porque
    la mediana general también se mueve cuando aparece una tienda más cara o más barata. Hacen falta 2 tiendas (Santi 01/01/2027, idea 21)."""
    hoy = hoy or datetime.now(ZoneInfo("America/La_Paz")).date()
    por = {}
    for f in locales(filas, producto):
        est = (f.get("estado") or "").lower()
        try:
            p, d = float(f["precio_bs"]), (hoy - date.fromisoformat(f["fecha"][:10])).days
        except (TypeError, ValueError):
            continue
        # un mayorista, un usado o un anuncio suelto de Marketplace no dicen si la MISMA cosa bajó
        if d < 0 or d > dias + 42 or any(x in est for x in ("usado", "agotado", "viejo")) or "marketplace" in (f.get("fuente") or "").lower() \
                or re.search(r"mayor|docena|por cantidad", f.get("condiciones") or "", re.I):
            continue
        t = (f.get("fuente") or "").split("(")[0].strip()
        por.setdefault(t, {}).setdefault("ahora" if d <= dias else "antes", []).append((f["fecha"], p))
    det = [(t, max(x["antes"])[1], max(x["ahora"])[1]) for t, x in por.items() if "antes" in x and "ahora" in x]
    if len(det) < 2:
        return None
    med = lambda v: (sorted(v)[(len(v) - 1) // 2] + sorted(v)[len(v) // 2]) / 2
    return {"pct": round((med([b / a for _, a, b in det]) - 1) * 100, 1) + 0.0, "tiendas": len(det),
            "antes": round(med([a for _, a, _ in det])), "ahora": round(med([b for _, _, b in det])),
            "detalle": [{"tienda": t, "antes": a, "ahora": b} for t, a, b in sorted(det, key=lambda x: x[2] / x[1])]}


def precio_venta(mediana, real=None, lx=1.0):
    """Precio de venta de los cálculos: 5 % debajo de la mediana local, y nunca más que lo que ya conseguimos nosotros."""
    return math.floor(min(mediana * 0.95, real or float("inf")) * lx / 10) * 10


def veredicto(m, g=0):
    return "conviene" if m >= CONVIENE or g >= GANANCIA_GRANDE else "justo" if m >= JUSTO else "no conviene"


def tabla(vigilar, eeuu, cbba, condicion, a):
    filas, detalle, sin = [], [], []
    for v in vigilar:
        prod, peso = v["producto"], float(v["peso_g_con_caja"])
        of, loc = oferta(eeuu, prod, condicion), locales(cbba, prod)
        if not of or not loc:
            falta = " y ".join(x for x, ok in (("eBay " + condicion, of), ("Cochabamba", loc)) if not ok)
            sin.append(f"- **{prod}**: falta precio de {falta}")
            continue
        c2, via2 = costo(of, peso, 2, a.tc, a.tax, a.aduana)
        c4, via4 = costo(of, peso, 4, a.tc, a.tax, a.aduana)
        mejor = min(loc, key=lambda f: float(f["precio_bs"]))
        p = float(mejor["precio_bs"])
        g2, g4 = p - c2, p - c4
        est = "" if of["tipo"] == "real" else " (est.)"
        usd = float(of["precio_usd"]) + float(of["envio_usd"] or 0)
        filas.append((g2 / p, f"| {prod} | [{usd:,.2f}]({of['link']}){est} | {bs(c2)} ({via2}) | {bs(c4)} ({via4}) "
                              f"| {bs(p)} | {bs(g2)} ({g2 / p:.0%}) | {bs(g4)} ({g4 / p:.0%}) | {veredicto(g2 / p, g2)} |"))
        lineas = []
        for f in sorted(loc, key=lambda f: float(f["precio_bs"])):
            pl = float(f["precio_bs"])
            link = f" · [ver]({f['link']})" if f["link"] else ""
            lineas.append(f"| {f['fuente']}{link} | {f['estado']} | {bs(pl)} | {bs(pl - c2)} ({(pl - c2) / pl:.0%}) | {f['fecha']} |")
        detalle.append(f"### {prod}\neBay {of['condicion']}: USD {usd:,.2f} con envío en EE.UU. ({of['fuente']}, {of['fecha']}). "
                       f"Costo puesto: **Bs {bs(c2)}**/u en pedido de 2, **Bs {bs(c4)}**/u en pedido de 4.\n\n"
                       "| Vendedor en Cochabamba | Estado | Precio Bs | Ganancia por u (2 u) | Fecha |\n|---|---|---|---|---|\n"
                       + "\n".join(lineas) + "\n")
    filas.sort(reverse=True)
    return [r for _, r in filas], detalle, sin


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tc", type=float, default=None, help="Bs por USD (por defecto: el último 'usado' de tipo-cambio.csv)")
    ap.add_argument("--tax", type=float, default=7, help="sales tax del courier A, %%")
    ap.add_argument("--aduana", type=float, default=0, help="aduana boliviana, %% del valor")
    a = ap.parse_args()
    a.tax, a.aduana = a.tax / 100, a.aduana / 100
    if a.tc is None:
        tcs = [f for f in leer("tipo-cambio.csv") if f["usado"]]
        a.tc = float(max(tcs, key=lambda f: f["fecha"])["usado"]) if tcs else 11.90

    vigilar, eeuu, cbba = leer("vigilar.csv"), leer("precios-eeuu.csv"), leer("precios-cochabamba.csv")
    cbba = [f for f in cbba if (f.get("precio_bs") or "").strip()]   # "agotado" sin precio: no entra en los cálculos
    enc = ("| Producto | eBay USD | Costo puesto 2 u (Bs/u) | Costo puesto 4 u (Bs/u) | Mejor local Bs "
           "| Ganancia 2 u | Ganancia 4 u | Estado |\n|---|---|---|---|---|---|---|---|")
    nuevo, detalle, sin = tabla(vigilar, eeuu, cbba, "nuevo", a)
    usado, _, _ = tabla(vigilar, eeuu, cbba, "usado", a)

    out = [
        f"# Comparación EE.UU. → Cochabamba ({datetime.now(ZoneInfo('America/La_Paz')).date().isoformat()})", "",
        f"Tipo de cambio **{a.tc:.2f} Bs/USD** · Courier B: USD {B_USD_KG}/kg, mínimo {B_MIN_KG:g} kg, saltos de {B_PASO_KG:g} kg, "
        f"+ {CAJA_EXTERIOR_G} g de caja exterior · Courier A: USD {A_USD_UNIDAD}/u + {a.tax:.0%} tax · "
        f"Aduana: {a.aduana:.0%}{' (incluida en los dos couriers)' if not a.aduana else ' extra'}.",
        f"Estado sobre el **mejor precio local** y pedido de 2: conviene ≥ {CONVIENE:.0%} o ≥ Bs {GANANCIA_GRANDE} por unidad, justo {JUSTO:.0%}–{CONVIENE:.0%}, "
        f"no conviene < {JUSTO:.0%}. Los precios de Marketplace son lo que piden los vendedores.", "",
        "## eBay nuevo", "", enc, *nuevo, "",
        "## eBay usado (mejor caso: se compara contra precios locales de nuevos)", "", enc, *usado, "",
        "## Detalle por vendedor (eBay nuevo)", "", *detalle,
        "## Sin comparación todavía (eBay nuevo)", "", *sin, "",
        "_Generado con `python3 comparar.py`._",
    ]
    with open(os.path.join(DIR, "comparacion.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    print("\n".join(out))


if __name__ == "__main__":
    main()
