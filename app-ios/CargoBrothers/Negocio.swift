import SwiftUI
import Charts

// Santi 14/12: más estadísticas y herramientas, todo tocable y con detalle.
// 1 · Plan de venta del día (por producto en stock)   2 · Caja y capital   3 · Ganancia real por pedido
// 4 · Precio contra interés de cada anuncio          5 · Aviso si la ronda no arranca (Avisador + Hoy)

// =====================================================================
// 1 · Plan de venta del día
// =====================================================================
extension PlanVenta {
    var paso: PasoVenta? { pasos.last { $0.dia <= dia } }
    var fueraDelPlan: Bool { dia > (pasos.map(\.dia).max() ?? 8) }
    var ganancia: Double? { precio.flatMap { p in costo.map { p - $0 } } }
    /// clave corta para encontrar tareas del producto ("RTX 4060", "7700X")
    var clave: String {
        let w = producto.split(separator: " ").map(String.init)
        if let x = w.first(where: { $0.rangeOfCharacter(from: .decimalDigits) != nil && $0.count >= 4 }) { return x }
        return w.prefix(2).joined(separator: " ")
    }
}

struct TarjetaPlanVenta: View {
    var p: PlanVenta
    var body: some View {
        Tarjeta(titulo: "Plan de venta · \(G.corto(p.producto))", icono: "flag.checkered") {
            HStack(alignment: .firstTextBaseline) {
                Text("Día \(p.dia)").font(.system(size: 30, weight: .semibold, design: .rounded))
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Tema.gris)
            }
            if p.fueraDelPlan { TiraDias(p: p) } else { PuntosPlan(dia: p.dia, total: p.pasos.count) }
            if p.fueraDelPlan, let r = p.vigente?.rec {
                Text(Tapa.t(r.texto)).font(.headline).foregroundStyle(Tema.bronce).multilineTextAlignment(.leading).lineLimit(3)
            } else if let x = p.paso {
                Text(p.fueraDelPlan ? "El Gerente deja la recomendación esta noche" : "Hoy toca: \(x.titulo.lowercased())")
                    .font(.headline).foregroundStyle(Tema.bronce)
            }
            EscaleraMini(p: p)
        }
    }
}

/// los 8 días del plan como puntos: hechos, hoy y lo que viene
struct PuntosPlan: View {
    var dia: Int; var total: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...max(total, 1), id: \.self) { i in
                let hecho = i < dia, hoy = i == min(dia, total)
                Capsule().fill(hoy ? Tema.bronce : hecho ? Tema.bronce.opacity(0.45) : Tema.linea)
                    .frame(height: hoy ? 9 : 7)
                    .overlay(Text("\(i)").font(.system(size: 7, weight: .bold)).foregroundStyle(hoy ? Tema.sobreAcento : .clear))
            }
        }
    }
}

/// arranque → precio de hoy → piso, en una barra
struct EscaleraMini: View {
    var p: PlanVenta
    var body: some View {
        if let a = p.arranque, let pi = p.piso, let x = p.precio, a > pi {
            VStack(alignment: .leading, spacing: 4) {
                GeometryReader { g in
                    let f = CGFloat((a - min(max(x, pi), a)) / (a - pi))
                    ZStack(alignment: .leading) {
                        Capsule().fill(LinearGradient(colors: [Tema.verde.opacity(0.5), Tema.ambar.opacity(0.5), Tema.rojo.opacity(0.5)], startPoint: .leading, endPoint: .trailing)).frame(height: 6)
                        Circle().fill(Tema.texto).frame(width: 14, height: 14).offset(x: max(0, f * g.size.width - 7))
                    }
                }.frame(height: 14)
                HStack {
                    Text("arranque \(Tapa.bs(a))"); Spacer(); Text("hoy \(Tapa.bs(x))").fontWeight(.semibold).foregroundStyle(Tema.texto); Spacer(); Text("piso \(Tapa.bs(pi))")
                }.font(.caption2.monospacedDigit()).foregroundStyle(Tema.gris)
            }
        }
    }
}

struct PlanVentaDetalle: View {
    var p: PlanVenta
    @Environment(Store.self) var store
    @State private var abierto: Int?
    @State private var nuevo: Double = 0
    @State private var sel: Date?
    @State private var confirmar = false
    @State private var enviado = false

    var body: some View {
        ScrollGuiado {
            VStack(alignment: .leading, spacing: 14) {
                Tarjeta(titulo: p.producto, icono: "flag.checkered") {
                    HStack { cifra("Día \(p.dia)", "del plan"); cifra(Tapa.bs(p.precio), "precio de hoy"); cifra("\(p.stock)", p.stock == 1 ? "unidad" : "unidades") }
                    HStack {
                        cifra(Tapa.bs(p.ganancia), "ganas si se vende hoy", (p.ganancia ?? 0) >= 0 ? Tema.verde : Tema.rojo)
                        cifra(Tapa.bs(p.costo), "te costó")
                        cifra(Tapa.bs(p.piso), "piso", Tema.rojo)
                    }
                    Text("Día 1 = \(F.dia(p.dia1)), cuando lo publicamos.").font(.caption).foregroundStyle(Tema.gris)
                }.objetivo("plan-detalle")
                if let v = p.vigente, let r = v.rec { Tarjeta { RecomendacionPlan(p: p, d: v, r: r) } }
                else { Tarjeta { Label("El Gerente deja la recomendación de cada día a las 20:00.", systemImage: "moon.stars").font(.subheadline).foregroundStyle(Tema.gris) } }
                if !p.fueraDelPlan { pasos }
                decisiones
                ComparaSalidas(p: p)
                DiarioPlan(p: p).objetivo("plan-diario")
                if p.conClics.count > 2 {
                    Tarjeta(titulo: "¿Bajar el precio trajo gente?", icono: "hand.tap") {
                        GraficoClics(dias: p.conClics)
                        Text("Clics nuevos entre una revisión y otra. Las líneas rojas son cambios de precio.").font(.caption).foregroundStyle(Tema.gris)
                    }
                }
                escalera
                probar
                if p.fueraDelPlan { pasos }
                if let d = store.datos, let a = anuncios(d).last(where: { $0.producto.hasPrefix(p.producto) || p.producto.hasPrefix($0.producto) }) {
                    NavigationLink { AnuncioDetalle(a: a) } label: {
                        Tarjeta {
                            HStack {
                                Label("Ver el anuncio: clics, mensajes y precio contra interés", systemImage: "megaphone").font(.subheadline.weight(.semibold))
                                Spacer(); Image(systemName: "chevron.right").foregroundStyle(Tema.gris)
                            }
                        }
                    }.buttonStyle(.plain)
                }
            }.padding(16)
        }
        .background(Tema.fondo).navigationTitle("Plan de venta").navigationBarTitleDisplayMode(.inline)
        .onAppear { if nuevo == 0 { nuevo = p.precio ?? p.piso ?? 0 } }
    }

