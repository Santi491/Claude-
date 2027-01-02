import SwiftUI

// Base de la app completa (Santi, 01/01/2027). Lo que no puede ir en el repositorio público vive en Santi491/cargo-privado:
// quién debe, cada cobro, pagos y gastos, y los movimientos de cada unidad. La app lo lee y lo escribe con la misma clave de
// GitHub (hay que darle permiso a ese repositorio). Nada de esto va a la oficina web ni a los datos públicos.

typealias Fila = [String: String]

struct Privado: Codable {
    var movimientos: [Fila] = []
    var cobros: [Fila] = []
    var porCobrar: [Fila] = []
    var pagos: [Fila] = []
    var ultimaCopia = ""
    // opcionales: la copia guardada por la versión anterior no los trae
    var garantias: [Fila]?
    var metas: [Fila]?
    var proveedores: [Fila]?
    var clientes: [Fila]?, clientesVentas: [Fila]?, negociaciones: [Fila]?, ofertas: [Fila]?, entregas: [Fila]?, evidencias: [Fila]?, caja: [Fila]?, cuentas: [Fila]?

    static let archivos = ["movimientos.csv", "cobros.csv", "por-cobrar.csv", "pagos.csv", "garantias.csv", "metas.csv", "proveedores.csv",
                           "clientes.csv", "clientes-ventas.csv", "negociaciones.csv", "ofertas.csv", "entregas.csv", "evidencias.csv", "caja.csv"]
    /// la última copia queda en el iPhone, cifrada mientras está bloqueado
    static var cache: URL {
        let c = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        return c.appendingPathComponent("privado.json")
    }

    static func filas(_ texto: String) throws -> [Fila] { let c = try CSV(texto); return c.registros.map { c.dic($0) } }

    static func bajar() async throws -> Privado {
        async let cu = try? GitHub.leer("cuentas.csv", en: .privado)   // si falta, lo demás se lee igual
        async let u = try? GitHub.leer("copia-publica/ultima.txt", en: .privado)
        let t = try await withThrowingTaskGroup(of: (String, [Fila]).self) { g in
            for a in archivos { g.addTask { (a, try filas(try await GitHub.leer(a, en: .privado).0)) } }
            // lo que se quitó queda en el archivo, marcado, pero no se muestra ni cuenta
            return try await g.reduce(into: [String: [Fila]]()) { $0[$1.0] = $1.1.filter { $0["estado"] != Correccion.quitada } }
        }
        var x = Privado()
        x.movimientos = t["movimientos.csv"] ?? []; x.cobros = t["cobros.csv"] ?? []; x.porCobrar = t["por-cobrar.csv"] ?? []; x.pagos = t["pagos.csv"] ?? []
        x.garantias = t["garantias.csv"]; x.metas = t["metas.csv"]; x.proveedores = t["proveedores.csv"]
        x.clientes = t["clientes.csv"]; x.clientesVentas = t["clientes-ventas.csv"]; x.negociaciones = t["negociaciones.csv"]; x.ofertas = t["ofertas.csv"]
        x.entregas = t["entregas.csv"]; x.evidencias = t["evidencias.csv"]; x.caja = t["caja.csv"]; x.cuentas = (await cu).flatMap { try? filas($0.0) }
        x.ultimaCopia = (await u)?.0.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return x
    }

    /// quién debe y hasta cuándo (la última fila de cada venta manda)
    func acuerdo(_ ref: String) -> Fila? { porCobrar.last { $0["venta"] == ref } }
    var pendientes: [Fila] { pagos.filter { $0["estado"] == "pendiente" }.sorted { ($0["vence"] ?? "").ifVacio("9999") < ($1["vence"] ?? "").ifVacio("9999") } }
    var hechos: [Fila] { pagos.filter { $0["estado"] == "pagado" } }
}

extension String { func ifVacio(_ otro: String) -> String { isEmpty ? otro : self } }

enum EstadoPrivado: Equatable { case sinClave, sinPermiso, listo, sinConexion }

extension Store {
    var privadoListo: Bool { practicando || privado != nil && estadoPrivado != .sinPermiso && estadoPrivado != .sinClave }

