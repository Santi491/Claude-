import Foundation
import UIKit

// Todo lo que Santi hace desde la app va directo a los mismos CSV que usa el equipo, con una fila en actividad.csv.
// Cada acción revisa sus datos antes de guardar (no hay verificar.py en el medio).

struct Compra: Codable, Hashable {
    var producto = ""
    var cantidad = 1
    var precioUSD = ""
    var envioUSD = ""        // vacío = no sé
    var courier = "Courier B"
    var tienda = "eBay"
    var fecha = Date()
    var tc = ""
    var prueba = false
    var nota = ""
}

struct Venta: Codable, Hashable {
    var producto = ""
    var cantidad = 1
    var precioBs = ""
    var canal = "Marketplace"
    var cobrado = true
    var reservada = false
    var pedidoID = ""
    var nota = ""
    // venta completa (01/01/2027)
    var id = "v" + F.bo("yyMMddHHmmss")
    var unidades: [String] = []
    var ciudad = ""
    /// lo que ya pagó el cliente, sin restar la comisión (nil = según `cobrado`)
    var pagado: Double?
    var comision: Double = 0
    /// solo para el espacio privado: quién debe y hasta cuándo
    var quien = ""
    var vence = ""
    /// día de la venta (vacío = hoy)
    var fecha = ""
    // entrega 4, todo para el espacio privado: quién compró, la entrega si falta y la negociación de donde salió
    var cliente = "", negociacion = ""
    var personaNueva: Persona?
    var entrega: Entrega?

    init() {}
    /// las ventas que quedaron en la cola de una versión anterior no traen los campos nuevos
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        producto = try c.decodeIfPresent(String.self, forKey: .producto) ?? ""
        cantidad = try c.decodeIfPresent(Int.self, forKey: .cantidad) ?? 1
        precioBs = try c.decodeIfPresent(String.self, forKey: .precioBs) ?? ""
        canal = try c.decodeIfPresent(String.self, forKey: .canal) ?? "Otro"
        cobrado = try c.decodeIfPresent(Bool.self, forKey: .cobrado) ?? true
        reservada = try c.decodeIfPresent(Bool.self, forKey: .reservada) ?? false
        pedidoID = try c.decodeIfPresent(String.self, forKey: .pedidoID) ?? ""
        nota = try c.decodeIfPresent(String.self, forKey: .nota) ?? ""
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? id
        unidades = try c.decodeIfPresent([String].self, forKey: .unidades) ?? []
        ciudad = try c.decodeIfPresent(String.self, forKey: .ciudad) ?? ""
        pagado = try c.decodeIfPresent(Double.self, forKey: .pagado)
        comision = try c.decodeIfPresent(Double.self, forKey: .comision) ?? 0
        quien = try c.decodeIfPresent(String.self, forKey: .quien) ?? ""
        vence = try c.decodeIfPresent(String.self, forKey: .vence) ?? ""
        fecha = try c.decodeIfPresent(String.self, forKey: .fecha) ?? ""
        cliente = try c.decodeIfPresent(String.self, forKey: .cliente) ?? ""
        negociacion = try c.decodeIfPresent(String.self, forKey: .negociacion) ?? ""
        personaNueva = try c.decodeIfPresent(Persona.self, forKey: .personaNueva)
        entrega = try c.decodeIfPresent(Entrega.self, forKey: .entrega)
    }
    var total: Double { (Accion.num(precioBs) ?? 0) * Double(cantidad) }
    /// lo que pagó el cliente hasta ahora
    var cobradoBs: Double { reservada ? 0 : pagado ?? (cobrado ? total : 0) }

    /// las mismas filas, como las va a mostrar la app cuando lleguen los datos
    func registros(_ hoy: String) -> [VentaReg] {
        partes.map { VentaReg(fecha: fecha.ifVacio(hoy), producto: producto, cantidad: Double($0.cantidad), precio_bs: Accion.num(precioBs), canal: canal, pedido_id: $0.pedido,
                              estado: reservada ? "reservada" : "vendida", cobrado_bs: $0.cobrado, comision_bs: $0.comision, ref: $0.id, unidades: $0.unidades.joined(separator: " "), ciudad: ciudad) }
    }

    struct Parte: Equatable { var id: String; var pedido: String; var unidades: [String]; var cantidad: Int; var cobrado: Double; var comision: Double }
    /// una fila por pedido del que salen las unidades (cada pedido tiene su costo): reparte lo cobrado y la comisión sin perder centavos
    var partes: [Parte] {
        let precio = Accion.num(precioBs) ?? 0
        guard !unidades.isEmpty else { return [Parte(id: id, pedido: pedidoID, unidades: [], cantidad: cantidad, cobrado: cobradoBs, comision: comision)] }
        var orden: [String] = [], grupos: [String: [String]] = [:]
        for u in unidades { let p = Unidades.pedido(u); if grupos[p] == nil { orden.append(p) }; grupos[p, default: []].append(u) }
        var restaCobro = cobradoBs, restaCom = comision, out: [Parte] = []
        for (i, p) in orden.enumerated() {
            let us = grupos[p]!, total = precio * Double(us.count), ultimo = i == orden.count - 1
            let cob = min(restaCobro, total); restaCobro -= cob
            let com = ultimo ? restaCom : (comision * Double(us.count) / Double(unidades.count) * 100).rounded() / 100; restaCom -= com
            out.append(Parte(id: i == 0 ? id : "\(id)-\(i + 1)", pedido: p, unidades: us, cantidad: us.count, cobrado: cob, comision: (com * 100).rounded() / 100))
        }
        return out
    }
}

/// un pago que hizo un cliente de una venta con saldo
struct Cobro: Codable, Hashable {
    var id = "c" + F.bo("yyMMddHHmmss")
    var ref = "", producto = ""
    var monto = 0.0
    var medio = "QR", nota = ""
    var privado = false
}

