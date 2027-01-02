import SwiftUI
import Charts

// Entrega 5 · Inteligencia (Santi, 01/01/2027): semáforo, auditor, informe semanal, predicciones y lo que se activa con más ventas.
// Nada de esto modifica datos: solo lee y explica. Lo que necesita muchas ventas dice cuántas faltan.

// =====================================================================
// Semáforo de salud (idea 35)
// =====================================================================
enum Luz: Int { case rojo = 0, ambar = 50, verde = 100
    var color: Color { self == .verde ? Tema.verde : self == .ambar ? Tema.ambar : Tema.rojo }
    var icono: String { self == .verde ? "checkmark.circle.fill" : self == .ambar ? "exclamationmark.circle.fill" : "xmark.octagon.fill" }
}
struct Senal: Identifiable { var nombre: String; var icono: String; var luz: Luz?; var texto: String; var regla: String; var id: String { nombre } }

enum Semaforo {
    static func liquidez(_ libre: Double, _ capital: Double) -> Luz { let r = libre / max(capital, 1); return r >= 0.2 ? .verde : r >= 0.1 ? .ambar : .rojo }
    static func rotacion(_ dias: Int) -> Luz { dias <= 14 ? .verde : dias <= 30 ? .ambar : .rojo }
    static func ganancia(_ pct: Double) -> Luz { pct >= 15 ? .verde : pct >= 5 ? .ambar : .rojo }
    static func inventario(_ parte: Double, fallas: Int) -> Luz { fallas > 0 ? .rojo : parte <= 0.6 ? .verde : parte <= 0.85 ? .ambar : .rojo }

    @MainActor static func senales(_ s: Store) -> [Senal] {
        guard let d = s.datos else { return [] }
        var l: [Senal] = []
        // 1 · liquidez: lo que queda en la cuenta después de lo que hay que pagar
        if let c = d.capital, let cuenta = c.cuenta {
            let debe = (s.priv?.pendientes ?? []).filter { $0["cuenta"] == "sí" }.reduce(0) { $0 + (Accion.num($1["monto_bs"] ?? "") ?? 0) }, libre = cuenta - debe
            l.append(Senal(nombre: "Liquidez", icono: "banknote", luz: liquidez(libre, c.hoy), texto: "\(Tapa.bs(libre)) libres: el \(Tapa.pct(libre / max(c.hoy, 1) * 100)) de tu capital", regla: "Verde si tienes libre 20 % o más; rojo con menos de 10 %."))
        } else { l.append(Senal(nombre: "Liquidez", icono: "banknote", luz: nil, texto: "Falta el saldo de la cuenta", regla: "")) }
        // 2 · rotación: la unidad que lleva más días disponible en Cochabamba
        let us = s.unidades, lotes = d.compras
        let quietas = us.filter { $0.estado == .disponible }.map { u in (u, G.dias(lotes.first { $0.pedidos.contains { $0.id == u.pedido.id } }?.llegada ?? u.pedido.fecha_compra, G.hoy)) }
        if let x = quietas.max(by: { $0.1 < $1.1 }) { l.append(Senal(nombre: "Rotación", icono: "arrow.triangle.2.circlepath", luz: rotacion(x.1), texto: "\(G.corto(x.0.producto)) lleva \(x.1) días a la venta", regla: "Verde hasta 14 días; rojo desde 31. Cuenta la unidad que más tarda.")) }
        else { l.append(Senal(nombre: "Rotación", icono: "arrow.triangle.2.circlepath", luz: .verde, texto: "No hay nada parado", regla: "Verde hasta 14 días; rojo desde 31.")) }
        // 3 · ganancia de los últimos 90 días sobre lo que costó lo vendido
        let g = s.ventas.filter { G.dias($0.fecha, G.hoy) <= 90 }.compactMap { v in s.gananciaDe(v).map { (v, $0) } }
        let gan = g.reduce(0) { $0 + $1.1 }, costo = g.reduce(0) { $0 + $1.0.total - ($1.0.comision_bs ?? 0) - $1.1 }
        if costo > 0 { l.append(Senal(nombre: "Ganancia", icono: "chart.line.uptrend.xyaxis", luz: ganancia(gan / costo * 100), texto: "\(Tapa.bs(gan)) en 90 días: \(Tapa.pct(gan / costo * 100)) sobre lo que costó", regla: "Verde con 15 % o más; rojo con menos de 5 %.")) }
        else { l.append(Senal(nombre: "Ganancia", icono: "chart.line.uptrend.xyaxis", luz: nil, texto: "Sin ventas en 90 días", regla: "")) }
        // 4 · inventario: fallas y cuánta plata está en un solo producto
        let q = us.filter { $0.estado != .vendida }, total = q.reduce(0) { $0 + ($1.costo ?? 0) }, fallas = q.filter { $0.estado == .fallada }.count
        if total > 0, let m = Dictionary(grouping: q, by: \.producto).map({ ($0.key, $0.value.reduce(0) { $0 + ($1.costo ?? 0) }) }).max(by: { $0.1 < $1.1 }) {
            l.append(Senal(nombre: "Inventario", icono: "shippingbox", luz: inventario(m.1 / total, fallas: fallas), texto: fallas > 0 ? "\(fallas) con falla" : "\(Tapa.pct(m.1 / total * 100)) de lo que tienes es \(G.corto(m.0))", regla: "Verde si ningún producto pasa del 60 %; rojo si pasa del 85 % o hay algo con falla."))
        } else { l.append(Senal(nombre: "Inventario", icono: "shippingbox", luz: nil, texto: "No queda nada sin vender", regla: "")) }
        // 5 · pedidos: lo que encontró el auditor
        if let h = d.auditor?.filter({ $0.area == "Pedidos" }) { l.append(Senal(nombre: "Pedidos", icono: "truck.box", luz: h.contains { $0.gravedad == "alta" } ? .rojo : h.isEmpty ? .verde : .ambar, texto: h.first.map { $0.detalle } ?? "Sin problemas ni plazos cerca", regla: "Rojo si un reclamo a eBay vence en 10 días o menos.")) }
        else { l.append(Senal(nombre: "Pedidos", icono: "truck.box", luz: nil, texto: "Todavía sin revisar", regla: "")) }
        return l
    }
    static func nota(_ l: [Senal]) -> Int? { let v = l.compactMap(\.luz); return v.isEmpty ? nil : v.reduce(0) { $0 + $1.rawValue } / v.count }
    static func general(_ n: Int) -> (Luz, String) { n >= 70 ? (.verde, "El negocio va bien") : n >= 40 ? (.ambar, "Hay cosas que atender") : (.rojo, "Necesita atención") }
}

