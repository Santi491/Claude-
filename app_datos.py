#!/usr/bin/env python3
"""Datos de la app de iPhone de Cargo Brothers (Santi, 18/11).

Arma app/datos-app.json, un resumen chico de la oficina para la app nativa (app-ios/), que lo lee desde GitHub.
Sale SOLO de oficina/datos.js (que ya pasó el filtro de privacidad de la oficina) y de analista.py --json:
nunca guías, números de pedido, direcciones, teléfonos ni nombres de personas. Lo corre oficina/generar.py al final.

    python3 app_datos.py
"""
import csv
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import comparar
import finanzas

DIR = os.path.dirname(os.path.abspath(__file__))
SALIDA = os.path.join(DIR, "app", "datos-app.json")
sys.path.insert(0, DIR)

ETAPAS = ["comprado", "enviado", "en bodega del courier", "en camino a Santa Cruz",
          "en camino a Cochabamba", "en Cochabamba", "entregado"]
NOMBRES = {"gerente": "Gerente", "wa": "WhatsApp", "mkt": "Marketplace", "ebay": "Rastreador eBay", "ana": "Analista",
           "pedidos": "Pedidos", "fin": "Finanzas", "dem": "Analista de demanda", "nube": "Informe diario",
           "local": "Oficina", "cat": "Catálogos"}


def leer_oficina():
    txt = open(os.path.join(DIR, "oficina", "datos.js"), encoding="utf-8").read()
    return json.loads(txt[txt.index("{"):txt.rstrip().rstrip(";").rindex("}") + 1])


def num(x):
    try:
        return float(str(x).replace(",", "."))
    except (TypeError, ValueError):
        return None


def analisis():
    try:
        out = subprocess.run([sys.executable, os.path.join(DIR, "analista.py"), "--json"], capture_output=True,
                             text=True, cwd=DIR, timeout=120).stdout
        return json.loads(out).get("productos", [])
    except Exception:  # noqa: BLE001
        return []


def etapa_idx(estado):
    e = (estado or "").lower()
    for i, n in reversed(list(enumerate(ETAPAS))):
        if e.startswith(n.lower()):
            return i
    return 0


def leer_csv(nombre):
    ruta = os.path.join(DIR, nombre)
    if not os.path.exists(ruta):
        return []
    return list(csv.DictReader(open(ruta, encoding="utf-8-sig")))