/// algo que hay que pagar, o un gasto ya hecho
struct Pago: Codable, Hashable {
    var id = "p" + F.bo("yyMMddHHmmss")
    var concepto = "Transporte"
    var aQuien = "", monto = "", vence = "", nota = ""
    var pagado = true
    func fila(_ hoy: String, _ hora: String) -> Fila {
        ["id": id, "fecha": hoy, "hora": hora, "tipo": pagado ? "gasto" : "por pagar", "concepto": concepto, "a_quien": aQuien, "monto_bs": Accion.n(Accion.num(monto) ?? 0), "vence": vence,
         "estado": pagado ? "pagado" : "pendiente", "pagado": pagado ? hoy : "", "cuenta": cuenta ? "sí" : "no", "nota": nota]
    }
    /// se descuenta de la cuenta del negocio (no, si ya está dentro del costo de un pedido)
    var cuenta = true
    static let conceptos = ["Transporte", "Publicidad", "Plan de Claude", "Courier de un pedido", "Compra de producto", "Herramientas", "Otro"]
    /// lo que ya cuenta en el costo del pedido: si además se descontara de la cuenta, se restaría dos veces
    static func yaCuenta(_ c: String) -> Bool { c == "Courier de un pedido" || c == "Compra de producto" }
}

/// algo que le pasó a una o más unidades
struct Movida: Codable, Hashable {
    var id = "m" + F.bo("yyMMddHHmmss")
    var unidades: [String] = []
    var tipo = "recibida"        // recibida | traslado | falla | reparada | nota
    var de = "", a = "", responsable = "", costo = "", nota = ""
}

/// garantía que se le dio a un cliente por una venta (privado)
struct Garantia: Codable, Hashable {
    var id = "g" + F.bo("yyMMddHHmmss")
    var venta = "", unidades = "", hasta = "", nota = ""
}

enum Accion {
    static func num(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
    static func n(_ d: Double) -> String { d.rounded() == d ? String(Int(d)) : String(d) }
}

extension Store {
    var hayClave: Bool { _ = pulso; return GitHub.pruebas != nil || Llavero.token?.isEmpty == false }
    var sello: String { "App \(F.bo("dd/MM HH:mm"))" }
    var hoy: String { F.bo("yyyy-MM-dd") }
    var hora: String { F.bo("HH:mm") }

    /// Pone una acción en la cola (Cola.swift): se confirma al instante con "Deshacer" por 5 segundos y después se sube;
    /// sin señal queda guardada en el teléfono y se sube sola al volver. `trabajo` es la acción en sí (ver `ejecutar`).
    func guardar(_ titulo: String, _ op: Op) -> Bool {
        if practicando { return practicar(titulo, op) }   // la guía: nada se guarda ni se sube
        guard hayClave else { aviso = "Primero pega la clave de GitHub en Ajustes (el engranaje de Hoy)."; return false }
        encolar(op, titulo: titulo)
        return true
    }

    /// La fila en actividad.csv es solo la nota de lo que ya se guardó: si GitHub la rechaza (una ronda escribió al
    /// mismo tiempo, 23/11), lo hecho NO se da por fallado; la nota queda en el teléfono y se sube sola después.
    func actividad(_ texto: String, _ hoy: String, _ hora: String) async throws {
        let fila = ["fecha": hoy, "hora": hora, "agente": "gerente", "texto": "App de iPhone (Santi): " + texto]
        do {
            try await GitHub.modificar("actividad.csv", mensaje: "App: \(texto.prefix(60))") { t in try CSV(t).agregar(fila) }
        } catch {
            var p = UserDefaults.standard.array(forKey: "notas_pendientes") as? [[String: String]] ?? []
            p.append(fila); UserDefaults.standard.set(p, forKey: "notas_pendientes")
        }
    }
    /// sube las notas de actividad que quedaron pendientes (se llama al abrir la app, al volver la señal y después de cada acción)
    func subirNotasPendientes() async {
        let p = UserDefaults.standard.array(forKey: "notas_pendientes") as? [[String: String]] ?? []
        guard !p.isEmpty, hayClave else { return }
        do {
            try await GitHub.modificar("actividad.csv", mensaje: "App: \(p.count) nota\(p.count == 1 ? "" : "s") pendiente\(p.count == 1 ? "" : "s")") { t in
                var s = t; for f in p { s = try CSV(s).agregar(f) }; return s
            }
            UserDefaults.standard.removeObject(forKey: "notas_pendientes")
        } catch { }
    }

    // ---------- lo que Santi puede hacer (validan y van a la cola) ----------
    func registrarCompra(_ c: Compra) async -> Bool {
        guard let precio = Accion.num(c.precioUSD), precio > 0, c.cantidad > 0, !c.producto.isEmpty else { aviso = "Falta el producto, la cantidad o el precio."; return false }
        return guardar("compra de \(c.cantidad) × \(c.producto) a USD \(Accion.n(precio))", .compra(c))
    }
    func registrarVenta(_ v: Venta) async -> Bool {
        guard let precio = Accion.num(v.precioBs), precio > 0, v.cantidad > 0, !v.producto.isEmpty else { aviso = "Falta el producto, la cantidad o el precio."; return false }
        return guardar("\(v.reservada ? "reserva" : "venta") de \(v.cantidad) × \(v.producto) a Bs \(Accion.n(precio))", .venta(v))
    }
    func registrarCobro(_ c: Cobro) -> Bool {
        guard c.monto > 0, !c.ref.isEmpty else { aviso = "Falta el monto."; return false }
        return guardar("cobro de \(F.bs(c.monto)) · \(G.corto(c.producto))", .cobro(c))
    }
    func registrarPago(_ p: Pago) -> Bool {
        guard let m = Accion.num(p.monto), m > 0, !p.concepto.isEmpty else { aviso = "Falta el concepto o el monto."; return false }
        return guardar("\(p.pagado ? "gasto" : "por pagar"): \(p.concepto) \(F.bs(m))", .pago(p))
    }
    func registrarMovida(_ m: Movida) -> Bool {
        guard !m.unidades.isEmpty else { aviso = "Falta elegir la unidad."; return false }
        let que = ["recibida": "recibida en \(m.a)", "traslado": "sale a \(m.a)", "falla": "con falla", "reparada": "ya está bien", "nota": "nota"][m.tipo] ?? m.tipo
        return guardar("\(m.unidades.joined(separator: ", ")): \(que)", .movida(m))
    }

    static let ciudades: [String: (String, Double, Double)] = [
        "en camino a Cochabamba": ("Santa Cruz", -17.78, -63.18),
        "en Cochabamba": ("Cochabamba", -17.39, -66.16),
        "entregado": ("Cochabamba", -17.39, -66.16)]