    /// prueba la clave en los dos repositorios y lo dice en una frase
    func probarClave() async -> String {
        if let e = await GitHub.probar() { return e }
        await refrescarPrivado()
        return estadoPrivado == .listo ? "Funciona: la app puede leer y guardar, también en el espacio privado." : "Funciona, pero todavía no entra al espacio privado: en GitHub edita la clave y agrégale el repositorio cargo-privado."
    }

    func refrescarPrivado() async {
        guard hayClave else { estadoPrivado = .sinClave; return }
        do {
            let p = try await Privado.bajar()
            privado = p; estadoPrivado = .listo
            try? JSONEncoder().encode(p).write(to: Privado.cache, options: .completeFileProtection)
        } catch GitHubError.http(let c, _) where c == 404 || c == 403 || c == 401 {
            estadoPrivado = .sinPermiso   // GitHub contesta 404 cuando la clave no tiene permiso para un repositorio privado
        } catch { estadoPrivado = .sinConexion }
    }
}

// =====================================================================
// Las unidades: cada producto comprado, con su código, dónde está y en qué estado
// =====================================================================
enum EstadoUnidad: String, CaseIterable, Identifiable {
    case disponible, camino, reservada, fallada, vendida
    var id: String { rawValue }
    var nombre: String { ["disponible": "Disponible", "camino": "En camino", "reservada": "Reservada", "fallada": "Con falla", "vendida": "Vendida"][rawValue]! }
    var plural: String { ["disponible": "Disponibles", "camino": "En camino", "reservada": "Reservadas", "fallada": "Con falla", "vendida": "Vendidas"][rawValue]! }
    var color: Color { [.disponible: Tema.verde, .camino: Tema.ambar, .reservada: Tema.bronce, .fallada: Tema.rojo, .vendida: Tema.gris][self]! }
    var icono: String { [.disponible: "checkmark.circle.fill", .camino: "truck.box.fill", .reservada: "bookmark.fill", .fallada: "exclamationmark.triangle.fill", .vendida: "banknote.fill"][self]! }
}

struct Unidad: Identifiable, Hashable {
    var codigo: String
    var pedido: Pedido
    var estado: EstadoUnidad
    var lugar: String
    var venta: VentaReg?
    var movs: [Fila]
    var id: String { codigo }
    var producto: String { pedido.producto }
    var costo: Double? { pedido.costo_unit_bs }
    /// la ciudad donde está ahora (vacío si va en camino)
    var ciudad: String { Unidades.ciudades.contains(lugar) ? lugar : "" }
    /// se puede vender: disponible o en camino (un kit se vendió antes de llegar a Cochabamba)
    var vendible: Bool { estado == .disponible || estado == .camino }
    /// lo que dejó esta unidad, con su parte de la comisión
    var ganancia: Double? {
        guard let v = venta, v.estado == "vendida", let p = v.precio_bs, let c = costo else { return nil }
        return p - c - (v.comision_bs ?? 0) / max(v.cantidad, 1)
    }
}

enum Unidades {
    static let ciudades = ["Cochabamba", "Santa Cruz", "La Paz", "Quillacollo", "Sacaba"]

    /// "real-4" → "R4"
    static func prefijo(_ pedido: String) -> String { pedido.hasPrefix("real-") ? "R" + pedido.dropFirst(5) : pedido }

    /// "R4-2" → "real-4"
    static func pedido(_ codigo: String) -> String {
        let p = codigo.split(separator: "-").dropLast().joined(separator: "-")
        return p.hasPrefix("R") && Int(p.dropFirst()) != nil ? "real-" + p.dropFirst() : p
    }

