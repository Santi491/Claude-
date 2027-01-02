import SwiftUI
import Charts

// Los gráficos de la entrega 2 (Santi, 01/01/2027). Cada uno vive en su pestaña: plata (Negocio), ventas, anuncios, mercado y equipo.
// Lo que todavía tiene pocos datos lo dice en la tarjeta en vez de mostrar un promedio que engaña.

/// fila con el nombre arriba, la barra abajo y el número al lado: los nombres nunca se enciman con el gráfico
struct BarraFila: View {
    var nombre: String
    var partes: [(valor: Double, color: Color, texto: String)]
    var tope: Double
    var nota = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) { Text(nombre).font(.subheadline.weight(.semibold)).lineLimit(1); Spacer(); if !nota.isEmpty { Text(nota).font(.caption).foregroundStyle(Tema.gris).lineLimit(1) } }
            ForEach(partes.indices, id: \.self) { i in
                let x = partes[i]
                HStack(spacing: 8) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Tema.linea.opacity(0.6))
                            Capsule().fill(x.color).frame(width: x.valor == 0 ? 0 : max(4, g.size.width * CGFloat(min(abs(x.valor) / max(tope, 0.0001), 1))))
                        }
                    }.frame(height: 8)
                    Text(x.texto).font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(x.valor < 0 ? Tema.rojo : Tema.texto).frame(minWidth: 72, alignment: .trailing)
                }
            }
        }.padding(.vertical, 3).accessibilityElement(children: .combine)
    }
}

struct PocosDatos: View {
    var texto: String
    var body: some View { Label(texto, systemImage: "hourglass").font(.caption).foregroundStyle(Tema.ambar).fixedSize(horizontal: false, vertical: true) }
}

extension G {
    static func lunes(_ s: String) -> String { guard let x = d(s) else { return s }
        var c = Calendar(identifier: .iso8601); c.timeZone = TimeZone(identifier: "America/La_Paz")!
        return self.s(c.dateInterval(of: .weekOfYear, for: x)?.start ?? x) }
    static func signo(_ v: Double) -> String { "\(v >= 0 ? "+" : "−")\(F.bs(abs(v)))" }
    static func miles2(_ v: Double) -> String { String(F.bs(v).dropFirst(3)) }
    static let meses = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
    /// "2027-01" → "enero 2027"
    static func mes(_ m: String) -> String { let p = m.split(separator: "-"); guard p.count > 1, let n = Int(p[1]), (1...12).contains(n) else { return m }; return "\(meses[n - 1]) \(p[0])" }
}

// =====================================================================
// La plata
// =====================================================================
/// lo que entró y salió en un mes
struct CuentaMes {
    var mes: String, ventas: [VentaReg], unidades = 0, vendido = 0.0, ganancia = 0.0, sinCosto = 0, comisiones = 0.0, gastos = 0.0
    var limpia: Double { ganancia - gastos }
    @MainActor init(_ s: Store, _ mes: String) {
        self.mes = mes
        ventas = s.ventas.filter { $0.estado == "vendida" && $0.fecha.hasPrefix(mes) }
        for v in ventas { unidades += Int(v.cantidad); vendido += v.total; comisiones += v.comision_bs ?? 0; if let g = s.gananciaDe(v) { ganancia += g } else { sinCosto += 1 } }
        gastos = (s.datos?.capital?.movimientos ?? []).filter { $0.tipo == "gasto" && $0.fecha.hasPrefix(mes) }.reduce(0) { $0 + ($1.bs ?? 0) }
    }
}

extension Store {
    /// la meta del mes: la del teléfono, o la del espacio privado si es otro teléfono
    var meta: Double? { _ = pulso; let l = UserDefaults.standard.double(forKey: "meta_mes"); return l > 0 ? l : privado?.metas?.last.flatMap { Accion.num($0["meta_bs"] ?? "") }.flatMap { $0 > 0 ? $0 : nil } }
    func ponerMeta(_ m: Double) {
        UserDefaults.standard.set(m, forKey: "meta_mes"); pulso += 1
        if privadoListo { _ = guardar(m > 0 ? "meta del mes: \(F.bs(m))" : "sin meta", .meta(m)) }
    }
    /// meses con movimiento, del más nuevo al más viejo
    var mesesConDatos: [String] { Array(Set(ventas.map { String($0.fecha.prefix(7)) } + [String(G.hoy.prefix(7))])).sorted(by: >) }
}

struct TarjetaMeta: View {
    @Environment(Store.self) var store
    @State private var editar = false
    @State private var texto = ""
    var body: some View {
        let mes = String(G.hoy.prefix(7)), c = CuentaMes(store, mes)
        Tarjeta(titulo: "Meta de \(G.mes(mes))", icono: "target") {
            if let m = store.meta {
                HStack(alignment: .firstTextBaseline) {
                    Text(Tapa.bs(c.limpia)).font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(c.limpia >= 0 ? Tema.texto : Tema.rojo)
                    Text("de \(Tapa.bs(m))").foregroundStyle(Tema.gris); Spacer()
                    Button("Cambiar") { abrir(m) }.font(.subheadline)
                }
                ProgressView(value: min(max(c.limpia, 0), m), total: m).tint(c.limpia >= m ? Tema.verde : Tema.bronce)
                Text(c.limpia >= m ? "Meta cumplida." : faltan(m - c.limpia)).font(.caption).foregroundStyle(Tema.gris)
            } else {
                Text("¿Cuánto quieres ganar al mes?").font(.headline)
                Text("Con la meta puesta ves cuánto te falta y cuántas ventas son.").font(.caption).foregroundStyle(Tema.gris)
                Button("Poner mi meta") { abrir(nil) }.buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento)
            }
        }
        .alert("Meta del mes (Bs)", isPresented: $editar) {
            TextField("0", text: $texto).keyboardType(.numberPad)
            Button("Guardar") { if let m = Accion.num(texto), m > 0 { store.ponerMeta(m) } }
            if store.meta != nil { Button("Quitar la meta", role: .destructive) { store.ponerMeta(0) } }
            Button("Cancelar", role: .cancel) { }
        } message: { Text("Ganancia limpia: lo que queda después del costo, las comisiones y los gastos.") }
    }
    func abrir(_ m: Double?) { texto = m.map { Accion.n($0) } ?? ""; editar = true }
    func faltan(_ x: Double) -> String {
        let gs = store.unidades.compactMap(\.ganancia)
        guard gs.count > 0 else { return "Te faltan \(Tapa.bs(x))." }
        let prom = gs.reduce(0, +) / Double(gs.count)
        return "Te faltan \(Tapa.bs(x))" + (prom > 0 ? ": unas \(Int((x / prom).rounded(.up))) unidades, a lo que dejaron las \(gs.count) vendidas (\(Tapa.bs(prom)) cada una)." : ".")
    }
}