def extras(D, caz):
    """Lo que usan las pantallas de cada agente, la calculadora y la venta (Santi, 18/11)."""
    import comparar as C
    topes = {t["producto"]: t for t in caz.get("topes", [])}
    cats = {p["name"]: p.get("cat", "") for p in D.get("productos", [])}
    vig = []
    for v in leer_csv("vigilar.csv"):
        t = topes.get(v["producto"], {})
        vig.append({"producto": v["producto"], "cat": cats.get(v["producto"], ""),
                    "peso_g": num(v.get("peso_g_con_caja")) or 350, "mediana_bs": t.get("mediana_bs"), "tope_usd": t.get("tope_usd"),
                    "venta_real_bs": comparar.venta_real(v["producto"])})
    # historial de precios por producto (de historial/historial.csv): último mes
    hist = {}
    for f in leer_csv("historial/historial.csv"):
        hist.setdefault(f["Producto"], []).append({"fecha": f["Fecha"], "nuevo": num(f.get("eBay nuevo USD")),
                                                    "usado": num(f.get("eBay usado USD")),
                                                    "mkt": num(f.get("Marketplace Bs")), "tienda": num(f.get("Tiendas Bs"))})
    hist = {k: sorted(v, key=lambda x: x["fecha"])[-45:] for k, v in hist.items()}
    # precios de Cochabamba de cada producto (lo que ve la oficina): para la competencia en la venta
    locales = {}
    for p in D.get("productos", []):
        locales[p["name"]] = [{"bs": l.get("bs"), "src": l.get("src", ""), "vendedor": l.get("vendedor", ""),
                               "estado": l.get("estado", ""), "fecha": l.get("fecha", ""), "url": l.get("url", ""),
                               "cuenta": "no cuenta" not in (l.get("estado") or "")} for l in p.get("local", [])]
    met = (D.get("metricas") or [{}])[-1]
    ag = D.get("agenda") or {}
    whatsapp = {
        "tiendas_total": num(met.get("tiendas_total")), "contactadas_7d": num(met.get("tiendas_contactadas_7d")),
        "respondieron_7d": num(met.get("tiendas_respondieron_7d")), "tasa_7d": num(met.get("tasa_respuesta_7d")),
        "lista_pedida": ag.get("lista_pedida"), "lista_faltan": len(ag.get("lista_completa") or []),
        "seguimiento": [x["tienda"] for x in ag.get("seguimiento") or []],
        "responder": [x["tienda"] for x in ag.get("responder") or []],
        "frias": len(ag.get("frias") or []), "respondieron": len(ag.get("respondieron") or []),
        "serie": [{"fecha": m["fecha"], "nuevos": num(m.get("chats_nuevos")) or 0, "respuestas": num(m.get("respuestas")) or 0,
                   "con_precio": num(m.get("respuestas_con_precio")) or 0} for m in (D.get("metricas") or [])[-21:]],
    }
    dem = D.get("demanda") or {}
    demanda = [{"producto": d["producto"], "anuncios": d.get("anuncios_prom"), "nuevos": d.get("nuevos"),
                "desaparecidos": d.get("desaparecidos"), "precio_bs": d.get("precio_ultimo_bs"),
                "tendencia": d.get("tendencia_precio"), "lectura": d.get("lectura", ""), "puntaje": d.get("puntaje")}
               for d in dem.get("productos", []) if d.get("vigilado")]
    docs = [{"titulo": d.get("titulo", ""), "tipo": d.get("tipo", ""), "fecha": d.get("fecha", ""), "url": d.get("url", ""),
             "carpeta": d.get("carpeta", "")} for d in D.get("documentos", []) if d.get("url")]
    docs.sort(key=lambda d: d["fecha"], reverse=True)
    informes = sorted([{"fecha": i["fecha"], "tipo": i.get("tipo", ""), "url": i.get("url", "")}
                       for i in D.get("informes_gerente", []) if i.get("url")], key=lambda i: i["fecha"], reverse=True)
    memoria = [{"id": m["id"], "tipo": m.get("tipo", ""), "resumen": m.get("resumen", ""), "vence": m.get("vence", ""),
                "fecha": m.get("fecha", "")} for m in D.get("memoria", []) if m.get("estado") == "abierta"]
    chat = [{"id": c["id"], "fecha": c["fecha"], "hora": c.get("hora", ""), "de": c["de"], "para": c["para"],
             "texto": c.get("texto", "")} for c in D.get("chat", [])[-150:]]
    salud14 = (D.get("salud") or {}).get("semana") or []
    fin = D.get("finanzas", {})
    fin_prod = [{"producto": p["producto"], "comprado": p.get("comprado"), "en_camino": p.get("en_camino"),
                 "en_stock": p.get("en_stock"), "vendido": p.get("vendido"), "costo_unitario_bs": p.get("costo_unitario_bs"),
                 "ganancia_bs": p.get("ganancia_bs")} for p in fin.get("productos", [])]
    rec = [r for r in leer_csv("recomendaciones.csv")]
    if rec:
        ult = max(r["fecha"] + " " + r.get("hora", "") for r in rec)
        rec = [{"texto": r["texto"], "por_que": r.get("por_que", ""), "accion": r.get("accion", "")}
               for r in rec if r["fecha"] + " " + r.get("hora", "") == ult]
        rec_cuando = ult
    else:
        rec_cuando = ""
    # ---------- ventas: clientes potenciales, nuestros anuncios y tiendas (Santi, 18/11) ----------
    clientes = [{"tienda": c["tienda"], "grupo": c.get("grupo", ""), "prioridad": c.get("prioridad", ""),
                 "por_que": c.get("por_que", ""), "productos": c.get("productos_interes", ""),
                 "precio_ref_bs": num(c.get("precio_referencia_bs")), "proximo_paso": c.get("proximo_paso", ""),
                 "actualizado": c.get("actualizado", "")} for c in leer_csv("clientes-potenciales.csv")]
    publicaciones = [{k: f.get(k, "") for k in ("fecha", "hora", "producto", "pedido_id", "accion", "precio_bs", "cantidad", "titulo",
                                                "clics", "mensajes", "notas")} for f in leer_csv("publicaciones.csv")]
    msj = leer_csv("mensajes.csv")
    pcb = leer_csv("precios-cochabamba.csv")
    cli = {c["tienda"].lower(): c for c in clientes}
    frias = {(x.get("tienda") if isinstance(x, dict) else str(x)) for x in (ag.get("frias") or [])}
    tiendas = []
    for t in leer_csv("tiendas-cochabamba.csv"):   # sin teléfono, dirección ni notas (pueden traer números)
        n = t["tienda"]
        mm = [m for m in msj if m.get("tienda") == n]
        pr = [{"fecha": x["fecha"], "producto": x["producto"], "precio_bs": num(x.get("precio_bs")), "estado": x.get("estado", "")}
              for x in pcb if (x.get("fuente") or "").lower().startswith(n.lower()) and num(x.get("precio_bs"))]
        c = cli.get(n.lower(), {})
        tiendas.append({"id": t.get("id", ""), "tienda": n, "ciudad": t.get("ciudad", ""), "estado": t.get("estado_contacto", ""),
                        "vende": t.get("vende_componentes", ""), "ultima": t.get("ultima_consulta", ""),
                        "enviados": sum(1 for m in mm if m.get("direccion") == "enviado"),
                        "recibidos": sum(1 for m in mm if m.get("direccion") == "recibido"),
                        "con_precio": sum(1 for m in mm if (m.get("con_precio") or "").startswith("s")),
                        "ultimo_mensaje": max((m["fecha"] for m in mm), default=""),
                        "lista": any((m.get("nota") or "").lower().startswith("lista completa") for m in mm if m.get("direccion") == "enviado"),
                        "fria": n in frias,
                        "grupo": c.get("grupo", ""), "precios": sorted(pr, key=lambda x: x["fecha"], reverse=True)[:12]})
    # ---------- documentos para leer dentro de la app ----------
    import glob
    inf_nube = [{"fecha": os.path.basename(f)[:10], "ruta": "informes/" + os.path.basename(f)}
                for f in sorted(glob.glob(os.path.join(DIR, "informes", "20??-??-??.md")), reverse=True)[:30]]
    catalogos = [{"fecha": c["fecha"], "tienda": c["tienda"], "canal": c.get("canal", ""), "formato": c.get("formato", ""),
                  "descripcion": c.get("descripcion", ""), "productos": c.get("productos", ""), "precios": c.get("precios_anotados", ""),
                  "ruta": ("oficina/" + c["archivo"]) if c.get("archivo") and os.path.exists(os.path.join(DIR, "oficina", c["archivo"])) else ""}
                 for c in leer_csv("catalogos.csv")]
    catalogos.sort(key=lambda c: c["fecha"], reverse=True)
    capturas = [{"fecha": c["fecha"], "hora": c.get("hora", ""), "agente": c.get("agente", ""), "descripcion": c.get("descripcion", ""),
                 "ruta": "oficina/" + c["archivo"]} for c in leer_csv("oficina/capturas.csv")
                if c.get("archivo") and os.path.exists(os.path.join(DIR, "oficina", c["archivo"])) and c.get("agente") != "wa"]
    capturas.sort(key=lambda c: c["fecha"] + c["hora"], reverse=True)
    # ---------- decisiones ya tomadas (vista "Decididas"), últimos 30 días ----------
    hace30 = (datetime.now(ZoneInfo("America/La_Paz")) - timedelta(days=30)).strftime("%Y-%m-%d")
    decididas = []
    for f in D.get("plan", []):
        if f.get("estado") in ("aprobado", "rechazado", "hecho") and (f.get("fecha_propuesta") or f.get("fecha_para", "")) >= hace30:
            decididas.append({"tipo": "plan", "ref": f["id"], "agente": f.get("agente", ""), "titulo": f.get("tarea", ""),
                              "estado": f["estado"], "decision": f.get("decision", ""), "fecha": f.get("fecha_para", "")})
    for f in D.get("ideas", []):
        if f.get("estado") in ("aprobada", "rechazada", "hecha"):
            decididas.append({"tipo": "idea", "ref": str(f["id"]), "agente": f.get("agente", ""), "titulo": f.get("idea", ""),
                              "estado": f["estado"], "decision": f.get("decision", ""), "fecha": f.get("fecha", "")})
    for f in D.get("necesidades_resueltas", []):
        if (f.get("resuelto") or "")[:10] >= hace30:
            decididas.append({"tipo": "necesidad", "ref": str(f["id"]), "agente": f.get("agente", ""), "titulo": f.get("necesita", ""),
                              "estado": "resuelta", "decision": f.get("resuelto", ""), "fecha": f.get("fecha", "")})
    decididas.sort(key=lambda d: d["fecha"], reverse=True)
    # ---------- la libreta del Gerente completa (abiertas y cerradas) ----------
    libreta = [{"id": m["id"], "fecha": m.get("fecha", ""), "tipo": m.get("tipo", ""), "fuente": m.get("fuente", ""),
                "resumen": m.get("resumen", ""), "vence": m.get("vence", ""), "estado": m.get("estado", ""), "cerrado": m.get("cerrado", "")}
               for m in D.get("memoria", [])]
    # ---------- estado de cuenta: cada precio que cambió (últimos 400 movimientos) ----------
    movimientos = [{"fecha": m["fecha"], "tipo": m.get("tipo", ""), "producto": m.get("producto", ""), "concepto": m.get("concepto", ""),
                    "detalle": (m.get("detalle") or "")[:140], "valor": m.get("valor"), "antes": m.get("antes"), "moneda": m.get("moneda", "")}
                   for m in D.get("movimientos", [])][-400:]
    # ---------- tabla completa de productos (como la de la oficina) ----------
    tabla = []
    for p in D.get("productos", []):
        def tot(o):
            return round((o.get("usd") or 0) + (o.get("ship") or 0), 2) if o and o.get("usd") else None
        cuentan = [l for l in p.get("local", []) if l.get("bs") and "no cuenta" not in (l.get("estado") or "")]
        mk = [l["bs"] for l in cuentan if l.get("src") == "mkt"]
        ti = [l["bs"] for l in cuentan if l.get("src") != "mkt"]
        tabla.append({"producto": p["name"], "cat": p.get("cat", ""), "peso_g": p.get("g") or 350,
                      "nuevo_usd": tot(p.get("nw")), "usado_usd": tot(p.get("us")),
                      "mkt_bs": min(mk) if mk else None, "tienda_bs": min(ti) if ti else None,
                      "nuevo_link": (p.get("nw") or {}).get("url", ""), "usado_link": (p.get("us") or {}).get("url", "")})
    # ---------- sincronización ----------
    ses = leer_csv("sesiones.csv")
    rondas = [x for x in ses if "ronda" in (x.get("tipo") or "") and x.get("fin")]
    publ = [a for a in D.get("actividad", []) if a.get("agente") == "local" and "publicad" in (a.get("texto") or "").lower()]
    sinc = {"ultima_ronda": (f"{rondas[-1]['fecha']} {rondas[-1].get('fin', '')}" if rondas else ""),
            "ultima_ronda_quien": rondas[-1].get("quien", "") if rondas else "",
            "oficina_publicada": (f"{publ[-1]['fecha']} {publ[-1].get('hora', '')}" if publ else ""),
            "armado_por": "GitHub (automático)" if os.environ.get("GITHUB_ACTIONS") else "una ronda o sesión",
            "armado": datetime.now(ZoneInfo("America/La_Paz")).strftime("%Y-%m-%d %H:%M")}
    # ---------- gráficos (Santi, 20/11): ventas y anuncios por día de Marketplace por producto ----------
    ventas = [{"fecha": v["fecha"], "producto": v["producto"], "cantidad": num(v.get("cantidad")) or 1, "precio_bs": num(v.get("precio_bs")),
               "canal": v.get("canal", ""), "pedido_id": v.get("pedido_id", ""), "estado": v.get("estado", "") or "vendida",
               "cobrado_bs": num(v.get("cobrado_bs")), "comision_bs": num(v.get("comision_bs")),
               "ref": v.get("id") or f"fila-{i}", "unidades": v.get("unidades") or "", "ciudad": v.get("ciudad") or ""}
              for i, v in enumerate(leer_csv("ventas.csv"), 1) if v.get("fecha")]
    dserie = {}
    for f in leer_csv("demanda.csv"):
        if (f.get("fuente") or "marketplace") == "marketplace" and (f.get("ciudad") or "Cochabamba") == "Cochabamba":
            dserie.setdefault(f["producto"], []).append({"fecha": f["fecha"], "anuncios": num(f.get("anuncios")) or 0,
                                                         "nuevos": num(f.get("nuevos")) or 0, "desaparecidos": num(f.get("desaparecidos")) or 0,
                                                         "min_bs": num(f.get("precio_min_bs")), "med_bs": num(f.get("precio_med_bs"))})
    dserie = {k: sorted(v, key=lambda x: x["fecha"])[-60:] for k, v in dserie.items()}
    return {
        "ventas": ventas, "demanda_serie": dserie,
        "decididas": decididas[:120], "libreta": libreta, "movimientos": movimientos, "tabla": tabla, "sincronizacion": sinc,
        "clientes": clientes, "publicaciones": publicaciones, "tiendas": tiendas,
        "informes_nube": inf_nube, "catalogos": catalogos, "capturas": capturas[:30],
        "vendedores": vendedores(), "cambio_local": cambios_locales(vig),
        "auditor": hallazgos(), "perdidas": perdidas(vig), "temporadas": temporadas(vig, ventas),
        "vigilar": vig, "historial": hist, "locales": locales, "whatsapp": whatsapp, "demanda": demanda,
        "documentos": docs[:40], "informes": informes[:30], "memoria": memoria, "chat": chat, "salud14": salud14,
        "finanzas_productos": fin_prod, "recomendaciones": rec, "recomendaciones_cuando": rec_cuando,
        "constantes": {"b_usd_kg": C.B_USD_KG, "b_min_kg": C.B_MIN_KG, "b_paso_kg": C.B_PASO_KG,
                       "caja_g": C.CAJA_EXTERIOR_G, "a_usd": C.A_USD_UNIDAD, "a_tax": C.A_TAX_DEF},
    }