    // los pasos del plan: toca uno para ver qué se hace
    var pasos: some View {
        Tarjeta(titulo: p.fueraDelPlan ? "Los primeros 8 días" : "Los pasos · toca uno", icono: "list.number") {
            ForEach(p.pasos, id: \.dia) { x in
                let hecho = x.dia < p.dia && !(x.dia == p.pasos.last?.dia && p.fueraDelPlan), hoy = x.dia == p.paso?.dia
                Button {
                    withAnimation(.snappy) { abierto = abierto == x.dia ? nil : x.dia }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            ZStack {
                                Circle().fill(hoy ? Tema.bronce : hecho ? Tema.bronce.opacity(0.25) : Tema.linea).frame(width: 26, height: 26)
                                if hecho && !hoy { Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Tema.bronce) }
                                else { Text("\(x.dia)").font(.caption.weight(.bold)).foregroundStyle(hoy ? Tema.sobreAcento : Tema.gris) }
                            }
                            Text(Tapa.t(x.titulo)).font(.subheadline.weight(hoy ? .bold : .regular)).foregroundStyle(hoy ? Tema.texto : hecho ? Tema.gris : Tema.texto)
                            if hoy { Chip(texto: p.fueraDelPlan ? "desde el día 8" : "hoy", color: Tema.bronce) }
                            Spacer()
                            Image(systemName: abierto == x.dia ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Tema.gris)
                        }
                        if abierto == x.dia {
                            Text(Tapa.t(x.texto)).font(.footnote).foregroundStyle(Tema.gris).padding(.leading, 36)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    // la escalera de precios: mueve el dedo para ver el precio de cada día
    var escalera: some View {
        let pts: [(Date, Double)] = p.precios.compactMap { x in G.d(x.fecha).map { ($0, x.precio) } } + (p.precio.flatMap { v in G.d(G.hoy).map { [($0, v)] } } ?? [])
        let ys = pts.map(\.1) + [p.piso, p.costo, p.arranque].compactMap { $0 }
        let lo = (ys.min() ?? 0) - 100, hi = (ys.max() ?? 1) + 100
        let elegido = sel.flatMap { s in pts.last(where: { $0.0 <= s }) }
        return Tarjeta(titulo: "Cómo fue bajando el precio", icono: "chart.line.downtrend.xyaxis") {
            if let e = elegido, let s = sel {
                Text("\(F.dia(G.s(s))): \(Tapa.bs(e.1))\(p.costo.map { " · ganancia \(Tapa.bs(e.1 - $0))" } ?? "")")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
            } else {
                Text("Mueve el dedo sobre el gráfico para ver cada día").font(.caption).foregroundStyle(Tema.gris)
            }
            Chart {
                ForEach(pts, id: \.0) { x in
                    LineMark(x: .value("día", x.0, unit: .day), y: .value("Bs", x.1)).interpolationMethod(.stepEnd).foregroundStyle(Tema.bronce)
                    PointMark(x: .value("día", x.0, unit: .day), y: .value("Bs", x.1)).foregroundStyle(Tema.bronce)
                }
                if let v = p.piso { RuleMark(y: .value("piso", v)).foregroundStyle(Tema.rojo).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .bottom, alignment: .leading) { Text("piso").font(.caption2).foregroundStyle(Tema.rojo) } }
                if let v = p.costo { RuleMark(y: .value("costo", v)).foregroundStyle(Tema.gris).lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .annotation(position: .bottom, alignment: .leading) { Text("te costó").font(.caption2).foregroundStyle(Tema.gris) } }
                if let s = sel { RuleMark(x: .value("sel", s, unit: .day)).foregroundStyle(Tema.gris.opacity(0.5)) }
            }
            .chartYScale(domain: lo...hi)
            .chartXSelection(value: $sel)
            .frame(height: 190)
        }
    }

    // probar un precio y pedirlo
    var probar: some View {
        let lo = min(p.piso ?? 0, p.costo ?? 0, p.precio ?? 0) - 200, hi = max(p.arranque ?? 0, p.precio ?? 0) + 100
        let g = p.costo.map { nuevo - $0 }
        let bajoPiso = p.piso.map { nuevo < $0 } ?? false
        return Tarjeta(titulo: "Probar otro precio", icono: "slider.horizontal.3") {
            HStack(alignment: .firstTextBaseline) {
                Text(Tapa.bs(nuevo)).font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                Spacer()
                if let g { Text("\(g >= 0 ? "ganas" : "pierdes") \(Tapa.bs(abs(g)))").font(.headline.monospacedDigit()).foregroundStyle(g >= 0 ? Tema.verde : Tema.rojo) }
            }
            if lo < hi {
                Slider(value: $nuevo, in: lo...hi, step: 10).tint(bajoPiso ? Tema.rojo : Tema.bronce)
                    .onChange(of: nuevo) { _, _ in UISelectionFeedbackGenerator().selectionChanged() }
            }
            if let c = p.costo, nuevo > 0 { Text("\(Tapa.pct((nuevo - c) / nuevo * 100)) sobre el precio de venta · en el grupo saldría \(Tapa.bs(max(nuevo - 50, p.piso ?? 0)))").font(.caption).foregroundStyle(Tema.gris) }
            if bajoPiso { Label("Está debajo del piso que fijaste (\(Tapa.bs(p.piso))).", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Tema.rojo) }
            if enviado {
                Label("Listo: Marketplace lo cambia en la próxima ronda y el Gerente está avisado.", systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(Tema.verde)
            } else if nuevo != (p.precio ?? 0) {
                Button { confirmar = true } label: { Text("Poner el anuncio a \(Tapa.bs(nuevo))").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(bajoPiso ? Tema.rojo : Tema.bronce).foregroundStyle(Tema.sobreAcento)
            }
        }
        .confirmationDialog("¿Cambiar el precio del \(p.producto) a \(Tapa.bs(nuevo))?", isPresented: $confirmar, titleVisibility: .visible) {
            Button("Sí, cambiarlo") { Task { enviado = await store.cambiarPrecio(producto: p.producto, precio: nuevo, piso: p.piso, antes: p.precio) } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text(bajoPiso ? "Queda debajo del piso: solo tú puedes decidirlo." : "Marketplace edita el anuncio y el grupo de WhatsApp en la próxima ronda.") }
    }

    // tareas del producto que esperan tu OK
    @ViewBuilder var decisiones: some View {
        if let d = store.datos {
            let l = d.decidir.filter { $0.titulo.localizedCaseInsensitiveContains(p.clave) }
            if !l.isEmpty {
                Tarjeta(titulo: "Esperan tu OK", icono: "checkmark.seal") {
                    ForEach(l) { x in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Tapa.t(x.titulo)).font(.subheadline)
                            if let e = store.enviadas[x.id] {
                                Label("Mandaste \"\(e)\"", systemImage: "paperplane").font(.footnote).foregroundStyle(Tema.verde)
                            } else {
                                HStack {
                                    Button { Task { await store.decidir(x, accion: "aprobar") } } label: { Text("Aprobar").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(Tema.verde)
                                    Button { Task { await store.decidir(x, accion: "rechazar") } } label: { Text("Rechazar").frame(maxWidth: .infinity) }.buttonStyle(.bordered).tint(Tema.rojo)
                                }
                            }
                        }
                        Divider().overlay(Tema.linea)
                    }
                }
            }
        }
    }
}

extension Store {
    /// Santi cambia el precio de un producto que ya está publicado (no es el precio de arranque)
    func cambiarPrecio(producto: String, precio: Double, piso: Double?, antes: Double?) async -> Bool {
        let p = Accion.n(precio)
        let grupo = Accion.n(max(precio - 50, piso ?? 0))
        let tarea = "Cambiar el anuncio de \(producto) en Marketplace\(antes.map { " de Bs \(Accion.n($0))" } ?? "") a Bs \(p) (lo decidió Santi desde la app\(piso.map { "; piso Bs \(Accion.n($0))" } ?? "")) y anotarlo en publicaciones.csv (editada). En la descripción, el precio de grupo Bs \(grupo); WhatsApp lo publica en el grupo citando la publicación anterior"
        let ok = await encargar(agente: "mkt", tarea: tarea, prioridad: "alta", para: Date(), obligatoria: true, motivo: "Santi cambió el precio desde la app (Plan de venta)")
        if ok { _ = await escribir(a: "gerente", "Cambié el precio del \(producto) a Bs \(p) (grupo Bs \(grupo)). Que Marketplace y André lo actualicen en la próxima ronda.") }
        return ok
    }
}

// =====================================================================
// 2 y 3 · La plata: dónde está, cómo creció y cuánto dejó cada pedido
// =====================================================================
struct Lote: Identifiable, Hashable {
    var producto: String; var fecha: String; var pedidos: [Pedido]; var ventas: [VentaReg]
    var id: String { producto + fecha }
    var unidades: Int { pedidos.reduce(0) { $0 + $1.cantidad } }
    var invertido: Double { pedidos.reduce(0.0) { $0 + ($1.costo_unit_bs ?? 0) * Double($1.cantidad) } }
    var vendidas: [VentaReg] { ventas.filter { $0.estado == "vendida" } }
    var nVendidas: Int { Int(vendidas.reduce(0) { $0 + $1.cantidad }) }
    func costoDe(_ v: VentaReg) -> Double { (pedidos.first { $0.id == v.pedido_id }?.costo_unit_bs ?? invertido / Double(max(unidades, 1))) * v.cantidad }
    var cobrado: Double { vendidas.reduce(0.0) { $0 + ($1.cobrado_bs ?? ($1.precio_bs ?? 0) * $1.cantidad) - ($1.comision_bs ?? 0) } }
    var costoVendido: Double { vendidas.reduce(0.0) { $0 + costoDe($1) } }
    var ganancia: Double? { nVendidas > 0 ? cobrado - costoVendido : nil }
    var pct: Double? { ganancia.flatMap { costoVendido > 0 ? $0 / costoVendido * 100 : nil } }
    var etapa: Int { pedidos.map(\.etapa).min() ?? 0 }
    var enCamino: Bool { etapa < 5 }
    var llegada: String? {
        guard !enCamino else { return nil }
        let ev = pedidos.flatMap(\.eventos).filter { $0.lugar.localizedCaseInsensitiveContains("Cochabamba") }.map(\.fecha)
        return ev.min() ?? pedidos.map { String($0.actualizado.prefix(10)) }.min()
    }
    var primeraVenta: String? { vendidas.map(\.fecha).min() }
    var ultimaVenta: String? { vendidas.map(\.fecha).max() }
    var todoVendido: Bool { nVendidas >= unidades }
    /// días con la plata puesta: de la compra a la última venta (o a hoy si queda stock)
    var dias: Int { max(G.dias(fecha, todoVendido ? (ultimaVenta ?? G.hoy) : G.hoy), 1) }
    var porDia: Double? { ganancia.map { $0 / Double(dias) } }
    var estado: String { todoVendido ? "vendido todo" : enCamino ? "en camino" : nVendidas > 0 ? "vendiendo" : "en stock" }
    var color: Color { todoVendido ? Tema.verde : enCamino ? Tema.ambar : Tema.bronce }
}

extension Datos {
    var compras: [Lote] {
        var g: [String: [Pedido]] = [:]
        for p in reales { g[p.producto + "|" + p.fecha_compra, default: []].append(p) }
        return g.values.map { l in
            let ids = Set(l.map(\.id))
            return Lote(producto: l[0].producto, fecha: l[0].fecha_compra, pedidos: l.sorted { $0.id < $1.id },
                          ventas: (ventas ?? []).filter { ids.contains($0.pedido_id) || ($0.pedido_id.isEmpty && $0.producto == l[0].producto) })
        }.sorted { $0.fecha < $1.fecha }
    }
}

/// una porción del capital: en camino, en stock o en la cuenta (a costo)
struct Porcion: Identifiable { var n: String; var bs: Double; var c: Color; var items: [CapitalItem]; var id: String { n } }

func porciones(_ d: Datos) -> [Porcion] {
    guard let c = d.capital else { return [] }
    func t(_ l: [CapitalItem]) -> Double { l.reduce(0) { $0 + $1.bs } }
    let cuenta = [CapitalItem(pedido: "", producto: "Plata disponible", unidades: 0, bs: max(c.cuenta ?? 0, 0))]
    return [Porcion(n: "En camino", bs: t(c.en_camino), c: Tema.ambar, items: c.en_camino),
            Porcion(n: "En stock", bs: t(c.en_stock), c: Tema.bronce, items: c.en_stock),
            Porcion(n: "En la cuenta", bs: t(cuenta), c: Tema.verde, items: cuenta)].filter { $0.bs > 0 }
}

struct NegocioView: View {
    @Environment(Store.self) var store
    @State private var porcion: String?
    @State private var anguloSel: Double?
    @State private var fechaSel: Date?
    @State private var barraSel: String?
    @State private var hoja: HojaCapital?
    @State private var cuadrar = false
    @State private var corregir = false

    /// dentro de la pestaña Negocio va sin su propio scroll
    var incrustada = false
    var body: some View {
        Group {
            if incrustada { contenido }
            else { ScrollView { contenido.padding(16) }.background(Tema.fondo).navigationTitle("La plata").navigationBarTitleDisplayMode(.inline) }
        }
    }

    @ViewBuilder var contenido: some View {
            if let d = store.datos {
                Sueltas(lado: .leading) {
                    resumen(d)
                    DondePlata().paseo("lugares")
                    TarjetaMeta().paseo("meta")
                    HStack(spacing: 10) {
                        Button { cuadrar = true } label: { Label("Cuadrar la caja", systemImage: "checkmark.rectangle.stack").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered).tint(Tema.bronce)
                        NavigationLink { CierreMes().pideOjo() } label: { Label("Cierre del mes", systemImage: "doc.text").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered).tint(Tema.bronce)
                    }.font(.subheadline)
                    .sheet(isPresented: $cuadrar) { NavigationStack { CuadreForm().pideOjo() }.environment(store).tint(Tema.bronce) }
                    CajaProyectada().paseo("caja")
                    CajaResponsables().paseo("manos")
                    if let c = d.capital, let p = c.proyeccion, !p.isEmpty { SiSeVendeTodo(c: c, items: p) }
                    dondeEsta(d)
                    if let c = d.capital, let s = d.estadisticas?.capital { CapitalEnElTiempo(s: s, base: c.base) }
                    GananciaAcumulada()
                    GananciaPor()
                    PlataParada()
                    enElTiempo(d)
                    porPedido(d)
                    NavigationLink { FinanzasView() } label: {
                        Tarjeta { HStack { Label("Ventas, stock y movimientos (Finanzas)", systemImage: "list.bullet.rectangle").font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").foregroundStyle(Tema.gris) } }
                    }.buttonStyle(.plain)
                    Text("El capital sale de capital.csv (lo que anotas acá); lo demás de pedidos.csv y ventas.csv: lo que registres en la app aparece apenas se sube. Los costos de un pedido en camino todavía no incluyen el courier si no está cargado.")
                        .font(.caption).foregroundStyle(Tema.gris)
                }
            }
    }

    // el capital de Santi (14/12): la base que puso, y dónde está hoy a costo (sin ganancias)
    @ViewBuilder func resumen(_ d: Datos) -> some View {
        if let c = d.capital {
            let dif = c.hoy - c.base
            Tarjeta(titulo: "Tu capital", icono: "building.columns") {
                HStack(alignment: .firstTextBaseline) {
                    Text(Tapa.bs(c.base)).font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                    Text("capital base").font(.caption).foregroundStyle(Tema.gris)
                }
                Text("Lo que pusiste en el negocio. Hoy, contando todo a lo que costó, tienes \(Tapa.bs(c.hoy))\(abs(dif) < 1 ? " (lo mismo)" : dif > 0 ? " (\(Tapa.bs(dif)) más: ganancia ya cobrada)" : " (\(Tapa.bs(-dif)) menos)").")
                    .font(.caption).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button { hoja = .saldo } label: { Label("Cuenta", systemImage: "creditcard").frame(maxWidth: .infinity) }.buttonStyle(.bordered).tint(Tema.bronce)
                    Menu {
                        Button { hoja = .aporte } label: { Label("Puse plata", systemImage: "plus.circle") }
                        Button { hoja = .retiro } label: { Label("Saqué plata", systemImage: "minus.circle") }
                    } label: { Label("Poner / sacar", systemImage: "arrow.left.arrow.right").frame(maxWidth: .infinity) }.buttonStyle(.bordered).tint(Tema.bronce)
                }
            }
            .sheet(item: $hoja) { h in AnotarCapital(tipo: h).pideOjo().presentationDetents([.medium]) }
            NavigationLink { InvertidoDetalle() } label: {
                Tarjeta {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Tapa.bs(c.invertido_acumulado)).font(.headline.monospacedDigit())
                            Text("invertido acumulado: todo lo que se compró, se va sumando").font(.caption).foregroundStyle(Tema.gris)
                        }
                        Spacer(); Image(systemName: "chevron.right").foregroundStyle(Tema.gris)
                    }
                }
            }.buttonStyle(.plain)
        }
    }

    // donut: toca una porción
    func dondeEsta(_ d: Datos) -> some View {
        let ps = porciones(d)
        let total = ps.reduce(0) { $0 + $1.bs }
        let elegida = ps.first { $0.n == porcion }
        return Tarjeta(titulo: "Dónde está tu capital · toca una porción", icono: "chart.pie") {
            Chart(ps) { x in
                SectorMark(angle: .value("Bs", x.bs), innerRadius: .ratio(0.62), angularInset: 2)
                    .cornerRadius(5).foregroundStyle(x.c).opacity(porcion == nil || porcion == x.n ? 1 : 0.3)
            }
            .chartAngleSelection(value: $anguloSel)
            .onChange(of: anguloSel) { _, v in
                guard let v else { return }
                var acc = 0.0
                for x in ps { acc += x.bs; if v <= acc { if porcion != x.n { withAnimation(.snappy) { porcion = x.n }; UISelectionFeedbackGenerator().selectionChanged() }; break } }
            }
            .chartBackground { _ in
                VStack(spacing: 0) {
                    Text(Tapa.bs(elegida?.bs ?? total)).font(.headline.monospacedDigit())
                    Text(elegida?.n.lowercased() ?? "tu capital hoy").font(.caption2).foregroundStyle(Tema.gris)
                }
            }
            .frame(height: 200)
            HStack(spacing: 8) {
                ForEach(ps) { x in
                    Button { withAnimation(.snappy) { porcion = porcion == x.n ? nil : x.n } } label: {
                        HStack(spacing: 5) { Circle().fill(x.c).frame(width: 8, height: 8); Text(Tapa.tapado ? x.n : "\(x.n) \(Int((x.bs / max(total, 1) * 100).rounded())) %").font(.caption).lineLimit(1).fixedSize() }
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background((porcion == x.n ? x.c.opacity(0.2) : Tema.linea), in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
            if elegida == nil { Text("Toca el círculo o un color para ver qué hay adentro. Todo a lo que costó, sin ganancias.").font(.caption).foregroundStyle(Tema.gris) }
            if let e = elegida {
                ForEach(e.items, id: \.self) { x in
                    if let l = d.compras.first(where: { $0.pedidos.contains { $0.id == x.pedido } }) {
                        NavigationLink { CompraDetalle(c: l) } label: { filaItem(x) }.buttonStyle(.plain)
                    } else { filaItem(x) }
                }
                if e.n == "En la cuenta", let c = d.capital {
                    Text("Último saldo que anotaste: \(F.dia(String(c.cuenta_desde.prefix(10)))) \(c.cuenta_desde.dropFirst(11)). Desde ahí suma sola lo que se cobra y resta lo que se compra (incluido el courier cuando se cargue).")
                        .font(.caption).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true)
                    Button { corregir = true } label: { Label("Corregir el saldo", systemImage: "pencil") }.font(.footnote)
                        .sheet(isPresented: $corregir) { AnotarCapital(tipo: .saldo).pideOjo().presentationDetents([.medium]) }
                }
            }
        }
    }

    func filaItem(_ x: CapitalItem) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(x.producto).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(x.pedido.isEmpty ? "en tus bancos y billeteras" : "\(Int(x.unidades)) \(x.unidades == 1 ? "unidad" : "unidades") · \(x.pedido)").font(.caption).foregroundStyle(Tema.gris)
            }
            Spacer()
            Text(Tapa.bs(x.bs)).font(.subheadline.monospacedDigit())
            if !x.pedido.isEmpty { Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris) }
        }.contentShape(Rectangle())
    }

    // capital en el tiempo: lo que salió y lo que volvió
    struct PuntoCaja: Identifiable { var fecha: Date; var salio: Double; var volvio: Double; var evento: String; var id: Date { fecha } }
    func serie(_ d: Datos) -> [PuntoCaja] {
        var ev: [String: (Double, Double, [String])] = [:]
        for c in d.compras { ev[c.fecha, default: (0, 0, [])].0 += c.invertido; ev[c.fecha]!.2.append("compra \(G.corto(c.producto))")
            for v in c.vendidas { let x = (v.cobrado_bs ?? (v.precio_bs ?? 0) * v.cantidad) - (v.comision_bs ?? 0); ev[v.fecha, default: (0, 0, [])].1 += x; ev[v.fecha]!.2.append("venta \(Int(v.cantidad)) \(G.corto(c.producto))") } }
        var s = 0.0, r = 0.0
        var out = ev.keys.sorted().compactMap { k -> PuntoCaja? in
            guard let f = G.d(k), let e = ev[k] else { return nil }
            s += e.0; r += e.1
            return PuntoCaja(fecha: f, salio: s, volvio: r, evento: e.2.joined(separator: " · "))
        }
        if let u = out.last, let h = G.d(G.hoy), u.fecha < h { out.append(PuntoCaja(fecha: h, salio: u.salio, volvio: u.volvio, evento: "hoy")) }
        return out
    }

    func enElTiempo(_ d: Datos) -> some View {
        let s = serie(d)
        let e = fechaSel.flatMap { f in s.last { $0.fecha <= f } }
        return Tarjeta(titulo: "Lo que salió y lo que volvió · mueve el dedo", icono: "chart.xyaxis.line") {
            if let e {
                VStack(alignment: .leading, spacing: 2) {
                    Text(F.dia(G.s(e.fecha))).font(.caption.weight(.semibold)).foregroundStyle(Tema.gris)
                    HStack { cifra(Tapa.bs(e.salio), "invertido hasta ahí", Tema.ambar); cifra(Tapa.bs(e.volvio), "cobrado hasta ahí", Tema.verde); cifra(Tapa.bs(e.salio - e.volvio), "puesto", Tema.texto) }
                    if e.evento != "hoy" { Text(e.evento).font(.caption).foregroundStyle(Tema.gris) }
                }
            } else {
                Text("Cada escalón es una compra (sale plata) o una venta (vuelve).").font(.caption).foregroundStyle(Tema.gris)
            }
            Chart {
                ForEach(s) { x in
                    LineMark(x: .value("día", x.fecha, unit: .day), y: .value("Bs", x.salio), series: .value("s", "invertido")).interpolationMethod(.stepEnd).foregroundStyle(Tema.ambar)
                    AreaMark(x: .value("día", x.fecha, unit: .day), y: .value("Bs", x.volvio), series: .value("s", "cobrado")).interpolationMethod(.stepEnd).foregroundStyle(Tema.verde.opacity(0.25))
                    LineMark(x: .value("día", x.fecha, unit: .day), y: .value("Bs", x.volvio), series: .value("s", "cobrado")).interpolationMethod(.stepEnd).foregroundStyle(Tema.verde)
                }
                if let f = fechaSel { RuleMark(x: .value("sel", f, unit: .day)).foregroundStyle(Tema.gris.opacity(0.5)) }
            }
            .chartXSelection(value: $fechaSel)
            .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let x = v.as(Double.self) { Text(Tapa.miles(x)) } } } }
            .frame(height: 200)
            Leyenda(items: [("invertido acumulado", Tema.ambar), ("cobrado acumulado", Tema.verde)])
        }
    }

    // ganancia por pedido: toca una barra o una fila
    func porPedido(_ d: Datos) -> some View {
        let cs = d.compras
        return Tarjeta(titulo: "Ganancia real por pedido · toca uno", icono: "chart.bar") {
            let conG = cs.filter { $0.ganancia != nil }
            if !conG.isEmpty {
                Chart(conG) { c in
                    BarMark(x: .value("pedido", G.corto(c.producto)), y: .value("%", c.pct ?? 0))
                        .foregroundStyle(c.color.opacity(barraSel == nil || barraSel == G.corto(c.producto) ? 1 : 0.35)).cornerRadius(5)
                        .annotation(position: .top) { Text(Tapa.pct(c.pct)).font(.caption2.monospacedDigit()) }
                }
                .tocable(categoria: { k in conG.first(where: { G.corto($0.producto) == k }).map { c in
                    Lectura("\(c.unidades) × \(c.producto)", [("ganancia", Tapa.bs(c.ganancia), Tema.verde), ("sobre lo invertido", Tapa.pct(c.pct), Tema.verde), ("invertido", Tapa.bs(c.invertido), Tema.gris), ("días", "\(c.dias)", Tema.gris)]) } })
                .frame(height: 150)
            }
            ForEach(cs) { c in
                NavigationLink { CompraDetalle(c: c) } label: {
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 3).fill(c.color).frame(width: 4, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(c.unidades) × \(c.producto)").font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text("\(F.dia(c.fecha)) · \(c.estado) · \(c.dias) días").font(.caption).foregroundStyle(Tema.gris)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(c.ganancia.map { Tapa.bs($0) } ?? Tapa.bs(c.invertido)).font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(c.ganancia == nil ? Tema.texto : (c.ganancia ?? 0) >= 0 ? Tema.verde : Tema.rojo)
                            Text(c.ganancia == nil ? "invertido" : "ganancia").font(.caption2).foregroundStyle(Tema.gris)
                        }
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
                    }
                    .padding(6)
                    .background(barraSel == G.corto(c.producto) ? Tema.bronce.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
}

/// el detalle de una compra: su línea de tiempo, la plata y cada venta
struct CompraDetalle: View {
    var c: Lote
    @Environment(Store.self) var store
    @State private var hito: String?

    struct Hito: Identifiable { var fecha: String; var titulo: String; var detalle: String; var icono: String; var color: Color; var id: String { fecha + titulo } }
    var hitos: [Hito] {
        var h = [Hito(fecha: c.fecha, titulo: "Compra", detalle: "\(c.unidades) unidades por \(Tapa.bs(c.invertido)) (\(Tapa.bs(c.invertido / Double(max(c.unidades, 1)))) c/u)", icono: "cart", color: Tema.ambar)]
        if let l = c.llegada { h.append(Hito(fecha: l, titulo: "Llegó a Cochabamba", detalle: "\(G.dias(c.fecha, l)) días después de la compra", icono: "shippingbox", color: Tema.bronce)) }
        for v in c.vendidas.sorted(by: { $0.fecha < $1.fecha }) {
            let g = (v.cobrado_bs ?? (v.precio_bs ?? 0) * v.cantidad) - (v.comision_bs ?? 0) - c.costoDe(v)
            h.append(Hito(fecha: v.fecha, titulo: "Venta de \(Int(v.cantidad))", detalle: "\(Int(v.cantidad)) × \(Tapa.bs(v.precio_bs)) por \(v.canal) · ganancia \(Tapa.bs(g))", icono: "banknote", color: Tema.verde))
        }
        if !c.todoVendido { h.append(Hito(fecha: G.hoy, titulo: "Hoy", detalle: "quedan \(c.unidades - c.nVendidas) por vender", icono: "clock", color: Tema.gris)) }
        return h
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Tarjeta(titulo: c.producto, icono: "cpu") {
                    HStack { cifra(Tapa.bs(c.invertido), "invertido"); cifra(Tapa.bs(c.cobrado), "cobrado", Tema.verde); cifra("\(c.nVendidas)/\(c.unidades)", "vendidas") }
                    HStack {
                        cifra(c.ganancia.map { Tapa.bs($0) } ?? "—", "ganancia", (c.ganancia ?? 0) >= 0 ? Tema.verde : Tema.rojo)
                        cifra(c.pct.map { Tapa.pct($0) } ?? "—", "sobre lo invertido")
                        cifra(c.porDia.map { Tapa.bs($0) } ?? "—", "por día puesto")
                    }
                    Chip(texto: c.estado, color: c.color)
                }
                Tarjeta(titulo: "Línea de tiempo · toca un punto", icono: "timeline.selection") {
                    linea
                    ForEach(hitos) { x in
                        Button { withAnimation(.snappy) { hito = hito == x.id ? nil : x.id } } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: x.icono).foregroundStyle(x.color).frame(width: 22)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack { Text(Tapa.t(x.titulo)).font(.subheadline.weight(.semibold)); Spacer(); Text(F.dia(x.fecha)).font(.caption).foregroundStyle(Tema.gris) }
                                    if hito == x.id || hito == nil { Text(Tapa.t(x.detalle)).font(.caption).foregroundStyle(Tema.gris) }
                                }
                            }
                            .padding(6).background(hito == x.id ? x.color.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                Tarjeta(titulo: "Los pedidos de esta compra", icono: "shippingbox") {
                    ForEach(c.pedidos) { p in
                        NavigationLink { PedidoDetalle(pedido: p) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(p.id) · \(p.cantidad) u").font(.subheadline.weight(.semibold))
                                    Text("\(p.estado) · \(Tapa.bs(p.costo_unit_bs)) c/u\(p.courier.map { $0.isEmpty ? "" : " · \($0)" } ?? "")").font(.caption).foregroundStyle(Tema.gris)
                                }
                                Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(16)
        }
        .background(Tema.fondo).navigationTitle("La compra").navigationBarTitleDisplayMode(.inline)
    }

    // la barra de días: compra → llegada → ventas
    var linea: some View {
        let total = max(G.dias(c.fecha, hitos.last?.fecha ?? G.hoy), 1)
        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Tema.linea).frame(height: 6)
                    if let l = c.llegada {
                        Capsule().fill(Tema.ambar.opacity(0.6)).frame(width: g.size.width * CGFloat(G.dias(c.fecha, l)) / CGFloat(total), height: 6)
                    }
                    ForEach(hitos) { x in
                        Circle().fill(x.color).frame(width: hito == x.id ? 16 : 11, height: hito == x.id ? 16 : 11)
                            .offset(x: g.size.width * CGFloat(G.dias(c.fecha, x.fecha)) / CGFloat(total) - (hito == x.id ? 8 : 5.5))
                            .onTapGesture { withAnimation(.snappy) { hito = hito == x.id ? nil : x.id } }
                    }
                }
            }.frame(height: 16)
            HStack { Text("día 0"); Spacer(); Text("día \(total)") }.font(.caption2).foregroundStyle(Tema.gris)
        }
    }
}

