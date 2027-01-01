#!/usr/bin/env python3
"""Qué pasa con la PC de la casa, mirado desde la Raspberry (Santi, 01/01/2027). Solo mira; no cambia nada.

    python3 raspberry/diagnostico_pc.py             # ¿hubo corte de luz?, ¿el router anda?, ¿la PC está en la red?
    python3 raspberry/diagnostico_pc.py --prender   # además manda la orden de prender y espera hasta 2 minutos

No muestra MAC ni claves, así se puede copiar el resultado al chat.
"""
import os
import re
import socket
import subprocess
import sys
import time

DIR = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [DIR, os.path.dirname(DIR)]
from notificar import cargar  # noqa: E402

PUERTOS = {7070: "AnyDesk", 445: "Windows (archivos)", 135: "Windows", 3389: "Escritorio remoto"}


def sh(*c, t=15):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=t).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def ping(ip):
    try:
        return subprocess.run(["ping", "-c", "2", "-W", "2", ip], capture_output=True, timeout=10).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def abierto(ip, puerto):
    try:
        with socket.create_connection((ip, puerto), timeout=2):
            return True
    except OSError:
        return False


def main():
    mac, ip_vieja = cargar("~/.cargo-bot", ("PC_MAC", "PC_IP"))
    if not mac:
        sys.exit("Falta PC_MAC en ~/.cargo-bot: sin eso no puedo reconocer a la PC.")
    os.environ["PC_MAC"] = mac
    if ip_vieja:
        os.environ["PC_IP"] = ip_vieja
    import red
    print("DIAGNÓSTICO DE LA PC ·", time.strftime("%d/%m/%Y %H:%M"))

    print("\n1. Luz en la casa")
    print("   La Raspberry está prendida sin cortes desde:", sh("uptime", "-s") or "no se pudo leer")
    print("   (si es del 28 o 29/12, hubo un corte de luz o alguien desenchufó todo)")

    print("\n2. Red")
    m = re.search(r"default via (\S+)", sh("ip", "route"))
    router = m[1] if m else None
    print("   Router:", "responde" if router and ping(router) else "NO responde")
    print("   Internet:", "anda" if ping("1.1.1.1") else "NO anda")

    print("\n3. La PC (buscada por su placa de red de cable)")
    ip = red.ip_pc()          # barre toda la red de la casa
    viva = red.pc_prendida()
    if viva:
        ip = ip or red.ip_pc()
        print(f"   SÍ está en la red, en {ip}: está PRENDIDA y con el cable bien.")
        for p, n in PUERTOS.items():
            print(f"   {n}: {'responde' if abierto(ip, p) else 'no responde'}")
        print("   Si AnyDesk no responde, el problema es el programa o Windows, no la red.")
    else:
        print("   NO está en la red: apagada, desenchufada, colgada o con el cable de red suelto.")
        print("   Desde acá no se puede distinguir cuál de esas es.")
    otros = {l.split()[0] for l in sh("ip", "-4", "neigh").splitlines()
             if "lladdr" in l and "FAILED" not in l and l.split()[0] not in (ip, router)}
    print(f"   Otros aparatos que la Raspberry ve en la red: {len(otros)}")

    if "--prender" in sys.argv and not viva:
        import despertar_pc as d
        print("\n4. Orden de prender", flush=True)
        for i in range(12):
            if i % 4 == 0:
                d.mandar(d.paquete(mac))
                print("   enviada, espero...", flush=True)
            time.sleep(5)
            if red.pc_prendida():
                print("   ¡La PC PRENDIÓ! Prueba AnyDesk en un minuto.")
                return
        print("   No prendió. Hay que ir a mirarla: luz, cable de red y botón de encendido.")


if __name__ == "__main__":
    main()