# ---------- Plan de venta (CLAUDE.md, "Plan de venta", Santi 27/11) ----------
# Piso y arranque que fijó Santi por producto (CLAUDE.md); si cambia, se corrige acá y en CLAUDE.md.
PISOS = {"RTX 4060 8GB": {"arranque": 5190, "piso": 4950}, "Ryzen 7 7700X": {"piso": 3050},
         "Corsair Vengeance RGB DDR5 32GB (2x16) 6000": {"arranque": 6400, "piso": 5890}}  # kits: Santi 28/12
PASOS_VENTA = [
    (1, "Publicar", "Marketplace, al menos 10 grupos de Facebook de PC, el grupo de WhatsApp y el estado de André, al precio de arranque."),
    (2, "Revisar", "Pocos clics: más grupos de PC. Muchos clics y ningún mensaje: precio por 2 unidades y frases de confianza (sellado, entrega en mano)."),
    (3, "Primer escalón", "Bajar el primer escalón de precio (lo apruebas tú) y proponer el anuncio pagado de USD 2 por día durante 3 días."),
    (4, "Anuncio pagado", "Sigue el anuncio pagado (lo pagas tú; los agentes lo dejan listo)."),
    (5, "Segundo escalón", "Segundo escalón de precio y oferta al por mayor a las tiendas que ya hablaron contigo."),
    (6, "Piso y cierre", "Llegar al piso y cerrar: escribir a todos los que preguntaron, oferta con fecha límite, sumar pasta térmica o probarlo."),
    (7, "Cerrar", "Cerrar con la mejor oferta igual o mayor al piso, o con una tienda."),
    (8, "Renovar", "Renovar el anuncio (Facebook deja recién a los 7 días); lo que sobre va a una tienda o a consignación."),
]