/// ganancia acumulada desde la primera venta, con la meta de cada mes
struct GananciaAcumulada: View {
    @Environment(Store.self) var store
    struct P: Identifiable { var f: Date; var bs: Double; var que: String; var id: Date { f } }
    var body: some View {
        let s = puntos
        if s.count > 1 {
            Tarjeta(titulo: "Ganancia acumulada", icono: "chart.line.uptrend.xyaxis") {
                HStack(alignment: .firstTextBaseline) { Text(Tapa.bs(s.last?.bs)).font(.title2.weight(.semibold).monospacedDigit()).foregroundStyle((s.last?.bs ?? 0) >= 0 ? Tema.verde : Tema.rojo); Text("desde la primera venta").font(.caption).foregroundStyle(Tema.gris) }
                Chart {
                    ForEach(s) { x in
                        AreaMark(x: .value("día", x.f), y: .value("Bs", x.bs)).interpolationMethod(.stepEnd).foregroundStyle(Tema.verde.opacity(0.18))
                        LineMark(x: .value("día", x.f), y: .value("Bs", x.bs)).interpolationMethod(.stepEnd).foregroundStyle(Tema.verde)
                    }
                    if let m = store.meta { RuleMark(y: .value("meta", m)).foregroundStyle(Tema.bronce).lineStyle(.init(lineWidth: 1, dash: [4, 4])).annotation(position: .top, alignment: .leading) { Text("una meta mensual").font(.caption2).foregroundStyle(Tema.bronce) } }
                }
                .ejePlata()
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { if let f = v.as(Date.self) { Text(F.dia(G.s(f))) } } } }
                .tocable(fechas: s.map(\.f)) { f in s.last { $0.f == f }.map { Lectura(F.dia(G.s(f)), [($0.que, Tapa.bs($0.bs), Tema.verde)]) } }
                .frame(height: 180)
                Text("Sube con cada venta y baja con cada gasto. Ya tiene restado el costo y la comisión.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
    var puntos: [P] {
        var ev: [String: (Double, [String])] = [:]
        for v in store.ventas { if let g = store.gananciaDe(v) { ev[v.fecha, default: (0, [])].0 += g; ev[v.fecha]!.1.append("venta \(G.corto(v.producto))") } }
        for m in store.datos?.capital?.movimientos ?? [] where m.tipo == "gasto" { ev[m.fecha, default: (0, [])].0 -= m.bs ?? 0; ev[m.fecha]!.1.append("gasto") }
        guard let uno = ev.keys.min() else { return [] }
        var acc = 0.0, out = [P(f: G.d(G.sumar(uno, -1)) ?? Date(), bs: 0, que: "inicio")]
        for k in ev.keys.sorted() { acc += ev[k]!.0; if let f = G.d(k) { out.append(P(f: f, bs: acc, que: Array(Set(ev[k]!.1)).sorted().joined(separator: " · "))) } }
        if let h = G.d(G.hoy), let u = out.last, u.f < h { out.append(P(f: h, bs: acc, que: "hoy")) }
        return out
    }
}

struct CapitalEnElTiempo: View {
    var s: [CapDia]
    var base: Double
    var body: some View {
        if s.count > 1 {
            let lo = min(s.map(\.bs).min() ?? 0, base), hi = max(s.map(\.bs).max() ?? 1, base), m = max((hi - lo) * 0.2, 100)
            Tarjeta(titulo: "Tu capital en el tiempo", icono: "chart.xyaxis.line") {
                Chart {
                    ForEach(s) { x in if let f = G.d(x.fecha) { LineMark(x: .value("día", f), y: .value("Bs", x.bs)).interpolationMethod(.stepEnd).foregroundStyle(Tema.bronce).lineStyle(.init(lineWidth: 2.5)) } }
                    RuleMark(y: .value("base", base)).foregroundStyle(Tema.gris).lineStyle(.init(lineWidth: 1, dash: [4, 4])).annotation(position: .bottom, alignment: .leading) { Text("lo que pusiste").font(.caption2).foregroundStyle(Tema.gris) }
                }
                .chartYScale(domain: (lo - m)...(hi + m))
                .ejePlata()
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { if let f = v.as(Date.self) { Text(F.dia(G.s(f))) } } } }
                .tocable(fechas: s.compactMap { G.d($0.fecha) }) { f in s.first { $0.fecha == G.s(f) }.map { Lectura(F.dia($0.fecha), [($0.evento.isEmpty ? "capital" : $0.evento, Tapa.bs($0.bs), Tema.bronce)]) } }
                .frame(height: 170)
                Text("Cuenta más productos a lo que costaron, desde el saldo que anotaste el \(F.dia(s[0].fecha)). Comprar no lo baja: la plata pasa a ser producto.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}

/// cuánta plata va a haber en la cuenta, con los cobros y pagos que tienen fecha
struct CajaProyectada: View {
    @Environment(Store.self) var store
    @State private var vender = false
    @State private var dias = 15.0
    struct Mov: Identifiable { var dia: Int; var bs: Double; var que: String; let id = UUID() }
    static func movimientos(_ s: Store) -> (con: [Mov], sinFecha: Double) {
        guard let p = s.privado else { return ([], s.ventas.reduce(0) { $0 + $1.falta }) }
        var l: [Mov] = [], sin = 0.0
        for v in s.ventas where v.falta > 0 || v.estado == "reservada" {
            let m = v.estado == "reservada" ? v.total - (v.comision_bs ?? 0) : v.falta, f = p.acuerdo(v.id)?["vence"] ?? ""
            if f.isEmpty { sin += m } else { l.append(Mov(dia: max(G.dias(G.hoy, f), 0), bs: m, que: "cobro \(G.corto(v.producto))")) }
        }
        // lo que no se descuenta de la cuenta (courier, compras) ya está en el costo del pedido: no se resta otra vez
        for x in p.pendientes where x["cuenta"] == "sí" {
            let m = Accion.num(x["monto_bs"] ?? "") ?? 0, f = x["vence"] ?? ""
            l.append(Mov(dia: f.isEmpty ? 0 : max(G.dias(G.hoy, f), 0), bs: -m, que: "\(x["concepto"] ?? "pago")"))
        }
        return (l, sin)
    }
    static func saldo(_ cuenta: Double, _ l: [Mov], _ dia: Int) -> Double { cuenta + l.filter { $0.dia <= dia }.reduce(0) { $0 + $1.bs } }

    var body: some View {
        if let c = store.datos?.capital, let cuenta = c.cuenta {
            let (con, sin) = Self.movimientos(store)
            let piso = (c.proyeccion ?? []).reduce(0) { $0 + $1.peor * $1.unidades - $1.courier_est }
            let l = con + (vender && piso > 0 ? [Mov(dia: Int(dias), bs: piso, que: "vender lo que queda")] : [])
            let s = (0...30).map { (d: $0, bs: Self.saldo(cuenta, l, $0)) }
            Tarjeta(titulo: "La caja que viene", icono: "calendar.badge.clock") {
                HStack { cifra(Tapa.bs(cuenta), "hoy"); ForEach([7, 15, 30], id: \.self) { n in cifra(Tapa.bs(Self.saldo(cuenta, l, n)), "en \(n) días", Self.saldo(cuenta, l, n) < 0 ? Tema.rojo : Tema.texto) } }
                Chart(s, id: \.d) { x in
                    AreaMark(x: .value("día", x.d), y: .value("Bs", x.bs)).interpolationMethod(.stepEnd).foregroundStyle(Tema.bronce.opacity(0.15))
                    LineMark(x: .value("día", x.d), y: .value("Bs", x.bs)).interpolationMethod(.stepEnd).foregroundStyle(Tema.bronce)
                }
                .ejePlata()
                .chartXAxis { AxisMarks(values: [0, 7, 15, 30]) { v in AxisGridLine(); AxisValueLabel { if let n = v.as(Int.self) { Text(n == 0 ? "hoy" : "\(n) d") } } } }
                .tocable(numeros: s.map { Double($0.d) }) { n in Lectura(Int(n) == 0 ? "Hoy" : F.dia(G.sumar(G.hoy, Int(n))), [("en la cuenta", Tapa.bs(Self.saldo(cuenta, l, Int(n))), Tema.bronce)] + l.filter { $0.dia == Int(n) }.map { ($0.que, Tapa.signo($0.bs), $0.bs >= 0 ? Tema.verde : Tema.rojo) }) }
                .frame(height: 150)
                if piso > 0 {
                    Toggle("Contar la venta de lo que queda, a tu piso (\(Tapa.bs(piso)))", isOn: $vender.animation()).font(.subheadline).tint(Tema.bronce).objetivo("caja-switch", valor: "\(vender)")
                    if vender { HStack { Text("en \(Int(dias)) días").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris); Slider(value: $dias, in: 1...30, step: 1).tint(Tema.bronce) } }
                }
                if con.isEmpty { Text("Todavía no hay cobros ni pagos con fecha: la línea se mueve cuando los anotes.").font(.caption).foregroundStyle(Tema.gris) }
                if sin > 0 { Label("Te deben \(Tapa.bs(sin)) sin fecha: no está contado.", systemImage: "questionmark.circle").font(.caption).foregroundStyle(Tema.ambar) }
                if !store.privadoListo { Label("Sin el espacio privado no se cuentan los pagos pendientes ni las fechas de cobro.", systemImage: "lock").font(.caption).foregroundStyle(Tema.ambar) }
            }
        }
    }
}

struct PlataParada: View {
    @Environment(Store.self) var store
    var body: some View {
        let us = store.unidades.filter { $0.estado != .vendida && $0.costo != nil }.sorted { G.dias($0.pedido.fecha_compra, G.hoy) > G.dias($1.pedido.fecha_compra, G.hoy) }
        if !us.isEmpty {
            let tope = Double(us.map { G.dias($0.pedido.fecha_compra, G.hoy) }.max() ?? 1)
            Tarjeta(titulo: "Plata parada", icono: "hourglass") {
                HStack { cifra(Tapa.bs(us.reduce(0) { $0 + ($1.costo ?? 0) }), "sin vender"); cifra("\(Int(us.reduce(0.0) { $0 + Double(G.dias($1.pedido.fecha_compra, G.hoy)) } / Double(us.count))) días", "en promedio") }
                ForEach(us) { u in
                    let n = Double(G.dias(u.pedido.fecha_compra, G.hoy))
                    NavigationLink { UnidadFicha(codigo: u.codigo) } label: {
                        BarraFila(nombre: "\(u.codigo) · \(G.corto(u.producto))", partes: [(n, n >= 45 ? Tema.rojo : n >= 30 ? Tema.ambar : Tema.bronce, "\(Int(n)) días")], tope: tope, nota: Tapa.bs(u.costo))
                    }.buttonStyle(.plain)
                }
                Text("Días desde que la compraste. Ámbar desde 30, rojo desde 45.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}

struct GananciaPor: View {
    @Environment(Store.self) var store
    @State private var por = "producto"
    var body: some View {
        let vs = store.ventas.compactMap { v in store.gananciaDe(v).map { (v, $0) } }
        if !vs.isEmpty {
            let g = Dictionary(grouping: vs) { x -> String in por == "producto" ? x.0.producto : por == "canal" ? x.0.canal.prefix(1).uppercased() + x.0.canal.dropFirst() : (x.0.ciudad ?? "").ifVacio("Sin anotar") }
            let filas = g.map { k, l in (k, l.reduce(0) { $0 + $1.1 }, l.reduce(0) { $0 + Int($1.0.cantidad) }) }.sorted { $0.1 > $1.1 }
            let tope = filas.map { abs($0.1) }.max() ?? 1, n = filas.reduce(0) { $0 + $1.2 }
            Tarjeta(titulo: "De dónde sale la ganancia", icono: "chart.bar.xaxis") {
                Picker("", selection: $por) { Text("Producto").tag("producto"); Text("Canal").tag("canal"); Text("Ciudad").tag("ciudad") }.pickerStyle(.segmented)
                ForEach(filas, id: \.0) { f in
                    BarraFila(nombre: por == "producto" ? G.corto(f.0) : f.0, partes: [(f.1, f.1 >= 0 ? Tema.verde : Tema.rojo, Tapa.bs(f.1))], tope: tope, nota: "\(f.2) u. · \(Tapa.bs(f.1 / Double(max(f.2, 1)))) c/u")
                }
                if n < 20 { PocosDatos(texto: "Pocos datos: \(n) de 20 unidades vendidas. Por ahora dice qué pasó, no qué canal es mejor.") }
            }
        }
    }
}

// ---------- Cuadre de caja ----------
struct CuadreForm: View {
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var real = ""
    @State private var nota = ""
    @State private var gasto = false
    var body: some View {
        let c = store.datos?.capital, dice = c?.cuenta ?? 0, hay = Accion.num(real), dif = hay.map { $0 - dice }
        Form {
            Section {
                LabeledContent("La app dice", value: F.bs(dice))
                LabeledContent("En la cuenta hay (Bs)") { TextField("0", text: $real).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            } footer: { Text("Mira el saldo de tu banco y escríbelo tal cual.") }
            if let dif {
                Section {
                    if abs(dif) < 1 { Label("Cuadra.", systemImage: "checkmark.circle.fill").foregroundStyle(Tema.verde) }
                    else {
                        Label(dif < 0 ? "Faltan \(F.bs(-dif))" : "Sobran \(F.bs(dif))", systemImage: "exclamationmark.triangle").font(.headline).foregroundStyle(Tema.ambar)
                        ForEach(pistas(dif), id: \.self) { Text("• \($0)").font(.footnote).foregroundStyle(Tema.gris) }
                        if dif < 0 { Button("Anotar el gasto que faltaba") { gasto = true } }
                        TextField("¿Qué pasó? (opcional)", text: $nota)
                    }
                } footer: { if abs(dif) >= 1 { Text("Primero busca qué falta anotar. Si corriges el saldo, la diferencia queda escrita en la nota. Esa nota es pública: sin nombres.") } }
                Section {
                    Button(abs(dif) < 1 ? "Guardar que cuadró" : "Corregir el saldo a \(F.bs(hay))") {
                        guard let c, let hay else { return }
                        let n = abs(dif) < 1 ? "Cuadre: bien" : "Cuadre: \(dif < 0 ? "faltaban" : "sobraban") Bs \(Accion.n(abs(dif).rounded()))\(nota.isEmpty ? "" : ". \(nota)")"
                        if store.guardar("cuadre de caja", .capital(tipo: "saldo_cuenta", monto: hay, nota: n, costo: c.invertido_acumulado, cobrado: c.cobrado_acumulado)) { cerrar() }
                    }.disabled(!store.cola.isEmpty)
                }
            }
            let h = (c?.movimientos ?? []).filter { $0.tipo == "saldo_cuenta" }.reversed()
            if !h.isEmpty { Section("Saldos anotados") { ForEach(Array(h.prefix(8)), id: \.self) { m in HStack { VStack(alignment: .leading) { Text(F.dia(m.fecha)).font(.subheadline); Text(m.nota).font(.caption).foregroundStyle(Tema.gris) }; Spacer(); Text(F.bs(m.bs)).monospacedDigit() } } } }
        }
        .navigationTitle("Cuadrar la caja").navigationBarTitleDisplayMode(.inline).toolbar { BotonCerrar() }
        .sheet(isPresented: $gasto) { NavigationStack { PagoForm() }.environment(store).tint(Tema.bronce) }
    }
    func pistas(_ dif: Double) -> [String] {
        var l: [String] = []
        let deben = store.ventas.filter { $0.falta > 0 }
        if dif > 0 {
            if let v = deben.first(where: { abs($0.falta - dif) < 1 }) { l.append("Coincide con lo que te deben por \(G.corto(v.producto)): ¿ya te pagaron?") }
            l.append("Una venta o un cobro sin anotar."); l.append("Plata tuya que pusiste y no anotaste.")
        } else {
            if let v = store.ventas.first(where: { ($0.comision_bs ?? 0) == 0 && $0.estado == "vendida" && abs(dif + 50) < 1 }) { l.append("Son Bs 50, justo una comisión. ¿Faltó en la venta de \(G.corto(v.producto))?") }
            l.append("Un gasto sin anotar: transporte, publicidad, el plan de Claude."); l.append("Plata que sacaste para ti."); l.append("Una venta anotada como cobrada que todavía te deben.")
        }
        return l
    }
}

// ---------- Cierre del mes ----------
struct CierreMes: View {
    @Environment(Store.self) var store
    @State private var elegido = false
    @State private var mes = String(G.hoy.prefix(7))
    var body: some View {
        let c = CuentaMes(store, mes), compras = (store.datos?.compras ?? []).filter { $0.fecha.hasPrefix(mes) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Mes", selection: $mes) { ForEach(store.mesesConDatos, id: \.self) { Text(G.mes($0)).tag($0) } }.pickerStyle(.menu).tint(Tema.bronce)
                Tarjeta(titulo: "Resultado de \(G.mes(mes))", icono: "doc.text") {
                    Text(F.bs(c.limpia)).font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(c.limpia >= 0 ? Tema.verde : Tema.rojo)
                    Text("ganancia limpia").font(.caption).foregroundStyle(Tema.gris)
                    Divider().overlay(Tema.linea)
                    fila("Vendiste (\(c.unidades) u.)", F.bs(c.vendido)); fila("Ganancia de las ventas", F.bs(c.ganancia)); fila("Comisiones (ya restadas)", F.bs(c.comisiones)); fila("Gastos", c.gastos > 0 ? "−\(F.bs(c.gastos))" : F.bs(0))
                    fila("Compraste", F.bs(compras.reduce(0) { $0 + $1.invertido }))
                    if let m = store.meta { fila("Meta", "\(F.bs(m)) · \(F.pct(c.limpia / m * 100))") }
                }
                if c.sinCosto > 0 { PocosDatos(texto: "\(c.sinCosto) ventas no tienen el costo del pedido: su ganancia no está contada.") }
                if mes == String(G.hoy.prefix(7)) { Text("El mes sigue abierto: estos números cambian con cada venta.").font(.caption).foregroundStyle(Tema.gris) }
                if !c.ventas.isEmpty { Tarjeta(titulo: "Ventas del mes", icono: "banknote") { ForEach(c.ventas.reversed()) { v in NavigationLink { VentaDetalle(ref: v.id) } label: { FilaVenta(v: v, ganancia: store.gananciaDe(v)) }.buttonStyle(.plain) } } }
                ShareLink(item: texto(c, compras.reduce(0) { $0 + $1.invertido })) { Label("Compartir el resumen", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.bronce)
            }.padding(16)
        }
        // recién empezado el mes, lo que se quiere ver es el que acaba de cerrar
        .onAppear { if !elegido { elegido = true; let l = store.mesesConDatos; if c.ventas.isEmpty, l.count > 1 { mes = l[1] } } }
        .background(Tema.fondo).navigationTitle("Cierre del mes").navigationBarTitleDisplayMode(.inline)
    }
    func fila(_ a: String, _ b: String) -> some View { HStack { Text(a).foregroundStyle(Tema.gris); Spacer(); Text(b).monospacedDigit() }.font(.subheadline) }
    func texto(_ c: CuentaMes, _ compras: Double) -> String { "Cargo Brothers · \(G.mes(mes))\nVendido: \(F.bs(c.vendido)) (\(c.unidades) unidades)\nGanancia de las ventas: \(F.bs(c.ganancia))\nGastos: \(F.bs(c.gastos))\nGanancia limpia: \(F.bs(c.limpia))\nComprado: \(F.bs(compras))" }
}

// =====================================================================
// Ventas
// =====================================================================
/// compra → viaje → en venta → vendido, una fila por compra
struct Recorrido: View {
    var d: Datos
    var body: some View {
        let cs = d.compras.sorted { $0.fecha > $1.fecha }
        let tope = Double(cs.map(\.dias).max() ?? 1)
        if !cs.isEmpty {
            Tarjeta(titulo: "El recorrido de cada compra", icono: "point.topleft.down.to.point.bottomright.curvepath") {
                ForEach(cs) { c in
                    let fin = c.todoVendido ? (c.ultimaVenta ?? G.hoy) : G.hoy
                    let viaje = max(G.dias(c.fecha, min(c.llegada ?? fin, fin)), 0), venta = c.llegada.map { max(G.dias($0, fin), 0) } ?? 0
                    NavigationLink { CompraDetalle(c: c) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text("\(c.unidades) × \(G.corto(c.producto))").font(.subheadline.weight(.semibold)); Spacer(); Text(c.estado).font(.caption).foregroundStyle(c.color) }
                            GeometryReader { g in
                                let w = g.size.width / CGFloat(max(tope, 1))
                                HStack(spacing: 2) {
                                    RoundedRectangle(cornerRadius: 3).fill(Tema.ambar).frame(width: max(CGFloat(viaje) * w - 2, viaje > 0 ? 3 : 0))
                                    RoundedRectangle(cornerRadius: 3).fill(c.todoVendido ? Tema.verde : Tema.bronce).frame(width: max(CGFloat(venta) * w - 2, venta > 0 ? 3 : 0))
                                }
                            }.frame(height: 12)
                            Text("\(F.dia(c.fecha)) · " + (c.llegada == nil ? "viajando hace \(viaje) días" : viaje == 0 ? "compra local" : "viajó \(viaje) días") + (c.llegada == nil ? "" : c.todoVendido ? " · vendido en \(venta) días" : " · \(venta) días en venta") + (c.nVendidas > 0 && !c.todoVendido ? " · \(c.nVendidas) de \(c.unidades) vendidas" : ""))
                                .font(.caption).foregroundStyle(Tema.gris).multilineTextAlignment(.leading)
                        }.padding(.vertical, 3).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Leyenda(items: [("viaje", Tema.ambar), ("en venta", Tema.bronce), ("vendido", Tema.verde)])
            }
        }
    }
}

struct EstimadoReal: View {
    var d: Datos
    var body: some View {
        let filas = d.compras.compactMap { c -> (Lote, Double?, Double, Int)? in
            guard let g = c.ganancia, c.nVendidas > 0 else { return nil }
            let e = d.estadisticas?.estimado.first { x in c.pedidos.contains { $0.id == x.pedido } }
            let costo = c.invertido / Double(max(c.unidades, 1))
            return (c, e?.venta.map { $0 - costo }, g / Double(c.nVendidas), e?.precios ?? 0)
        }
        if !filas.isEmpty {
            let tope = filas.flatMap { [abs($0.1 ?? 0), abs($0.2)] }.max() ?? 1
            Tarjeta(titulo: "Lo que esperabas y lo que ganaste", icono: "arrow.left.and.right") {
                ForEach(filas, id: \.0.id) { c, e, r, n in
                    BarraFila(nombre: G.corto(c.producto), partes: (e.map { [(valor: $0, color: Tema.gris.opacity(0.6), texto: Tapa.bs($0))] } ?? []) + [(valor: r, color: r >= 0 ? Tema.verde : Tema.rojo, texto: Tapa.bs(r))], tope: tope, nota: e == nil ? "sin precios de acá al comprar" : "\(n) precios al comprar")
                }
                Leyenda(items: [("esperada por unidad", Tema.gris.opacity(0.6)), ("real por unidad", Tema.verde)])
                Text("Esperada: 5 % menos que la mediana de Cochabamba de los 30 días antes de comprar, menos lo que costó.").font(.caption).foregroundStyle(Tema.gris)
                if filas.count < 5 { PocosDatos(texto: "Pocos datos: \(filas.count) compras con ventas. Con 5 o más se ve si solemos calcular de más.") }
            }
        }
    }
}

// =====================================================================
// Anuncios
// =====================================================================
struct DeClicsAVenta: View {
    var d: Datos
    var l: [Anuncio]
    var body: some View {
        let ps = Array(Set(l.map(\.producto))).sorted()
        if !ps.isEmpty {
            Tarjeta(titulo: "De clics a venta", icono: "line.3.horizontal.decrease") {
                ForEach(ps, id: \.self) { p in
                    let a = l.filter { $0.producto == p }, c = a.reduce(0) { $0 + $1.clics }, m = a.compactMap(\.mensajesVistos).reduce(0, +), falta = a.contains { $0.mensajesVistos == nil }
                    let v = d.cuantas(p, "vendida"), tope = Double(max(c, 1))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(G.corto(p)).font(.subheadline.weight(.semibold))
                        paso("Clics", Double(c), tope, Tema.bronce, "")
                        paso("Chats", Double(m), tope, Tema.verde, notaChats(a, c, m, falta))
                        paso("Vendidas", Double(v), tope, Tema.texto, v > 0 && !d.ventasDe(p).contains { $0.canal.localizedCaseInsensitiveContains("market") } ? "por otro canal" : "")
                    }.padding(.vertical, 4)
                }
            }
        }
    }
    func notaChats(_ a: [Anuncio], _ c: Int, _ m: Int, _ falta: Bool) -> String {
        if falta { return "sin anotar" }
        if let h = a.compactMap(\.mensajesHasta).first { return "hasta el \(F.dia(h))" }
        return c > 0 ? "\(F.pct(Double(m) / Double(c) * 100)) de los clics" : ""
    }
    func paso(_ t: String, _ v: Double, _ tope: Double, _ c: Color, _ x: String) -> some View {
        HStack(spacing: 8) {
            Text(t).font(.caption).foregroundStyle(Tema.gris).frame(width: 58, alignment: .leading)
            GeometryReader { g in RoundedRectangle(cornerRadius: 4).fill(c).frame(width: v == 0 ? 0 : max(4, g.size.width * CGFloat(v / tope))) }.frame(height: 14)
            Text("\(Int(v))").font(.caption.weight(.semibold).monospacedDigit()).frame(width: 36, alignment: .trailing)
            Text(x).font(.caption2).foregroundStyle(Tema.gris).frame(width: 92, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

// =====================================================================
// Mercado
// =====================================================================
struct GraficosMercado: View {
    var d: Datos
    @State private var producto = ""
    var body: some View {
        let ps = (d.vigilar ?? []).map(\.producto).filter { (d.historial?[$0]?.filter { $0.nuevo != nil }.count ?? 0) > 1 }.sorted()
        Group {
            if !ps.isEmpty {
                HStack { Text("Producto").foregroundStyle(Tema.gris); Spacer(); Picker("Producto", selection: $producto) { ForEach(ps, id: \.self) { Text($0).tag($0) } }.tint(Tema.bronce) }.font(.subheadline)
                CostoContraLocal(d: d, producto: producto)
                SiSubeElDolar(d: d, producto: producto).id(producto)
            }
            MapaDemanda(d: d)
            CaidasPrecio(d: d)
        }.onAppear { if producto.isEmpty { producto = d.productos.first { $0.condicion == "nuevo" && ps.contains($0.producto) }?.producto ?? ps.first ?? "" } }
    }
}

struct CostoContraLocal: View {
    var d: Datos; var producto: String
    struct P: Identifiable { var f: Date; var costo: Double?; var local: Double?; var visto: String; var id: Date { f } }
    static func puntos(_ d: Datos, _ producto: String) -> [P] {
        guard let k = d.constantes, let v = d.vigilar?.first(where: { $0.producto == producto }) else { return [] }
        let tcs = Dictionary(d.dolar.serie.map { ($0.fecha, $0.valor ?? 0) }, uniquingKeysWith: { $1 })
        var local: Double?, visto = ""
        return (d.historial?[producto] ?? []).compactMap { h in
            guard let f = G.d(h.fecha) else { return nil }
            if let x = [h.mkt, h.tienda].compactMap({ $0 }).min() { local = x; visto = h.fecha }
            let tc = tcs[h.fecha].flatMap { $0 > 0 ? $0 : nil } ?? d.dolar.usado ?? 12
            return P(f: f, costo: h.nuevo.map { Calculo.hacer(usd: $0, envio: 0, peso: v.peso_g, cant: 2, tc: tc, mediana: nil, k: k).costoBs }, local: local, visto: visto)
        }
    }
    var body: some View {
        let s = Self.puntos(d, producto)
        Tarjeta(titulo: "Traerlo contra el precio de acá", icono: "arrow.up.arrow.down") {
            if let u = s.last(where: { $0.costo != nil && $0.local != nil }), let c = u.costo, let l = u.local {
                HStack { cifra(Tapa.bs(c), "puesto acá", Tema.bronce); cifra(Tapa.bs(l), "lo más barato acá", Tema.verde); cifra(Tapa.signo(l - c), "diferencia", l >= c ? Tema.verde : Tema.rojo) }
            }
            if s.filter({ $0.costo != nil }).count > 1 {
                Chart(s) { x in
                    if let c = x.costo { LineMark(x: .value("día", x.f), y: .value("Bs", c), series: .value("s", "costo")).foregroundStyle(Tema.bronce).lineStyle(.init(lineWidth: 2.5)) }
                    if let l = x.local { LineMark(x: .value("día", x.f), y: .value("Bs", l), series: .value("s", "local")).interpolationMethod(.stepEnd).foregroundStyle(Tema.verde) }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .ejePlata()
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { if let f = v.as(Date.self) { Text(F.dia(G.s(f))) } } } }
                .tocable(fechas: s.map(\.f)) { f in s.first { $0.f == f }.map { Lectura(F.dia(G.s(f)), [("puesto acá", Tapa.bs($0.costo), Tema.bronce), ("lo más barato acá", $0.local == nil ? "—" : Tapa.bs($0.local), Tema.verde), ("visto el", F.dia($0.visto), Tema.gris)]) } }
                .frame(height: 200)
                Leyenda(items: [("traerlo (2 unidades, courier y dólar de ese día)", Tema.bronce), ("acá", Tema.verde)])
            } else { Text("Faltan días con precio para este producto.").font(.subheadline).foregroundStyle(Tema.gris) }
        }
    }
}

struct SiSubeElDolar: View {
    var d: Datos; var producto: String
    @State private var tc = 0.0
    var body: some View {
        if let k = d.constantes, let v = d.vigilar?.first(where: { $0.producto == producto }), let hoy = d.dolar.usado, let usd = d.historial?[producto]?.last(where: { $0.nuevo != nil })?.nuevo {
            let usar = tc > 0 ? tc : hoy, c = Calculo.hacer(usd: usd, envio: 0, peso: v.peso_g, cant: 2, tc: usar, mediana: v.mediana_bs, real: v.venta_real_bs, k: k)
            let porBs = c.costoBs / usar
            Tarjeta(titulo: "Si se mueve el dólar", icono: "dollarsign.arrow.trianglehead.counterclockwise.rotate.90") {
                HStack { cifra(F.num(usar), "dólar USDT"); cifra(F.bs(c.costoBs), "te cuesta", Tema.bronce); cifra(c.gananciaUnidad.map { Tapa.signo($0) } ?? "—", "ganarías", (c.gananciaUnidad ?? 0) >= 0 ? Tema.verde : Tema.rojo) }
                Slider(value: Binding(get: { usar }, set: { tc = $0 }), in: (hoy * 0.85)...(hoy * 1.3), step: 0.05).tint(Tema.bronce)
                Text("Cada 10 centavos que sube el dólar, este producto cuesta \(F.bs(porBs * 0.1)) más." + (c.ventaBs.map { " Vendiéndolo a \(F.bs($0)), dejas de ganar si el dólar llega a \(F.num($0 / porBs))." } ?? " Falta el precio de acá para saber cuándo deja de convenir."))
                    .font(.caption).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true)
                Button("Volver al de hoy (\(F.num(hoy)))") { tc = 0 }.font(.caption.weight(.semibold)).disabled(tc == 0)
            }
        }
    }
}

struct MapaDemanda: View {
    var d: Datos
    @State private var sel: String?
    struct Linea: Identifiable { var p: String; var v: [Double?]; var total: Double; var id: String { p } }
    var semanas: [String] { let h = G.lunes(G.hoy); return (0..<8).map { G.sumar(h, -7 * (7 - $0)) } }
    func lineas(_ sems: [String]) -> [Linea] {
        let vig = Set((d.vigilar ?? []).map(\.producto) + d.comprados)
        var out: [Linea] = []
        for (p, l) in d.demanda_serie ?? [:] where vig.contains(p) {
            var g: [String: Double] = [:]
            for x in l { g[G.lunes(x.fecha), default: 0] += x.desaparecidos }
            let v: [Double?] = sems.map { g[$0] }
            let t: Double = v.reduce(0) { $0 + ($1 ?? 0) }
            if t > 0 { out.append(Linea(p: p, v: v, total: t)) }
        }
        return Array(out.sorted { $0.total == $1.total ? $0.p < $1.p : $0.total > $1.total }.prefix(12))
    }
    func cuadro(_ p: String, _ sem: String, _ v: Double?, _ tope: Double) -> some View {
        let color: Color = v.map { Tema.bronce.opacity(0.1 + 0.9 * ($0 / tope)) } ?? Tema.linea.opacity(0.35)
        return Button {
            let que = v.map { Int($0) == 1 ? "salió 1 anuncio" : "salieron \(Int($0)) anuncios" } ?? "sin revisar"
            sel = "\(G.corto(p)), semana del \(F.dia(sem)): \(que)"; UISelectionFeedbackGenerator().selectionChanged()
        } label: { RoundedRectangle(cornerRadius: 4).fill(color).frame(height: 24).frame(maxWidth: .infinity) }.buttonStyle(.plain)
    }
    var body: some View {
        let sems = semanas, filas = lineas(sems)
        let tope: Double = filas.flatMap { $0.v.compactMap { $0 } }.max() ?? 1
        if !filas.isEmpty {
            Tarjeta(titulo: "Qué se mueve cada semana", icono: "square.grid.3x3.fill") {
                Text(sel ?? "Toca un cuadro para ver el número").font(.caption.weight(.semibold)).foregroundStyle(sel == nil ? Tema.gris : Tema.texto)
                VStack(spacing: 3) {
                    ForEach(filas) { f in
                        HStack(spacing: 3) {
                            Text(G.corto(f.p)).font(.caption2).lineLimit(1).frame(width: 96, alignment: .leading)
                            ForEach(sems.indices, id: \.self) { i in cuadro(f.p, sems[i], f.v[i], tope) }
                        }
                    }
                    HStack(spacing: 3) {
                        Color.clear.frame(width: 96, height: 1)
                        ForEach(sems.indices, id: \.self) { i in Text(i % 2 == 0 ? F.dia(sems[i]) : "").font(.system(size: 9)).foregroundStyle(Tema.gris).fixedSize().frame(maxWidth: .infinity) }
                    }
                }
                Text("Más oscuro: más anuncios de Marketplace desaparecieron esa semana; lo más probable es que se vendieron. Gris: no se revisó.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}

struct CaidasPrecio: View {
    var d: Datos
    struct Cambio: Identifiable { var p: String; var antes: Double; var ahora: Double; var desde: String; var pct: Double { (ahora - antes) / antes * 100 }; var id: String { p } }
    static func cambios(_ d: Datos) -> [Cambio] {
        (d.historial ?? [:]).compactMap { p, l in
            let n = l.filter { $0.nuevo != nil && $0.fecha >= G.sumar(G.hoy, -35) }
            // medianas de varios días, no un solo día: un anuncio suelto muy barato no es una baja del mercado
            guard let u = n.last, G.dias(u.fecha, G.hoy) <= 5, let p0 = n.first, G.dias(p0.fecha, u.fecha) >= 14 else { return nil }
            let a = n.filter { G.dias(p0.fecha, $0.fecha) <= 6 }.compactMap(\.nuevo), b = n.filter { G.dias($0.fecha, u.fecha) <= 6 }.compactMap(\.nuevo)
            guard let x = G.mediana(a), let y = G.mediana(b), x > 0 else { return nil }
            return Cambio(p: p, antes: x, ahora: y, desde: p0.fecha)
        }.sorted { $0.pct < $1.pct }
    }
    var body: some View {
        let l = Self.cambios(d).filter { abs($0.pct) >= 2 }
        Tarjeta(titulo: "Quién bajó y quién subió en eBay", icono: "arrow.down.right") {
            if l.isEmpty { Text("Ningún precio se movió más de 2 % en el último mes.").font(.subheadline).foregroundStyle(Tema.gris) }
            let tope = l.map { abs($0.pct) }.max() ?? 1
            ForEach(l) { x in
                VStack(alignment: .leading, spacing: 3) {
                    HStack { Text(G.corto(x.p)).font(.subheadline.weight(.semibold)); Spacer(); Text("\(x.pct < 0 ? "↓" : "↑") \(F.pct(abs(x.pct)))").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(x.pct < 0 ? Tema.verde : Tema.rojo) }
                    GeometryReader { g in Capsule().fill((x.pct < 0 ? Tema.verde : Tema.rojo).opacity(0.7)).frame(width: max(4, g.size.width * CGFloat(abs(x.pct) / tope))) }.frame(height: 6)
                    Text("de \(F.usd(x.antes)) a \(F.usd(x.ahora))").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris)
                }.padding(.vertical, 2)
            }
            Text("La mediana de esta semana contra la de hace un mes, nuevo y con envío. Que baje es bueno para comprar.").font(.caption).foregroundStyle(Tema.gris)
        }
    }
}

// =====================================================================
// Equipo
// =====================================================================
struct RespuestaTiendas: View {
    var s: [SemanaResp]
    /// dos tramos de la misma barra: los que contestaron y los que no
    struct Tramo: Identifiable { var semana: String; var n: Int; var si: Bool; var id: String { semana + (si ? "s" : "n") } }
    var tramos: [Tramo] { s.flatMap { [Tramo(semana: F.dia($0.semana), n: $0.contestaron, si: true), Tramo(semana: F.dia($0.semana), n: $0.escritas - $0.contestaron, si: false)] } }
    var marcas: [String] { stride(from: 0, to: s.count, by: 3).map { F.dia(s[$0].semana) } }
    func lectura(_ k: String) -> Lectura? {
        guard let x = s.first(where: { F.dia($0.semana) == k }) else { return nil }
        let pct = Double(x.contestaron) / Double(max(x.escritas, 1)) * 100
        return Lectura("Semana del \(k)", [("les escribimos", "\(x.escritas)", Tema.bronce), ("contestaron", "\(x.contestaron)", Tema.verde), ("contestan", F.pct(pct), Tema.gris)])
    }
    var body: some View {
        if s.count > 1 {
            Tarjeta(titulo: "Cuántas tiendas contestan", icono: "message") {
                Chart(tramos) { x in
                    BarMark(x: .value("semana", x.semana), y: .value("tiendas", x.n)).foregroundStyle(x.si ? Tema.verde : Tema.bronce.opacity(0.3))
                }
                .chartXAxis { AxisMarks(values: marcas) { _ in AxisValueLabel() } }
                .tocable(categoria: lectura)
                .frame(height: 170)
                Leyenda(items: [("contestaron", Tema.verde), ("no contestaron", Tema.bronce.opacity(0.4))])
                Text("Tiendas distintas a las que escribimos cada semana.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}

/// qué pasó con lo que el equipo propuso y con las recomendaciones del plan de venta
struct QuePasoConLoPropuesto: View {
    @Environment(Store.self) var store
    var body: some View {
        if let d = store.datos {
            let l = (d.decididas ?? []).filter { $0.tipo != "necesidad" }
            let hechas = l.filter { $0.estado.hasPrefix("hech") }.count, ok = l.filter { $0.estado.hasPrefix("aprob") }.count, no = l.filter { $0.estado.hasPrefix("rechaz") }.count
            let recs = (d.plan_venta ?? []).flatMap(\.dias).compactMap(\.rec).filter { !$0.id.isEmpty }
            let tope = Double(max(hechas, ok, no, 1))
            Tarjeta(titulo: "Qué pasó con lo que aprobaste", icono: "checklist.checked") {
                BarraFila(nombre: "Hechas", partes: [(Double(hechas), Tema.verde, "\(hechas)")], tope: tope)
                BarraFila(nombre: "Aprobadas, sin terminar", partes: [(Double(ok), Tema.ambar, "\(ok)")], tope: tope)
                BarraFila(nombre: "Rechazadas", partes: [(Double(no), Tema.gris, "\(no)")], tope: tope)
                Text("Las últimas \(l.count) tareas e ideas decididas en 30 días, incluidas las de rutina.").font(.caption).foregroundStyle(Tema.gris)
                Divider().overlay(Tema.linea)
                if recs.isEmpty { PocosDatos(texto: "Plan de venta: empieza a contar con la primera recomendación que aceptes.") }
                else {
                    let si = recs.filter { ["aceptada", "hecha"].contains(store.estadoPlan($0)) }
                    Text("Plan de venta: aceptaste \(si.count) de \(recs.count); \(si.filter { !$0.resultado.isEmpty }.count) ya tienen resultado.").font(.subheadline)
                }
            }
        }
    }
}

// =====================================================================
// Garantías y reclamos
// =====================================================================
struct GarantiasLista: View {
    @Environment(Store.self) var store
    struct Reclamo: Identifiable { var producto: String; var hasta: String; var n: Int; var ps: [Pedido]; var id: String { producto + hasta } }
    var reclamos: [Reclamo] {
        let g = Dictionary(grouping: (store.datos?.reales ?? []).filter { !($0.reclamo_hasta ?? "").isEmpty }) { $0.producto + "|" + $0.reclamo_hasta! }
        return g.values.map { Reclamo(producto: $0[0].producto, hasta: $0[0].reclamo_hasta!, n: $0.reduce(0) { $0 + $1.cantidad }, ps: $0) }.sorted { $0.hasta > $1.hasta }
    }
    var body: some View {
        let fallas = store.unidades.filter { $0.estado == .fallada }, gs = (store.priv?.garantias ?? []).sorted { ($0["hasta"] ?? "") < ($1["hasta"] ?? "") }
        if !fallas.isEmpty { Tarjeta(titulo: "Con falla", icono: "exclamationmark.triangle") { ForEach(fallas) { u in NavigationLink { UnidadFicha(codigo: u.codigo) } label: { FilaUnidad(u: u) }.buttonStyle(.plain) } } }
        Tarjeta(titulo: "Reclamos a eBay", icono: "shield.lefthalf.filled") {
            if reclamos.isEmpty { Text("Ninguna compra tiene plazo de reclamo anotado.").font(.subheadline).foregroundStyle(Tema.gris) }
            ForEach(reclamos) { r in
                let q = G.dias(G.hoy, r.hasta)
                HStack {
                    VStack(alignment: .leading, spacing: 2) { Text("\(r.n) × \(G.corto(r.producto))").font(.subheadline.weight(.semibold)); Text("hasta el \(F.dia(r.hasta))").font(.caption).foregroundStyle(Tema.gris) }
                    Spacer(); Chip(texto: q < 0 ? "venció" : q == 0 ? "vence hoy" : "quedan \(q) días", color: q < 0 ? Tema.gris : q <= 10 ? Tema.rojo : Tema.verde)
                }
                if q >= 0 { BotonesProbado(ps: r.ps) }
            }
            Text("Antes de ese día hay que probar lo que llegó: después eBay no devuelve la plata.").font(.caption).foregroundStyle(Tema.gris)
        }.paseo("garantias")
        AvisoPrivado()
        if store.privadoListo {
            Tarjeta(titulo: "Garantías que diste", icono: "checkmark.shield") {
                if gs.isEmpty { Text("Ninguna todavía. Se ponen desde el detalle de una venta.").font(.subheadline).foregroundStyle(Tema.gris) }
                ForEach(gs, id: \.self) { g in
                    if let v = store.ventas.first(where: { $0.id == g["venta"] }) { NavigationLink { VentaDetalle(ref: v.id) } label: { FilaGarantia(g: g, nombre: G.corto(v.producto)) }.buttonStyle(.plain) }
                }
            }
        }
    }
}

struct FilaGarantia: View {
    var g: Fila; var nombre: String
    var body: some View {
        let h = g["hasta"] ?? "", e = g["estado"] ?? "", viva = h >= G.hoy
        HStack {
            VStack(alignment: .leading, spacing: 2) { Text(nombre).font(.subheadline.weight(.semibold)); Text("hasta el \(F.dia(h))\((g["nota"] ?? "").isEmpty ? "" : " · \(g["nota"]!)")").font(.caption).foregroundStyle(Tema.gris).multilineTextAlignment(.leading) }
            Spacer(); Chip(texto: e == "vigente" ? (viva ? "vigente" : "terminó") : e, color: e == "reclamo" ? Tema.rojo : e == "vigente" && viva ? Tema.verde : Tema.gris)
        }.contentShape(Rectangle())
    }
}

/// en el detalle de una venta
struct TarjetaGarantia: View {
    var v: VentaReg
    @Environment(Store.self) var store
    @State private var poner = false
    var body: some View {
        if v.estado == "vendida" {
            let g = store.priv?.garantias?.last { $0["venta"] == v.id }
            Tarjeta(titulo: "Garantía", icono: "checkmark.shield") {
                if !store.privadoListo { Text("Activa el espacio privado para anotar garantías.").font(.footnote).foregroundStyle(Tema.gris) }
                else if let g {
                    FilaGarantia(g: g, nombre: G.corto(v.producto))
                    if g["estado"] == "vigente" { Button("El cliente reclamó") { cambiar(g, "reclamo") }.font(.subheadline.weight(.semibold)) }
                    if g["estado"] == "reclamo" { Button("Ya se resolvió") { cambiar(g, "resuelta") }.font(.subheadline.weight(.semibold)) }
                    if g["estado"] == "resuelta" { Button("Volvió a reclamar") { cambiar(g, "reclamo") }.font(.subheadline.weight(.semibold)) }
                    Button("Quitar esta garantía", role: .destructive) { store.quitar("garantias.csv", g["id"] ?? "", "una garantía") }.font(.footnote)
                } else {
                    Text("Esta venta no tiene garantía anotada.").font(.subheadline).foregroundStyle(Tema.gris)
                    Button("Poner garantía") { poner = true }.font(.subheadline.weight(.semibold))
                }
            }
            .confirmationDialog("¿Cuánto tiempo, desde el \(F.dia(v.fecha))?", isPresented: $poner, titleVisibility: .visible) {
                ForEach([(7, "7 días"), (30, "1 mes"), (90, "3 meses"), (180, "6 meses"), (365, "1 año")], id: \.0) { n, t in
                    Button(t) { var g = Garantia(); g.venta = v.id; g.unidades = v.unidades ?? ""; g.hasta = G.sumar(v.fecha, n); _ = store.guardar("garantía de \(t) · \(G.corto(v.producto))", .garantia(g)) }
                }
                Button("Cancelar", role: .cancel) { }
            }
        }
    }
    func cambiar(_ g: Fila, _ e: String) { _ = store.guardar("garantía: \(e)", .garantiaEstado(id: g["id"] ?? "", estado: e, nota: "")) }
}
