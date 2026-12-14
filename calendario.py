"""Calendario de Santi (14/12): disponibilidad ("ocupado" por Telegram), feriados y eventos con hora para su Google Calendar.

    python calendario.py                       # resumen: ocupado o no, próximos feriados, eventos por crear
    python calendario.py ocupado AAAA-MM-DD ["nota"] [--quien telegram]   # Santi está ocupado hasta ese día (incluido)
    python calendario.py libre ["nota"]        # Santi vuelve a estar disponible
    python calendario.py proponer AAAA-MM-DD HH:MM "título" ["nota"] [--min 30] [--por gerente]   # propuesta (Santi decide)
    python calendario.py agendar AAAA-MM-DD HH:MM "título" ["nota"] [--min 30] [--por santi]      # aprobado por Santi
    python calendario.py aprobar <id> | rechazar <id>
    python calendario.py creado <id>           # la PC ya lo creó en Google Calendar
    python calendario.py --json

Reglas: el repo es público: títulos de negocio, sin nombres de personas, teléfonos, direcciones, guías ni números de pedido.
Un evento se crea en Google Calendar solo si está "aprobado" (lo pidió o lo aceptó Santi). Siempre con hora.
"""
import csv, datetime as dt, json, os, re, sys

AQUI = os.path.dirname(os.path.abspath(__file__))
DISP, FER, CAL = (os.path.join(AQUI, n) for n in ("disponibilidad.csv", "feriados.csv", "calendario.csv"))


def ahora():
    return dt.datetime.now(dt.timezone.utc).replace(tzinfo=None) - dt.timedelta(hours=4)  # Bolivia, sin horario de verano