def plan_venta(pedidos, ventas, publicaciones, hoy):
    """Un bloque por producto con unidades en Cochabamba sin vender: día del plan, qué toca, precios y su historia."""
    out = []
    reales = [p for p in pedidos if not p["prueba"]]
    for prod in sorted({p["producto"] for p in reales}):
        ped = [p for p in reales if p["producto"] == prod]
        en_cbba = sum(p["cantidad"] for p in ped if p["etapa"] >= 5)
        vendidas = sum(v["cantidad"] for v in ventas if v["producto"] == prod and v["estado"] == "vendida")
        stock = int(en_cbba - vendidas)
        if stock <= 0:
            continue
        pubs = sorted([x for x in publicaciones if x["producto"].split(" (")[0] == prod.split(" (")[0]], key=lambda x: x["fecha"] + x["hora"])
        pub1 = next((x["fecha"] for x in pubs if x["accion"] == "publicada"), None)
        dia1 = pub1 or min((p["actualizado"][:10] for p in ped if p["etapa"] >= 6), default=None)
        if not dia1:
            continue
        dia = (datetime.strptime(hoy, "%Y-%m-%d") - datetime.strptime(dia1, "%Y-%m-%d")).days + 1
        precios = []
        for x in pubs:
            v = num(x.get("precio_bs"))
            if v and (not precios or precios[-1]["precio"] != v):
                precios.append({"fecha": x["fecha"], "precio": v, "accion": x["accion"]})
        costo = [costo_pedido(p["id"]) for p in ped if costo_pedido(p["id"])]
        diario = diario_venta(prod, dia1, hoy, pubs, [v for v in ventas if v["producto"] == prod])
        pisos = PISOS.get(prod, {})
        out.append({
            "producto": prod, "diario": diario, "dia1": dia1, "dia": dia, "stock": stock,
            "precio": precios[-1]["precio"] if precios else None, "precios": precios,
            "piso": pisos.get("piso"), "arranque": pisos.get("arranque") or (precios[0]["precio"] if precios else None),
            "costo": round(sum(costo) / len(costo)) if costo else None,
            "pasos": [{"dia": n, "titulo": t, "texto": x} for n, t, x in PASOS_VENTA],
        })
    return out


def _clave(prod):
    """La palabra que identifica al producto en un texto: RTX 4060 8GB → 4060, Ryzen 7 7700X → 7700X, Corsair … 6000 → Corsair."""
    if prod.startswith("Corsair"):
        return "Corsair|DDR5|kits?"
    if prod.startswith("RTX"):
        return "RTX|" + prod.split()[1]
    return next((w for w in prod.split() if len(w) >= 4 and any(c.isdigit() for c in w)), prod)


def diario_venta(prod, dia1, hoy, pubs, ventas):
    """Un espacio por día del plan (Santi 01/01/2027), del más nuevo al más viejo: lo que pasó y lo que recomendó el Gerente.
    Desde el 01/01 la recomendación sale de plan-venta.csv; antes, de recomendaciones.csv (la última de ese día sobre el producto)."""
    import re
    pat = re.compile(r"\b(" + _clave(prod) + r")\b", re.I)
    viejas, nuevas = {}, {}
    for r in leer_csv("recomendaciones.csv"):
        if pat.search(r["texto"]) and (r["fecha"], r.get("hora", "")) >= viejas.get(r["fecha"], ("", ""))[:2]:
            if (r["fecha"], r.get("hora", "")) != viejas.get(r["fecha"], ("", ""))[:2]:   # la primera de la última tanda
                viejas[r["fecha"]] = (r["fecha"], r.get("hora", ""), r)
    for r in leer_csv("plan-venta.csv"):
        if r["producto"] == prod:
            nuevas[r["fecha"]] = r
    out, antes, precio = [], None, None
    d0, d1 = datetime.strptime(dia1, "%Y-%m-%d"), datetime.strptime(hoy, "%Y-%m-%d")
    for k in range((d1 - d0).days + 1):
        f = (d0 + timedelta(days=k)).strftime("%Y-%m-%d")
        filas = [x for x in pubs if x["fecha"] == f]
        clics = [int(v) for v in (num(x.get("clics")) for x in filas) if v is not None]
        msj = [int(v) for v in (num(x.get("mensajes")) for x in filas) if v is not None]
        hechos = []
        for x in filas:
            v = num(x.get("precio_bs"))
            if x["accion"] == "publicada":
                hechos.append(f"Publicada a Bs {v:g}" if v else "Publicada")
            elif x["accion"] in ("renovada", "pausada", "eliminada"):
                hechos.append("Se renovó el anuncio" if x["accion"] == "renovada" else "Anuncio " + x["accion"])
            if v and precio and v != precio:
                hechos.append(f"El precio pasó de Bs {precio:g} a Bs {v:g}")
            precio = v or precio
        c = clics[-1] if clics else None
        for v in ventas:
            if v["fecha"] == f and v["estado"] in ("vendida", "reservada"):
                hechos.append(f"{v['estado'].capitalize()} {v['cantidad']:g} a Bs {v['precio_bs'] or 0:g}")
        rec = None
        if f in nuevas:
            r = nuevas[f]
            rec = {"id": r["id"], "texto": r["texto"], "por_que": r["por_que"], "accion": r["accion"], "precio": num(r["precio"]),
                   "estado": r["estado"], "decision": r["decision"], "resultado": r["resultado"]}
        elif f in viejas:
            r = viejas[f][2]
            rec = {"id": "", "texto": r["texto"], "por_que": r.get("por_que", ""), "accion": "", "precio": None, "estado": "", "decision": "", "resultado": ""}
        out.append({"fecha": f, "dia": k + 1, "precio": precio, "clics": c, "clics_mas": c - antes if c is not None and antes is not None else None,
                    "mensajes": msj[-1] if msj else None, "hechos": hechos, "rec": rec})
        antes = c if c is not None else antes
    return out[::-1]


