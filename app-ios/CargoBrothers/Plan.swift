import SwiftUI
import Charts

// El plan de venta día por día (Santi, 01/01/2027): no termina en el día 8. Cada día tiene su espacio: qué pasó, qué recomienda
// el Gerente y por qué, qué contestó Santi y cómo salió. Los datos los arma app_datos.diario_venta; la recomendación la escribe
// el Gerente cada noche (plan_venta.py → plan-venta.csv).

extension PlanVenta {
    var dias: [DiaPlan] { diario ?? [] }
    /// la recomendación vigente: la última que hay (la de anoche vale para hoy)
    var vigente: DiaPlan? { dias.first { $0.rec != nil } }
    /// quita el "RTX|4060" y deja lo que necesita el gráfico: un punto por día con clics anotados
    var conClics: [DiaPlan] { dias.filter { $0.clics != nil }.reversed() }
}

extension Store {
    func estadoPlan(_ r: RecPlan) -> String { respuestasPlan[r.id] ?? r.estado }

    /// "Hacerlo": un cambio de precio pide confirmación aparte y además crea la tarea de Marketplace
    func aceptarPlan(_ p: PlanVenta, _ r: RecPlan) async {
        if r.accion == "precio", let x = r.precio { guard await cambiarPrecio(producto: p.producto, precio: x, piso: p.piso, antes: p.precio) else { return } }
        _ = guardar("recomendación aceptada", .planDia(id: r.id, producto: p.producto, estado: "aceptada"))
    }
}

/// la recomendación con sus botones
struct RecomendacionPlan: View {
    var p: PlanVenta
    var d: DiaPlan
    var r: RecPlan
    @Environment(Store.self) var store
    @State private var confirmar = false
    @State private var preguntar = false

    var body: some View {
        let e = store.estadoPlan(r)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Avatar(agente: "gerente", tam: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("El Gerente te recomienda").font(.subheadline.weight(.semibold))
                    Text("día \(d.dia) · \(F.dia(d.fecha))").font(.caption).foregroundStyle(Tema.gris)
                }
                Spacer()
                if let (t, c) = Self.chip(e) { Chip(texto: t, color: c) }
            }
            Text(Tapa.t(r.texto)).font(.headline).fixedSize(horizontal: false, vertical: true)
            if !r.por_que.isEmpty { Text("Por qué: \(Tapa.t(r.por_que))").font(.footnote).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true) }
            if !r.resultado.isEmpty { Label(r.resultado, systemImage: "flag.checkered").font(.footnote).foregroundStyle(Tema.verde) }
            HStack {
                if !r.id.isEmpty && e == "propuesta" {
                    Button { if r.accion == "precio" { confirmar = true } else { Task { await store.aceptarPlan(p, r) } } } label: { Text("Hacerlo").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento)
                    Button { _ = store.guardar("recomendación: ahora no", .planDia(id: r.id, producto: p.producto, estado: "descartada")) } label: { Text("Ahora no").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered).tint(Tema.gris)
                }
                if !r.id.isEmpty && e == "aceptada" { Button { responder("hecha") } label: { Text("Ya lo hice").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(Tema.verde) }
                if !r.id.isEmpty && ["aceptada", "descartada"].contains(e) && r.resultado.isEmpty { Button { cambiarIdea(e) } label: { Text("Cambié de idea").frame(maxWidth: .infinity) }.buttonStyle(.bordered).tint(Tema.gris) }
                Button { preguntar = true } label: { Text("Preguntar").frame(maxWidth: .infinity) }.buttonStyle(.bordered).tint(Tema.bronce)
            }.font(.subheadline)
        }
        .confirmationDialog("¿Cambiar el precio a \(Tapa.bs(r.precio))?", isPresented: $confirmar, titleVisibility: .visible) {
            Button("Sí, cambiarlo") { Task { await store.aceptarPlan(p, r) } }
            Button("Cancelar", role: .cancel) { }
        } message: { Text("Marketplace edita el anuncio y el grupo de WhatsApp en la próxima ronda.") }
        .sheet(isPresented: $preguntar) { NavigationStack { PreguntarGerente(tema: "\(G.corto(p.producto)), día \(d.dia): «\(r.texto)»") }.environment(store).tint(Tema.bronce).presentationDetents([.medium]) }
    }
    func responder(_ e: String) {
        if store.guardar("recomendación: \(e)", .corregir(Correccion(archivo: "plan-venta.csv", privado: false, valor: r.id, cambios: ["estado": e, "decision": e == "propuesta" ? "" : store.sello], mensaje: "plan de venta \(e)", actividad: "plan de venta de \(p.producto): recomendación \(r.id) \(e)"))) { store.respuestasPlan[r.id] = e }
    }
    func cambiarIdea(_ e: String) {
        responder(e == "aceptada" ? "descartada" : "propuesta")
        // si ya la había aceptado, el equipo pudo empezar: se avisa
        if e == "aceptada" { Task { _ = await store.escribir(a: "gerente", "Cambié de idea con el plan de venta de \(p.producto): no hagas «\(r.texto)». Si ya se hizo, dime y vemos.") } }
    }
    static func chip(_ e: String) -> (String, Color)? {
        switch e {
        case "aceptada": return ("lo hacemos", Tema.verde)
        case "descartada": return ("dijiste que no", Tema.gris)
        case "hecha": return ("hecho", Tema.verde)
        default: return nil
        }
    }
}