    func cambiarEtapa(_ p: Pedido, a etapa: String, todoElPaquete: Bool) async -> Bool {
        let ids = todoElPaquete
            ? (datos?.pedidos ?? []).filter { $0.producto == p.producto && $0.fecha_compra == p.fecha_compra && $0.estado == p.estado }.map(\.id)
            : [p.id]
        let archivo = p.id.hasPrefix("prueba") ? "pedidos-prueba.csv" : "pedidos.csv"
        return guardar("\(p.producto): \(etapa)", .etapa(ids: ids, archivo: archivo, producto: p.producto, etapa: etapa))
    }

    func decidirDirecto(_ d: Decision, accion: String) async {
        let txt = accion == "resuelta" ? "resuelta" : accion == "aprobar" ? "aprobada" : "rechazada"
        if guardar("\(d.tipo == "plan" ? "tarea" : d.tipo) \(d.ref) \(txt)", .decision(d, accion: accion)) {
            enviadas[d.id] = accion; UserDefaults.standard.set(enviadas, forKey: "enviadas")
        }
    }

    func escribir(a agente: String, _ texto: String) async -> Bool {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !limpio.isEmpty else { return false }
        let ok = guardar("mensaje a \(Equipo.nombre(agente))", .chat(agente: agente, texto: limpio))
        if ok { enviadosChat.append(Mensaje(id: UUID().uuidString, fecha: hoy, hora: hora, de: "santi", para: agente, texto: limpio)) }
        return ok
    }

    func encargar(agente: String, tarea: String, prioridad: String, para fecha: Date, obligatoria: Bool, motivo: String = "pedido de Santi desde la app") async -> Bool {
        let t0 = tarea.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t0.isEmpty else { return false }
        return guardar("tarea para \(Equipo.nombre(agente))", .tarea(agente: agente, tarea: t0, prioridad: prioridad, fecha: F.bo("yyyy-MM-dd", fecha), obligatoria: obligatoria, motivo: motivo))
    }

    func anotarLibreta(_ texto: String, tipo: String, vence: Date?) async -> Bool {
        let t0 = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t0.isEmpty else { return false }
        return guardar("nota en la libreta del Gerente", .libreta(texto: t0, tipo: tipo, vence: vence.map { F.bo("yyyy-MM-dd", $0) } ?? ""))
    }

    func fijarPrecio(producto: String, precio: Double, piso: Double?, unidades: Int) async -> Bool {
        let p = Accion.n(precio)
        let tarea = "Publicar los \(unidades) \(producto) en Marketplace a Bs \(p) c/u (precio fijado por Santi en la app\(piso.map { "; piso Bs \(Accion.n($0))" } ?? "")), con las fotos de Santi de la PC; avisarle cada interesado el mismo día"
        let ok = await encargar(agente: "mkt", tarea: tarea, prioridad: "alta", para: Date(), obligatoria: true, motivo: "Santi fijó el precio de venta desde la app")
        if ok { _ = await escribir(a: "gerente", "Fijé el precio del \(producto): Bs \(p) c/u\(piso.map { ", piso Bs \(Accion.n($0))" } ?? ""). Que Marketplace publique y el Analista lo vigile frente a la competencia.") }
        return ok
    }

    /// Santi fija la etapa del negocio (o la vuelve a automática): etapa.csv manda sobre la regla (objetivos.py)
    func fijarEtapa(_ valor: String) async -> Bool {
        let n = Int(valor).flatMap { Etapa.nombres[$0] }
        let ok = guardar(n.map { "etapa \(valor) · \($0)" } ?? "etapa automática", .etapaNegocio(valor))
        if ok { etapaLocal = valor }
        return ok
    }

    // ---------- ayudas de la venta completa, los cobros y los pagos ----------
    /// agrega la fila solo si su id no está (un reintento no la duplica)
    static func agregarUna(_ t: String, _ f: [String: String]) throws -> String {
        let csv = try CSV(t)
        return csv.registros.contains { csv.dic($0)["id"] == f["id"] } ? t : csv.agregar(f)
    }
    /// la venta por su id, o por el número de fila si la anotó un agente sin id (las filas nunca se borran)
    static func esVenta(_ i: Int, _ d: [String: String], _ ref: String) -> Bool { ref.hasPrefix("fila-") ? "fila-\(i + 1)" == ref : d["id"] == ref }

    /// agrega filas al repositorio privado, sin duplicar si es un reintento
    func anotarPrivado(_ archivo: String, _ que: String, _ fs: [Fila]) async throws {
        try await GitHub.modificar(archivo, en: .privado, mensaje: "App: \(que)") { t in try fs.reduce(t) { try Self.agregarUna($0, $1) } }
    }
    func anotarPersona(_ p: Persona, _ hoy: String, _ hora: String) async throws {
        try await GitHub.modificar("clientes.csv", en: .privado, mensaje: "App: persona") { t in
            let (n, k) = try CSV(t).cambiar(donde: { _, d in d["id"] == p.id }) { d in for (c, v) in p.fila(hoy, hora) where c != "fecha" && c != "hora" { d[c] = v } }
            return k > 0 ? n : try CSV(t).agregar(p.fila(hoy, hora))
        }
    }
    func anotarVentaCliente(_ venta: String, _ cliente: String, _ hoy: String, _ hora: String) async throws {
        try await GitHub.modificar("clientes-ventas.csv", en: .privado, mensaje: "App: cliente de una venta") { t in
            let csv = try CSV(t)
            return csv.registros.map { csv.dic($0) }.last { $0["venta"] == venta }?["cliente"] == cliente ? t : csv.agregar(["fecha": hoy, "hora": hora, "venta": venta, "cliente": cliente])
        }
    }
    func cambiarNegociacion(_ id: String, _ f: Fila) async throws {
        try await GitHub.modificar("negociaciones.csv", en: .privado, mensaje: "App: negociación") { t in
            let (n, k) = try CSV(t).cambiar(donde: { _, d in d["id"] == id }) { d in d.merge(f) { $1 } }
            guard k > 0 else { throw GitHubError.datos("no encontré esa negociación") }
            return n
        }
    }