def vendedores():
    """Comparador de vendedores (idea 19): la foto del día de vendedores.json y cuántos días cada uno fue el más barato."""
    import re
    ruta = os.path.join(DIR, "vendedores.json")
    try:
        todo = json.load(open(ruta, encoding="utf-8"))
    except (OSError, ValueError):
        return []
    dias = {}
    for f in leer_csv("precios-eeuu.csv"):
        m = re.search(r"vendedor ([^\s;,]+) [\d.]+%", f.get("fuente") or "")
        if m:
            dias.setdefault((f["producto"], m.group(1)), set()).add(f["fecha"])
    return [{"producto": p, "condicion": c, "cuando": x["cuando"],
             "ofertas": [o | {"veces": len(dias.get((p, o["vendedor"]), ()))} for o in x["ofertas"]]}
            for p, cs in todo.items() for c, x in cs.items() if x.get("ofertas")]


def cambios_locales(vig):
    """Cómo se movió el precio de acá, tienda por tienda (idea 21). Solo los que tienen 2 tiendas para comparar."""
    filas = [f for f in leer_csv("precios-cochabamba.csv") if (f.get("precio_bs") or "").strip()]
    out = [{"producto": v["producto"]} | c for v in vig if (c := comparar.cambio_local(filas, v["producto"]))]
    return sorted(out, key=lambda x: x["pct"])


def hallazgos():
    """Modo auditor (auditor.py). Si falla, los datos salen igual."""
    try:
        import auditor
        return auditor.revisar({k: v.get("piso") for k, v in PISOS.items()})
    except Exception as e:   # noqa: BLE001
        print("auditor.py falló:", e)
        return None


def temporadas(vig, ventas):
    """Movimiento por mes (idea 24): anuncios que salieron de Marketplace por día revisado, por tipo de producto, y lo que vendimos."""
    cat = {v["producto"]: v.get("cat") or "otros" for v in vig}
    meses = {}
    for f in leer_csv("demanda.csv"):
        if f["producto"] in cat and f.get("fecha"):
            m = meses.setdefault(f["fecha"][:7], {"dias": set(), "cat": {}})
            m["dias"].add(f["fecha"])
            m["cat"][cat[f["producto"]]] = m["cat"].get(cat[f["producto"]], 0) + (num(f.get("desaparecidos")) or 0)
    return [{"mes": m, "dias": len(x["dias"]), "salieron": {c: n for c, n in sorted(x["cat"].items())},
             "vendidas": sum(v["cantidad"] for v in ventas if v["estado"] == "vendida" and v["fecha"].startswith(m))}
            for m, x in sorted(meses.items())][-24:]


def perdidas(vig):
    """Oportunidades perdidas (idea 23): lo que costaba traer cada producto hace 35 a 75 días (un pedido tarda 35) contra lo que se
    vende hoy. Usa la mediana de esos días, no el día más barato: elegir el mejor día sabiendo el final sería trampa."""
    import statistics
    hoy = datetime.now(ZoneInfo("America/La_Paz")).date()
    tc = sorted((f["fecha"], num(f["usado"])) for f in leer_csv("tipo-cambio.csv") if num(f.get("usado")))
    comprados = {p["producto"] for p in leer_csv("pedidos.csv")}
    por = {}
    for f in leer_csv("precios-eeuu.csv"):
        if f.get("tipo") == "real" and f["condicion"] == "nuevo" and num(f.get("precio_usd")):
            d = (hoy - datetime.strptime(f["fecha"][:10], "%Y-%m-%d").date()).days
            if 35 <= d <= 75:
                por.setdefault(f["producto"], {})[f["fecha"]] = f
    out = []
    for v in vig:
        fs = por.get(v["producto"], {})
        if v["producto"] in comprados or not v.get("mediana_bs") or len(fs) < 5 or not tc:
            continue
        cs = [comparar.costo(f, v["peso_g"], 2, max([x for x in tc if x[0] <= d] or tc[:1])[1], comparar.A_TAX_DEF, 0)[0] for d, f in fs.items()]
        c, venta = statistics.median(cs), comparar.precio_venta(v["mediana_bs"], v.get("venta_real_bs"))
        out.append({"producto": v["producto"], "costo": round(c), "venta": venta, "ganancia": round(venta - c), "dias": len(fs),
                    "desde": min(fs), "hasta": max(fs)})
    return sorted(out, key=lambda x: -x["ganancia"])


