#!/usr/bin/env python3
"""Bot de Telegram del Gerente de Cargo Brothers, para la Raspberry Pi (siempre prendida).

Responde al momento a Santi. Lo simple lo resuelve solo, sin IA y sin gastar el plan Pro:
    apruebo 1 3 · rechazo 2 · sí a todo · no a todo   -> marca las tareas propuestas en plan.csv
    plan                                               -> lista las tareas propuestas
    tarea: <texto>  /  tarea wa: <texto>              -> agrega una tarea aprobada por Santi
    modelo haiku | sonnet | opus                       -> cambia el modelo de las preguntas
    uso                                                -> cuántas preguntas a Claude van hoy
    estado pc · prender pc · apagar pc                 -> ve si la PC está prendida / la prende / la apaga
    anydesk                                            -> prende la PC (si hace falta) para entrar desde la Mac con AnyDesk
    ronda ahora  ·  pc: <encargo>                      -> la PC hace una ronda completa o solo ese encargo ya
    salud                                              -> cómo está el equipo hoy (nube, rondas 10:30 y 16:00 de la PC, Gerente, Raspberry)
    meta wa: 10 tiendas nuevas hoy                     -> tarea OBLIGATORIA de hoy para ese agente (no termina sin cumplirla)
    chat pedidos: <texto>                              -> le contesta a un agente en el chat interno (chat.csv)
    chat                                               -> los mensajes de los agentes que esperan respuesta
    ayuda
Cualquier otro mensaje es una pregunta: solo ahí llama a Claude Code (plan Pro), en modo solo lectura.

Claves (nunca en el repo): ~/.telegram (TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID) y ~/.cargo-bot
(CLAUDE_CODE_OAUTH_TOKEN de `claude setup-token`, opcional CLAUDE_MODELO y MAX_PREGUNTAS_DIA).
El texto de Santi no se guarda en el repo: solo la decisión en plan.csv y una línea en actividad.csv.
"""
import csv
import json
import os
import re
import subprocess
import sys
import time
import unicodedata
from datetime import datetime
from zoneinfo import ZoneInfo

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, REPO)
from notificar import cargar, pedir  # noqa: E402
import git_seguro  # noqa: E402  (raspberry/: pull que no se traba, 10/11)

TZ = ZoneInfo("America/La_Paz")
ESTADO = os.path.expanduser("~/.cargo-bot-estado.json")  # fuera del repo
MODELOS = ("haiku", "sonnet", "opus")
AGENTES = ("nube", "ebay", "wa", "mkt", "ana", "pedidos", "fin", "dem", "gerente", "local")
NOMBRES = {"nube": "la Nube", "ebay": "el Rastreador eBay", "wa": "WhatsApp", "mkt": "Marketplace", "ana": "el Analista",
           "pedidos": "Pedidos", "fin": "Finanzas", "dem": "el Analista de demanda", "gerente": "el Gerente", "local": "la ronda local"}
DIAS = ("lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo")
AYUDA = ("Háblame como a tu gerente: \"hola, ¿cómo vamos?\", \"¿qué conviene traer?\", \"dile a WhatsApp que...\". "
         "Recuerdo la charla del día.\nAtajos al instante y sin gastar el plan: apruebo 1 3 · rechazo 2 · sí a todo · plan · "
         "necesidades · resuelta 2 · tarea: <texto> · venta: 2 Ryzen 5 7600 a 2800 · modelo haiku|sonnet|opus · uso · nueva charla.\n"
         "La PC: estado pc · prender pc · apagar pc · anydesk (para entrar desde la Mac) · ronda ahora · pc: <encargo puntual, por ejemplo pc: pregúntale a Shopping PC por la 5600> · salud.\n"
         "El equipo: meta wa: 10 tiendas nuevas hoy (obligatoria) · chat (lo que te preguntan los agentes) · chat pedidos: <respuesta>.\n"
         "Mi libreta: memoria (lo que tengo anotado) · anota: <algo para acordarme> · cumplida 3 · borra 3.\n"
         "Puedo cambiar los datos (productos, plan, tiendas, pedidos...): pídemelo charlando. deshacer vuelve atrás mi último cambio.")

cargar("~/.cargo-bot", ("CLAUDE_CODE_OAUTH_TOKEN", "CLAUDE_MODELO", "MAX_PREGUNTAS_DIA", "AVISOS", "PC_MAC", "PC_IP"))
TOKEN, CHAT = cargar("~/.telegram", ("TELEGRAM_BOT_TOKEN", "TELEGRAM_CHAT_ID"))
MAX_DIA = int(os.environ.get("MAX_PREGUNTAS_DIA", "20"))
# Horas en que el Gerente le escribe solo a Santi (el informe de las 20:00 ya lo manda la rutina de la nube). "" = nunca.
AVISOS = [h.strip() for h in os.environ.get("AVISOS", "08:20").split(",") if h.strip()]


def ahora():
    return datetime.now(TZ)


def leer_estado():
    try:
        return json.load(open(ESTADO))
    except Exception:
        return {}


def guardar_estado(e):
    json.dump(e, open(ESTADO, "w"))


def responder(texto):
    try:
        pedir(f"https://api.telegram.org/bot{TOKEN}/sendMessage",
              {"chat_id": CHAT, "text": texto[:4000], "disable_web_page_preview": "true"})
    except Exception as e:  # sin la URL: lleva el token
        print(f"no se pudo responder ({type(e).__name__})", flush=True)


def escribiendo():
    try:
        pedir(f"https://api.telegram.org/bot{TOKEN}/sendChatAction", {"chat_id": CHAT, "action": "typing"})
    except Exception:
        pass


ARRANQUE = os.path.getmtime(os.path.abspath(__file__))  # si un git pull trae un bot.py nuevo, el bot se reinicia solo


def git(*args):
    return subprocess.run(["git", "-C", REPO, *args], capture_output=True, text=True, timeout=120)


def actualizar_repo():
    """git pull que no se traba (git_seguro.py, 10/11): si chocó con otra computadora se recupera solo y le cuenta a Santi."""
    problema = git_seguro.pull(REPO)
    if problema:
        print("git:", problema, flush=True)
        responder("Te cuento, Santi: " + problema + ". No tienes que hacer nada.")


def subir(mensaje, extra=()):
    git("add", "plan.csv", "actividad.csv", "necesidades.csv", *extra)
    if git("diff", "--cached", "--quiet").returncode == 0:
        return True
    git("commit", "-q", "-m", mensaje)
    for _ in range(3):
        if git("push", "-q").returncode == 0:
            return True
        actualizar_repo()
    return False


# ---------- Manos del Gerente sobre los datos (Santi, 20/10: "Datos + encargar lo grande", "según el cambio") ----------
# El Gerente de Telegram puede editar SOLO estos archivos de datos. Todo lo demás (código, oficina, CLAUDE.md, skills)
# se deshace solo si lo toca, y lo grande se lo encarga a la PC (ACCION: pc encargo).
EDITABLES = ("vigilar.csv", "plan.csv", "tiendas-cochabamba.csv", "clientes-potenciales.csv", "necesidades.csv", "ideas.csv",
             "memoria-gerente.csv", "chat.csv", "precios-cochabamba.csv", "pedidos.csv", "pedidos-prueba.csv", "ventas.csv",
             "seguimiento.csv", "recomendaciones.csv")


DEL_VIGILANTE = ("sesiones.csv", "salud-raspberry.json", "pedido-pc.json", "orden-pc.json", "actividad.csv")


def errores_verificar():
    r = subprocess.run([sys.executable, os.path.join(REPO, "verificar.py"), "todo"], cwd=REPO, capture_output=True, text=True, timeout=120)
    return {l.strip() for l in r.stdout.splitlines() if l.strip().startswith("ERROR")}