def leer(p):
    if not os.path.exists(p):
        return []
    with open(p, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def agregar(p, fila):
    b = open(p, "rb").read()
    nl = "\r\n" if b"\r\n" in b else "\n"
    cols = next(csv.reader(open(p, encoding="utf-8")))
    with open(p, "a", encoding="utf-8", newline="") as f:
        csv.DictWriter(f, fieldnames=cols, lineterminator=nl).writerow(fila)


def reescribir(p, filas):
    b = open(p, "rb").read()
    nl = "\r\n" if b"\r\n" in b else "\n"
    cols = next(csv.reader(open(p, encoding="utf-8")))
    with open(p, "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=cols, lineterminator=nl)
        w.writeheader()
        w.writerows(filas)


def disponibilidad(hoy=None):
    """{'ocupado': bool, 'hasta': 'AAAA-MM-DD' | '', 'nota': ''} según la última fila de disponibilidad.csv."""
    hoy = hoy or ahora().strftime("%Y-%m-%d")
    filas = leer(DISP)
    if not filas:
        return {"ocupado": False, "hasta": "", "nota": ""}
    u = filas[-1]
    oc = u["estado"] == "ocupado" and (not u["hasta"] or u["hasta"] >= hoy)
    return {"ocupado": oc, "hasta": u["hasta"] if oc else "", "nota": u["nota"] if oc else ""}


def feriados(dias=30, hoy=None):
    hoy = hoy or ahora().strftime("%Y-%m-%d")
    fin = (dt.date.fromisoformat(hoy) + dt.timedelta(days=dias)).isoformat()
    return [f for f in leer(FER) if hoy <= f["fecha"] <= fin]


def eventos(estados=("propuesto", "aprobado")):
    return [e for e in leer(CAL) if e["estado"] in estados]


def _valida(fecha, hora):
    dt.date.fromisoformat(fecha)
    if not re.fullmatch(r"\d{2}:\d{2}", hora):
        raise ValueError("la hora va como HH:MM")


def nuevo_evento(fecha, hora, titulo, nota="", minutos=30, por="gerente", estado="propuesto"):
    _valida(fecha, hora)
    filas = leer(CAL)
    hoy = ahora().strftime("%Y-%m-%d")
    for e in filas:  # no repetir el mismo evento
        if e["fecha"] == fecha and e["hora"] == hora and e["titulo"].strip().lower() == titulo.strip().lower() and e["estado"] != "rechazado":
            return e["id"]
    n = 1 + max([int(e["id"].split("-")[-1].lstrip("c")) for e in filas if e["id"].startswith(hoy)] or [0])
    id_ = f"{hoy}-c{n}"
    agregar(CAL, {"id": id_, "fecha": fecha, "hora": hora, "duracion_min": str(minutos), "titulo": titulo.strip(), "nota": nota.strip(),
                  "estado": estado, "propuesto_por": por, "fecha_propuesta": hoy,
                  "decision": "pedido o aceptado por Santi" if estado == "aprobado" else ""})
    return id_


def cambiar(id_, estado, decision=""):
    filas = leer(CAL)
    ok = False
    for e in filas:
        if e["id"] == id_ or e["id"].endswith("-" + id_):
            e["estado"] = estado
            e["decision"] = (e["decision"] + " · " if e["decision"] else "") + (decision or f"{estado} {ahora():%d/%m %H:%M}")
            ok = True
    if ok:
        reescribir(CAL, filas)
    return ok


def resumen():
    d = disponibilidad()
    l = [f"Santi OCUPADO hasta el {d['hasta'][8:]}/{d['hasta'][5:7]}" + (f" ({d['nota']})" if d["nota"] else "")
         + ": solo lo urgente, corto; lo demás se junta para cuando vuelva." if d["ocupado"] else "Santi disponible."]
    fs = feriados(30)
    l.append("Feriados próximos (30 días): " + (", ".join(f"{f['fecha'][8:]}/{f['fecha'][5:7]} {f['nombre']}" + ("" if f["tipo"] == "feriado" else " (celebración)") for f in fs) if fs else "ninguno"))
    ev = eventos()
    l.append("Eventos para su calendario: " + ("; ".join(f"{e['id']} {e['estado']}: {e['fecha'][8:]}/{e['fecha'][5:7]} {e['hora']} {e['titulo']}" for e in ev) if ev else "ninguno pendiente"))
    return "\n".join(l)


def _opt(args, k, d):
    if k in args:
        i = args.index(k)
        v = args[i + 1]
        del args[i:i + 2]
        return v
    return d


def main(a):
    a = list(a)
    if "--json" in a:
        print(json.dumps({"disponibilidad": disponibilidad(), "feriados": feriados(60), "eventos": eventos()}, ensure_ascii=False, indent=1))
        return
    if not a:
        print(resumen())
        return
    c = a.pop(0)
    quien = _opt(a, "--quien", "sesion")
    mins = int(_opt(a, "--min", "30"))
    por = _opt(a, "--por", "santi" if c == "agendar" else "gerente")
    t = ahora()
    if c == "ocupado":
        dt.date.fromisoformat(a[0])
        agregar(DISP, {"fecha": t.strftime("%Y-%m-%d"), "hora": t.strftime("%H:%M"), "estado": "ocupado", "hasta": a[0],
                       "nota": (a[1] if len(a) > 1 else "") + f" ({quien})"})
        print(f"Anotado: Santi ocupado hasta el {a[0]}.")
    elif c == "libre":
        agregar(DISP, {"fecha": t.strftime("%Y-%m-%d"), "hora": t.strftime("%H:%M"), "estado": "libre", "hasta": "",
                       "nota": (a[0] if a else "") + f" ({quien})"})
        print("Anotado: Santi disponible.")
    elif c in ("proponer", "agendar"):
        print(nuevo_evento(a[0], a[1], a[2], a[3] if len(a) > 3 else "", mins, por, "aprobado" if c == "agendar" else "propuesto"))
    elif c in ("aprobar", "rechazar", "creado"):
        est = {"aprobar": "aprobado", "rechazar": "rechazado", "creado": "creado"}[c]
        print("ok" if cambiar(a[0], est) else "no encontré ese id")
    else:
        print(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