def estadisticas(pedidos, ventas, cap, hoy):
    """Lo que no se puede calcular en el teléfono: capital día por día, lo que se esperaba ganar al comprar y respuestas por semana."""
    import statistics
    reales = {p["id"]: p for p in pedidos if not p["prueba"]}
    # capital: se va hacia atrás desde hoy hasta el primer saldo anotado. Comprar no lo cambia (la plata pasa a producto);
    # lo cambian la ganancia de cada venta, los gastos, lo que Santi pone o saca y las correcciones de un cuadre de caja.
    serie = []
    if cap and cap.get("cuenta_desde"):
        filas = leer_csv("capital.csv")
        idx = min(i for i, f in enumerate(filas) if f["tipo"] == "saldo_cuenta")
        desde, ev = filas[idx]["fecha"], {}
        for v in ventas:
            p = reales.get(v["pedido_id"])
            if v["estado"] == "vendida" and v["fecha"] >= desde and p and p["costo_unit_bs"]:
                cob = v["cobrado_bs"] if v["cobrado_bs"] is not None else (v["precio_bs"] or 0) * v["cantidad"]
                ev.setdefault(v["fecha"], []).append((cob - (v["comision_bs"] or 0) - p["costo_unit_bs"] * v["cantidad"], f"venta {v['producto']}"))
        ult, movs = filas[idx], 0
        for f in filas[idx + 1:]:
            m = num(f.get("monto_bs")) or 0
            if f["tipo"] == "saldo_cuenta":   # cuadre: lo que había de más o de menos contra lo que decía la cuenta
                n = lambda x, c: num(x.get(c)) or 0
                dice = n(ult, "monto_bs") + movs + n(f, "cobrado_bs") - n(ult, "cobrado_bs") - n(f, "costo_pedidos_bs") + n(ult, "costo_pedidos_bs")
                if abs(m - dice) >= 1:
                    ev.setdefault(f["fecha"], []).append((m - dice, "cuadre de caja"))
                ult, movs = f, 0
                continue
            if f["tipo"] in ("aporte", "retiro", "gasto"):
                movs += m if f["tipo"] == "aporte" else -m
                ev.setdefault(f["fecha"], []).append((m if f["tipo"] == "aporte" else -m, f["tipo"]))
        d, bs = datetime.strptime(hoy, "%Y-%m-%d"), cap["hoy"]
        while d.strftime("%Y-%m-%d") >= desde:
            f = d.strftime("%Y-%m-%d")
            serie.append({"fecha": f, "bs": round(bs), "evento": ", ".join(t for _, t in ev.get(f, []))})
            bs -= sum(x for x, _ in ev.get(f, []))
            d -= timedelta(days=1)
        serie.reverse()
    # lo que se esperaba ganar: 5 % menos que la mediana local de los 30 días antes de comprar
    pcb, est = leer_csv("precios-cochabamba.csv"), []
    for p in reales.values():
        ini = (datetime.strptime(p["fecha_compra"], "%Y-%m-%d") - timedelta(days=30)).strftime("%Y-%m-%d")
        v = [num(x["precio_bs"]) for x in pcb if x["producto"] == p["producto"] and ini <= x["fecha"] <= p["fecha_compra"]
             and num(x["precio_bs"]) and "no cuenta" not in (x.get("estado") or "") and "usado" not in (x.get("estado") or "").lower()]
        est.append({"pedido": p["id"], "precios": len(v), "venta": round(statistics.median(v) * 0.95) if len(v) >= 2 else None})
    sem = {}
    for m in leer_csv("mensajes.csv"):
        if m.get("canal") == "grupo" or m.get("tipo") == "automatica" or not m.get("fecha"):
            continue
        d = datetime.strptime(m["fecha"], "%Y-%m-%d")
        s = sem.setdefault((d - timedelta(days=d.weekday())).strftime("%Y-%m-%d"), (set(), set()))
        s[0 if m["direccion"] == "enviado" else 1].add(m["tienda"])
    return {"capital": serie, "estimado": est,
            "respuestas": [{"semana": k, "escritas": len(a), "contestaron": len(a & b)} for k, (a, b) in sorted(sem.items()) if a][-12:]}


def pausa_de(pid):
    """Pausa abierta del pedido (pausas.csv, Santi 28/12): {desde, motivo} o None. Mientras dure, esos días no cuentan como demora."""
    for r in reversed(leer_csv("pausas.csv")):
        if r.get("pedido_id") == pid and r.get("desde") and not r.get("hasta"):
            return {"desde": r["desde"], "motivo": r.get("motivo", "")}
    return None


def _reclamo(pid):
    """Último día para reclamarle a eBay (solo si es una fecha: nunca texto de las notas)."""
    f = next((r.get("reclamo_hasta") or "" for r in leer_csv("pedidos.csv") if r["id"] == pid), "")
    return f if len(f) == 10 and f[:2] == "20" else ""


def _crudo(pid):
    """Lo que Santi puede corregir de una compra desde la app: números tal como están anotados, problema abierto y si ya lo probó."""
    r = next((x for x in leer_csv("pedidos.csv") + leer_csv("pedidos-prueba.csv") if x["id"] == pid), {})
    notas = r.get("notas") or ""
    return {"usd": num(r.get("precio_usd")), "envio_usd": num(r.get("envio_usd")), "tc": num(r.get("tc")), "incidencia": (r.get("incidencia") or "")[:200],
            "probado": notas.rfind("Probado: está bien") > notas.rfind("Sin probar todavía")}


def cancelados():
    """Compras canceladas, para recuperarlas si fue un error."""
    out = []
    for r in leer_csv("pedidos.csv"):
        if (r.get("estado") or "").lower() == "cancelado":
            antes = (r.get("notas") or "").rpartition("Compra cancelada; estaba: ")[2].split(" (")[0]
            out.append({"id": r["id"], "producto": r["producto"], "cantidad": int(num(r.get("cantidad")) or 1), "fecha": r["fecha_compra"], "antes": antes if antes in ETAPAS else "comprado"})
    return out


_PED = None


def costo_pedido(pid):
    """Costo real por unidad en Bs (precio_usd + envio_usd, al dólar con que se pagó). Sin guía ni notas."""
    global _PED
    if _PED is None:
        _PED = {r["id"]: r for r in leer_csv("pedidos.csv") + leer_csv("pedidos-prueba.csv")}
    r = _PED.get(pid) or {}
    u, e, tc = num(r.get("precio_usd")), num(r.get("envio_usd")) or 0, num(r.get("tc"))
    return round((u + e) * tc, 2) if u and tc else None