    static func armar(_ d: Datos, _ p: Privado?, ventas: [VentaReg]? = nil) -> [Unidad] {
        var out: [Unidad] = []
        let movs = Dictionary(grouping: p?.movimientos ?? [], by: { $0["unidad"] ?? "" })
        for ped in d.reales.sorted(by: { ($0.fecha_compra, $0.id) < ($1.fecha_compra, $1.id) }) where ped.cantidad > 0 {
            for k in 1...ped.cantidad {
                let cod = "\(prefijo(ped.id))-\(k)"
                let m = (movs[cod] ?? []).enumerated().sorted { a, b in
                    let x = (a.element["fecha"] ?? "") + (a.element["hora"] ?? ""), y = (b.element["fecha"] ?? "") + (b.element["hora"] ?? "")
                    return x == y ? a.offset < b.offset : x < y }.map(\.element)
                let (e, l) = situacion(ped, m)
                out.append(Unidad(codigo: cod, pedido: ped, estado: e, lugar: l, venta: nil, movs: m))
            }
        }
        repartir(ventas ?? d.ventas ?? [], &out)
        return out
    }

    /// dónde está y si se puede vender, según la etapa del pedido y lo que se anotó de esa unidad
    static func situacion(_ ped: Pedido, _ movs: [Fila]) -> (EstadoUnidad, String) {
        let llego = ped.etapa >= 5
        var estado: EstadoUnidad = llego ? .disponible : .camino
        var lugar = llego ? "Cochabamba" : ped.estado
        let diaLlegada = ped.eventos.filter { $0.lugar.localizedCaseInsensitiveContains("Cochabamba") }.map { $0.fecha + $0.hora }.max() ?? ""
        var falla = false
        for m in movs {
            let cuando = (m["fecha"] ?? "") + (m["hora"] ?? "")
            switch m["tipo"] {
            // si después de anotar la unidad en otra ciudad el pedido entero llegó a Cochabamba, vale la llegada
            case "recibida": if !(llego && cuando < diaLlegada) { lugar = m["a"] ?? lugar; estado = .disponible }
            case "traslado": if !(llego && cuando < diaLlegada) { lugar = (m["de"] ?? "").isEmpty ? "hacia \(m["a"] ?? "")" : "de \(m["de"] ?? "") a \(m["a"] ?? "")"; estado = .camino }
            case "falla": falla = true
            case "reparada": falla = false
            default: break
            }
        }
        return (falla ? .fallada : estado, lugar)
    }

    /// qué unidad salió en cada venta: la que dice la venta; si no dice, las del pedido y después las que ya llegaron
    static func repartir(_ ventas: [VentaReg], _ us: inout [Unidad]) {
        let valen = ventas.filter { $0.estado == "vendida" || $0.estado == "reservada" }
        var falta: [(VentaReg, Int)] = []
        func marcar(_ i: Int, _ v: VentaReg) {
            us[i].venta = v; us[i].estado = v.estado == "vendida" ? .vendida : .reservada
            if v.estado == "vendida", let c = v.ciudad, !c.isEmpty { us[i].lugar = c }
        }
        for v in valen {
            var n = Int(v.cantidad)
            for c in v.codigos where n > 0 {
                if let i = us.firstIndex(where: { $0.codigo == c && $0.venta == nil && $0.producto == v.producto }) { marcar(i, v); n -= 1 }
            }
            if n > 0 { falta.append((v, n)) }
        }
        for (v, n0) in falta {
            var n = n0
            let orden = us.indices.filter { us[$0].producto == v.producto && us[$0].venta == nil }.sorted { a, b in
                func peso(_ i: Int) -> Int { (us[i].pedido.id == v.pedido_id ? 0 : 10) + (us[i].estado == .disponible ? 0 : us[i].estado == .camino ? 1 : 2) }
                return peso(a) == peso(b) ? a < b : peso(a) < peso(b) }
            for i in orden where n > 0 { marcar(i, v); n -= 1 }
        }
    }
}

