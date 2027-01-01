#!/usr/bin/env python3
"""Horas adelantadas: ningún agente puede anotar una hora que todavía no pasó (Santi, 15/12).

    python3 horas.py              # la hora real de Bolivia, para copiarla al anotar (AAAA-MM-DD HH:MM)
    python3 horas.py --revisar    # filas con una hora que todavía no llegó
    python3 horas.py --corregir   # les pone la hora de ahora (no borra filas ni toca el resto de la fila)

`verificar.py` (en el chequeo de cualquier agente) da ERROR si encuentra alguna. Hay que corregir ANTES del commit:
cuando esa hora llega, ya no se nota que estaba mal.
"""
import os
import re
import sys
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

DIR = os.path.dirname(os.path.abspath(__file__))
ARCHIVOS = ["actividad.csv", "chat.csv", "mensajes.csv", "recomendaciones.csv", "publicaciones.csv", "necesidades.csv",
            "ideas.csv", "memoria-gerente.csv", "seguimiento.csv", "catalogos.csv", "plan-venta.csv"]
FILA = re.compile(rb'^((?:[^,"\r\n]*,)?)(20\d\d-\d\d-\d\d),(\d\d:\d\d),')   # [id,]fecha,hora,
MARGEN = timedelta(minutes=2)   # relojes apenas distintos entre la PC, la nube y la Raspberry


def ahora():
    return datetime.now(ZoneInfo("America/La_Paz")).replace(tzinfo=None)


def adelantadas(corregir=False, t=None):
    """[(archivo, línea, fecha, hora)] de las filas con hora futura. Trabaja en bytes: respeta los fines de línea."""
    t, malas = t or ahora(), []
    for n in ARCHIVOS:
        ruta = os.path.join(DIR, n)
        if not os.path.exists(ruta):
            continue
        with open(ruta, "rb") as f:
            lineas = f.read().split(b"\n")
        cambio = False
        for i, l in enumerate(lineas):
            m = FILA.match(l)
            if not m:
                continue
            try:
                cuando = datetime.strptime((m[2] + b" " + m[3]).decode(), "%Y-%m-%d %H:%M")
            except ValueError:
                continue
            if cuando > t + MARGEN:
                malas.append((n, i + 1, m[2].decode(), m[3].decode()))
                if corregir:
                    lineas[i] = m[1] + t.strftime("%Y-%m-%d,%H:%M,").encode() + l[m.end():]
                    cambio = True
        if cambio:
            with open(ruta, "wb") as f:
                f.write(b"\n".join(lineas))
    return malas


if __name__ == "__main__":
    if "--revisar" not in sys.argv and "--corregir" not in sys.argv:
        print(ahora().strftime("%Y-%m-%d %H:%M"))
        sys.exit(0)
    corregir = "--corregir" in sys.argv
    malas = adelantadas(corregir)
    for n, i, f, h in malas:
        print(f"{n} línea {i}: {f} {h}" + (" → corregida" if corregir else " todavía no pasó"))
    print(f"{len(malas)} fila(s) con hora adelantada" if malas else "Horas bien.")
    sys.exit(1 if malas and not corregir else 0)