    func anotarAcuerdo(ref: String, quien: String, vence: String, nota: String, _ hoy: String, _ hora: String) async throws {
        try await GitHub.modificar("por-cobrar.csv", en: .privado, mensaje: "App: por cobrar \(ref)") { t in
            let csv = try CSV(t)
            if let u = csv.registros.map({ csv.dic($0) }).last(where: { $0["venta"] == ref }), u["quien"] == quien, u["vence"] == vence, u["nota"] == nota { return t }
            return csv.agregar(["fecha": hoy, "hora": hora, "venta": ref, "quien": quien, "vence": vence, "nota": nota])
        }
    }
    /// si ese pago está hoy descontado de la cuenta (se puede pagar, anular y volver a pagar)
    static func descontado(_ t: String, _ id: String) -> Bool { t.components(separatedBy: "#\(id) pagado").count > t.components(separatedBy: "#\(id) anulado").count }
    /// baja la cuenta del negocio (capital.csv es público: solo el concepto, nunca a quién)
    func moverCuenta(id: String, monto: Double, concepto: String, _ hoy: String, _ hora: String) async throws {
        try await GitHub.modificar("capital.csv", mensaje: "App: gasto (\(concepto))") { t in
            Self.descontado(t, id) ? t : try CSV(t).agregar(["fecha": hoy, "hora": hora, "tipo": "gasto", "monto_bs": Accion.n(monto), "nota": "\(concepto) #\(id) pagado"])
        }
    }
    func devolverCuenta(id: String, monto: Double, concepto: String, _ hoy: String, _ hora: String) async throws {
        try await GitHub.modificar("capital.csv", mensaje: "App: gasto anulado (\(concepto))") { t in
            guard Self.descontado(t, id) else { return t }
            return try CSV(t).agregar(["fecha": hoy, "hora": hora, "tipo": "gasto", "monto_bs": Accion.n(-monto), "nota": "\(concepto) #\(id) anulado"])
        }
    }

    static let ordenEtapas = ["comprado", "enviado", "en bodega del courier", "en camino a Santa Cruz", "en camino a Cochabamba", "en Cochabamba", "entregado"]
    static let avisos = ["en camino a Cochabamba": "Llegó a Santa Cruz (aviso de Santi en la app); sigue a Cochabamba",
                         "en Cochabamba": "Llegó a Cochabamba (aviso de Santi en la app)", "entregado": "Santi lo recogió (aviso en la app)"]
    static func sinIncidencia(_ t: String, _ quitar: String?) -> String { t.components(separatedBy: "; ").filter { !$0.isEmpty && $0 != quitar }.joined(separator: "; ") }