struct PreguntarGerente: View {
    var tema: String
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var texto = ""
    var body: some View {
        Form {
            Section { Text(tema).font(.footnote).foregroundStyle(Tema.gris) }
            Section { TextField("¿Qué quieres saber?", text: $texto, axis: .vertical).lineLimit(3...6) } footer: { Text("Te contesta en el chat del equipo.") }
        }
        .navigationTitle("Preguntar al Gerente").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            BotonCerrar()
            ToolbarItem(placement: .topBarTrailing) {
                Button("Enviar") { Task { if await store.escribir(a: "gerente", "Sobre el plan de venta (\(tema)): \(texto)") { cerrar() } } }.disabled(texto.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}

/// vender hoy, esperar o pasarla a una tienda: cuánto queda y cuánto rinde por día de plata puesta
struct ComparaSalidas: View {
    var p: PlanVenta
    @Environment(Store.self) var store
    @State private var tienda = 0.0
    @State private var espera = 7.0
    var body: some View {
        if let precio = p.precio, let costo = p.costo {
            let puestos = max(store.datos?.reales.filter { $0.producto == p.producto }.map { G.dias($0.fecha_compra, G.hoy) }.max() ?? p.dia, 1)
            let n = Int(espera)
            Tarjeta(titulo: "¿Qué te conviene?", icono: "arrow.triangle.branch") {
                opcion("Vender hoy", "al precio del anuncio, \(Tapa.bs(precio))", precio - costo, puestos)
                Divider().overlay(Tema.linea)
                opcion("Esperar \(n) días más", "al mismo precio; tu plata ya lleva \(puestos) días", precio - costo, puestos + n)
                Slider(value: $espera, in: 1...30, step: 1).tint(Tema.bronce)
                Divider().overlay(Tema.linea)
                opcion("Pasarla a una tienda", "si te pagan \(Tapa.bs(tienda))", tienda - costo, puestos)
                Slider(value: $tienda, in: (costo - 300)...(precio), step: 10).tint(tienda < (p.piso ?? 0) ? Tema.rojo : Tema.bronce)
                Text(tienda < (p.piso ?? 0) ? "Está debajo de tu piso (\(Tapa.bs(p.piso))): solo tú lo decides." : "Mueve la barra con lo que te ofrezca la tienda.")
                    .font(.caption).foregroundStyle(tienda < (p.piso ?? 0) ? Tema.rojo : Tema.gris)
            }
            .onAppear { if tienda == 0 { tienda = p.piso ?? precio } }
        }
    }
    func opcion(_ t: String, _ x: String, _ g: Double, _ dias: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) { Text(t).font(.subheadline.weight(.semibold)); Text(x).font(.caption).foregroundStyle(Tema.gris) }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(g >= 0 ? "+" : "−")\(Tapa.bs(abs(g)))").font(.headline.monospacedDigit()).foregroundStyle(g >= 0 ? Tema.verde : Tema.rojo)
                Text("\(Tapa.bs(g / Double(max(dias, 1)))) por día").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris)
            }
        }
    }
}