// =====================================================================
// 4 · Precio contra interés de un anuncio
// =====================================================================
struct DiaAnuncio: Identifiable { var fecha: Date; var precio: Double?; var clics: Double; var mensajes: Double; var id: Date { fecha } }
func diasAnuncio(_ a: Anuncio) -> [DiaAnuncio] {
    var porDia: [String: (Double, Double, Double?)] = [:]
    var precio: Double?
    for f in a.filas {
        if let p = G.n(f.precio_bs) { precio = p }
        let c = G.n(f.clics) ?? porDia[f.fecha]?.0 ?? 0, m = G.n(f.mensajes) ?? porDia[f.fecha]?.1 ?? 0
        porDia[f.fecha] = (max(porDia[f.fecha]?.0 ?? 0, c), max(porDia[f.fecha]?.1 ?? 0, m), precio)
    }
    var c0 = 0.0, m0 = 0.0, out: [DiaAnuncio] = []
    for k in porDia.keys.sorted() {
        guard let f = G.d(k), let v = porDia[k] else { continue }
        let c = max(v.0, c0), m = max(v.1, m0)
        out.append(DiaAnuncio(fecha: f, precio: v.2, clics: c - c0, mensajes: m - m0))
        c0 = c; m0 = m
    }
    return out
}

struct PrecioInteres: View {
    var a: Anuncio
    @State private var sel: Date?
    @State private var nivel: Double?
    var body: some View {
        let s = diasAnuncio(a)
        let niveles = Array(Set(s.compactMap(\.precio))).sorted(by: >)
        let elegido = sel.flatMap { x in s.min { abs($0.fecha.timeIntervalSince(x)) < abs($1.fecha.timeIntervalSince(x)) } }
        Tarjeta(titulo: "Precio contra interés · mueve el dedo", icono: "tag") {
            if let e = elegido {
                Text("\(F.dia(G.s(e.fecha))) · \(Tapa.bs(e.precio)) · \(Int(e.clics)) clics · \(Int(e.mensajes)) mensajes").font(.subheadline.weight(.semibold).monospacedDigit())
            } else {
                Text("Cada barra son los clics nuevos de un día; el color es el precio que tenía ese día.").font(.caption).foregroundStyle(Tema.gris)
            }
            Chart(s) { x in
                BarMark(x: .value("día", x.fecha, unit: .day), y: .value("clics", x.clics))
                    .foregroundStyle(by: .value("precio", x.precio.map { Tapa.bs($0) } ?? "sin precio"))
                    .opacity(nivel == nil || nivel == x.precio ? 1 : 0.25)
                if x.mensajes > 0 {
                    PointMark(x: .value("día", x.fecha, unit: .day), y: .value("clics", x.clics))
                        .symbol { Image(systemName: "bubble.left.fill").font(.system(size: 10)).foregroundStyle(Tema.verde) }
                        .annotation(position: .top) { Text("\(Int(x.mensajes))").font(.caption2).foregroundStyle(Tema.verde) }
                }
                if let x = sel { RuleMark(x: .value("sel", x, unit: .day)).foregroundStyle(Tema.gris.opacity(0.4)) }
            }
            .chartXSelection(value: $sel)
            .chartForegroundStyleScale(domain: niveles.map { Tapa.bs($0) }, range: niveles.indices.map { i in [Tema.bronce, Tema.ambar, Tema.rojo, Tema.gris, Tema.verde][i % 5] })
            .frame(height: 200)
            Text("Globito verde = días con mensajes nuevos. Toca un precio para ver solo esos días:").font(.caption).foregroundStyle(Tema.gris)
            ForEach(niveles, id: \.self) { p in
                let l = s.filter { $0.precio == p }
                let cl = l.reduce(0) { $0 + $1.clics }, ms = l.reduce(0) { $0 + $1.mensajes }
                Button { withAnimation(.snappy) { nivel = nivel == p ? nil : p }; UISelectionFeedbackGenerator().selectionChanged() } label: {
                    HStack {
                        Text(Tapa.bs(p)).font(.subheadline.weight(.semibold).monospacedDigit())
                        Spacer()
                        Text("\(l.count) \(l.count == 1 ? "día" : "días") · \(F.num(cl / Double(max(l.count, 1)), 0)) clics/día · \(Int(ms)) mensajes").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris)
                    }
                    .padding(8).background(nivel == p ? Tema.bronce.opacity(0.15) : Tema.linea.opacity(0.5), in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
}

// =====================================================================
// 5 · ¿Arrancó la ronda?
// =====================================================================
enum RondaFaltante {
    /// la ronda que ya tendría que haber empezado y sigue "pendiente" (10:45–13:00 L-V; 16:15–18:00 L-S)
    static func cual(_ d: Datos) -> Salud? {
        let h = Int(F.bo("HHmm")) ?? 0, dia = Calendar(identifier: .gregorian).component(.weekday, from: Date()) // 1 = domingo
        guard dia != 1 else { return nil }
        if (1045...1300).contains(h), dia != 7, let s = d.salud.first(where: { $0.parte == "manana" }), s.estado == "pendiente" { return s }
        if (1615...1800).contains(h), let s = d.salud.first(where: { $0.parte == "pc" }), s.estado == "pendiente" { return s }
        return nil
    }
}

struct AvisoRonda: View {
    var s: Salud
    @Environment(Store.self) var store
    var body: some View {
        Tarjeta {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tema.rojo).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("La \(s.nombre.replacingOccurrences(of: "PC · ", with: "")) no arrancó").font(.headline)
                    Text("Puede que la PC esté apagada o sin corriente. La Raspberry vuelve a intentar sola; si quieres, préndela ya.").font(.caption).foregroundStyle(Tema.gris)
                }
            }
            Button { Task { await store.prenderPC() } } label: { Label("Prender la PC (Telegram)", systemImage: "power").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(Tema.rojo)
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Tema.rojo.opacity(0.5)))
    }
}

extension Store {
    /// abre el chat del bot con "prender pc" escrito (Santi solo toca enviar)
    func prenderPC() async {
        UIPasteboard.general.string = "prender pc"
        var comp = URLComponents(string: "https://t.me/\(botUsuario)")!
        comp.queryItems = [URLQueryItem(name: "text", value: "prender pc")]
        if !botUsuario.isEmpty, let url = comp.url { await UIApplication.shared.open(url) }
    }
}

// =====================================================================
// Anotar el capital: saldo de la cuenta, puse plata, saqué plata
// =====================================================================
enum HojaCapital: String, Identifiable { case saldo, aporte, retiro; var id: String { rawValue } }

struct AnotarCapital: View {
    var tipo: HojaCapital
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var monto = ""
    @State private var nota = ""
    var titulo: String { tipo == .saldo ? "Saldo de la cuenta" : tipo == .aporte ? "Puse plata" : "Saqué plata" }
    var ayuda: String {
        switch tipo {
        case .saldo: return "Cuánto hay hoy en la cuenta del negocio. Desde acá la app suma lo que se cobre y resta lo que se compre."
        case .aporte: return "Plata nueva tuya que entra al negocio: sube el capital base y la cuenta."
        case .retiro: return "Plata que sacas del negocio para ti: baja el capital base y la cuenta."
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Bs", text: $monto).keyboardType(.decimalPad).font(.title2.monospacedDigit()) } footer: { Text(ayuda) }
                Section { TextField(tipo == .saldo ? "Nota (opcional)" : "¿Para qué? (opcional)", text: $nota) }
            }
            .navigationTitle(titulo).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        guard let m = Accion.num(monto), m >= 0, let c = store.datos?.capital else { return }
                        let t = tipo == .saldo ? "saldo_cuenta" : tipo == .aporte ? "aporte" : "retiro"
                        if store.guardar(titulo + ": Bs " + Accion.n(m), .capital(tipo: t, monto: m, nota: nota, costo: c.invertido_acumulado, cobrado: c.cobrado_acumulado)) { cerrar() }
                    }.disabled(Accion.num(monto) == nil)
                }
            }
        }
    }
}