def capital(pedidos, ventas, productos=None, planes=None):
    """Capital de Santi (14/12): la base = lo que puso (aportes - retiros); hoy = cuenta + unidades sin vender a costo.
    La cuenta parte del último saldo anotado y se mueve sola: + lo cobrado después, - lo que se compró (o el courier que se
    sumó) después. capital.csv guarda en cada saldo el costo de los pedidos y lo cobrado en ese momento."""
    reales = [p for p in pedidos if not p["prueba"]]
    costo_now = sum((p["costo_unit_bs"] or 0) * p["cantidad"] for p in reales)
    vend = [v for v in ventas if v["estado"] == "vendida"]
    cobrado_now = sum((v["cobrado_bs"] if v["cobrado_bs"] is not None else (v["precio_bs"] or 0) * v["cantidad"]) - (v["comision_bs"] or 0) for v in vend)
    filas = leer_csv("capital.csv")
    if not filas:
        return None
    base = sum((num(f.get("monto_bs")) or 0) * (-1 if f["tipo"] == "retiro" else 1) for f in filas if f.get("tipo") in ("aporte", "retiro", "ajuste"))   # ajuste (01/01/2027): corrige la base, con signo; no mueve la cuenta
    idx = max([i for i, f in enumerate(filas) if f.get("tipo") == "saldo_cuenta"], default=None)
    cuenta = None
    if idx is not None:
        f = filas[idx]
        cuenta = (num(f.get("monto_bs")) or 0) + (cobrado_now - (num(f.get("cobrado_bs")) or 0)) - (costo_now - (num(f.get("costo_pedidos_bs")) or 0))
        for g in filas[idx + 1:]:
            if g.get("tipo") in ("aporte", "retiro", "gasto"):   # gasto: baja la cuenta, no el capital base (01/01/2027)
                cuenta += (num(g.get("monto_bs")) or 0) * (1 if g["tipo"] == "aporte" else -1)
    vendidas = finanzas.vendidas_por_pedido([p for p in leer_csv("pedidos.csv") if p.get("estado") != "cancelado"], leer_csv("ventas.csv"))
    camino, stock = [], []
    for p in reales:
        q = p["cantidad"] - vendidas.get(p["id"], 0)
        if q <= 0 or not p["costo_unit_bs"]:
            continue
        x = {"pedido": p["id"], "producto": p["producto"], "unidades": q, "bs": round(q * p["costo_unit_bs"])}
        (camino if p["etapa"] < 5 else stock).append(x)
    hoy_bs = (cuenta or 0) + sum(x["bs"] for x in camino + stock)
    # proyección (Santi 14/12): si se vende todo lo que queda, en el mejor y en el peor caso (sin tocar los CSV)
    proy = []
    por_id = {p["id"]: p for p in reales}
    for x in camino + stock:
        p = por_id[x["pedido"]]
        pv = next((v for v in (planes or []) if v["producto"] == x["producto"]), None)
        an = next((a for a in (productos or []) if a["producto"] == x["producto"] and a.get("condicion") == "nuevo"), None)
        if pv and pv.get("piso"):
            mejor, peor = pv.get("precio") or pv.get("arranque"), pv["piso"]
            fm, fp = "el precio del anuncio hoy", "tu piso"
        elif PISOS.get(x["producto"], {}).get("piso") and PISOS[x["producto"]].get("arranque"):   # todavía no se publica, pero Santi ya fijó los precios
            mejor, peor = PISOS[x["producto"]]["arranque"], PISOS[x["producto"]]["piso"]
            fm, fp = "tu precio de arranque", "tu piso"
        elif an and an.get("local_bs"):
            mejor, peor = an["local_bs"], round((an.get("sugerido_bs") or an["local_bs"]) * 0.9)
            fm, fp = "la mediana de Cochabamba", "10 % menos que el precio sugerido (venta lenta o a una tienda)"
        else:
            continue
        courier = 0
        if not num(next((r.get("envio_usd") for r in leer_csv("pedidos.csv") if r["id"] == p["id"]), None)) and an and an.get("courier_usd"):
            courier = round(an["courier_usd"] * x["unidades"] * (an.get("tc") or 12))
        proy.append({"producto": x["producto"], "pedido": x["pedido"], "unidades": x["unidades"], "costo": x["bs"],
                     "courier_est": courier, "mejor": mejor, "peor": peor, "fuente_mejor": fm, "fuente_peor": fp,
                     "estado": "en camino" if x in camino else "en stock"})
    return {"base": round(base), "cuenta": round(cuenta) if cuenta is not None else None,
            "cuenta_desde": f"{filas[idx]['fecha']} {filas[idx].get('hora', '')}" if idx is not None else "",
            "en_camino": camino, "en_stock": stock, "hoy": round(hoy_bs),
            "invertido_acumulado": round(costo_now), "proyeccion": proy, "cobrado_acumulado": round(cobrado_now),
            "movimientos": [{"fecha": f["fecha"], "hora": f.get("hora", ""), "tipo": f["tipo"], "bs": num(f.get("monto_bs")), "nota": f.get("nota", "")} for f in filas]}