/// un espacio por día, del más nuevo al más viejo
struct DiarioPlan: View {
    var p: PlanVenta
    @State private var cuantos = 7
    @State private var abierto: String?
    var body: some View {
        Tarjeta(titulo: "Día por día", icono: "calendar") {
            ForEach(p.dias.prefix(cuantos)) { d in
                Button { withAnimation(.snappy) { abierto = abierto == d.id ? nil : d.id } } label: { fila(d) }.buttonStyle(.plain)
                if d.id != p.dias.prefix(cuantos).last?.id { Divider().overlay(Tema.linea) }
            }
            if p.dias.count > cuantos {
                Button("Ver más días (\(p.dias.count - cuantos))") { withAnimation { cuantos += 14 } }.font(.subheadline.weight(.semibold))
            }
        }
    }
    func fila(_ d: DiaPlan) -> some View {
        let on = abierto == d.id
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Text("día").font(.caption2).foregroundStyle(Tema.gris)
                Text("\(d.dia)").font(.headline.monospacedDigit()).foregroundStyle(d.dia == p.dia ? Tema.bronce : Tema.texto)
            }.frame(width: 34)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(F.dia(d.fecha)).foregroundStyle(Tema.gris)
                    if let c = d.clics { Label("\(c)\((d.clics_mas ?? 0) > 0 ? " (+\(d.clics_mas!))" : "")", systemImage: "hand.tap") }
                    if let m = d.mensajes { Label("\(m)", systemImage: "message") }
                    if let v = d.precio { Text(Tapa.bs(v)).foregroundStyle(Tema.gris) }
                }.font(.caption.monospacedDigit()).lineLimit(1)
                ForEach(d.hechos, id: \.self) { Text(Tapa.t($0)).font(.footnote.weight(.semibold)).foregroundStyle(Tema.bronce) }
                if let r = d.rec {
                    Text(Tapa.t(r.texto)).font(.subheadline).lineLimit(on ? nil : 2)
                    if on {
                        if !r.por_que.isEmpty { Text("Por qué: \(Tapa.t(r.por_que))").font(.footnote).foregroundStyle(Tema.gris) }
                        if let (t, c) = RecomendacionPlan.chip(r.estado) { Chip(texto: t, color: c) }
                        if !r.resultado.isEmpty { Label(r.resultado, systemImage: "flag.checkered").font(.footnote).foregroundStyle(Tema.verde) }
                    }
                } else if d.hechos.isEmpty && d.clics == nil { Text("Sin novedades anotadas").font(.footnote).foregroundStyle(Tema.gris) }
            }.multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if d.rec != nil { Image(systemName: on ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Tema.gris) }
        }.padding(.vertical, 3).contentShape(Rectangle())
    }
}

/// clics nuevos entre una revisión y la otra, con cada cambio de precio marcado: ¿bajar el precio trajo gente?
struct GraficoClics: View {
    var dias: [DiaPlan]
    var alto: CGFloat = 180
    struct P: Identifiable { var f: Date; var mas: Double; var precio: Double?; var cambio: Double?; var alto = false; var id: Date { f } }
    var pts: [P] {
        var out: [P] = [], antes: Double?
        for d in dias { guard let f = G.d(d.fecha), d.clics_mas != nil || d.precio != antes else { continue }
            out.append(P(f: f, mas: Double(max(d.clics_mas ?? 0, 0)), precio: d.precio, cambio: antes != nil && d.precio != antes ? d.precio : nil)); antes = d.precio ?? antes }
        // dos cambios de precio seguidos: el segundo rótulo va más arriba para que no se encimen
        var ult: Int?
        for i in out.indices where out[i].cambio != nil {
            if let u = ult, out[i].f.timeIntervalSince(out[u].f) < 5 * 86400 { out[i].alto = !out[u].alto }
            ult = i
        }
        return out
    }
    var body: some View {
        let s = pts, tope = max(s.map(\.mas).max() ?? 1, 1)
        Chart {
            ForEach(s) { x in BarMark(x: .value("día", x.f, unit: .day), y: .value("clics", x.mas)).foregroundStyle(Tema.bronce).cornerRadius(2) }
            ForEach(s.filter { $0.cambio != nil }) { x in
                RuleMark(x: .value("día", x.f, unit: .day)).foregroundStyle(Tema.rojo.opacity(0.7)).lineStyle(.init(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, spacing: x.alto ? 12 : 1, overflowResolution: .init(x: .fit, y: .disabled)) { Text(G.miles2(x.cambio ?? 0)).font(.system(size: 9).monospacedDigit()).foregroundStyle(Tema.rojo) }
            }
        }
        .chartYScale(domain: 0...(tope * 1.1))
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { if let f = v.as(Date.self) { Text(F.dia(G.s(f))) } } } }
        .tocable(fechas: s.map(\.f)) { f in s.first { $0.f == f }.map { Lectura(F.dia(G.s(f)), [("clics nuevos", "\(Int($0.mas))", Tema.bronce), ("precio", Tapa.bs($0.precio), Tema.gris)]) } }
        .padding(.top, 24).frame(height: alto)
    }
}

/// para Hoy: los últimos 14 días en barras chicas
struct TiraDias: View {
    var p: PlanVenta
    var body: some View {
        let l = Array(p.dias.prefix(14).reversed()), tope = Double(max(l.compactMap(\.clics_mas).max() ?? 1, 1))
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(l) { d in
                VStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 2).fill(d.dia == p.dia ? Tema.bronce : Tema.bronce.opacity(0.35)).frame(height: 4 + 26 * CGFloat(Double(max(d.clics_mas ?? 0, 0)) / tope))
                    Text("\(d.dia)").font(.system(size: 9).monospacedDigit()).foregroundStyle(d.dia == p.dia ? Tema.bronce : Tema.gris)
                }.frame(maxWidth: .infinity)
            }
        }.frame(height: 44, alignment: .bottom).accessibilityElement(children: .ignore).accessibilityLabel("Clics nuevos de los últimos 14 días")
    }
}