/// el invertido acumulado: cada compra, cómo se fue sumando
struct InvertidoDetalle: View {
    @Environment(Store.self) var store
    @State private var sel: Date?
    var body: some View {
        ScrollView {
            if let d = store.datos {
                let cs = d.compras
                let pts: [(Date, Double, Lote)] = { var s = 0.0; return cs.compactMap { c in s += c.invertido; return G.d(c.fecha).map { ($0, s, c) } } }()
                let e = sel.flatMap { x in pts.last { $0.0 <= x } }
                VStack(alignment: .leading, spacing: 14) {
                    Tarjeta(titulo: "Invertido acumulado · mueve el dedo", icono: "chart.line.uptrend.xyaxis") {
                        if let e { Text("\(F.dia(G.s(e.0))): \(Tapa.bs(e.1)) · \(e.2.unidades) × \(G.corto(e.2.producto))").font(.subheadline.weight(.semibold).monospacedDigit()) }
                        else { Text("Todo lo que se compró, sumado. No es lo que tienes: la plata vuelve con cada venta y se reinvierte.").font(.caption).foregroundStyle(Tema.gris) }
                        Chart {
                            ForEach(pts, id: \.0) { x in
                                LineMark(x: .value("día", x.0, unit: .day), y: .value("Bs", x.1)).interpolationMethod(.stepEnd).foregroundStyle(Tema.ambar)
                                PointMark(x: .value("día", x.0, unit: .day), y: .value("Bs", x.1)).foregroundStyle(Tema.ambar)
                            }
                            if let c = d.capital { RuleMark(y: .value("base", c.base)).foregroundStyle(Tema.verde).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                .annotation(position: .top, alignment: .leading) { Text("tu capital base").font(.caption2).foregroundStyle(Tema.verde) } }
                            if let s = sel { RuleMark(x: .value("sel", s, unit: .day)).foregroundStyle(Tema.gris.opacity(0.5)) }
                        }
                        .chartXSelection(value: $sel).frame(height: 200)
                    }
                    Tarjeta(titulo: "Cada compra", icono: "cart") {
                        ForEach(cs.reversed()) { c in
                            NavigationLink { CompraDetalle(c: c) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("\(c.unidades) × \(c.producto)").font(.subheadline.weight(.semibold)).lineLimit(1)
                                        Text("\(F.dia(c.fecha)) · \(c.estado)").font(.caption).foregroundStyle(Tema.gris)
                                    }
                                    Spacer(); Text(Tapa.bs(c.invertido)).font(.subheadline.monospacedDigit())
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                    if let c = d.capital, !c.movimientos.isEmpty {
                        Tarjeta(titulo: "Lo que anotaste del capital", icono: "list.bullet") {
                            ForEach(c.movimientos.reversed(), id: \.self) { m in
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(m.nota.hasPrefix("Capital base") ? "Capital base" : m.tipo == "ajuste" ? "Corrección de la base" : m.tipo == "aporte" ? "Puse plata" : m.tipo == "retiro" ? "Saqué plata" : m.tipo == "gasto" ? ((m.bs ?? 0) < 0 ? "Gasto anulado" : "Gasto") : "Saldo de la cuenta").font(.subheadline.weight(.semibold))
                                        Text("\(F.dia(m.fecha)) \(m.hora)\(m.nota.isEmpty ? "" : " · " + Tapa.t(m.nota.components(separatedBy: " #").first ?? m.nota))").font(.caption).foregroundStyle(Tema.gris)
                                    }
                                    Spacer(); Text(Tapa.bs(m.bs)).font(.subheadline.monospacedDigit()).foregroundStyle(m.tipo == "retiro" || (m.tipo == "gasto" && (m.bs ?? 0) > 0) ? Tema.rojo : Tema.texto)
                                    let marca = "Anula lo del \(F.dia(m.fecha)) \(m.hora)"
                                    if ["aporte", "retiro"].contains(m.tipo), !m.nota.hasPrefix("Capital base"), !m.nota.hasPrefix("Anula"), !c.movimientos.contains(where: { $0.nota == marca }) {
                                        MenuFila { Button("Anular (fue un error)", role: .destructive) { _ = store.guardar("anulado: \(F.bs(m.bs))", .capital(tipo: m.tipo == "aporte" ? "retiro" : "aporte", monto: m.bs ?? 0, nota: marca, costo: 0, cobrado: 0)) } }
                                    }
                                }
                            }
                        }
                    }
                }.padding(16)
            }
        }.background(Tema.fondo).navigationTitle("Invertido").navigationBarTitleDisplayMode(.inline)
    }
}

// =====================================================================
// Si se vende todo lo que queda (Santi 14/12): peor caso, mejor caso y tu escenario con un deslizador por producto
// =====================================================================
struct SiSeVendeTodo: View {
    var c: Capital
    var items: [Proyeccion]
    @State private var precio: [String: Double] = [:]
    @State private var abierto: String?