struct CambioVenta: Hashable {
    var id: UUID
    var ref: String
    /// total cobrado que tiene que quedar (no lo que se suma: así nunca se cuenta dos veces)
    var cobrado: Double?
    var estado: String?
    var cuando = Date()
    /// true = lo cobrado queda exactamente así (al anular un cobro baja)
    var exacto = false
    /// columnas corregidas de la venta
    var editar: [String: String]?
    func aplicar(_ v: VentaReg) -> VentaReg {
        var x = v
        if let estado { x.estado = estado }
        if let cobrado { x.cobrado_bs = exacto ? cobrado : max(x.cobrado_bs ?? x.total, cobrado) }
        if let editar {
            let cob = CambioVenta.cobradoTras(total: x.total, cobrado: x.cobrado_bs ?? x.total, precio: editar["precio_bs"].flatMap(Accion.num), cantidad: x.cantidad, nuevo: editar["cobrado_bs"].flatMap(Accion.num))
            if let p = editar["precio_bs"].flatMap(Accion.num) { x.precio_bs = p }
            if let c = editar["comision_bs"].flatMap(Accion.num) { x.comision_bs = c }
            if let c = editar["canal"] { x.canal = c }
            if let c = editar["ciudad"] { x.ciudad = c }
            if let f = editar["fecha"] { x.fecha = f }
            x.cobrado_bs = cob
        }
        return x
    }
}

extension CambioVenta {
    /// al cambiar el precio: si ya estaba pagada, sigue pagada; si debía, lo que pagó queda igual (nunca más que el total)
    static func cobradoTras(total: Double, cobrado: Double, precio: Double?, cantidad: Double, nuevo: Double?) -> Double {
        let t = (precio.map { $0 * max(cantidad, 1) }) ?? total
        if let nuevo { return min(nuevo, t) }
        return cobrado >= total - 0.01 ? t : min(cobrado, t)
    }
}