    // ---------- lo que de verdad se escribe en GitHub (lo corre la cola, con la fecha y hora de cuando Santi lo hizo) ----------
    func ejecutar(_ op: Op, hoy: String, hora: String, sello: String) async throws {
        switch op {
        case .compra(let c):
            let archivo = c.prueba ? "pedidos-prueba.csv" : "pedidos.csv"
            let fecha = F.bo("yyyy-MM-dd", c.fecha)
            let precio = Accion.num(c.precioUSD) ?? 0
            let resumen = "\(c.cantidad) × \(c.producto) a USD \(Accion.n(precio)) c/u (\(c.courier), \(c.tienda)\(c.prueba ? ", prueba" : ""))"
            try await GitHub.modificar(archivo, mensaje: "App: compra \(resumen)") { t in
                let csv = try CSV(t)
                let pref = c.prueba ? "prueba-" : "real-"
                let usados = csv.registros.compactMap { r -> Int? in
                    let id = csv.dic(r)["id"] ?? ""; return id.hasPrefix(pref) ? Int(id.dropFirst(pref.count)) : nil }
                let id = pref + String((usados.max() ?? 0) + 1)
                var nota = "Registrado por Santi desde la app de iPhone (\(sello.replacingOccurrences(of: "App ", with: "")))."
                if Accion.num(c.envioUSD) == nil { nota += " Envío en EE.UU. sin dato (vacío, no 0)." }
                if !c.nota.isEmpty { nota += " " + c.nota }
                return csv.agregar(["id": id, "fecha_compra": fecha, "tienda": c.tienda, "producto": c.producto,
                                    "cantidad": String(c.cantidad), "precio_usd": Accion.n(precio),
                                    "envio_usd": Accion.num(c.envioUSD).map(Accion.n) ?? "", "courier": c.courier,
                                    "destino": "Cochabamba", "estado": "comprado", "actualizado": "\(hoy) \(hora)",
                                    "notas": nota, "tc": Accion.num(c.tc).map { String($0) } ?? ""])
            }
            try await actividad("compra registrada: \(resumen)", hoy, hora)
        case .venta(let v):
            let precio = Accion.num(v.precioBs) ?? 0
            let resumen = "\(v.cantidad) × \(v.producto) a Bs \(Accion.n(precio)) (\(v.canal))\(v.reservada ? ", reservada" : "")"
            // primero lo privado (quién debe): si la clave no tiene permiso, no queda una venta a medias
            if !v.quien.isEmpty || !v.vence.isEmpty {
                for p in v.partes where v.reservada || p.cobrado < precio * Double(p.cantidad) { try await anotarAcuerdo(ref: p.id, quien: v.quien, vence: v.vence, nota: "", hoy, hora) }
            }
            if let p = v.personaNueva { try await anotarPersona(p, hoy, hora) }
            for p in v.partes {
                if !v.cliente.isEmpty { try await anotarVentaCliente(p.id, v.cliente, hoy, hora) }
                if var e = v.entrega { e.venta = p.id; e.id += "-" + p.id; try await anotarPrivado("entregas.csv", "entrega", [e.fila(hoy, hora)]) }
            }
            try await GitHub.modificar("ventas.csv", mensaje: "App: venta \(resumen)") { t in
                let csv = try CSV(t)
                if csv.registros.contains(where: { csv.dic($0)["id"] == v.id }) { return t }   // ya se había subido (reintento)
                var s = t
                for p in v.partes {
                    s = try CSV(s).agregar(["fecha": v.fecha.ifVacio(hoy), "producto": v.producto, "cantidad": String(p.cantidad), "precio_bs": Accion.n(precio),
                                            "canal": v.canal, "pedido_id": p.pedido, "notas": ("desde la app. " + v.nota).trimmingCharacters(in: .whitespaces),
                                            "estado": v.reservada ? "reservada" : "vendida", "cobrado_bs": Accion.n(p.cobrado), "comision_bs": Accion.n(p.comision),
                                            "id": p.id, "unidades": p.unidades.joined(separator: " "), "ciudad": v.ciudad])
                }
                return s
            }
            if !v.negociacion.isEmpty { try await cambiarNegociacion(v.negociacion, ["estado": "ganada", "venta": v.id, "cerrada": hoy, "volver": ""]) }
            try await actividad("venta registrada: \(resumen)", hoy, hora)
        case .cobro(let c):
            if c.privado {
                try await GitHub.modificar("cobros.csv", en: .privado, mensaje: "App: cobro \(c.ref)") { t in
                    try Self.agregarUna(t, ["id": c.id, "fecha": hoy, "hora": hora, "venta": c.ref, "monto_bs": Accion.n(c.monto), "medio": c.medio, "nota": c.nota])
                }
            }
            try await GitHub.modificar("ventas.csv", mensaje: "App: cobro de Bs \(Accion.n(c.monto))") { t in
                let csv = try CSV(t)
                var error: String?
                let (n, k) = csv.cambiar(donde: { i, d in Self.esVenta(i, d, c.ref) }) { d in
                    guard !(d["notas"] ?? "").contains("#\(c.id)") else { return }
                    let total = (Accion.num(d["precio_bs"] ?? "") ?? 0) * (Accion.num(d["cantidad"] ?? "") ?? 1)
                    let nuevo = (Accion.num(d["cobrado_bs"] ?? "") ?? total) + c.monto
                    if nuevo > total + 0.01 { error = "esa venta ya no debe tanto: el total es \(F.bs(total))"; return }
                    d["cobrado_bs"] = Accion.n(nuevo)
                    d["notas"] = ((d["notas"] ?? "") + " Cobro de Bs \(Accion.n(c.monto)) el \(F.dia(hoy)) #\(c.id)").trimmingCharacters(in: .whitespaces)
                }
                if let error { throw GitHubError.datos(error) }
                guard k > 0 else { throw GitHubError.datos("no encontré esa venta") }
                return n
            }
            try await actividad("cobro de Bs \(Accion.n(c.monto)) de una venta de \(c.producto)", hoy, hora)
        case .acuerdo(let ref, let quien, let vence, let nota):
            try await anotarAcuerdo(ref: ref, quien: quien, vence: vence, nota: nota, hoy, hora)
        case .ventaEstado(let ref, let producto, let estado, let pagado):
            try await GitHub.modificar("ventas.csv", mensaje: "App: venta \(estado)") { t in
                let (n, k) = try CSV(t).cambiar(donde: { i, d in Self.esVenta(i, d, ref) }) { d in
                    guard d["estado"] != estado else { return }
                    let antes = (d["estado"] ?? "").ifVacio("vendida")
                    if antes == "reservada", estado == "vendida" {
                        d["notas"] = (d["notas"] ?? "") + " Reservada el \(F.dia(d["fecha"] ?? "")), entregada el \(F.dia(hoy))."
                        d["fecha"] = hoy; d["cobrado_bs"] = Accion.n(pagado ?? 0)
                    } else { d["notas"] = (d["notas"] ?? "") + " Pasó de \(antes) a \(estado) el \(F.dia(hoy))." }
                    d["estado"] = estado
                }
                guard k > 0 else { throw GitHubError.datos("no encontré esa venta") }
                return n
            }
            try await actividad("venta de \(producto): \(estado)", hoy, hora)
        case .pago(let p):
            let monto = Accion.num(p.monto) ?? 0
            try await GitHub.modificar("pagos.csv", en: .privado, mensaje: "App: \(p.pagado ? "gasto" : "por pagar") \(p.concepto)") { t in
                try Self.agregarUna(t, p.fila(hoy, hora))
            }
            if p.pagado && p.cuenta { try await moverCuenta(id: p.id, monto: monto, concepto: p.concepto, hoy, hora) }
        case .pagoEstado(let id, let concepto, let monto, let estado, let cuenta):
            var antes = ""
            try await GitHub.modificar("pagos.csv", en: .privado, mensaje: "App: \(concepto) \(estado)") { t in
                let (n, k) = try CSV(t).cambiar(donde: { _, d in d["id"] == id }) { d in
                    antes = d["estado"] ?? ""
                    d["estado"] = estado
                    if estado == "pagado" { d["pagado"] = hoy } else if estado == "pendiente" { d["pagado"] = "" } else if antes == "pagado" { d["nota"] = (d["nota"] ?? "") + " Anulado el \(F.dia(hoy))." }
                }
                guard k > 0 else { throw GitHubError.datos("no encontré ese pago") }
                return n
            }
            if cuenta && estado == "pagado" { try await moverCuenta(id: id, monto: monto, concepto: concepto, hoy, hora) }
            // anular algo que ya se había descontado: la plata vuelve a la cuenta (no se borra la fila)
            if cuenta && (estado == "anulado" || estado == "pendiente") { try await devolverCuenta(id: id, monto: monto, concepto: concepto, hoy, hora) }
        case .movida(let m):
            let costo = Accion.num(m.costo) ?? 0
            try await GitHub.modificar("movimientos.csv", en: .privado, mensaje: "App: \(m.tipo) \(m.unidades.joined(separator: " "))") { t in
                var s = t
                for u in m.unidades {
                    s = try Self.agregarUna(s, ["id": "\(m.id)-\(u)", "fecha": hoy, "hora": hora, "unidad": u, "tipo": m.tipo, "de": m.de, "a": m.a, "responsable": m.responsable,
                                                "costo_bs": costo > 0 ? Accion.n((costo / Double(m.unidades.count) * 100).rounded() / 100) : "", "nota": m.nota])
                }
                return s
            }
            if costo > 0 {
                try await GitHub.modificar("pagos.csv", en: .privado, mensaje: "App: transporte") { t in
                    try Self.agregarUna(t, ["id": m.id, "fecha": hoy, "hora": hora, "tipo": "gasto", "concepto": "Transporte", "a_quien": m.responsable, "monto_bs": Accion.n(costo),
                                            "estado": "pagado", "pagado": hoy, "cuenta": "sí", "nota": "Traslado de \(m.unidades.joined(separator: ", "))"])
                }
                try await moverCuenta(id: m.id, monto: costo, concepto: "Transporte", hoy, hora)
            }
        case .planDia(let id, let producto, let estado):
            try await GitHub.modificar("plan-venta.csv", mensaje: "App: plan de venta \(estado)") { t in
                let (n, k) = try CSV(t).cambiar(donde: { _, d in d["id"] == id }) { d in
                    guard d["estado"] == "propuesta" else { return }   // ya contestada (reintento)
                    d["estado"] = estado; d["decision"] = sello
                }
                guard k > 0 else { throw GitHubError.datos("no encontré esa recomendación") }
                return n
            }
            try await actividad("plan de venta de \(producto): recomendación \(id) \(estado)", hoy, hora)
        case .garantia(let g):
            try await GitHub.modificar("garantias.csv", en: .privado, mensaje: "App: garantía") { t in
                try Self.agregarUna(t, ["id": g.id, "fecha": hoy, "hora": hora, "venta": g.venta, "unidades": g.unidades, "hasta": g.hasta, "estado": "vigente", "nota": g.nota])
            }
        case .garantiaEstado(let id, let estado, let nota):
            try await GitHub.modificar("garantias.csv", en: .privado, mensaje: "App: garantía \(estado)") { t in
                let (n, k) = try CSV(t).cambiar(donde: { _, d in d["id"] == id }) { d in
                    guard d["estado"] != estado else { return }
                    d["estado"] = estado; d["nota"] = ((d["nota"] ?? "") + " \(F.dia(hoy)): \(estado)\(nota.isEmpty ? "" : " (\(nota))").").trimmingCharacters(in: .whitespaces)
                }
                guard k > 0 else { throw GitHubError.datos("no encontré esa garantía") }
                return n
            }
        case .revision(let r):
            try await GitHub.modificar("proveedores.csv", en: .privado, mensaje: "App: cómo llegó") { t in
                try Self.agregarUna(t, ["id": r.id, "fecha": hoy, "hora": hora, "pedidos": r.pedidos.joined(separator: " "), "vendedor": r.vendedor,
                                        "pedidas": String(r.pedidas), "llegaron": String(r.llegaron), "estado": r.estado, "nota": r.nota])
            }
            if let i = r.incidencia, let p = r.pedidos.first {
                try await GitHub.modificar("pedidos.csv", mensaje: "App: incidencia en \(p)") { t in
                    let (n, k) = try CSV(t).cambiar(donde: { _, d in d["id"] == p }) { d in
                        let antes = Self.sinIncidencia(d["incidencia"] ?? "", r.antes)
                        d["incidencia"] = antes
                        if !antes.contains(i) { d["incidencia"] = antes.isEmpty ? i : "\(antes); \(i)" }
                    }
                    guard k > 0 else { throw GitHubError.datos("no encontré el pedido \(p)") }
                    return n
                }
                try await actividad("revisó cómo llegó \(r.producto) (\(p)): \(i)", hoy, hora)
            } else if let a = r.antes, let p = r.pedidos.first {   // se corrigió: llegó todo bien
                try await GitHub.modificar("pedidos.csv", mensaje: "App: corrige cómo llegó \(p)") { t in
                    try CSV(t).cambiar(donde: { _, d in d["id"] == p && (d["incidencia"] ?? "").contains(a) }) { d in d["incidencia"] = Self.sinIncidencia(d["incidencia"] ?? "", a) }.0
                }
                try await actividad("corrigió cómo llegó \(r.producto) (\(p)): todo bien", hoy, hora)
            }
        // entrega 4: todo esto va solo al repositorio privado y no deja nota en la actividad pública
        case .persona(let p): try await anotarPersona(p, hoy, hora)
        case .negociacion(let n, let os, let p):
            if let p { try await anotarPersona(p, hoy, hora) }
            try await anotarPrivado("negociaciones.csv", "negociación", [n.fila(hoy, hora)])
            if !os.isEmpty { try await anotarPrivado("ofertas.csv", "precio dicho", os.map { $0.fila(hoy, hora) }) }
        case .ofertaDicha(let o): try await anotarPrivado("ofertas.csv", "precio dicho", [o.fila(hoy, hora)])
        case .negociacionEstado(let id, let e, let m, let v): try await cambiarNegociacion(id, ["estado": e, "motivo": m, "volver": v, "cerrada": e == "abierta" ? "" : hoy])
        case .ventaCliente(let v, let c): try await anotarVentaCliente(v, c, hoy, hora)
        case .entrega(let e): try await anotarPrivado("entregas.csv", "entrega", [e.fila(hoy, hora)])
        case .caja(let c): try await anotarPrivado("caja.csv", "caja", [c.fila(hoy, hora)])
        case .cuentas(let l): try await anotarPrivado("cuentas.csv", "dónde está la plata", l.map { $0.fila(hoy, hora) })
        case .evidencia(let e):
            guard let d = try? Data(contentsOf: Evidencias.local(e.archivo)) else { throw GitHubError.datos("el archivo ya no está en el teléfono") }
            try await GitHub.subirArchivo(e.archivo, d, mensaje: "App: evidencia")
            try await anotarPrivado("evidencias.csv", "evidencia", [e.fila(hoy, hora)])
        case .evidenciaQuitar(let id):
            try await GitHub.modificar("evidencias.csv", en: .privado, mensaje: "App: evidencia quitada") { t in try CSV(t).cambiar(donde: { _, d in d["id"] == id }) { d in d["estado"] = "quitada" }.0 }
        case .corregir(let c):
            try await GitHub.modificar(c.archivo, en: c.privado ? .privado : .publico, mensaje: "App: \(c.mensaje)") { t in try c.en(t) }
            if !c.actividad.isEmpty { try await actividad(c.actividad, hoy, hora) }
        case .cobroAnular(let id, let ref, let producto, let monto):
            try await GitHub.modificar("ventas.csv", mensaje: "App: cobro anulado") { t in
                let (n, k) = try CSV(t).cambiar(donde: { i, d in Self.esVenta(i, d, ref) }) { d in
                    guard !(d["notas"] ?? "").contains("#\(id) anulado") else { return }
                    let total = (Accion.num(d["precio_bs"] ?? "") ?? 0) * (Accion.num(d["cantidad"] ?? "") ?? 1)
                    d["cobrado_bs"] = Accion.n(max(0, (Accion.num(d["cobrado_bs"] ?? "") ?? total) - monto))
                    d["notas"] = (d["notas"] ?? "") + " Cobro de Bs \(Accion.n(monto)) #\(id) anulado el \(F.dia(hoy))"
                }
                guard k > 0 else { throw GitHubError.datos("no encontré esa venta") }
                return n
            }
            let q = Correccion(archivo: "cobros.csv", valor: id, cambios: ["estado": Correccion.quitada], mensaje: "cobro anulado")
            try await GitHub.modificar("cobros.csv", en: .privado, mensaje: "App: cobro anulado") { t in try q.en(t) }
            try await actividad("anuló un cobro de Bs \(Accion.n(monto)) de una venta de \(producto)", hoy, hora)
        case .ventaEditar(let ref, let producto, let cambios):
            try await GitHub.modificar("ventas.csv", mensaje: "App: venta corregida") { t in
                let (n, k) = try CSV(t).cambiar(donde: { i, d in Self.esVenta(i, d, ref) }) { d in
                    let dif = cambios.filter { (d[$0.key] ?? "") != $0.value && (Accion.num(d[$0.key] ?? "") == nil || Accion.num(d[$0.key] ?? "") != Accion.num($0.value)) }
                    guard !dif.isEmpty else { return }   // ya estaba (reintento)
                    let cant = Accion.num(d["cantidad"] ?? "") ?? 1, total = (Accion.num(d["precio_bs"] ?? "") ?? 0) * cant
                    let cob = CambioVenta.cobradoTras(total: total, cobrado: Accion.num(d["cobrado_bs"] ?? "") ?? total, precio: cambios["precio_bs"].flatMap(Accion.num), cantidad: cant, nuevo: cambios["cobrado_bs"].flatMap(Accion.num))
                    d["notas"] = (d["notas"] ?? "") + " Corregida el \(F.dia(hoy)): " + dif.keys.sorted().map { "\($0.replacingOccurrences(of: "_bs", with: "")) \((d[$0] ?? "").ifVacio("vacío")) → \(cambios[$0] ?? "")" }.joined(separator: ", ") + "."
                    d.merge(cambios) { $1 }
                    if d["estado"] != "reservada" { d["cobrado_bs"] = Accion.n((cob * 100).rounded() / 100) }
                }
                guard k > 0 else { throw GitHubError.datos("no encontré esa venta") }
                return n
            }
            try await actividad("corrigió una venta de \(producto)", hoy, hora)
        case .pausa(let ids, let producto, let abrir):
            try await GitHub.modificar("pausas.csv", mensaje: "App: \(abrir ? "pausa" : "fin de la pausa")") { t in
                let csv = try CSV(t)
                if !abrir { return csv.cambiar(donde: { _, d in ids.contains(d["pedido_id"] ?? "") && (d["hasta"] ?? "").isEmpty }) { d in d["hasta"] = hoy }.0 }
                let ya = Set(csv.registros.map { csv.dic($0) }.filter { ($0["hasta"] ?? "").isEmpty }.compactMap { $0["pedido_id"] })
                return try ids.filter { !ya.contains($0) }.reduce(t) { try CSV($0).agregar(["pedido_id": $1, "desde": hoy, "hasta": "", "motivo": "Santi lo puso en pausa desde la app"]) }
            }
            try await actividad(abrir ? "puso en pausa \(producto): el paquete espera" : "terminó la pausa de \(producto): sigue su camino", hoy, hora)
        case .meta(let m):
            try await GitHub.modificar("metas.csv", en: .privado, mensaje: "App: meta del mes") { t in try CSV(t).agregar(["fecha": hoy, "hora": hora, "meta_bs": Accion.n(m)]) }
        case .etapa(let ids, let archivo, let producto, let etapa):
            let evento: String = Self.avisos[etapa] ?? "Etapa: \(etapa) (aviso de Santi en la app)"
            var atras = false   // se había avisado de más: vuelve a una etapa anterior
            try await GitHub.modificar(archivo, mensaje: "App: \(ids.joined(separator: ", ")) \(etapa)") { t in
                let (nuevo, n) = try CSV(t).cambiar(donde: { _, d in ids.contains(d["id"] ?? "") }) { d in
                    if let a = Self.ordenEtapas.firstIndex(of: d["estado"] ?? ""), let b = Self.ordenEtapas.firstIndex(of: etapa), b < a { atras = true }
                    d["estado"] = etapa; d["actualizado"] = "\(hoy) \(hora)"
                    d["notas"] = (d["notas"] ?? "") + " \(sello.replacingOccurrences(of: "App ", with: "")) Santi avisó desde la app: \(etapa)."
                }
                guard n > 0 else { throw GitHubError.datos("no encontré el pedido en \(archivo)") }
                return nuevo
            }
            if atras {
                // los avisos de más quedan en el archivo, marcados: dejan de contar en el mapa y en los días de viaje
                let n = Self.ordenEtapas.firstIndex(of: etapa) ?? 0
                try await GitHub.modificar("seguimiento.csv", mensaje: "App: corrige la etapa") { t in
                    try CSV(t).cambiar(donde: { _, d in
                        ids.contains(d["id"] ?? "") && (d["fuente"] ?? "").hasPrefix("Santi (app)") && !(d["evento"] ?? "").hasPrefix("Anulado")
                            && Self.ordenEtapas.enumerated().contains { $0.offset > n && Self.avisos[$0.element] == d["evento"] }
                    }) { d in d["evento"] = "Anulado: " + (d["evento"] ?? "") }.0
                }
            } else if let (lugar, lat, lon) = Store.ciudades[etapa] {
                try await GitHub.modificar("seguimiento.csv", mensaje: "App: seguimiento \(etapa)") { t in
                    var csv = try CSV(t)
                    for id in ids {
                        csv.texto = csv.agregar(["id": id, "fecha": hoy, "hora": hora, "lugar": lugar, "lat": String(lat), "lon": String(lon),
                                                 "evento": evento, "fuente": "Santi (app)"])
                    }
                    return csv.texto
                }
            }
            try await actividad("\(ids.joined(separator: " y ")) (\(producto)) pasa a '\(etapa)'", hoy, hora)
        case .decision(let d, let accion):
            switch d.tipo {
            case "plan":
                try await GitHub.modificar("plan.csv", mensaje: "App: \(accion) tarea \(d.ref)") { t in
                    let (n, c) = try CSV(t).cambiar(donde: { _, x in x["id"] == d.ref && x["estado"] == "propuesto" }) { x in
                        x["estado"] = accion == "aprobar" ? "aprobado" : "rechazado"; x["decision"] = sello }
                    guard c > 0 else { throw GitHubError.datos("la tarea \(d.ref) ya estaba decidida") }
                    return n
                }
            case "idea":
                guard let i = Int(d.ref) else { return }
                try await GitHub.modificar("ideas.csv", mensaje: "App: \(accion) idea \(d.ref)") { t in
                    let (n, c) = try CSV(t).cambiar(donde: { k, x in k == i - 1 && x["estado"] == "propuesta" }) { x in
                        x["estado"] = accion == "aprobar" ? "aprobada" : "rechazada"; x["decision"] = sello }
                    guard c > 0 else { throw GitHubError.datos("la idea \(d.ref) ya estaba decidida") }
                    return n
                }
            default:
                guard let i = Int(d.ref) else { return }
                try await GitHub.modificar("necesidades.csv", mensaje: "App: necesidad \(d.ref) resuelta") { t in
                    let (n, c) = try CSV(t).cambiar(donde: { k, x in k == i - 1 && x["estado"] == "abierta" }) { x in
                        x["estado"] = "resuelta"; x["resuelto"] = "\(hoy) (Santi, app)" }
                    guard c > 0 else { throw GitHubError.datos("la necesidad \(d.ref) ya estaba resuelta") }
                    return n
                }
            }
            try await actividad("\(d.tipo) \(d.ref): \(accion == "resuelta" ? "resuelta" : accion == "aprobar" ? "aprobada" : "rechazada")", hoy, hora)
        case .chat(let agente, let texto):
            try await GitHub.modificar("chat.csv", mensaje: "App: mensaje de Santi a \(agente)") { t in
                let csv = try CSV(t)
                let pref = hoy.replacingOccurrences(of: "-", with: "") + "-"
                let n = csv.registros.compactMap { r -> Int? in let id = csv.dic(r)["id"] ?? ""; return id.hasPrefix(pref) ? Int(id.dropFirst(pref.count)) : nil }.max() ?? 0
                return csv.agregar(["id": pref + String(n + 1), "fecha": hoy, "hora": hora, "de": "santi", "para": agente,
                                    "texto": texto, "ref": "", "estado": "nuevo", "respuesta_a": ""])
            }
        case .tarea(let agente, let t0, let prioridad, let fp, let obligatoria, let motivo):
            try await GitHub.modificar("plan.csv", mensaje: "App: tarea de Santi para \(agente)") { t in
                let csv = try CSV(t)
                let pref = hoy + "-"
                let n = csv.registros.compactMap { r -> Int? in let id = csv.dic(r)["id"] ?? ""; return id.hasPrefix(pref) ? Int(id.dropFirst(pref.count)) : nil }.max() ?? 0
                return csv.agregar(["id": pref + String(n + 1), "fecha_para": fp, "agente": agente, "tarea": t0, "motivo": motivo,
                                    "estado": "aprobado", "propuesto_por": "santi", "fecha_propuesta": hoy, "decision": sello,
                                    "prioridad": prioridad, "plazo": fp, "meta": "", "obligatoria": obligatoria ? "sí" : ""])
            }
            try await actividad("tarea para \(agente): \(t0.prefix(80))", hoy, hora)
        case .etapaNegocio(let valor):
            let nombre = Int(valor).flatMap { Etapa.nombres[$0] }
            let txt = nombre.map { "etapa \(valor) (\($0))" } ?? "etapa automática"
            try await GitHub.modificar("etapa.csv", mensaje: "App: Santi fija la \(txt)") { t in
                try CSV(t).agregar(["fecha": hoy, "hora": hora, "etapa": valor, "quien": "santi", "nota": "desde la app de iPhone"])
            }
            try await actividad("fijó la \(txt) del negocio", hoy, hora)
            try await GitHub.modificar("chat.csv", mensaje: "App: aviso de etapa al Gerente") { t in
                let csv = try CSV(t)
                let pref = hoy.replacingOccurrences(of: "-", with: "") + "-"
                let k = csv.registros.compactMap { r -> Int? in let id = csv.dic(r)["id"] ?? ""; return id.hasPrefix(pref) ? Int(id.dropFirst(pref.count)) : nil }.max() ?? 0
                let texto = nombre.map { "Pasé el negocio a la etapa \(valor) (\($0)) desde la app. Ajusta el foco del equipo a esa etapa." }
                    ?? "Volví la etapa a automática desde la app (la decide la regla de los pedidos)."
                return csv.agregar(["id": pref + String(k + 1), "fecha": hoy, "hora": hora, "de": "santi", "para": "gerente",
                                    "texto": texto, "ref": "", "estado": "nuevo", "respuesta_a": ""])
            }
        case .capital(let tipo, let monto, let nota, let costo, let cobrado):
            try await GitHub.modificar("capital.csv", mensaje: "App: capital (\(tipo))") { t in
                try CSV(t).agregar(["fecha": hoy, "hora": hora, "tipo": tipo, "monto_bs": Accion.n(monto),
                                    "costo_pedidos_bs": tipo == "saldo_cuenta" ? Accion.n(costo) : "",
                                    "cobrado_bs": tipo == "saldo_cuenta" ? Accion.n(cobrado) : "", "nota": nota])
            }
            let que = tipo == "aporte" ? "puse Bs \(Accion.n(monto)) al negocio" : tipo == "retiro" ? "saqué Bs \(Accion.n(monto)) del negocio" : "la cuenta tiene Bs \(Accion.n(monto))"
            try await actividad("capital: \(que)\(nota.isEmpty ? "" : " (\(nota))")", hoy, hora)
        case .libreta(let t0, let tipo, let vence):
            try await GitHub.modificar("memoria-gerente.csv", mensaje: "App: Santi anota en la libreta del Gerente") { t in
                let csv = try CSV(t)
                let n = csv.registros.compactMap { Int(csv.dic($0)["id"] ?? "") }.max() ?? 0
                return csv.agregar(["id": String(n + 1), "fecha": hoy, "hora": hora, "fuente": "santi", "tipo": tipo,
                                    "resumen": t0, "vence": vence, "estado": "abierta", "cerrado": ""])
            }
            try await actividad("nota en la libreta del Gerente (\(tipo))", hoy, hora)
        }
    }
}