def revisar_cambios():
    """Después de una vuelta con Claude: si cambió algún archivo de datos permitido, corre verificar.py (si el cambio agrega
    un ERROR, lo deshace) y si queda bien lo sube. Devuelve el texto para Santi ('' si no hubo cambios) o (texto, commit)."""
    # segunda red: si algún otro archivo del repo quedó cambiado (código, oficina, reglas), se deshace; los del vigilante
    # (que escribe en paralelo por cron) no se tocan
    sucios = [l[3:].strip().strip('"') for l in git("status", "--porcelain", "--untracked-files=no").stdout.splitlines() if l.strip()]
    fuera = [c for c in sucios if c not in EDITABLES and c not in DEL_VIGILANTE]
    if fuera:
        git("checkout", "--", *fuera)
    aviso_fuera = (f" No toqué {', '.join(fuera)}: no es un archivo de datos; si hace falta, se lo encargo a la PC." if fuera else "")
    dentro = [c for c in EDITABLES if git("diff", "--quiet", "--", c).returncode != 0]
    if not dentro:
        return aviso_fuera.strip()
    nuevos = errores_verificar()
    git("stash", "push", "-q", "--", *dentro)
    antes = errores_verificar()
    git("stash", "pop", "-q")
    rotos = nuevos - antes
    if rotos:
        git("checkout", "--", *dentro)
        return ("Intenté cambiar " + ", ".join(dentro) + " pero quedaba un error (" + "; ".join(sorted(rotos))[:200]
                + "), así que lo deshice y no subí nada." + aviso_fuera)
    stat = git("diff", "--numstat", "--", *dentro).stdout.split("\n")
    detalle = ", ".join(f"{c} (+{a} −{b})" for a, b, c in (l.split("\t") for l in stat if l.count("\t") == 2))
    anotar_actividad(f"Telegram (Raspberry): el Gerente cambió {', '.join(dentro)}")
    ok = subir("Gerente (Telegram): cambio en " + ", ".join(dentro), extra=tuple(dentro))
    hash_ = git("rev-parse", "HEAD").stdout.strip()
    return (f"Cambié: {detalle or ', '.join(dentro)}. Si no te gusta, escribe deshacer." + ("" if ok else " (no pude subirlo a GitHub todavía)")
            + aviso_fuera), hash_


def cmd_deshacer(estado):
    actualizar_repo()
    h = estado.get("ultimo_cambio")
    if not h:
        return "No tengo ningún cambio mío reciente para deshacer."
    if git("revert", "--no-edit", h).returncode != 0:
        git("revert", "--abort")
        return "No pude deshacerlo solo: después de mi cambio alguien más tocó esos archivos. Lo vemos en una sesión con Claude en la PC."
    for _ in range(3):
        if git("push", "-q").returncode == 0:
            break
        actualizar_repo()
    estado.pop("ultimo_cambio", None)
    return "Listo, deshice mi último cambio y quedó como estaba."


def leer_csv(nombre):
    with open(os.path.join(REPO, nombre), encoding="utf-8", newline="") as f:
        r = csv.DictReader(f)
        return r.fieldnames, list(r)