/// en Hoy: una línea; se toca y lleva a Equipo → Control
struct TarjetaSemaforo: View {
    @Environment(Store.self) var store
    var body: some View {
        let l = Semaforo.senales(store)
        if let n = Semaforo.nota(l) {
            let (g, t) = Semaforo.general(n)
            Button { store.destino = .control } label: {
                Tarjeta {
                    HStack(spacing: 12) {
                        ZStack { Circle().stroke(Tema.suave, lineWidth: 5); Circle().trim(from: 0, to: CGFloat(max(n, 3)) / 100).stroke(g.color, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)); Text("\(n)").font(.headline.monospacedDigit()) }.frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(t).font(.headline)
                            HStack(spacing: 7) { ForEach(l) { x in HStack(spacing: 3) { Circle().fill(x.luz?.color ?? Tema.suave).frame(width: 7, height: 7); Text(x.nombre).font(.caption2).foregroundStyle(Tema.gris).lineLimit(1).minimumScaleFactor(0.6) } } }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }.buttonStyle(.plain).accessibilityLabel("\(t), \(n) de 100")
        }
    }
}

// =====================================================================
// Equipo → Control
// =====================================================================
struct ControlView: View {
    @Environment(Store.self) var store
    var body: some View {
        Pantalla(titulo: "Control") {
            EquipoTab.secciones(store)
            SemaforoDetalle()
            AuditorTarjeta().paseo("auditor")
            NavigationLink { InformeSemanal().pideOjo() } label: { Tarjeta { HStack { Image(systemName: "doc.text.magnifyingglass").font(.title2).foregroundStyle(Tema.bronce); VStack(alignment: .leading, spacing: 2) { Text("Informe semanal").font(.headline); Text("Ventas, ganancia, capital y problemas de cada semana").font(.caption).foregroundStyle(Tema.gris) }; Spacer(); Image(systemName: "chevron.right").foregroundStyle(Tema.gris) } } }.buttonStyle(.plain).paseo("semanal")
            if let d = store.datos { Predicciones(d: d) }
            DecisionesResultado()
        }
    }
}

struct SemaforoDetalle: View {
    @Environment(Store.self) var store
    @State private var abierta: String?
    var body: some View {
        let l = Semaforo.senales(store)
        if let n = Semaforo.nota(l) {
            let (g, t) = Semaforo.general(n)
            Tarjeta(titulo: "Salud del negocio", icono: "heart.text.square") {
                HStack(alignment: .firstTextBaseline) { Text("\(n)").font(.system(size: 40, weight: .semibold, design: .rounded)).foregroundStyle(g.color); Text("de 100 · \(t.lowercased())").font(.subheadline).foregroundStyle(Tema.gris) }
                ForEach(l) { x in
                    Button { withAnimation(.snappy) { abierta = abierta == x.id ? nil : x.id } } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: x.luz?.icono ?? "circle.dashed").foregroundStyle(x.luz?.color ?? Tema.gris).frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) { Text(x.nombre).font(.subheadline.weight(.semibold)); Text(Tapa.t(x.texto)).font(.footnote).foregroundStyle(Tema.gris).multilineTextAlignment(.leading); if abierta == x.id, !x.regla.isEmpty { Text(x.regla).font(.caption).foregroundStyle(Tema.bronce) } }
                            Spacer(minLength: 0)
                        }.padding(.vertical, 3).contentShape(Rectangle())
                    }.buttonStyle(.plain).objetivo(x.id == l.first?.id ? "luz" : "luz-" + x.id, valor: abierta ?? "-")
                }
                Text("Cada luz vale 100, 50 o 0, y la nota es el promedio. Toca una para ver su regla.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}

// ---------- auditor (ideas 33 y 36) ----------
enum Auditor {
    /// lo que solo se puede revisar en el teléfono, porque está en el espacio privado. Sin nombres de clientes.
    static func privados(_ p: Privado, ventas: [VentaReg]) -> [Hallazgo] {
        var l: [Hallazgo] = []
        func h(_ g: String, _ a: String, _ t: String, _ d: String) { l.append(Hallazgo(gravedad: g, area: a, titulo: t, detalle: d, quien: "santi")) }
        let por = Dictionary(ventas.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (ref, cs) in Dictionary(grouping: p.cobros, by: { $0["venta"] ?? "" }) {
            let suma = cs.reduce(0) { $0 + (Accion.num($1["monto_bs"] ?? "") ?? 0) }
            guard let v = por[ref] else { h("media", "Cobros", "Hay cobros de una venta que no existe", "\(Tapa.bs(suma)) en \(cs.count) \(cs.count == 1 ? "cobro" : "cobros")"); continue }
            if suma > (v.cobrado_bs ?? v.total) + 1 { h("alta", "Cobros", "Los cobros suman más que lo cobrado en la venta", "\(G.corto(v.producto)), \(F.dia(v.fecha)): cobros \(Tapa.bs(suma)), la venta dice \(Tapa.bs(v.cobrado_bs ?? v.total))") }
        }
        for v in ventas where v.falta > 0 {
            let f = p.acuerdo(v.id)?["vence"] ?? ""
            if !f.isEmpty && f < G.hoy { h("alta", "Cobros", "Un cobro está vencido", "\(G.corto(v.producto)): \(Tapa.bs(v.falta)), vencía el \(F.dia(f))") }
            else if f.isEmpty { h("baja", "Cobros", "Te deben plata sin fecha de pago", "\(G.corto(v.producto)): \(Tapa.bs(v.falta))") }
        }
        for x in p.pendientes { if let f = x["vence"], !f.isEmpty, f < G.hoy { h("alta", "Pagos", "Un pago está vencido", "\(x["concepto"] ?? ""): \(Tapa.bs(Accion.num(x["monto_bs"] ?? ""))), vencía el \(F.dia(f))") } }
        for v in ventas {
            guard let e = p.entrega(de: v.id) else { continue }
            if v.estado == "reservada", e["estado"] == "entregada" { h("alta", "Entregas", "Figura entregada, pero sigue como reserva", "\(G.corto(v.producto)): marca «Ya se la llevó» en la venta") }
            if v.estado == "vendida", e["estado"] != "entregada", let f = e["para"], !f.isEmpty, f < G.hoy { h("media", "Entregas", "Una entrega está atrasada", "\(G.corto(v.producto)): era para el \(F.dia(f))") }
        }
        for n in p.negos where n.estado == "ganada" && por[n.f["venta"] ?? ""]?.estado != "vendida" && por[n.f["venta"] ?? ""]?.estado != "reservada" { h("media", "Clientes", "Una negociación ganada no tiene venta", "\(G.corto(n.producto)), \(F.dia(n.f["cerrada"] ?? ""))") }
        for x in CajaResponsables.saldos(p.caja ?? []) where x.saldo < -1 { h("media", "Caja", "Alguien justificó más plata de la que recibió", "\(x.quien): \(Tapa.bs(-x.saldo)) de más") }
        return l
    }
}
extension Store {
    /// lo del auditor del equipo más lo privado, del más grave al más leve
    var hallazgos: [Hallazgo] {
        let o = ["alta": 0, "media": 1, "baja": 2]
        return ((datos?.auditor ?? []) + (privadoListo ? priv.map { Auditor.privados($0, ventas: ventas) } ?? [] : [])).enumerated().sorted { (o[$0.element.gravedad] ?? 3, $0.offset) < (o[$1.element.gravedad] ?? 3, $1.offset) }.map(\.element)
    }
}

struct AuditorTarjeta: View {
    @Environment(Store.self) var store
    @AppStorage("auditor_vistos") private var vistos = ""
    @State private var verVistos = false
    var body: some View {
        let v = Set(vistos.split(separator: "\n").map(String.init)), todos = store.hallazgos, l = todos.filter { !v.contains($0.id) }, ya = todos.filter { v.contains($0.id) }
        Tarjeta(titulo: "Auditor", icono: "magnifyingglass.circle") {
            if store.datos?.auditor == nil { Text("El equipo lo corre con la próxima actualización de datos.").font(.subheadline).foregroundStyle(Tema.gris) }
            else if l.isEmpty { Label("Todo cuadra\(ya.isEmpty ? "" : " (menos lo que ya viste)").", systemImage: "checkmark.seal.fill").font(.subheadline).foregroundStyle(Tema.verde) }
            ForEach(l) { x in fila(x, visto: false) }
            if !ya.isEmpty {
                Button(verVistos ? "Ocultar lo ya visto" : "Ya viste \(ya.count)") { withAnimation { verVistos.toggle() } }.font(.caption.weight(.semibold))
                if verVistos { ForEach(ya) { fila($0, visto: true) } }
            }
            Text("Busca cosas que se contradicen en ventas, pedidos, precios y cobros. Solo avisa: nunca cambia nada.").font(.caption).foregroundStyle(Tema.gris)
        }
    }
    func fila(_ x: Hallazgo, visto: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(x.gravedad == "alta" ? Tema.rojo : x.gravedad == "media" ? Tema.ambar : Tema.gris).frame(width: 9, height: 9).padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) { Text(Tapa.t(x.titulo)).font(.subheadline.weight(.semibold)); Text(Tapa.t(x.detalle)).font(.caption).foregroundStyle(Tema.gris); Text("\(x.area) · lo mira \(x.quien == "santi" ? "Santi" : Equipo.nombre(x.quien))").font(.caption2).foregroundStyle(Tema.bronce) }
            Spacer(minLength: 0)
            if !visto { Button { withAnimation { vistos = (vistos.split(separator: "\n").map(String.init).suffix(80) + [x.id]).joined(separator: "\n") } } label: { Image(systemName: "eye.slash").font(.footnote).foregroundStyle(Tema.gris).frame(width: 36, height: 36) }.buttonStyle(.plain).accessibilityLabel("Ya lo vi") }
        }.opacity(visto ? 0.6 : 1)
    }
}

// =====================================================================
// Predicciones contra lo real (idea 32) y decisiones con su resultado (idea 31)
// =====================================================================
struct Predicciones: View {
    var d: Datos
    struct Una: Identifiable { var que: String; var esperado: Double; var real: Double; var menosEsMejor: Bool; var dias: Bool; let id = UUID()
        /// 100 % = exacto
        var acierto: Double { max(0, 100 - abs(real - esperado) / max(abs(esperado), 1) * 100) } }
    static func de(_ c: Lote, _ d: Datos) -> [Una] {
        var l: [Una] = []
        if c.nVendidas > 0, let v = d.estadisticas?.estimado.first(where: { x in c.pedidos.contains { $0.id == x.pedido } })?.venta {
            l.append(Una(que: "Precio de venta", esperado: v, real: c.vendidas.reduce(0) { $0 + $1.total } / Double(c.nVendidas), menosEsMejor: false, dias: false))
            if let g = c.ganancia { l.append(Una(que: "Ganancia por unidad", esperado: v - c.invertido / Double(max(c.unidades, 1)), real: g / Double(c.nVendidas), menosEsMejor: false, dias: false)) }
        }
        if let a = c.llegada, c.pedidos.contains(where: { !($0.courier ?? "").isEmpty }) { l.append(Una(que: "Días de viaje", esperado: 35, real: Double(G.dias(c.fecha, a)), menosEsMejor: true, dias: true)) }
        if let a = c.llegada { let f = c.todoVendido ? c.ultimaVenta ?? G.hoy : G.hoy, n = Double(max(G.dias(a, f), 1)); if c.todoVendido || n > 7 { l.append(Una(que: c.todoVendido ? "Días para vender todo" : "Días para vender (sigue)", esperado: 7, real: n, menosEsMejor: true, dias: true)) } }
        return l
    }
    var body: some View {
        let g = d.compras.map { ($0, Self.de($0, d)) }.filter { !$0.1.isEmpty }, t = g.flatMap(\.1)
        if !t.isEmpty {
            Tarjeta(titulo: "Lo que calculamos y lo que pasó", icono: "scope") {
                ForEach(g, id: \.0.id) { c, l in
                    Text("\(c.unidades) × \(G.corto(c.producto)) · \(F.dia(c.fecha))").font(.subheadline.weight(.semibold))
                    ForEach(l) { x in
                        HStack { Text(x.que).foregroundStyle(Tema.gris); Spacer(); Text(x.dias ? "\(Int(x.esperado))" : Tapa.bs(x.esperado)).foregroundStyle(Tema.gris); Image(systemName: "arrow.right").font(.caption2).foregroundStyle(Tema.gris); Text(x.dias ? "\(Int(x.real)) días" : Tapa.bs(x.real)).foregroundStyle((x.menosEsMejor ? x.real <= x.esperado : x.real >= x.esperado) ? Tema.verde : Tema.rojo) }.font(.footnote.monospacedDigit())
                    }
                }
                Divider().overlay(Tema.linea)
                let m = Dictionary(grouping: t) { $0.que.replacingOccurrences(of: " (sigue)", with: " todo") }.map { ($0.key, $0.value.reduce(0) { $0 + $1.acierto } / Double($0.value.count)) }.sorted { $0.1 > $1.1 }
                ForEach(m, id: \.0) { q, a in BarraFila(nombre: q, partes: [(a, a >= 80 ? Tema.verde : a >= 50 ? Tema.ambar : Tema.rojo, F.pct(a))], tope: 100, nota: "acierto") }
                if d.compras.filter(\.todoVendido).count < 5 { PocosDatos(texto: "Faltan datos: \(d.compras.filter(\.todoVendido).count) de 5 compras terminadas. Todavía no dice si solemos calcular de más.") }
            }
        }
    }
}

struct DecisionesResultado: View {
    @Environment(Store.self) var store
    var body: some View {
        let recs = (store.datos?.plan_venta ?? []).flatMap { p in p.dias.compactMap { x in x.rec.map { (p.producto, x.fecha, $0) } } }.filter { !$0.2.id.isEmpty && store.estadoPlan($0.2) != "propuesta" }
        Tarjeta(titulo: "Tus decisiones y cómo salieron", icono: "arrow.triangle.branch") {
            if recs.isEmpty { PocosDatos(texto: "Empieza con la primera recomendación del plan de venta que contestes: la noche siguiente el Gerente anota qué pasó.") }
            ForEach(recs.prefix(10), id: \.2.id) { p, f, r in
                VStack(alignment: .leading, spacing: 3) {
                    HStack { Text("\(F.dia(f)) · \(G.corto(p))").font(.caption).foregroundStyle(Tema.gris); Spacer(); if let c = RecomendacionPlan.chip(store.estadoPlan(r)) { Chip(texto: c.0, color: c.1) } }
                    Text(Tapa.t(r.texto)).font(.subheadline.weight(.semibold))
                    Text(r.resultado.isEmpty ? "Todavía sin resultado" : r.resultado).font(.footnote).foregroundStyle(Tema.gris)
                }.padding(.vertical, 3)
            }
        }
    }
}

// =====================================================================
// Informe semanal (idea 34)
// =====================================================================
struct Semana {
    var lunes: String, ventas: [VentaReg] = [], unidades = 0, vendido = 0.0, ganancia = 0.0, gastos = 0.0, capital: Double?, escritas = 0, contestaron = 0, interesados = 0
    var domingo: String { G.sumar(lunes, 6) }
    @MainActor init(_ s: Store, _ l: String) {
        lunes = l; let fin = G.sumar(l, 6); func en(_ f: String) -> Bool { f >= l && f.prefix(10) <= fin }
        ventas = s.ventas.filter { $0.estado == "vendida" && en($0.fecha) }
        for v in ventas { unidades += Int(v.cantidad); vendido += v.total; ganancia += s.gananciaDe(v) ?? 0 }
        gastos = (s.datos?.capital?.movimientos ?? []).filter { $0.tipo == "gasto" && en($0.fecha) }.reduce(0) { $0 + ($1.bs ?? 0) }
        capital = s.datos?.estadisticas?.capital.last { $0.fecha <= fin }?.bs
        if let r = s.datos?.estadisticas?.respuestas.first(where: { $0.semana == l }) { escritas = r.escritas; contestaron = r.contestaron }
        interesados = (s.priv?.negociaciones ?? []).filter { en($0["fecha"] ?? "") }.count
    }
}
struct InformeSemanal: View {
    @Environment(Store.self) var store
    @State private var atras = 0
    var body: some View {
        let l = G.sumar(G.lunes(G.hoy), -7 * atras), x = Semana(store, l), y = Semana(store, G.sumar(l, -7)), actual = atras == 0
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Button { atras += 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.disabled(atras >= 26).accessibilityLabel("Semana anterior")
                    Spacer(); VStack { Text("\(F.dia(l)) al \(F.dia(x.domingo))").font(.headline); Text(actual ? "esta semana, hasta hoy" : atras == 1 ? "la semana pasada" : "hace \(atras) semanas").font(.caption).foregroundStyle(Tema.gris) }; Spacer()
                    Button { atras -= 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.disabled(actual).accessibilityLabel("Semana siguiente")
                }.tint(Tema.bronce)
                Tarjeta(titulo: "La plata", icono: "banknote") {
                    HStack { cifra(Tapa.signo(x.ganancia - x.gastos), "ganancia limpia", x.ganancia >= x.gastos ? Tema.verde : Tema.rojo); cifra(F.bs(x.vendido), "vendido"); cifra("\(x.unidades)", "unidades") }
                    if x.gastos > 0 { Text("Incluye \(F.bs(x.gastos)) de gastos.").font(.caption).foregroundStyle(Tema.gris) }
                    let dif = (x.ganancia - x.gastos) - (y.ganancia - y.gastos)
                    Text(x.unidades == 0 && y.unidades == 0 ? "Sin ventas esta semana ni la anterior." : abs(dif) < 1 ? "Igual que la semana anterior." : "\(F.bs(abs(dif))) \(dif > 0 ? "más" : "menos") que la semana anterior.").font(.subheadline)
                    if let c = x.capital { HStack { Text("Capital al cierre").foregroundStyle(Tema.gris); Spacer(); Text(F.bs(c)).monospacedDigit() }.font(.subheadline) }
                    ForEach(x.ventas) { v in NavigationLink { VentaDetalle(ref: v.id) } label: { FilaVenta(v: v, ganancia: store.gananciaDe(v)) }.buttonStyle(.plain) }
                }.objetivo("semana-detalle")
                Tarjeta(titulo: "Clientes y tiendas", icono: "person.2") {
                    HStack { cifra("\(x.interesados)", "interesados"); cifra("\(x.escritas)", "tiendas escritas"); cifra("\(x.contestaron)", "contestaron") }
                }
                if actual, let d = store.datos {
                    let q = store.unidades.filter { $0.estado != .vendida }, of = d.cazador.topes.filter(\.bajo_tope), h = store.hallazgos.filter { $0.gravedad != "baja" }
                    Tarjeta(titulo: "Lo que tienes", icono: "shippingbox") { HStack { cifra("\(q.filter { $0.estado == .disponible }.count)", "a la venta"); cifra("\(q.filter { $0.estado == .camino }.count)", "en camino"); cifra(F.bs(q.reduce(0) { $0 + ($1.costo ?? 0) }), "a lo que costó") } }
                    Tarjeta(titulo: "Oportunidades", icono: "scope") { if of.isEmpty { Text("Hoy nada está bajo su tope en eBay.").font(.subheadline).foregroundStyle(Tema.gris) }; ForEach(of.prefix(5)) { t in HStack { Text(G.corto(t.producto)); Spacer(); Text("\(F.usd(t.hoy_usd)) de \(F.usd(t.tope_usd))").monospacedDigit().foregroundStyle(Tema.verde) }.font(.subheadline) } }
                    Tarjeta(titulo: "Problemas", icono: "exclamationmark.triangle") { if h.isEmpty { Text("Ninguno importante.").font(.subheadline).foregroundStyle(Tema.verde) }; ForEach(h.prefix(5)) { z in VStack(alignment: .leading, spacing: 1) { Text(z.titulo).font(.subheadline.weight(.semibold)); Text(z.detalle).font(.caption).foregroundStyle(Tema.gris) } } }
                } else { Text("El stock, las oportunidades y los problemas son los de hoy: se ven en la semana actual.").font(.caption).foregroundStyle(Tema.gris) }
                ShareLink(item: texto(x)) { Label("Compartir el resumen", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.bronce)
                Text("Los domingos a las 20:15 te avisa el iPhone. El informe largo del Gerente sigue en Archivo.").font(.caption).foregroundStyle(Tema.gris)
            }.padding(16)
        }.background(Tema.fondo).navigationTitle("Informe semanal").navigationBarTitleDisplayMode(.inline)
    }
    /// sin nombres de clientes: se puede mandar
    func texto(_ x: Semana) -> String {
        (["Cargo Brothers · semana del \(F.dia(x.lunes)) al \(F.dia(x.domingo))", "Ganancia limpia: \(Tapa.signo(x.ganancia - x.gastos))", "Vendido: \(F.bs(x.vendido)) (\(x.unidades) unidades)"]
         + (x.gastos > 0 ? ["Gastos: \(F.bs(x.gastos))"] : []) + (x.capital.map { ["Capital: \(F.bs($0))"] } ?? []) + x.ventas.map { "· \(Int($0.cantidad)) × \($0.producto) a \(F.bs($0.precio_bs))" }).joined(separator: "\n")
    }
}

// =====================================================================
// Mercado → Gráficos: generaciones, oportunidades perdidas, temporadas y demanda por ciudad
// =====================================================================
enum Familia {
    static func de(_ p: String) -> String? {
        if p.contains("DDR5") { return "RAM DDR5" }; if p.contains("DDR4") { return "RAM DDR4" }; if p.contains("SSD") { return "SSD NVMe" }
        if p.contains("Ultra") { return "Intel Core Ultra" }
        if let r = p.range(of: #"i[3579]-\d{2}"#, options: .regularExpression) { return "Intel \(p[r].suffix(2))ª generación" }
        if p.contains("Ryzen"), let r = p.range(of: #"\b\d{4}"#, options: .regularExpression) { return "Ryzen \(p[r].prefix(1))000" }
        return nil
    }
}
/// idea 22: qué generación conviene más
struct Generaciones: View {
    var d: Datos
    @Environment(Store.self) var store
    struct G1: Identifiable { var n: String; var gan: Double; var margen: Double; var n_p: Int; var salen: Double; var real: (Double, Int)?; var id: String { n } }
    var filas: [G1] {
        let ps = d.productos.filter { $0.condicion == "nuevo" && $0.ganancia_bs != nil && $0.margen != nil }, desde = G.sumar(G.hoy, -30)
        let reales = store.ventas.compactMap { v in store.gananciaDe(v).flatMap { g in Familia.de(v.producto).map { ($0, g, Int(v.cantidad)) } } }
        return Dictionary(grouping: ps) { Familia.de($0.producto) ?? "" }.filter { !$0.key.isEmpty }.map { f, l in
            let salen = l.reduce(0.0) { s, p in s + (d.demanda_serie?[p.producto] ?? []).filter { $0.fecha >= desde }.reduce(0) { $0 + $1.desaparecidos } }, r = reales.filter { $0.0 == f }
            return G1(n: f, gan: G.mediana(l.compactMap(\.ganancia_bs)) ?? 0, margen: G.mediana(l.compactMap(\.margen)) ?? 0, n_p: l.count, salen: salen, real: r.isEmpty ? nil : (r.reduce(0) { $0 + $1.1 } / Double(max(r.reduce(0) { $0 + $1.2 }, 1)), r.reduce(0) { $0 + $1.2 }))
        }.sorted { $0.gan > $1.gan }
    }
    var body: some View {
        let l = filas, tope = l.map { abs($0.gan) }.max() ?? 1
        if l.count > 1 {
            Tarjeta(titulo: "Qué generación deja más", icono: "cpu") {
                ForEach(l) { x in
                    BarraFila(nombre: x.n, partes: [(x.gan, x.gan >= 0 ? Tema.verde : Tema.rojo, x.gan < 0 ? G.signo(x.gan) : F.bs(x.gan))], tope: tope, nota: "\(x.n_p) \(x.n_p == 1 ? "modelo" : "modelos") · salieron \(Int(x.salen))")
                    if let r = x.real { Text("De verdad te dejó \(F.bs(r.0)) por unidad en \(r.1) \(r.1 == 1 ? "vendida" : "vendidas")").font(.caption).foregroundStyle(Tema.bronce) }
                }
                Text("Ganancia calculada por unidad con los precios de hoy (el modelo del medio de cada grupo) y los anuncios que salieron de Marketplace en 30 días.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}
/// idea 23
struct Perdidas: View {
    var l: [Perdida]
    @State private var todas = false
    var body: some View {
        let si = l.filter { $0.ganancia > 0 }
        if !l.isEmpty {
            Tarjeta(titulo: "Lo que no compramos", icono: "arrow.uturn.backward.circle") {
                if si.isEmpty { Text("Nada de lo que dejamos pasar habría dado ganancia.").font(.subheadline) }
                else { Text("Si lo comprabas hace un mes y medio y lo vendías hoy, en papel dejaba:").font(.subheadline) }
                ForEach(todas ? si : Array(si.prefix(5))) { x in
                    BarraFila(nombre: G.corto(x.producto), partes: [(x.ganancia, Tema.verde, F.bs(x.ganancia))], tope: si.first?.ganancia ?? 1, nota: "costaba \(F.bs(x.costo)), hoy \(F.bs(x.venta))")
                }
                if si.count > 5 { Button(todas ? "Ver menos" : "Ver los \(si.count)") { withAnimation { todas.toggle() } }.font(.caption.weight(.semibold)) }
                if l.count > si.count { Text("Otros \(l.count - si.count) no dejaban nada: estuvo bien no comprarlos.").font(.caption).foregroundStyle(Tema.verde) }
                Text("Por unidad, llevando 2, con el precio de eBay del medio entre hace 35 y 75 días. En papel: en tus compras reales ganaste menos de lo calculado, y cada uno se vende a su ritmo.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}
/// idea 24
struct Temporadas: View {
    var l: [MesMov]
    struct Barra: Identifiable { var mes: String; var cat: String; var v: Double; var id: String { mes + cat } }
    static func nombre(_ m: String) -> String { String(G.mes(m).prefix(3)) + " " + m.dropFirst(2).prefix(2) }
    var body: some View {
        // un mes con pocos días revisados no dice nada
        let buenos = l.filter { $0.dias >= 5 }, cats = Array(Set(buenos.flatMap { $0.salieron.keys })).sorted()
        if !buenos.isEmpty {
            let bs = buenos.flatMap { m in cats.map { c in Barra(mes: Self.nombre(m.mes), cat: c, v: (m.salieron[c] ?? 0) / Double(m.dias) * 30) } }
            Tarjeta(titulo: "Qué se mueve en cada época", icono: "calendar") {
                Chart(bs) { x in BarMark(x: .value("mes", x.mes), y: .value("anuncios", x.v)).foregroundStyle(by: .value("tipo", x.cat)).position(by: .value("tipo", x.cat)) }
                    .chartForegroundStyleScale(domain: cats, range: [Tema.bronce, Tema.verde, Tema.ambar, Tema.gris])
                    .tocable(categoria: { k in buenos.first { Self.nombre($0.mes) == k }.map { m in Lectura(G.mes(m.mes), cats.enumerated().map { i, c in (c, "\(Int((m.salieron[c] ?? 0) / Double(m.dias) * 30))", [Tema.bronce, Tema.verde, Tema.ambar, Tema.gris][i % 4]) } + [("vendiste", "\(Int(m.vendidas))", Tema.texto)]) } })
                    .frame(height: 170)
                Text("Anuncios que salieron de Marketplace en Cochabamba, llevados a 30 días de revisión.").font(.caption).foregroundStyle(Tema.gris)
                if buenos.count < 12 { PocosDatos(texto: "Faltan datos: \(buenos.count) de 12 meses. Recién con un año se ve si hay temporadas.") }
            }
        }
    }
}
/// idea 25
struct DemandaPorCiudad: View {
    var d: Datos
    @Environment(Store.self) var store
    var body: some View {
        let ps = Dictionary((store.priv?.clientes ?? []).map { ($0["id"] ?? "", $0["ciudad"] ?? "") }, uniquingKeysWith: { _, b in b })
        let filas = Unidades.ciudades.map { c -> (c: String, u: Int, g: Double, i: Int, t: Int) in
            let vs = store.ventas.filter { $0.ciudad == c && $0.estado == "vendida" }
            return (c, Int(vs.reduce(0) { $0 + $1.cantidad }), vs.compactMap { store.gananciaDe($0) }.reduce(0, +), (store.priv?.negociaciones ?? []).filter { ps[$0["cliente"] ?? ""] == c }.count, (d.tiendas ?? []).filter { $0.ciudad.hasPrefix(c) }.count)
        }.filter { $0.u + $0.i + $0.t > 0 }
        let n = filas.reduce(0) { $0 + $1.u }
        Tarjeta(titulo: "Demanda por ciudad", icono: "map") {
            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow { Text("Ciudad").gridColumnAlignment(.leading); Text("Interesados"); Text("Vendidas"); Text("Ganancia"); Text("Tiendas") }.font(.caption2).foregroundStyle(Tema.gris)
                ForEach(filas, id: \.c) { x in GridRow { Text(x.c).fontWeight(.semibold); Text("\(x.i)"); Text("\(x.u)"); Text(x.u > 0 ? Tapa.bs(x.g) : "—"); Text("\(x.t)") }.font(.footnote.monospacedDigit()) }
            }.frame(maxWidth: .infinity)
            if n < 20 { PocosDatos(texto: "Faltan datos: \(n) de 20 ventas. Los interesados se cuentan desde que los anotas en Clientes.") }
        }
    }
}
