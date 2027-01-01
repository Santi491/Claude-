#!/usr/bin/env python3
"""El plan de venta día por día (Santi, 01/01/2027): cada producto en stock tiene su recomendación del Gerente, sin límite de días.

    python3 plan_venta.py ver                      # los números de cada producto en stock y las recomendaciones sin resultado
    python3 plan_venta.py anotar "<producto>" <accion> "<qué hacer>" "<por qué, con el dato>" [--precio 4950]
    python3 plan_venta.py resultado <id> "<qué pasó>" [--hecha]

accion: esperar | contestar | precio | anuncio | grupos | renovar | tienda | otro. Con `precio` va --precio y nunca bajo el piso.
Santi contesta desde la app (estado propuesta → aceptada o descartada). Las filas nunca se borran.
"""
import csv
import io
import json
import os
import re
import sys

import horas

DIR = os.path.dirname(os.path.abspath(__file__))
RUTA = os.path.join(DIR, "plan-venta.csv")
ACCIONES = ("esperar", "contestar", "precio", "anuncio", "grupos", "renovar", "tienda", "otro")
ESTADOS = ("propuesta", "aceptada", "descartada", "hecha")
COLS = ["id", "fecha", "hora", "producto", "dia", "texto", "por_que", "accion", "precio", "estado", "decision", "resultado"]


def leer():
    if not os.path.exists(RUTA):
        return []
    with open(RUTA, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def escribir(filas):
    s = io.StringIO()
    w = csv.DictWriter(s, COLS, lineterminator="\n")
    w.writeheader()
    w.writerows(filas)
    with open(RUTA, "w", encoding="utf-8", newline="") as f:
        f.write(s.getvalue())


def planes():
    with open(os.path.join(DIR, "app", "datos-app.json"), encoding="utf-8") as f:
        return json.load(f).get("plan_venta") or []


def anotar(producto, accion, texto, por_que, precio=None):
    p = next((x for x in planes() if x["producto"] == producto), None)
    if not p:
        raise SystemExit(f"'{producto}' no está en stock. En stock: {', '.join(x['producto'] for x in planes()) or 'nada'} (corre antes oficina/generar.py)")
    if accion not in ACCIONES:
        raise SystemExit("accion: " + " | ".join(ACCIONES))
    if not texto.strip() or not re.search(r"\d", por_que):
        raise SystemExit("Falta qué hacer, o el porqué no trae ningún dato (un número).")
    if (accion == "precio") != (precio is not None):
        raise SystemExit("--precio va siempre y solo con la acción precio")
    if precio is not None and p.get("piso") and precio < p["piso"]:
        raise SystemExit(f"Bs {precio:g} está debajo del piso ({p['piso']:g}): eso solo lo decide Santi")
    filas, (hoy, hora) = leer(), horas.ahora().strftime("%Y-%m-%d %H:%M").split()
    n = max([int(f["id"]) for f in filas if f["id"].isdigit()], default=0) + 1
    filas.append({"id": str(n), "fecha": hoy, "hora": hora, "producto": producto, "dia": str(p["dia"]), "texto": texto.strip(), "por_que": por_que.strip(),
                  "accion": accion, "precio": f"{precio:g}" if precio is not None else "", "estado": "propuesta", "decision": "", "resultado": ""})
    escribir(filas)
    print(f"Anotada la {n}: {producto}, día {p['dia']}")


def resultado(i, texto, hecha=False):
    filas = leer()
    f = next((x for x in filas if x["id"] == i), None)
    if not f:
        raise SystemExit(f"no existe la recomendación {i}")
    f["resultado"] = texto.strip()
    if hecha:
        f["estado"] = "hecha"
    escribir(filas)
    print(f"Resultado de la {i} anotado")


def ver():
    for p in planes():
        print(f"\n{p['producto']} · día {p['dia']} · {p['stock']} en stock · anuncio Bs {p['precio'] or 0:g} · piso {p['piso'] or 0:g} · costó {p['costo'] or 0:g}")
        for d in p.get("diario", [])[:7]:
            x = [f"clics {d['clics']}" if d.get("clics") is not None else "", f"chats {d['mensajes']}" if d.get("mensajes") is not None else ""] + d.get("hechos", [])
            print(f"  día {d['dia']} ({d['fecha'][8:]}/{d['fecha'][5:7]}): " + "; ".join(t for t in x if t))
            if d.get("rec"):
                print(f"      dijiste: {d['rec']['texto']} [{d['rec']['estado'] or 'sin respuesta'}]")
    faltan = [f for f in leer() if not f["resultado"] and f["estado"] != "descartada"]
    if faltan:
        print("\nSin resultado anotado: " + "; ".join(f"{f['id']} ({f['fecha']}, {f['estado']}): {f['texto'][:70]}" for f in faltan))


if __name__ == "__main__":
    a = sys.argv[1:]
    precio = None
    if "--precio" in a:
        k = a.index("--precio")
        precio = float(a[k + 1].replace(",", "."))
        del a[k:k + 2]
    hecha = "--hecha" in a
    a = [x for x in a if x != "--hecha"]
    if a[:1] == ["anotar"] and len(a) == 5:
        anotar(*a[1:], precio=precio)
    elif a[:1] == ["resultado"] and len(a) == 3:
        resultado(a[1], a[2], hecha)
    elif a[:1] in ([], ["ver"]):
        ver()
    else:
        raise SystemExit(__doc__)