    func total(_ f: (Proyeccion) -> Double) -> Double { (c.cuenta ?? 0) + items.reduce(0) { $0 + f($1) * $1.unidades - $1.courier_est } }
    var peor: Double { total(\.peor) }
    var mejor: Double { total(\.mejor) }
    var tuyo: Double { total { precio[$0.id] ?? ($0.peor + $0.mejor) / 2 } }

    var body: some View {
        Tarjeta(titulo: "Si se vende todo lo que queda", icono: "chart.line.uptrend.xyaxis") {
            HStack {
                escenario("Peor caso", peor, Tema.ambar)
                escenario("Tu escenario", tuyo, Tema.bronce)
                escenario("Mejor caso", mejor, Tema.verde)
            }
            barra
            Text("Tu capital base es \(Tapa.bs(c.base)). Mueve cada precio para armar tu escenario; toca un producto para ver de dónde salen los números.")
                .font(.caption).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true)
            ForEach(items) { x in fila(x) }
            if let cu = c.cuenta { HStack { Text("Más lo que hay en la cuenta").font(.subheadline); Spacer(); Text(Tapa.bs(cu)).font(.subheadline.monospacedDigit()) }.foregroundStyle(Tema.gris) }
        }
    }

    func escenario(_ t: String, _ v: Double, _ col: Color) -> some View {
        let g = v - c.base
        return VStack(alignment: .leading, spacing: 2) {
            Text(t).font(.caption2.weight(.semibold)).foregroundStyle(Tema.gris)
            Text(Tapa.bs(v)).font(.subheadline.weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            Text("\(g >= 0 ? "+" : "−")\(Tapa.bs(abs(g))) · \(Tapa.pct(g / max(c.base, 1) * 100))").font(.caption.monospacedDigit()).foregroundStyle(g >= 0 ? col : Tema.rojo).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    // base → peor … mejor, con tu escenario marcado
    var barra: some View {
        let lo = min(c.base, peor) * 0.98, hi = mejor * 1.01
        func x(_ v: Double, _ w: CGFloat) -> CGFloat { CGFloat((v - lo) / max(hi - lo, 1)) * w }
        return GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Tema.linea).frame(height: 10)
                Capsule().fill(LinearGradient(colors: [Tema.ambar, Tema.verde], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(x(mejor, w) - x(peor, w), 4), height: 10).offset(x: x(peor, w))
                Rectangle().fill(Tema.texto).frame(width: 2, height: 22).offset(x: x(c.base, w) - 1)
                Text("base").font(.caption2).foregroundStyle(Tema.gris).offset(x: x(c.base, w) - 12, y: 18)
                Circle().fill(Tema.bronce).overlay(Circle().stroke(.white, lineWidth: 2)).frame(width: 18, height: 18)
                    .offset(x: x(tuyo, w) - 9).animation(.snappy, value: tuyo)
            }.frame(height: 22)
        }.frame(height: 40)
    }

    func fila(_ x: Proyeccion) -> some View {
        let p = precio[x.id] ?? (x.peor + x.mejor) / 2
        let costoU = (x.costo + x.courier_est) / max(x.unidades, 1)
        let g = (p - costoU) * x.unidades
        return VStack(alignment: .leading, spacing: 6) {
            Button { withAnimation(.snappy) { abierto = abierto == x.id ? nil : x.id } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(Int(x.unidades)) × \(G.corto(x.producto))").font(.subheadline.weight(.semibold))
                        Text("\(x.estado) · a \(Tapa.bs(p)) c/u").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(g >= 0 ? "+" : "−")\(Tapa.bs(abs(g)))").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(g >= 0 ? Tema.verde : Tema.rojo)
                        Text(Tapa.pct(g / max(x.costo + x.courier_est, 1) * 100) + " sobre lo que costó").font(.caption2).foregroundStyle(Tema.gris)
                    }
                    Image(systemName: abierto == x.id ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Tema.gris)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if x.mejor > x.peor {
                Slider(value: Binding(get: { p }, set: { precio[x.id] = $0 }), in: x.peor...x.mejor, step: 10).tint(Tema.bronce)
                    .onChange(of: precio[x.id]) { _, _ in UISelectionFeedbackGenerator().selectionChanged() }
                HStack { Text("peor \(Tapa.bs(x.peor))"); Spacer(); Text("mejor \(Tapa.bs(x.mejor))") }.font(.caption2.monospacedDigit()).foregroundStyle(Tema.gris)
            }
            if abierto == x.id {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Te costó \(Tapa.bs(x.costo))\(x.courier_est > 0 ? " + courier estimado \(Tapa.bs(x.courier_est)) (todavía no está cargado)" : "") = \(Tapa.bs(costoU)) por unidad.")
                    Text("Mejor caso: \(Tapa.bs(x.mejor)), \(x.fuente_mejor).")
                    Text("Peor caso: \(Tapa.bs(x.peor)), \(x.fuente_peor).")
                    Text("Para no perder: vender a más de \(Tapa.bs(costoU)) c/u.").foregroundStyle(Tema.texto)
                }.font(.caption).foregroundStyle(Tema.gris).padding(10)
                .background(Tema.linea.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            }
            Divider().overlay(Tema.linea)
        }
    }
}