extension Store {
    /// las ventas de los datos más las recién guardadas
    var ventas: [VentaReg] {
        let l = datos?.ventas ?? [], ids = Set(l.map(\.id))
        return (l + ventasLocales.filter { !ids.contains($0.id) } + practicaVentas).map { v in
            cambiosVenta.filter { $0.ref == v.id }.reduce(v) { $1.aplicar($0) }
        }
    }
    /// lo que ya vino en los datos deja de ser local (o a los 15 minutos, si los datos dicen otra cosa)
    func limpiarLocales(_ d: Datos) {
        if cola.isEmpty, Date().timeIntervalSince(marcasDesde) > 300 { marcas = [:] }
        let porRef = Dictionary((d.ventas ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        ventasLocales.removeAll { porRef[$0.id] != nil }
        cambiosVenta.removeAll { c in
            if let v = porRef[c.ref], c.aplicar(v) == v { return true }
            return Date().timeIntervalSince(c.cuando) > 900 && enLinea && !cola.contains { $0.id == c.id }
        }
    }
    var unidades: [Unidad] { datos.map { Unidades.armar($0, priv, ventas: ventas) } ?? [] }
}

// =====================================================================
// Duplicados (idea 30): la misma compra, venta, cobro o gasto anotado dos veces en pocos días
// =====================================================================
enum Huella {
    static func n(_ s: String) -> String { Accion.num(s).map { Accion.n($0) } ?? s }
    /// nil = esa acción no se revisa
    static func de(_ op: Op) -> String? {
        switch op {
        case .compra(let c): return ["compra", c.producto, String(c.cantidad), n(c.precioUSD)].joined(separator: "|")
        case .venta(let v): return ["venta", v.producto, String(v.cantidad), n(v.precioBs)].joined(separator: "|")
        case .cobro(let c): return ["cobro", c.ref, Accion.n(c.monto)].joined(separator: "|")
        case .pago(let p): return ["pago", p.concepto.lowercased(), n(p.monto)].joined(separator: "|")
        case .capital(let t, let m, _, _, _): return t == "saldo_cuenta" ? nil : ["capital", t, Accion.n(m)].joined(separator: "|")
        default: return nil
        }
    }
    static let clave = "huellas"
    static var guardadas: [Fila] { UserDefaults.standard.array(forKey: clave) as? [Fila] ?? [] }
    static func anotar(_ op: Op, id: UUID) {
        guard let h = de(op) else { return }
        UserDefaults.standard.set(Array((guardadas + [["h": h, "dia": G.hoy, "hora": F.bo("HH:mm"), "id": id.uuidString]]).suffix(60)), forKey: clave)
    }
    static func olvidar(_ id: UUID) { UserDefaults.standard.set(guardadas.filter { $0["id"] != id.uuidString }, forKey: clave) }
}

extension Store {
    /// frase para avisar antes de guardar, o nil si no se parece a nada de los últimos 3 días
    func parecida(_ op: Op) -> String? {
        if let h = Huella.de(op), let x = Huella.guardadas.last(where: { $0["h"] == h && G.dias($0["dia"] ?? "", G.hoy) <= 3 }) {
            return "Ya guardaste algo igual desde este iPhone el \(F.dia(x["dia"] ?? "")) a las \(x["hora"] ?? "")."
        }
        func cerca(_ f: String) -> Bool { abs(G.dias(f, G.hoy)) <= 3 }
        switch op {
        case .venta(let v):
            if let x = ventas.last(where: { $0.producto == v.producto && Int($0.cantidad) == v.cantidad && $0.precio_bs == Accion.num(v.precioBs) && cerca($0.fecha) && ["vendida", "reservada"].contains($0.estado) }) {
                return "Ya hay una venta igual del \(F.dia(x.fecha)): \(Int(x.cantidad)) × \(G.corto(x.producto)) a \(F.bs(x.precio_bs)) por \(x.canal)."
            }
        case .compra(let c):
            if let x = datos?.pedidos.last(where: { $0.producto == c.producto && $0.cantidad == c.cantidad && $0.fecha_compra == F.bo("yyyy-MM-dd", c.fecha) }) {
                return "Ya hay una compra de \(x.cantidad) × \(G.corto(x.producto)) con esa misma fecha (\(x.id))."
            }
        case .pago(let p):
            if let x = privado?.pagos.last(where: { ($0["concepto"] ?? "").lowercased() == p.concepto.lowercased() && Accion.num($0["monto_bs"] ?? "") == Accion.num(p.monto) && cerca($0["fecha"] ?? "") && $0["estado"] != "anulado" }) {
                return "Ya hay uno igual del \(F.dia(x["fecha"] ?? "")): \(x["concepto"] ?? "") por Bs \(x["monto_bs"] ?? "")."
            }
        case .cobro(let c):
            if let x = privado?.cobros.last(where: { $0["venta"] == c.ref && Accion.num($0["monto_bs"] ?? "") == c.monto && cerca($0["fecha"] ?? "") }) {
                return "Ya anotaste un cobro igual de esta venta el \(F.dia(x["fecha"] ?? "")) a las \(x["hora"] ?? "")."
            }
        default: break
        }
        return nil
    }
}

// ---------- cuando la clave todavía no puede entrar al repositorio privado ----------
struct AvisoPrivado: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Group {
            switch store.estadoPrivado {
            case .listo: EmptyView()
            case .sinConexion:
                Label(store.privado == nil ? "Sin conexión: no pude leer el espacio privado." : "Sin conexión: pagos y movimientos son los de la última vez.", systemImage: "wifi.slash")
                    .font(.footnote).foregroundStyle(Tema.ambar).frame(maxWidth: .infinity, alignment: .leading)
            case .sinClave: tarjeta("Falta la clave de GitHub", "Pégala en Ajustes (el engranaje de Hoy).")
            case .sinPermiso:
                tarjeta("Activa el espacio privado", "Una sola vez, en GitHub: Settings → Developer settings → Fine-grained tokens → tu clave → Edit → en Repository access agrega cargo-privado → Update. La clave es la misma, no hay que pegarla de nuevo.")
            }
        }
    }
    func tarjeta(_ t: String, _ x: String) -> some View {
        Tarjeta {
            Label(t, systemImage: "lock.fill").font(.headline).foregroundStyle(Tema.bronce)
            Text(x).font(.footnote).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Abrir GitHub") { if let u = URL(string: "https://github.com/settings/personal-access-tokens") { UIApplication.shared.open(u) } }.buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento)
                Button("Ya está, probar") { Task { await store.refrescarPrivado() } }.buttonStyle(.bordered).tint(Tema.bronce)
            }.font(.subheadline)
        }
    }
}