def main():
    D = leer_oficina()
    hoy = datetime.now(ZoneInfo("America/La_Paz"))

    pedidos = []
    for p in D.get("pedidos", []):
        pedidos.append({
            "prueba": bool(p.get("prueba")),
            "id": p["id"], "producto": p["producto"], "cantidad": int(num(p.get("cantidad")) or 1),
            "estado": p.get("estado", ""), "etapa": etapa_idx(p.get("estado")), "etapas": ETAPAS,
            "fecha_compra": p.get("fecha_compra", ""), "actualizado": p.get("actualizado", ""),
            "tienda": p.get("tienda", ""), "courier": p.get("courier", ""),
            "costo_unit_bs": costo_pedido(p["id"]),
            "pausa": pausa_de(p["id"]), "reclamo_hasta": _reclamo(p["id"]), **_crudo(p["id"]),
            "eventos": [{"fecha": e["fecha"], "hora": e.get("hora", ""), "lugar": e.get("lugar", ""),
                         "evento": e.get("evento", ""), "lat": num(e.get("lat")), "lon": num(e.get("lon"))}
                        for e in p.get("eventos", [])],
        })

    fx = D.get("dolar", [])
    ult = fx[-1] if fx else {}
    dolar = {"usado": num(ult.get("usado")), "oficial": num(ult.get("oficial")),
             "paralelo": num(ult.get("paralelo_venta")), "fecha": ult.get("fecha", ""),
             "serie": [{"fecha": f["fecha"], "valor": num(f.get("usado")), "oficial": num(f.get("oficial")),
                        "paralelo": num(f.get("paralelo_venta"))} for f in fx[-45:] if num(f.get("usado"))]}

    productos = []
    for a in analisis():
        esc = a.get("escenarios_margen_pct") or {}
        productos.append({
            "producto": a["producto"], "condicion": a.get("condicion", ""), "ebay_usd": a.get("ebay_usd"),
            "costo_bs": a.get("costo_bs"), "local_bs": a.get("mejor_local_bs"), "sugerido_bs": a.get("precio_sugerido_bs"),
            "margen": a.get("margen_pct"), "peor": esc.get("peor caso"), "recomendacion": a.get("recomendacion", ""),
            "por_que": a.get("por_que", ""), "link": a.get("link_ebay") or "",
            "courier_usd": a.get("courier_usd"), "tc": a.get("tc"), "ganancia_bs": a.get("ganancia_bs"),
            "precios_locales": a.get("precios_locales"), "via": a.get("via", ""),
        })
    orden = {"traer": 0, "esperar": 1, "sin datos": 2, "no traer": 3}
    productos.sort(key=lambda p: (orden.get(p["recomendacion"], 2), -(p["margen"] or -99)))

    caz = D.get("cazador", {})
    nuevos = {p["name"]: p.get("nw") or {} for p in D.get("productos", [])}
    cazador = []
    for t in caz.get("topes", []):
        nw = nuevos.get(t["producto"], {})
        hoy_usd = round((nw.get("usd") or 0) + (nw.get("ship") or 0), 2) if nw.get("usd") else None
        cazador.append({"producto": t["producto"], "tope_usd": t.get("tope_usd"), "mediana_bs": t.get("mediana_bs"),
                        "hoy_usd": hoy_usd, "link": nw.get("url", ""),
                        "bajo_tope": bool(t.get("tope_usd") and hoy_usd and hoy_usd <= t["tope_usd"])})

    decidir = []
    for f in D.get("plan", []):
        if f.get("estado") == "propuesto":
            decidir.append({"tipo": "plan", "ref": f["id"], "agente": f.get("agente", ""), "fecha": f.get("fecha_propuesta", ""),
                            "titulo": f.get("tarea", ""), "detalle": f.get("motivo", ""), "plazo": f.get("plazo", ""),
                            "fecha_para": f.get("fecha_para", "")})
    for f in D.get("ideas", []):
        if f.get("estado") == "propuesta":
            decidir.append({"tipo": "idea", "ref": str(f["id"]), "agente": f.get("agente", ""), "fecha": f.get("fecha", ""),
                            "titulo": f.get("idea", ""), "detalle": f.get("por_que", ""), "plazo": ""})
    for f in D.get("necesidades", []):
        decidir.append({"tipo": "necesidad", "ref": str(f["id"]), "agente": f.get("agente", ""), "fecha": f.get("fecha", ""),
                        "titulo": f.get("necesita", ""), "detalle": f.get("para_que", ""), "plazo": ""})
    decidir.sort(key=lambda d: d["fecha"], reverse=True)

    ob = D.get("objetivos", {})
    rend = ob.get("rendimiento", {})
    equipo = []
    for ag, r in rend.items():
        u = r.get("ultima") or {}
        equipo.append({"agente": ag, "nombre": NOMBRES.get(ag, ag), "acciones": r.get("acciones", 0), "serie": r.get("serie", []),
                       "ultima": u.get("texto", ""), "cuando": f"{u.get('fecha', '')} {u.get('hora', '')}".strip()})
    objetivos = [{"id": o["id"], "agente": o["agente"], "nombre": NOMBRES.get(o["agente"], o["agente"]), "objetivo": o["objetivo"],
                  "meta": o.get("meta", ""), "avance": o.get("avance"), "hasta": o.get("hasta", ""),
                  "cumplido": bool(o.get("cumplido")), "vencido": bool(o.get("vencido")), "estado": o.get("estado") or ""} for o in ob.get("objetivos", [])]

    salud = [{"parte": k, "nombre": v.get("nombre", k), "estado": v.get("estado", ""), "hora": v.get("hora", "")}
             for k, v in (D.get("salud", {}).get("hoy") or {}).items()]

    fin = D.get("finanzas", {})
    finanzas = {k: fin.get(k) for k in ("invertido_bs", "unidades_compradas", "unidades_en_camino", "unidades_en_stock",
                                         "unidades_vendidas", "ventas_bs", "ganancia_bs")}

    alertas = (D.get("alertas") or {}).get("ultimas") if isinstance(D.get("alertas"), dict) else None

    out = {
        "generado": D.get("generado") or hoy.strftime("%Y-%m-%d %H:%M"),
        "etapa": {"numero": ob.get("etapa"), "nombre": ob.get("nombre", ""), "auto": ob.get("auto"), "fijada": ob.get("fijada")},
        "dolar": dolar, "pedidos": pedidos, "finanzas": finanzas, "productos": productos,
        "cazador": {"meta": caz.get("meta"), "topes": cazador}, "decidir": decidir,
        "equipo": sorted(equipo, key=lambda e: e["cuando"], reverse=True), "objetivos": objetivos, "salud": salud,
        "alertas": alertas or [],
    }
    out.update(extras(D, caz))
    out["plan_venta"] = plan_venta(pedidos, out.get("ventas") or [], out.get("publicaciones") or [], hoy.strftime("%Y-%m-%d"))
    out["cancelados"] = cancelados()
    out["capital"] = capital(pedidos, out.get("ventas") or [], productos, out["plan_venta"])
    out["estadisticas"] = estadisticas(pedidos, out.get("ventas") or [], out["capital"], hoy.strftime("%Y-%m-%d"))
    os.makedirs(os.path.dirname(SALIDA), exist_ok=True)
    json.dump(out, open(SALIDA, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    # los mismos datos de los gráficos para la oficina web (oficina/graficos.js, Santi 20/11); ya pasaron el filtro de la app
    claves = ("etapa", "pedidos", "finanzas_productos", "ventas", "publicaciones", "plan_venta", "capital", "productos", "demanda", "demanda_serie",
              "locales", "tiendas", "generado")
    graf = {k: out.get(k) for k in claves}
    graf["catalogos"] = [{"tienda": c["tienda"]} for c in out.get("catalogos", [])]
    with open(os.path.join(DIR, "oficina", "graficos-datos.js"), "w", encoding="utf-8") as f:
        f.write("window.GRAF = " + json.dumps(graf, ensure_ascii=False) + ";\n")
    print(f"app/datos-app.json: {len(productos)} productos, {len(pedidos)} pedidos, {len(decidir)} por decidir")


if __name__ == "__main__":
    main()