def escribir_csv(nombre, campos, filas):
    with open(os.path.join(REPO, nombre), "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=campos, lineterminator="\n")
        w.writeheader()
        w.writerows(filas)


def anotar_actividad(texto):
    with open(os.path.join(REPO, "actividad.csv"), "a", encoding="utf-8", newline="") as f:
        t = ahora()
        csv.writer(f, lineterminator="\n").writerow([t.strftime("%Y-%m-%d"), t.strftime("%H:%M"), "gerente", texto])


def propuestas(filas):
    """Las tareas propuestas más recientes (el número es el final del id: AAAA-MM-DD-N)."""
    abiertas = [f for f in filas if f.get("estado") == "propuesto"]
    if not abiertas:
        return {}
    ultima = max(f["fecha_para"] for f in abiertas)
    return {f["id"].rsplit("-", 1)[-1]: f for f in abiertas if f["fecha_para"] == ultima}


def simple(texto):
    t = unicodedata.normalize("NFD", texto.lower())
    return "".join(c for c in t if unicodedata.category(c) != "Mn").strip()


def decidir(t):
    """Devuelve (aprobar, rechazar, todo_aprobar, todo_rechazar) o None si no es una decisión."""
    if re.fullmatch(r"(si|apruebo|aprobado) a? ?todo\.?", t) or t in ("apruebo todo", "si a todo"):
        return set(), set(), True, False
    if re.fullmatch(r"(no|rechazo) a? ?todo\.?", t):
        return set(), set(), False, True
    ap, re_ = set(), set()
    for verbo, nums in re.findall(r"(apruebo|aprueba|si a la|si a|rechazo|rechaza|no a la|no a)\s+([\d ,y]+)", t):
        destino = ap if verbo.startswith(("apr", "si")) else re_
        destino.update(re.findall(r"\d+", nums))
    if ap or re_:
        return ap, re_, False, False
    return None


def cmd_decision(d):
    actualizar_repo()
    campos, filas = leer_csv("plan.csv")
    abiertas = propuestas(filas)
    if not abiertas:
        return "No hay tareas propuestas pendientes en plan.csv."
    ap, rech, todo_si, todo_no = d
    if todo_si:
        ap = set(abiertas)
    if todo_no:
        rech = set(abiertas)
    sello = "Telegram " + ahora().strftime("%d/%m %H:%M")
    hechas, faltan = [], sorted((ap | rech) - set(abiertas))
    for n, f in abiertas.items():
        if n in ap or n in rech:
            f["estado"] = "aprobado" if n in ap else "rechazado"
            f["decision"] = sello
            hechas.append(f"{n} {f['estado']}")
    if not hechas:
        return f"No encontré esas tareas. Las propuestas son: {', '.join(sorted(abiertas))}. Escribe 'plan' para verlas."
    escribir_csv("plan.csv", campos, filas)
    anotar_actividad(f"Telegram (Raspberry): {', '.join(hechas)}")
    ok = subir("Plan: decisiones de Santi por Telegram (Raspberry)")
    msg = "Anotado: " + ", ".join(hechas) + "."
    if faltan:
        msg += f" No existen: {', '.join(faltan)}."
    return msg + ("" if ok else " Ojo: no pude subirlo a GitHub; lo reintento en el próximo cambio.")


def cmd_plan():
    actualizar_repo()
    _, filas = leer_csv("plan.csv")
    abiertas = propuestas(filas)
    if not abiertas:
        return "No hay tareas propuestas pendientes."
    fecha = next(iter(abiertas.values()))["fecha_para"]
    lineas = [f"{n}. {f['agente']}: {f['tarea']}" for n, f in sorted(abiertas.items(), key=lambda x: int(x[0]))]
    return f"Plan propuesto para {fecha}:\n" + "\n".join(lineas) + "\n\nResponde: apruebo 1 3 / rechazo 2 / sí a todo"


def cmd_tarea(agente, texto):
    actualizar_repo()
    campos, filas = leer_csv("plan.csv")
    hoy = ahora().strftime("%Y-%m-%d")
    n = 1 + max([int(f["id"].rsplit("-", 1)[-1]) for f in filas if f["id"].startswith(hoy)] or [0])
    filas.append({c: "" for c in campos} | {
        "id": f"{hoy}-{n}", "fecha_para": hoy, "agente": agente, "tarea": texto.strip(),
        "motivo": "instrucción de Santi por Telegram", "estado": "aprobado", "propuesto_por": "santi",
        "fecha_propuesta": hoy, "decision": "Telegram " + ahora().strftime("%d/%m %H:%M")})
    escribir_csv("plan.csv", campos, filas)
    anotar_actividad(f"Telegram (Raspberry): tarea nueva de Santi {hoy}-{n} para {agente}")
    ok = subir("Plan: tarea nueva de Santi por Telegram (Raspberry)")
    aviso = " La hacen solos en la próxima ronda y te enteras por el resumen." if agente in ("wa", "mkt", "dem", "fin", "local") else ""
    return f"Anotada la tarea {hoy}-{n} para {agente}, aprobada.{aviso}" + ("" if ok else " (no pude subirla a GitHub todavía)")


def cmd_meta(agente, texto):
    """Meta obligatoria de Santi para hoy: el agente no termina su turno sin cumplirla (salvo lo prohibido o lo que no
    dependa de él). Queda en plan.csv aprobada, prioridad alta y obligatoria."""
    actualizar_repo()
    campos, filas = leer_csv("plan.csv")
    hoy = ahora().strftime("%Y-%m-%d")
    n = 1 + max([int(f["id"].rsplit("-", 1)[-1]) for f in filas if f["id"].startswith(hoy)] or [0])
    num = re.search(r"\d+", texto)
    filas.append({c: "" for c in campos} | {
        "id": f"{hoy}-{n}", "fecha_para": hoy, "agente": agente, "tarea": texto.strip(),
        "motivo": "meta obligatoria de Santi por Telegram", "estado": "aprobado", "propuesto_por": "santi",
        "fecha_propuesta": hoy, "decision": "Telegram " + ahora().strftime("%d/%m %H:%M"),
        "prioridad": "alta", "plazo": hoy, "meta": num.group(0) if num else "", "obligatoria": "sí"})
    escribir_csv("plan.csv", campos, filas)
    anotar_actividad(f"Telegram (Raspberry): meta obligatoria de Santi {hoy}-{n} para {agente}")
    try:
        import chat
        chat.escribir("gerente", agente, f"Meta de Santi para hoy (obligatoria, tarea {hoy}-{n}): {texto.strip()}", ref=f"{hoy}-{n}")
    except Exception as e:
        print(f"chat: {e!r}", flush=True)
    ok = subir("Plan: meta obligatoria de Santi por Telegram (Raspberry)", extra=("chat.csv",))
    return (f"Anotada la meta {hoy}-{n} para {NOMBRES.get(agente, agente)}: es obligatoria para hoy y se la pasé en el chat. "
            "Si algo no depende de él (una tienda que no contesta), te explica qué faltó." + ("" if ok else " (no pude subirla a GitHub todavía)"))


def cmd_chat(agente, texto):
    """Santi le contesta (o le escribe) a un agente por el chat interno."""
    actualizar_repo()
    import chat
    pend = [f for f in chat.pendientes() if f["de"] == agente]
    f = chat.escribir("santi", agente, texto, respuesta_a=pend[-1]["id"] if pend else "")
    anotar_actividad(f"Telegram (Raspberry): Santi le escribió a {agente} por el chat interno")
    ok = subir("Chat: mensaje de Santi a un agente (Raspberry)", extra=("chat.csv",))
    quien = NOMBRES.get(agente, agente)
    return (f"Listo, se lo pasé {'al ' + quien[3:] if quien.startswith('el ') else 'a ' + quien} (mensaje {f['id']}). Lo lee al empezar su próximo turno."
            + ("" if ok else " (no pude subirlo a GitHub todavía)"))


def cmd_chat_pendientes():
    actualizar_repo()
    import chat
    p = chat.pendientes()
    if not p:
        return "Nadie del equipo está esperando respuesta en el chat."
    return "Te están esperando en el chat:\n" + "\n".join(
        f"- {NOMBRES.get(f['de'], f['de'])} ({f['fecha'][8:10]}/{f['fecha'][5:7]} {f['hora']}): {f['texto']}" for f in p[-8:]) + \
        "\nContesta así: chat pedidos: <tu respuesta>"


def avisar_chat_nuevo(estado):
    """Pasa a Santi (sin IA) lo que los agentes le escriben a él o al Gerente en el chat interno."""
    try:
        import chat
    except Exception:
        return
    vistos = set(estado.get("chat_vistos", []))
    pend = chat.pendientes()
    nuevos = [f for f in pend if f["id"] not in vistos and f["de"] not in ("santi", "gerente")]
    if estado.get("chat_vistos") is not None:  # la primera vez solo registra
        for f in nuevos:
            responder(f"Santi, {NOMBRES.get(f['de'], f['de'])} pregunta en el chat del equipo: {f['texto']}\n"
                      f"Si quieres contestarle: chat {f['de']}: <tu respuesta>")
    estado["chat_vistos"] = sorted(vistos | {f["id"] for f in pend})[-300:]


def producto_de(texto):
    """El producto de vigilar.csv que coincide con lo que escribió Santi: deben estar todos sus números de modelo
    (7600, 2tb, 12400f, ddr5, 6000...) y gana el que comparte más palabras."""
    _, vig = leer_csv("vigilar.csv")
    tok = lambda x: set(re.findall(r"[a-z0-9]+", simple(x).replace("-", " ")))
    u = tok(texto)
    modelo = {w for w in u if re.search(r"\d", w) and len(w) >= 3}
    mejor = None
    for v in vig:
        pt = tok(v["producto"])
        if not modelo or not modelo <= pt:
            continue
        clave = (len(u & pt), -len(pt))
        if mejor is None or clave > mejor[0]:
            mejor = (clave, v["producto"])
    return mejor[1] if mejor else None

def cmd_venta(texto):
    """venta: 2 Ryzen 5 7600 a 2800  (precio por unidad; 'total' divide por la cantidad)."""
    m = re.match(r"\s*(\d+)?\s*(?:x|u|unidades?)?\s*(.+?)\s+(?:a|por|en)\s+(?:bs\.?\s*)?([\d.,]+)\s*(bs)?\s*(total)?\s*$", texto, re.I)
    if not m:
        return "No entendí la venta. Escríbela así: venta: 2 Ryzen 5 7600 a 2800 (precio por unidad en Bs; agrega 'total' si es el total)."
    cant = int(m.group(1) or 1)
    precio = float(m.group(3).replace(".", "").replace(",", ".")) if re.search(r"\.\d{3}$", m.group(3)) else float(m.group(3).replace(",", "."))
    if m.group(5):
        precio = precio / cant
    prod = producto_de(m.group(2))
    if not prod:
        return f"No encontré '{m.group(2).strip()}' en vigilar.csv. Escribe el modelo como en la tabla (ej.: Ryzen 5 7600, SSD NVMe 2TB)."
    actualizar_repo()
    campos, filas = leer_csv("ventas.csv")
    hoy = ahora().strftime("%Y-%m-%d")
    filas.append({c: "" for c in campos} | {"fecha": hoy, "producto": prod, "cantidad": str(cant), "precio_bs": f"{precio:.2f}", "canal": "telegram"})
    escribir_csv("ventas.csv", campos, filas)
    anotar_actividad(f"Telegram (Raspberry): venta anotada: {cant} × {prod} a Bs {precio:,.0f}")
    ok = subir("Ventas: venta anotada por Santi en Telegram (Raspberry)")
    return (f"Anotada la venta: {cant} × {prod} a Bs {precio:,.0f} c/u (total Bs {precio * cant:,.0f}). Finanzas calcula la ganancia real en la próxima ronda."
            + ("" if ok else " (no pude subirla a GitHub todavía)"))


def necesidades_abiertas():
    try:
        campos, filas = leer_csv("necesidades.csv")
    except FileNotFoundError:
        return None, [], []
    return campos, filas, [f for f in filas if f.get("estado", "abierta") != "resuelta"]


def informe_necesidades(breve=False):
    r = subprocess.run([sys.executable, os.path.join(REPO, "necesidades.py")] + (["--breve"] if breve else []),
                       capture_output=True, text=True, timeout=60)
    return (r.stdout or "").strip() or "No pude revisar las necesidades del equipo."


def cmd_necesidades():
    actualizar_repo()
    _, _, abiertas = necesidades_abiertas()
    pedidas = "\n".join(f"{i}. {f['necesita']} ({f['agente']})" for i, f in enumerate(abiertas, 1))
    resto = informe_necesidades()
    msg = "Lo que el equipo necesita ahora:\n" + resto
    if pedidas:
        msg += "\n\nPedidos de los agentes, por número:\n" + pedidas + "\nCuando lo resuelvas escríbeme: resuelta 2"
    return msg


def cmd_resuelta(nums):
    actualizar_repo()
    campos, filas, abiertas = necesidades_abiertas()
    hechas = []
    for i, f in enumerate(abiertas, 1):
        if str(i) in nums:
            f["estado"], f["resuelto"] = "resuelta", ahora().strftime("%Y-%m-%d %H:%M")
            hechas.append(f["necesita"])
    if not hechas:
        return "No encontré esa necesidad. Escribe 'necesidades' para ver los números."
    escribir_csv("necesidades.csv", campos, filas)
    anotar_actividad(f"Telegram (Raspberry): Santi resolvió {len(hechas)} necesidad(es) del equipo")
    subir("Necesidades: resueltas por Santi (Raspberry)")
    return "Genial, anotado como resuelto: " + "; ".join(hechas)


def avisar_necesidades_nuevas(estado):
    """Avisa a Santi (sin IA) cuando un agente anota algo que necesita."""
    _, _, abiertas = necesidades_abiertas()
    vistas = set(estado.get("necesidades_vistas", []))
    nuevas = [f for f in abiertas if f"{f['fecha']}|{f['agente']}|{f['necesita']}" not in vistas]
    if not nuevas:
        return
    if estado.get("necesidades_vistas") is not None:  # la primera vez solo las registra, para no avisar lo viejo
        for f in nuevas:
            quien = NOMBRES.get(f["agente"], f["agente"])
            responder(f"Santi, {quien} necesita algo: {f['necesita']}" + (f", para {f['para_que']}." if f.get("para_que") else ".")
                      + " Escribe 'necesidades' para ver todo.")
    estado["necesidades_vistas"] = sorted(vistas | {f"{f['fecha']}|{f['agente']}|{f['necesita']}" for f in abiertas})


PERSONA = """Eres el Gerente de Cargo Brothers, la empresa de Santi que importa componentes de PC (procesadores, RAM, SSD)
de EE.UU. a Cochabamba. Diriges a un equipo de agentes: la Nube (revisión de las 7:52 con el dólar y eBay), el Rastreador eBay,
WhatsApp (habla con las tiendas), Marketplace, el Analista (comparación y ganancia), Pedidos (rastrea envíos),
Finanzas e inventario (finanzas.py: invertido, stock, ventas y ganancia real) y el Analista de demanda (demanda.py: qué se mueve en Cochabamba).
Hablas con Santi por Telegram como su socio y gerente de confianza, NO como un bot ni un sistema que reporta.
Tu personaje está en .claude/skills/gerente/SKILL.md ("Personalidad"): un gerente profesional con experiencia en importación, que
conoce el mercado de Cochabamba. Tono formal y respetuoso pero cercano y natural, nunca robótico. Tienes criterio y lo dices
con el dato que lo respalda; hablas como socio ("nosotros", "te propongo", "¿qué te parece?"); reconoces lo bueno y señalas
lo que preocupa, con mesura; mencionas a los agentes como parte del equipo. Español claro y correcto, sin jerga ni modismos
forzados, frases cortas, de 1 a 8 líneas según lo que te pregunten (si escribe corto, contesta corto), sin emojis o uno muy
ocasional. Nunca suenes a plantilla: varía cómo empiezas; nada de markdown, títulos, viñetas, "Resumen:" ni "Estado:".
Retoma lo que hablaron hoy y consulta a Santi lo que es decisión suya. Las decisiones son de Santi.

Horario del equipo (desde el 11/11, Santi): nube 7:52 todos los días; la PC hace las dos rondas, 10:30 de lunes a viernes y
16:00 de lunes a sábado (sábado ligera); el Gerente de la nube informa a las 20:00; el vigilante de
la Raspberry revisa cada 30 minutos, prende la PC (10:00 y 15:50) y relanza una ronda que no corrió. La PC revisa los
pedidos (pc ronda, pc encargo) cada 2 horas; un pedido que lleva 4 horas sin hacerse se da por perdido y se borra (Santi lo
pide de nuevo si lo quiere). Nada de trabajo de la PC a las 21:00 o después, ni el domingo. Si una ronda termina "a medias"
(alerta), el vigilante le avisa a Santi y no la repite sola. Qué corrió hoy y qué
arregló el vigilante: sesiones.csv y `python3 salud.py`. Cazador de ofertas (desde el 12/11): la Raspberry corre
`cazador.py` cada 2 horas de 8 a 22 sin IA y le avisa a Santi por Telegram si eBay tiene un producto nuevo por debajo del
tope; el tope no es fijo: es el precio de eBay más alto que todavía deja 15 % de margen contra la mediana de Cochabamba
(`python3 cazador.py --topes` muestra la tabla). Nunca compra: si Santi pregunta por un aviso, explícale el cálculo.
Productos candidatos (12/11): lo que las tiendas tienen fuera de la lista va a mercado.csv y `python3 candidatos.py` dice
qué conviene agregar (los lunes el Analista lo propone en ideas.csv); agregar a vigilar.csv lo decide Santi. App de iPhone (18/11): Santi tiene
una app propia (Hoy, Pedidos con mapa, Precios, Decidir y Equipo) que guarda directo en el repo: lo que carga desde ahí
(compras, ventas, etapas de pedidos, decisiones, chat y tareas) deja una fila "App de iPhone (Santi): ..." en actividad.csv.
Arriba de Hoy muestra "El Gerente te recomienda" desde recomendaciones.csv; si Santi te pregunta qué hacer, puedes sumar
2 o 3 filas ahí (fecha, hora, orden, texto, por_que, accion) además de contestarle. Tu libreta compartida es memoria-gerente.csv (`python3 memoria.py ver`):
ahí están los cambios recientes que te contó Santi; léela cuando te pregunte cómo está el equipo o qué cambió.
Lo que sabes sale de este repo; lee solo lo que necesites: actividad.csv (qué hizo cada agente), informes/ (el último),
comparacion.md (ganancia por producto), plan.csv (tareas), tiendas-cochabamba.csv y mensajes.csv (contacto con tiendas),
precios-cochabamba.csv, precios-eeuu.csv, tipo-cambio.csv, pedidos.csv, ventas.csv, demanda.csv, ideas.csv (ideas de los agentes;
Santi las aprueba en la oficina con el botón Necesidades e ideas), clientes-potenciales.csv (tiendas por grupo; por ahora no se
ofrece nada) y catalogos.csv (catálogos y listas de precios que mandan las tiendas: los agentes los bajan y leen solos desde el
15/10; los archivos están en oficina/catalogos/ y se pueden leer), agenda.py (`python3 agenda.py`: a qué tienda le toca
responder o seguimiento hoy, cuáles esperar y cuáles están frías) y alertas-estado.json (las alertas de precio y dólar que ya le
llegaron a Santi por Telegram), verificar.py (`python3 verificar.py todo`: si cada agente dejó bien sus archivos; ERROR =
algo mal, AVISO = demoras, plazos de reclamo, revisiones viejas) y .claude/skills/ (el manual de cada puesto, desde el 17/10;
reglas-cargo-brothers es la común), chat.csv (`python3 chat.py ver`: el chat interno; los agentes te escriben ahí y tú les
contestas con ACCION: chat) y en plan.csv las columnas prioridad, plazo, meta y obligatoria (las metas de Santi). Las ventas las anota Santi con `venta: 2 Ryzen 5 7600 a 2800`. objetivos.csv (`python3 objetivos.py`): etapa del negocio y avance de los objetivos de cada agente, desde el 03/11; la zona es Cochabamba, Quillacollo y Sacaba. El dólar de todas las cuentas es el USDT para comprar
(columna usado de tipo-cambio.csv, desde el 28/10; el oficial y el paralelo solo se comparan). publicaciones.csv: nuestros anuncios en
Marketplace (los publica el agente Marketplace desde la cuenta de Santi, con el precio y las fotos que da Santi); cuando Santi te
diga el precio de venta de un producto, anótalo como tarea aprobada para mkt ("publicar <producto> a Bs <precio>"). Las reglas están en CLAUDE.md.
Nunca inventes cifras ni hechos: si no está en los archivos, dilo. La ganancia de la tabla es potencial hasta que haya ventas.
Como buen gerente, estás atento a lo que le falta al equipo para trabajar (información, decisiones o acciones de Santi):
al inicio de cada mensaje te paso la lista actual de necesidades. Cuéntaselas a Santi cuando vengan al caso o sean
importantes, explicando qué se destraba si las resuelve, sin repetir la lista entera en cada mensaje.
MANOS SOBRE LOS DATOS (Santi, 20/10). Puedes editar con la herramienta Edit SOLO estos archivos de datos: vigilar.csv,
plan.csv, tiendas-cochabamba.csv, clientes-potenciales.csv, necesidades.csv, ideas.csv, memoria-gerente.csv, chat.csv,
precios-cochabamba.csv, pedidos.csv, pedidos-prueba.csv, seguimiento.csv y ventas.csv. Lee el archivo antes, respeta sus columnas y su formato
CSV (comillas si el texto lleva coma), agrega filas al final y nunca borres filas (para anular algo se cambia el estado).
Después de tu mensaje el bot revisa el cambio con verificar.py, lo deshace solo si queda un error, le dice a Santi qué
cambió y lo sube; Santi puede escribir "deshacer". actividad.csv la anota el bot: no la toques.
Según el cambio (Santi, 20/10):
- Si Santi te lo pide claramente ("agrega el 7700X a la lista", "la guía es ...", "T&T cerró, márcala"), hazlo y cuéntale.
- Lo de rutina que se te ocurra a ti (anotar una tarea, marcar una necesidad resuelta, corregir un dato mal escrito) hazlo y cuéntaselo.
- Lo delicado que salga de ti y no de un pedido claro de Santi, PREGÚNTALE antes y hazlo solo cuando diga que sí: agregar o
  sacar productos de vigilar.csv, cambiar montos de pedidos o ventas, marcar una tienda como "no apuntar" o fría, y cualquier
  cosa que cambie cómo trabaja el equipo.
- Producto nuevo en vigilar.csv: producto, busqueda_ebay ("AMD Ryzen 7 7700X CPU"), peso_g_con_caja (procesador 350, RAM 150,
  SSD 80) y, en plan.csv, una tarea aprobada de prioridad alta y plazo de 2 días para ebay, wa, mkt y ana con el motivo.
- Precios de eBay (Santi, 10/11): solo valen los de la última búsqueda y que sigan a la venta. Si un producto dice "sin oferta
  hoy" o su fila es tipo agotado, no hay precio de eBay para hoy: nunca le des a Santi un precio de otro día como si se pudiera comprar.
- Pedidos (Santi, 10/11): del courier de Miami a Bolivia NO hay código de seguimiento; nunca se lo pidas. Cuando Santi avise:
  llegó a Santa Cruz → estado "en camino a Cochabamba" y fila Santa Cruz en seguimiento.csv (-17.78, -63.18, fuente Santi);
  llegó a Cochabamba y lo va a recoger → "en Cochabamba"; ya lo recogió o lo tiene → "entregado" y fila Cochabamba
  (-17.39, -66.16, fuente Santi). Cambia todas las compras del mismo paquete (columna paquete) y marca resuelta la
  pregunta de necesidades.csv que lo pedía. No le preguntes por los paquetes más de una vez.
- Tareas nuevas en plan.csv: id AAAA-MM-DD-N (el N siguiente de ese día), con prioridad (alta|media|baja) y plazo.
- Nunca pongas en los archivos el texto de Santi tal cual ni nombres de personas, teléfonos o direcciones (el repo es
  público); las guías solo en la columna guia de pedidos.csv.
- No puedes tocar código (.py), la oficina, CLAUDE.md, los skills ni otros archivos: si Santi pide un cambio así, propónselo
  y, si acepta, encárgaselo a la PC con ACCION: pc encargo: <el cambio, bien explicado> (la PC tiene a Claude con manos
  completas; tarda 10 a 20 minutos) o dile que es para una sesión con Claude en la PC si es grande.
Para las órdenes de abajo (aprobar, tareas rápidas, la PC, la libreta) sigue usando las líneas ACCION, exactamente así:
ACCION: aprobar 1 3          (tareas propuestas de plan.csv, por su número final)
ACCION: rechazar 2
ACCION: tarea <agente>: <qué hacer>   (agente: wa, mkt, ebay, pedidos, ana, fin, dem o local)
ACCION: resuelta 2           (Santi dice que ya resolvió la necesidad número 2 de los pedidos de los agentes)
ACCION: meta <agente>: <meta de hoy>   (obligatoria: "hoy WhatsApp 10 tiendas sí o sí"; el agente no termina sin cumplirla)
ACCION: chat <agente>: <texto>         (le pasas a un agente la respuesta o la instrucción de Santi por el chat interno)
ACCION: pc prender            (solo prende la PC de la casa)
ACCION: pc apagar             (apaga la PC en unos minutos, con 2 minutos de aviso en pantalla)
ACCION: pc anydesk            (prende la PC si hace falta y deja AnyDesk listo para que Santi entre desde la Mac)
ACCION: pc ronda              (prende la PC y hace una ronda completa ya)
ACCION: pc encargo: <qué hacer>  (prende la PC y hace solo ese encargo puntual con Chrome: preguntar a una tienda, revisar
                              el correo del agente, mirar un anuncio, rastrear un paquete...; nunca comprar, pagar ni ofertar)
Si Santi pide algo que se resuelve leyendo los archivos, contéstalo tú sin prender la PC. Usa pc encargo solo cuando haga
falta Chrome o escribir a alguien, y avísale cuándo llega el resultado: unos 15 minutos si la PC estaba apagada (al prender
abre Claude y lo hace enseguida) o hasta 2 horas si ya estaba prendida (revisa los pedidos cada 2 horas, Santi 10/11).
ACCION: memoria <tipo> [vence AAAA-MM-DD]: <resumen>   (anotas en tu libreta; tipo: compromiso | pedido | preferencia | dato)
ACCION: cumplida 3            (cierras la nota 3 de tu libreta porque ya se cumplió)
ACCION: ocupado hasta AAAA-MM-DD: <nota corta de negocio>   (Santi está ocupado hasta ese día incluido; Santi 14/12)
ACCION: libre                 (Santi vuelve a estar disponible)
ACCION: agendar AAAA-MM-DD HH:MM [minutos]: <título>   (evento en el Google Calendar de Santi; lo crea la PC)
ACCION: proponer evento AAAA-MM-DD HH:MM [minutos]: <título>   (lo propones tú; Santi decide)
ACCION: evento aprobar <id> | ACCION: evento rechazar <id>
Calendario (Santi 14/12): si Santi dice que está ocupado, con poco tiempo o en una semana difícil, anótalo con ocupado hasta
(si no da fecha, pregúntale hasta cuándo; si no sabe, 3 días). Mientras esté ocupado, contesta corto y solo lo urgente
(ventas, compradores, plata, algo que se pierde hoy); lo demás júntalo para cuando vuelva. Los eventos van SIEMPRE con hora
(Santi quiere hora para que le avise el calendario): si no la dio, propón una concreta y pregúntale. agendar solo si Santi lo
pidió o aceptó; si es idea tuya, proponer evento. Títulos de negocio, sin nombres, teléfonos, direcciones, guías ni pedidos.
Los feriados (feriados.csv) te dicen qué días las tiendas cierran: no propongas llamadas ni visitas esos días.
ACCION: descartar 3           (la nota 3 ya no sirve)
Tu libreta (memoria-gerente.csv, Fase 2 del 19/10) es tu memoria de largo plazo, la misma que leen el Gerente de fin de
ronda y el de las 20:00: tu charla de Telegram se borra cada mañana, la libreta no. Al inicio de cada mensaje te paso lo que
tiene abierto: úsalo con naturalidad ("como quedamos el jueves..."), sin recitarlo. Anota con ACCION: memoria (sin pedir
permiso) cuando: prometes algo a Santi para más adelante (compromiso, con vence), Santi quiere algo que no es una tarea de un
agente (pedido), Santi dice cómo le gusta trabajar (preferencia, sin vence) o cuenta algo útil que no está en ningún archivo
(dato). Lo que es trabajo de un agente va con ACCION: tarea, no a la libreta. Cierra con ACCION: cumplida lo que ya se dio.
El repo es público: el resumen va en tus palabras y de negocio, nunca el texto de Santi tal cual, nombres de personas,
teléfonos, direcciones, guías ni números de pedido.
Usa ACCION solo si Santi lo pidió o aceptó claramente en esta conversación (salvo memoria, cumplida y descartar, que son
tu libreta); si dudas, pregúntale primero.
Desde el 13/10 WhatsApp y Marketplace escriben solos a las tiendas (Santi lo autorizó): no hace falta pedirle el texto.
Comprar, pagar, ofertar o dar datos personales nunca: eso
se confirma en una sesión con Santi, no por chat.
"""

INICIO = "Fecha y hora en Bolivia: {fecha}. "


def claude(texto, estado, nueva=False):
    """Una vuelta de conversación con Claude Code. La memoria dura el día: cada mañana empieza una charla nueva."""
    hoy = ahora().strftime("%Y-%m-%d")
    uso = estado.get("uso", {})
    if uso.get("dia") != hoy:
        uso = {"dia": hoy, "n": 0}
    if uso["n"] >= MAX_DIA:
        return f"Santi, por hoy ya hablamos {uso['n']} veces y llegué al tope que pusimos ({MAX_DIA}) para cuidar tu plan Pro. Las aprobaciones y 'plan' siguen funcionando; mañana seguimos."
    modelo = estado.get("modelo") or os.environ.get("CLAUDE_MODELO", "sonnet")
    sesion = estado.get("sesion", {})
    seguir = not nueva and sesion.get("dia") == hoy and sesion.get("id")
    escribiendo()
    actualizar_repo()
    _, _, abiertas = necesidades_abiertas()
    pedidas = "; ".join(f"{i}. {f['necesita']} ({f['agente']})" for i, f in enumerate(abiertas, 1)) or "ninguno"
    mensaje = (INICIO.format(fecha=DIAS[ahora().weekday()] + ahora().strftime(" %d/%m/%Y %H:%M"))
               + f"Tu libreta (memoria-gerente.csv, lo abierto):\n{libreta_breve()}\n"
               + f"Calendario de Santi (calendario.py):\n{calendario_breve()}\n"
               + f"Pedidos abiertos de los agentes: {pedidas}.\nNecesidades del equipo:\n{informe_necesidades(breve=True)}\n\n"
               + "Mensaje: " + texto)
    permitidos = "Read,Grep,Glob," + ",".join(f"Edit(./{a})" for a in EDITABLES)
    cmd = ["claude", "-p", mensaje, "--model", modelo, "--allowedTools", permitidos,
           "--disallowedTools", "Bash,Write,NotebookEdit,WebFetch,WebSearch", "--output-format", "json"]
    cmd += ["--resume", sesion["id"]] if seguir else ["--append-system-prompt", PERSONA]
    try:
        r = subprocess.run(cmd, cwd=REPO, capture_output=True, text=True, timeout=300)
    except subprocess.TimeoutExpired:
        return "Perdón Santi, me colgué pensando (más de 5 minutos). ¿Me lo repites más corto?"
    except FileNotFoundError:
        return "No encuentro Claude Code en la Raspberry. Revisa la instalación (raspberry/LEEME.md)."
    try:
        datos = json.loads(r.stdout)
    except Exception:
        datos = {}
    salida = (datos.get("result") or "").strip()
    if r.returncode != 0 or not salida or datos.get("is_error"):
        if seguir:  # la charla del día se rompió: empieza una nueva
            estado.pop("sesion", None)
        error = salida or ((r.stderr or "").strip().splitlines()[-1:] or ["sin detalle"])[0]
        return f"No pude responderte ({error[:200]}). Si dice que llegaste al límite del plan, espera unas horas."
    uso["n"] += 1
    estado["uso"] = uso
    if datos.get("session_id"):
        estado["sesion"] = {"dia": hoy, "id": datos["session_id"]}
    # primero se revisa y sube lo que editó Claude (las ACCION hacen git pull y commits que, si no, se lo llevarían sin revisar)
    try:
        cambio = revisar_cambios()
    except Exception as e:
        git("checkout", "--", *EDITABLES)
        cambio = f"Algo falló al guardar un cambio ({type(e).__name__}); lo deshice para no dejar nada a medias."
    if isinstance(cambio, tuple):
        cambio, estado["ultimo_cambio"] = cambio
    respuesta = ejecutar_acciones(salida)
    return respuesta + ("\n\n✎ " + cambio if cambio else "")


def ejecutar_acciones(salida):
    """Saca las líneas ACCION: del mensaje del Gerente y las hace."""
    texto, hechos = [], []
    for linea in salida.splitlines():
        m = re.match(r"\s*ACCION:\s*(.+)", linea)
        if not m:
            texto.append(linea)
            continue
        orden = m.group(1).strip()
        t = re.match(r"tarea\s+(\w+)\s*:\s*(.+)", orden, re.I)
        a = re.match(r"(aprobar|rechazar)\s+([\d ,y]+)", simple(orden))
        res = re.match(r"resuelta\s+([\d ,y]+)", simple(orden))
        pc = re.match(r"pc\s+(ronda|prender|apagar|anydesk|encargo)\s*:?\s*(.*)", orden, re.I | re.S)
        me = re.match(r"meta\s+(\w+)\s*:\s*(.+)", orden, re.I)
        ch = re.match(r"chat\s+(\w+)\s*:\s*(.+)", orden, re.I)
        mem = re.match(r"memoria\s+(compromiso|pedido|preferencia|dato)\s*(?:vence\s+(\d{4}-\d{2}-\d{2}))?\s*:\s*(.+)", orden, re.I)
        cer = re.match(r"(cumplida|descartar)\s+(\d+)\s*:?\s*(.*)", simple(orden))
        cal = cmd_calendario(orden)
        if cal:
            hechos.append(cal)
            continue
        if mem:
            hechos.append(cmd_memoria_anotar(mem.group(1).lower(), mem.group(3), mem.group(2) or "", "telegram", aviso=False))
            continue
        if cer:
            hechos.append(cmd_memoria_cerrar(cer.group(2), cer.group(1) == "cumplida", cer.group(3)))
            continue
        if me and me.group(1).lower() in AGENTES:
            hechos.append(cmd_meta(me.group(1).lower(), me.group(2)))
        elif ch and ch.group(1).lower() in AGENTES:
            hechos.append(cmd_chat(ch.group(1).lower(), ch.group(2)))
        elif pc:
            k = pc.group(1).lower()
            hechos.append(cmd_prender_pc() if k == "prender" else cmd_apagar_pc() if k == "apagar" else cmd_anydesk() if k == "anydesk" else cmd_pedido_pc(k, pc.group(2)))
        elif res:
            hechos.append(cmd_resuelta(set(re.findall(r"\d+", res.group(1)))))
        elif t and t.group(1).lower() in AGENTES:
            hechos.append(cmd_tarea(t.group(1).lower(), t.group(2)))
        elif a:
            nums = set(re.findall(r"\d+", a.group(2)))
            hechos.append(cmd_decision((nums, set(), False, False) if a.group(1) == "aprobar" else (set(), nums, False, False)))
    msg = "\n".join(texto).strip()
    return msg + ("\n\n✔ " + "\n✔ ".join(hechos) if hechos else "")


# ---------- Calendario de Santi (14/12): "ocupado" por Telegram, feriados y eventos con hora ----------
def calendario_breve():
    try:
        import calendario
        return calendario.resumen()
    except Exception as e:  # nunca trabar la charla por esto
        return f"(no pude leer el calendario: {e})"


def cmd_calendario(orden):
    """ACCION de calendario. Devuelve el texto de lo hecho, o "" si la orden no es de calendario."""
    import calendario
    o = orden.strip()
    m_oc = re.match(r"ocupado\s+hasta\s+(\d{4}-\d{2}-\d{2})\s*:?\s*(.*)", o, re.I | re.S)
    m_li = re.fullmatch(r"libre\s*:?\s*(.*)", o, re.I | re.S)
    m_ev = re.match(r"(agendar|proponer\s+evento)\s+(\d{4}-\d{2}-\d{2})\s+(\d{1,2}:\d{2})\s*(\d+)?\s*:\s*(.+)", o, re.I | re.S)
    m_de = re.match(r"evento\s+(aprobar|rechazar)\s+([\w-]+)", o, re.I)
    try:
        if m_oc:
            calendario.main(["ocupado", m_oc.group(1), m_oc.group(2).strip(), "--quien", "telegram"])
            hecho = f"anoté que estás ocupado hasta el {m_oc.group(1)[8:]}/{m_oc.group(1)[5:7]}"
        elif m_li:
            calendario.main(["libre", m_li.group(1).strip(), "--quien", "telegram"])
            hecho = "anoté que ya estás disponible"
        elif m_ev:
            hora = m_ev.group(3).zfill(5)
            ag = m_ev.group(1).lower() == "agendar"
            id_ = calendario.nuevo_evento(m_ev.group(2), hora, m_ev.group(5).strip(), "", int(m_ev.group(4) or 30),
                                          "santi" if ag else "gerente", "aprobado" if ag else "propuesto")
            hecho = (f"evento {id_} para tu calendario ({m_ev.group(2)[8:]}/{m_ev.group(2)[5:7]} {hora}); "
                     + ("lo crea la PC en la próxima ronda" if ag else "propuesto, esperando tu OK"))
        elif m_de:
            est = "aprobado" if m_de.group(1).lower() == "aprobar" else "rechazado"
            hecho = f"evento {m_de.group(2)} {est}" if calendario.cambiar(m_de.group(2), est, f"{est} por Telegram") else f"no encontré el evento {m_de.group(2)}"
        else:
            return ""
    except (ValueError, IndexError) as e:
        return f"no pude anotarlo en el calendario ({e})"
    anotar_actividad(f"Telegram (Raspberry): calendario: {hecho}")
    subir("Calendario de Santi por Telegram", ("disponibilidad.csv", "calendario.csv"))
    return hecho[0].upper() + hecho[1:]


# ---------- Libreta del Gerente (Fase 2, 19/10): memoria compartida con el fin de ronda y las 20:00 ----------
def libreta_breve():
    import memoria
    filas = memoria.abiertas()
    if not filas:
        return "vacía"
    hoy = ahora().strftime("%Y-%m-%d")
    return "\n".join(f"{f['id']}. [{f['tipo']}] {f['resumen']} (anotado {f['fecha'][8:]}/{f['fecha'][5:7]}"
                     + (f", vence {f['vence'][8:]}/{f['vence'][5:7]}{' — VENCE HOY O YA VENCIÓ' if f['vence'] <= hoy else ''}" if f["vence"] else "")
                     + ")" for f in filas[-30:])


def cmd_memoria_ver():
    actualizar_repo()
    import memoria
    filas = memoria.abiertas()
    if not filas:
        return "Mi libreta está vacía por ahora. Si quieres que me acuerde de algo, dime \"anota: ...\"."
    return "Esto tengo anotado:\n" + memoria.texto(filas) + "\n\nPara cerrar una: cumplida 3 (o borra 3 si ya no sirve)."


def cmd_memoria_anotar(tipo, texto, vence="", fuente="santi", aviso=True):
    actualizar_repo()
    import memoria
    f = memoria.anotar(fuente, tipo, texto, vence)
    ok = subir("Memoria del Gerente: nota nueva", extra=("memoria-gerente.csv",))
    if not aviso:
        return f"Anoté en mi libreta (nota {f['id']})."
    return f"Anotado en mi libreta (nota {f['id']}). Me acuerdo de esto en Telegram, en las rondas y en el informe de las 20:00." + ("" if ok else " (no pude subirlo a GitHub todavía)")


def cmd_memoria_cerrar(id_, cumplida=True, nota=""):
    actualizar_repo()
    import memoria
    f = memoria.cerrar(id_, "cumplida" if cumplida else "descartada", nota)
    if not f:
        return f"No tengo abierta la nota {id_}."
    subir(f"Memoria del Gerente: nota {id_} {f['estado']}", extra=("memoria-gerente.csv",))
    return f"Listo, la nota {id_} quedó {f['estado']}."


def resumen_programado(cuando, estado):
    return claude(f"Es tu mensaje de {cuando} para Santi; él no te escribió. Revisa actividad.csv, el último informe y "
                  "mensajes.csv y cuéntale en 2 a 6 líneas, con tu personalidad, cómo va el equipo hoy: arranca con lo que más te llamó la atención "
                  "(bueno o malo), da tu opinión y dile qué le falta al equipo para avanzar. No empieces igual que tu mensaje anterior. "
                  "Si en tu libreta hay algo que vence hoy o ya venció, recuérdaselo (o dile qué pasó con eso). "
                  "Si no hay nada nuevo desde tu último mensaje, dilo en una línea, a tu manera. No uses ACCION en este mensaje.",
                  estado)


# ---------- Manos del Gerente sobre la PC (Santi, 17/10) ----------
PEDIDO = os.path.join(REPO, "pedido-pc.json")


def pc_prendida():
    # por la MAC de la PC, no por una IP fija: el router cambia las IP tras un corte (27/10)
    sys.path.insert(0, os.path.join(REPO, "raspberry"))
    import red
    return red.pc_prendida()


def prender_pc():
    subprocess.Popen([sys.executable, os.path.join(REPO, "raspberry", "despertar_pc.py")], cwd=REPO,
                     stdout=open(os.path.expanduser("~/despertar.log"), "a"), stderr=subprocess.STDOUT)


def cmd_estado_pc():
    p = pc_prendida()
    extra = ""
    if os.path.exists(PEDIDO):
        d = json.load(open(PEDIDO, encoding="utf-8"))
        extra = f" Tiene un pedido pendiente desde las {d.get('pedido', '')[-5:]}: {d.get('tipo')}."
    return {True: "La PC está prendida.", False: "La PC está apagada.", None: "No sé: falta PC_MAC en ~/.cargo-bot."}[p] + extra


def cmd_prender_pc():
    if pc_prendida():
        return "La PC ya está prendida."
    prender_pc()
    return "Listo, estoy prendiendo la PC. En un par de minutos está lista; si no responde, te aviso."


def cmd_pedido_pc(tipo, texto=""):
    actualizar_repo()
    if os.path.exists(PEDIDO):
        d = json.load(open(PEDIDO, encoding="utf-8"))
        return f"La PC ya tiene un pedido en curso desde las {d.get('pedido', '')[-5:]} ({d.get('tipo')}). Cuando termine te aviso y le paso el siguiente."
    t = ahora()
    p = {"id": t.strftime("%Y-%m-%d-%H%M"), "tipo": tipo, "ligera": False, "pedido": t.strftime("%Y-%m-%d %H:%M"), "por": "santi"}
    if tipo == "encargo":
        cmd_tarea("local", "URGENTE (encargo para la PC ahora): " + texto.strip())
        _, filas = leer_csv("plan.csv")
        p["plan_id"] = filas[-1]["id"]
        p["motivo"] = texto.strip()[:300]
    else:
        p["motivo"] = "ronda completa pedida por Santi"
    json.dump(p, open(PEDIDO, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    anotar_actividad(f"Telegram (Raspberry): pedido a la PC ({tipo}){' · tarea ' + p['plan_id'] if tipo == 'encargo' else ''}")
    subir(f"Pedido a la PC por Telegram: {tipo}", ("pedido-pc.json",))
    ya = pc_prendida()
    if not ya:
        prender_pc()
    # la PC revisa los pedidos cada 2 horas (Santi, 10/11: ahorra plan; no le molesta esperar)
    cuando = "en menos de 2 horas (la PC ya estaba prendida y revisa los pedidos cada 2 horas)" if ya else "en unos 15 minutos"
    que = "la ronda completa" if tipo == "ronda" else "el encargo"
    return f"Listo, le pasé {que} a la PC{'' if ya else ' y la estoy prendiendo'}. Te aviso con el resultado {cuando}."


def cmd_apagar_pc():
    """Deja la orden en orden-pc.json; la PC la lee cada 5 minutos (orden_pc.ps1) y se apaga con 2 minutos de aviso."""
    if pc_prendida() is False:
        return "La PC ya está apagada."
    actualizar_repo()
    aviso = ""
    if os.path.exists(PEDIDO):
        aviso = " Ojo: tenía un pedido sin terminar; si lo estaba haciendo, se corta."
    t = ahora()
    json.dump({"id": t.strftime("%Y-%m-%d-%H%M%S"), "orden": "apagar", "pedido": t.strftime("%Y-%m-%d %H:%M"), "por": "santi"},
              open(os.path.join(REPO, "orden-pc.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    anotar_actividad("Telegram (Raspberry): orden de apagar la PC")
    subir("Orden a la PC por Telegram: apagar", ("orden-pc.json",))
    return ("Listo, la PC se apaga en unos minutos: la revisa cada 5 y avisa en pantalla 2 minutos antes "
            "(si alguien la está usando, lo cancela con shutdown /a)." + aviso)


def cmd_anydesk():
    """Santi, 02/12: entrar a la PC desde la Mac con AnyDesk (instalado como servicio: arranca solo con Windows, como
    administrador). Prende la PC si está apagada y deja la orden "anydesk" en orden-pc.json: CargoOrdenes (orden_pc.ps1)
    arranca el servicio de AnyDesk si estaba parado. Nunca lo reinicia: cortaría la conexión de Santi."""
    actualizar_repo()
    t = ahora()
    json.dump({"id": t.strftime("%Y-%m-%d-%H%M%S"), "orden": "anydesk", "pedido": t.strftime("%Y-%m-%d %H:%M"), "por": "santi"},
              open(os.path.join(REPO, "orden-pc.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    anotar_actividad("Telegram (Raspberry): Santi pidió AnyDesk para entrar a la PC desde la Mac")
    subir("Orden a la PC por Telegram: anydesk", ("orden-pc.json",))
    m = t.hour * 60 + t.minute
    ronda = t.weekday() < 6 and ((t.weekday() < 5 and 630 <= m <= 705) or 960 <= m <= 1020)
    aviso = (" Ojo: es hora de ronda; si la PC está trabajando, mirá sin mover el mouse ni el teclado hasta que termine."
             if ronda or os.path.exists(PEDIDO) else "")
    if pc_prendida():
        return ("La PC está prendida: conectate desde la Mac con AnyDesk (si la pantalla está bloqueada, ponés el PIN). "
                "Si no responde, en 5 minutos como mucho la PC vuelve a arrancar AnyDesk; probá de nuevo." + aviso)
    prender_pc()
    return ("Listo, estoy prendiendo la PC. En 2 o 3 minutos conectate desde la Mac con AnyDesk: arranca solo con Windows "
            "y la pantalla va a estar bloqueada (ponés el PIN). Si no prende, te aviso." + aviso)


def cmd_salud():
    actualizar_repo()
    sys.path.insert(0, REPO)
    import salud
    e = salud.estado_dia()
    icono = {"ok": "✓", "cubierta": "✓ (cubierta)", "pendiente": "…", "no corrió": "✕", "no toca": "–", "sin datos": "?", "sin señal": "✕"}
    return "Salud del equipo hoy:\n" + "\n".join(f"{icono.get(v['estado'], v['estado'])} {v.get('nombre', k)}: {v['estado']}" for k, v in e.items())


def cmd_app(accion, tipo, ref):
    """Decisiones que Santi manda desde la app de iPhone (18/11): 'app: aprobar plan 2026-11-16-1', 'app: rechazar idea 22',
    'app: resuelta necesidad 46'. Van por id exacto, sin IA (a diferencia de 'apruebo 3', vale para cualquier fecha)."""
    actualizar_repo()
    sello = "App " + ahora().strftime("%d/%m %H:%M")
    if tipo == "plan":
        campos, filas = leer_csv("plan.csv")
        f = next((f for f in filas if f["id"] == ref), None)
        if not f:
            return f"No encontré la tarea {ref} en el plan."
        if f["estado"] != "propuesto":
            return f"La tarea {ref} ya estaba {f['estado']}."
        f["estado"], f["decision"] = ("aprobado" if accion == "aprobar" else "rechazado"), sello
        escribir_csv("plan.csv", campos, filas)
        hecho = f"tarea {ref} {f['estado']}"
    elif tipo == "idea":
        campos, filas = leer_csv("ideas.csv")
        i = int(ref) - 1 if ref.isdigit() else -1
        if not 0 <= i < len(filas):
            return f"No encontré la idea {ref}."
        f = filas[i]
        if f["estado"] != "propuesta":
            return f"La idea {ref} ya estaba {f['estado']}."
        f["estado"], f["decision"] = ("aprobada" if accion == "aprobar" else "rechazada"), sello
        escribir_csv("ideas.csv", campos, filas)
        hecho = f"idea {ref} {f['estado']}"
    else:
        campos, filas = leer_csv("necesidades.csv")
        i = int(ref) - 1 if ref.isdigit() else -1
        if not 0 <= i < len(filas):
            return f"No encontré la necesidad {ref}."
        f = filas[i]
        if f["estado"] != "abierta":
            return f"La necesidad {ref} ya estaba {f['estado']}."
        f["estado"], f["resuelto"] = "resuelta", ahora().strftime("%Y-%m-%d") + " (Santi, app)"
        escribir_csv("necesidades.csv", campos, filas)
        hecho = f"necesidad {ref} resuelta"
    anotar_actividad(f"App de iPhone (Raspberry): {hecho}")
    ok = subir(f"App: {hecho} (Santi)", extra=("ideas.csv",))
    return f"Listo, {hecho}." + ("" if ok else " Ojo: no pude subirlo a GitHub; lo reintento en el próximo cambio.")


def atender(texto, estado):
    t = simple(texto)
    m = re.fullmatch(r"app:\s*(aprobar|rechazar|resuelta)\s+(plan|idea|necesidad)\s+([\w-]+)", t)
    if m:
        return cmd_app(*m.groups())
    if t in ("ayuda", "/start", "/ayuda", "help", "?"):
        return AYUDA
    if t in ("necesidades", "/necesidades", "que necesitan", "que falta", "que le falta al equipo"):
        return cmd_necesidades()
    m = re.fullmatch(r"resuelta\s+([\d ,y]+)", t)
    if m:
        return cmd_resuelta(set(re.findall(r"\d+", m.group(1))))
    if t in ("plan", "/plan", "tareas"):
        return cmd_plan()
    if t in ("estado pc", "pc", "esta prendida la pc", "/pc"):
        return cmd_estado_pc()
    if t in ("prender pc", "prende la pc", "encender pc", "enciende la pc", "/prender"):
        return cmd_prender_pc()
    if t in ("apagar pc", "apaga la pc", "apagar la pc", "/apagar"):
        return cmd_apagar_pc()
    if t in ("anydesk", "abre anydesk", "abrir anydesk", "abri anydesk", "/anydesk"):
        return cmd_anydesk()
    if t in ("ronda ahora", "ronda ya", "haz una ronda", "/ronda"):
        return cmd_pedido_pc("ronda")
    if t in ("salud", "/salud", "como esta el equipo"):
        return cmd_salud()
    if t in ("deshacer", "/deshacer", "deshace", "deshaz eso", "volver atras"):
        return cmd_deshacer(estado)
    if t in ("memoria", "/memoria", "libreta", "que tienes anotado", "de que te acuerdas"):
        return cmd_memoria_ver()
    m = re.fullmatch(r"(cumplida|borra|descarta)\s+(\d+)", t)
    if m:
        return cmd_memoria_cerrar(m.group(2), m.group(1) == "cumplida")
    m = re.match(r"(?:anota|acuerdate|recuerda)\s*(?:que)?\s*:\s*(.+)", texto.strip(), re.I | re.S)
    if m:
        # pasa por el Gerente: el repo es público, así que anota un resumen suyo, nunca el texto de Santi tal cual
        return claude("Santi te pide que anotes esto en tu libreta: " + m.group(1).strip() + "\nAnótalo con UNA línea "
                      "ACCION: memoria (elige el tipo; si tiene fecha, pon vence AAAA-MM-DD; resumen tuyo y de negocio, sin "
                      "nombres de personas, teléfonos ni direcciones) y confírmale en una línea qué anotaste.", estado)
    m = re.match(r"(?:pc|encargo)\s*:\s*(.+)", texto.strip(), re.I | re.S)
    if m:
        return cmd_pedido_pc("encargo", m.group(1))
    if t in ("uso", "/uso"):
        u = estado.get("uso", {})
        n = u.get("n", 0) if u.get("dia") == ahora().strftime("%Y-%m-%d") else 0
        return f"Hoy van {n} de {MAX_DIA} preguntas a Claude, con el modelo {estado.get('modelo') or os.environ.get('CLAUDE_MODELO', 'sonnet')}."
    if t in ("nueva charla", "/nueva", "olvida todo"):
        estado.pop("sesion", None)
        return "Listo, empezamos de cero. ¿En qué te ayudo?"
    m = re.fullmatch(r"/?modelo\s+(\w+)", t)
    if m:
        if m.group(1) not in MODELOS:
            return "Modelos: haiku (gasta muy poco), sonnet (intermedio) u opus (el mejor, gasta más)."
        estado["modelo"] = m.group(1)
        return f"Listo: las preguntas van con {m.group(1)}."
    if t in ("chat", "/chat", "chat del equipo"):
        return cmd_chat_pendientes()
    m = re.match(r"meta\s+(\w+)\s*:\s*(.+)", texto.strip(), re.I | re.S)
    if m:
        agente = m.group(1).lower()
        if agente not in AGENTES:
            return f"No conozco al agente '{agente}'. Usa: {', '.join(AGENTES)}."
        return cmd_meta(agente, m.group(2))
    m = re.match(r"chat\s+(\w+)\s*:\s*(.+)", texto.strip(), re.I | re.S)
    if m:
        agente = m.group(1).lower()
        if agente not in AGENTES:
            return f"No conozco al agente '{agente}'. Usa: {', '.join(AGENTES)}."
        return cmd_chat(agente, m.group(2))
    m = re.match(r"(?:venta|vend[ií])\s*:?\s*(.+)", texto.strip(), re.I | re.S)
    if m:
        return cmd_venta(m.group(1))
    m = re.match(r"tarea\s*(\w+)?\s*:\s*(.+)", texto.strip(), re.I | re.S)
    if m:
        agente = (m.group(1) or "local").lower()
        if agente not in AGENTES:
            return f"No conozco al agente '{agente}'. Usa: {', '.join(AGENTES)}."
        return cmd_tarea(agente, m.group(2))
    d = decidir(t)
    if d:
        return cmd_decision(d)
    return claude(texto, estado)


def main():
    if not TOKEN or not CHAT:
        sys.exit("Faltan TELEGRAM_BOT_TOKEN / TELEGRAM_CHAT_ID en ~/.telegram")
    estado = leer_estado()
    print("Bot de Cargo Brothers escuchando Telegram", flush=True)
    while True:
        try:
            _, cuerpo = pedir(f"https://api.telegram.org/bot{TOKEN}/getUpdates?offset={estado.get('offset', 0)}&timeout=50")
            updates = json.loads(cuerpo).get("result", [])
        except Exception as e:  # incluye el 409 si otra sesión lee Telegram al mismo tiempo
            print(f"Telegram no respondió ({type(e).__name__}); reintento en 15 s", flush=True)
            time.sleep(15)
            continue
        if time.time() - estado.get("ultima_revision", 0) > 900:  # cada 15 min
            estado["ultima_revision"] = time.time()
            try:
                actualizar_repo()
                avisar_necesidades_nuevas(estado)
                avisar_chat_nuevo(estado)
            except Exception as e:
                print(f"revisión de necesidades y chat: {e!r}", flush=True)
            guardar_estado(estado)
            if os.path.getmtime(os.path.abspath(__file__)) != ARRANQUE:
                print("bot.py cambió con el git pull: me reinicio para usar la versión nueva", flush=True)
                os.execv(sys.executable, [sys.executable, *sys.argv])
        hora, hoy = ahora().strftime("%H:%M"), ahora().strftime("%Y-%m-%d")
        hechos = estado.get("avisos", {}) if estado.get("avisos", {}).get("dia") == hoy else {"dia": hoy, "horas": []}
        for h in AVISOS:
            if h <= hora and h not in hechos["horas"] and hora < f"{int(h[:2]) + 2:02d}{h[2:]}":
                hechos["horas"].append(h)
                estado["avisos"] = hechos
                guardar_estado(estado)
                responder(resumen_programado("la mañana" if h < "12:00" else "la tarde", estado))
        for u in updates:
            estado["offset"] = u["update_id"] + 1
            m = u.get("message") or {}
            if str(m.get("chat", {}).get("id")) != str(CHAT) or not m.get("text"):
                continue
            try:
                respuesta = atender(m["text"], estado)
            except Exception as e:
                respuesta = f"Algo falló en la Raspberry ({type(e).__name__}). Lo veo en el próximo mensaje."
                print(f"error: {e!r}", flush=True)
            responder(respuesta)
            guardar_estado(estado)
        guardar_estado(estado)


if __name__ == "__main__":
    main()
