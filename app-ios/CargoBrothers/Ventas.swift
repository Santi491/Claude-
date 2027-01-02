import SwiftUI
import UserNotifications

// =====================================================================
// Pestaña Negocio: la plata, las ventas con sus cobros y pagos, los anuncios, los clientes y las tiendas
// =====================================================================
struct NegocioTab: View {
    @Environment(Store.self) var store
    @State private var vender = false
    @State private var pagar = false
    @State private var interesado = false
    var body: some View {
        Pantalla(titulo: "Negocio") {
            Secciones(tab: 1, nombres: ["Plata", "Ventas", "Anuncios", "Clientes", "Tiendas"], globos: [1: Vencimientos.todos(store).filter { $0.fecha <= G.hoy && $0.tipo == "venta" }.count, 3: Vencimientos.todos(store).filter { $0.fecha <= G.hoy && $0.tipo == "cliente" }.count])
            switch store.seccion[1] ?? 0 {
            case 1: VentasSeccion()
            case 2: AnunciosView()
            case 3: ClientesSeccion()
            case 4: TiendasView()
            default: NegocioView(incrustada: true)
            }
        } barra: {
            BotonOjo()
            Menu {
                Button { vender = true } label: { Label("Registrar venta", systemImage: "banknote") }
                Button { pagar = true } label: { Label("Pago o gasto", systemImage: "creditcard") }
                Button { interesado = true } label: { Label("Anotar un interesado", systemImage: "person.badge.plus") }
            } label: { Image(systemName: "plus.circle.fill").font(.title3) }.accessibilityLabel("Registrar")
        }
        .sheet(isPresented: $vender) { NavigationStack { VentaForm() }.environment(store).tint(Tema.bronce) }
        .sheet(isPresented: $pagar) { NavigationStack { PagoForm() }.environment(store).tint(Tema.bronce) }
        .sheet(isPresented: $interesado) { NavigationStack { NegociacionForm() }.environment(store).tint(Tema.bronce) }
    }
}

// ---------- Registrar venta: producto, precio y canal; lo demás se completa solo ----------
struct VentaForm: View {
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    /// si viene de la ficha de una unidad
    var unidad: String? = nil
    /// si viene de una negociación que se cerró
    var nego: Nego? = nil
    @State private var persona = ""
    @State private var nueva = Persona()
    @State private var falta = false
    @State private var conDia = true
    @State private var entregar = Date()
    @State private var lugar = ""
    @State private var v = Venta()
    @State private var pago = "todo"       // todo | parte | nada | reserva
    @State private var parte = ""
    @State private var otro = false
    @State private var comision = "50"
    @State private var conFecha = false
    @State private var vence = Date().addingTimeInterval(7 * 86400)
    @State private var dia = Date()
    @State private var confirmar = false
    @State private var guardando = false

    var libres: [Unidad] { store.unidades.filter(\.vendible) }
    var productos: [String] { Array(Set(libres.map(\.producto))).sorted() }
    /// las del producto: primero las que ya están en mano
    var delProducto: [Unidad] { libres.filter { $0.producto == v.producto }.sorted { a, b in (a.estado == .disponible ? 0 : 1, a.pedido.fecha_compra, a.codigo) < (b.estado == .disponible ? 0 : 1, b.pedido.fecha_compra, b.codigo) } }

    /// la venta como se va a guardar
    var final: Venta {
        var x = v
        x.cantidad = max(v.unidades.count, 1)
        x.reservada = pago == "reserva"
        x.cobrado = pago == "todo"
        x.pagado = pago == "parte" ? (Accion.num(parte) ?? 0) : nil
        x.comision = otro ? (Accion.num(comision) ?? 0) : 0
        x.vence = pago != "todo" && conFecha && store.privadoListo ? F.bo("yyyy-MM-dd", vence) : ""
        if pago == "todo" || !store.privadoListo { x.quien = "" }
        x.fecha = F.bo("yyyy-MM-dd", dia)
        if store.privadoListo {
            x.cliente = persona == "nueva" ? nueva.id : persona
            x.personaNueva = persona == "nueva" ? nueva : nil
            x.negociacion = nego?.id ?? ""
            if falta { var e = Entrega(); e.id = "e" + v.id; e.para = conDia ? F.bo("yyyy-MM-dd", entregar) : ""; e.lugar = lugar; x.entrega = e }
            // si debe, es la misma persona: no hace falta escribirla dos veces
            if pago != "todo", x.quien.isEmpty { x.quien = persona == "nueva" ? nueva.nombre : store.priv?.clientes?.first { $0["id"] == persona }?["nombre"] ?? "" }
        }
        x.pedidoID = v.unidades.first.map(Unidades.pedido) ?? ""
        return x
    }
    var error: String? {
        let x = final
        if x.producto.isEmpty || x.unidades.isEmpty { return "Elige qué vendiste." }
        guard let p = Accion.num(x.precioBs), p > 0 else { return "Falta el precio." }
        if pago == "parte" { guard let m = Accion.num(parte), m > 0, m < x.total else { return "Lo que te pagó tiene que ser menos que \(F.bs(x.total))." } }
        if persona == "nueva", nueva.nombre.trimmingCharacters(in: .whitespaces).isEmpty { return "Falta el nombre de la persona." }
        if otro { guard let c = Accion.num(comision), c >= 0, c < x.total else { return "Revisa la comisión." } }
        return nil
    }
    /// ganancia limpia de toda la venta: cada unidad con el costo de su pedido
    var ganancia: Double? {
        guard let p = Accion.num(v.precioBs), p > 0, !v.unidades.isEmpty else { return nil }
        let costos = v.unidades.compactMap { c in store.unidades.first { $0.codigo == c }?.costo }
        guard costos.count == v.unidades.count else { return nil }
        return p * Double(costos.count) - costos.reduce(0, +) - final.comision
    }
    var piso: Double? { store.datos?.plan_venta?.first { $0.producto == v.producto }?.piso }

    var body: some View {
        Form {
            SinClave()
            if productos.isEmpty {
                Section { Text("No queda ninguna unidad para vender. Si compraste algo, regístralo primero con «Registrar compra».").foregroundStyle(Tema.gris) }
            }
            Section("Qué vendiste") {
                Picker("Producto", selection: $v.producto) {
                    Text("Elegir…").tag("")
                    ForEach(productos, id: \.self) { p in Text("\(p) · quedan \(libres.filter { $0.producto == p }.count)").tag(p) }
                }.objetivo("venta-producto", valor: v.producto)
                if delProducto.count > 1 {
                    Stepper("Cantidad: \(v.unidades.count)", value: Binding(get: { v.unidades.count }, set: { n in tomar(n) }), in: 1...delProducto.count)
                }
                LabeledContent("Precio c/u (Bs)") { TextField("0", text: $v.precioBs).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("precio") }.objetivo("venta-precio", valor: v.precioBs)
                Picker("Canal", selection: $v.canal) { ForEach(["Marketplace", "WhatsApp", "Tienda", "Conocido", "Otro"], id: \.self) { Text($0).tag($0) } }
            }
            Section("El pago") {
                Picker("Pago", selection: $pago) {
                    Text("Me pagó todo").tag("todo"); Text("Me pagó una parte").tag("parte"); Text("Todavía no me pagó").tag("nada"); Text("Solo la reservó").tag("reserva")
                }
                if pago == "parte" { LabeledContent("Cuánto te pagó (Bs)") { TextField("0", text: $parte).keyboardType(.decimalPad).multilineTextAlignment(.trailing) } }
                if pago != "todo" {
                    if store.privadoListo {
                        TextField(pago == "reserva" ? "Quién la reservó (queda en privado)" : "Quién debe (queda en privado)", text: $v.quien)
                        Toggle("Tiene fecha", isOn: $conFecha)
                        if conFecha { DatePicker(pago == "reserva" ? "La recoge el" : "Paga el", selection: $vence, displayedComponents: .date) }
                    } else { Text("Para anotar quién y cuándo, activa el espacio privado (Negocio → Ventas).").font(.footnote).foregroundStyle(Tema.gris) }
                }
                Toggle("La vendió otra persona", isOn: $otro)
                if otro { LabeledContent("Se queda con (Bs)") { TextField("50", text: $comision).keyboardType(.decimalPad).multilineTextAlignment(.trailing) } }
            }
            if store.privadoListo {
                Section {
                    ElegirPersona(id: $persona, nueva: $nueva, vacio: "Sin anotar")
                    Toggle("Falta entregársela", isOn: $falta)
                    if falta { Toggle("Tiene fecha", isOn: $conDia); if conDia { DatePicker("Entregar el", selection: $entregar, displayedComponents: .date) }; TextField("Lugar (opcional)", text: $lugar) }
                } header: { Text("Quién compró y la entrega · opcional") } footer: { Text("Queda solo en tu espacio privado.") }
            }
            if !v.producto.isEmpty {
                Section {
                    ForEach(delProducto) { u in
                        Button { alternar(u.codigo) } label: {
                            HStack {
                                Image(systemName: v.unidades.contains(u.codigo) ? "checkmark.circle.fill" : "circle").foregroundStyle(v.unidades.contains(u.codigo) ? Tema.bronce : Tema.gris)
                                Text(u.codigo).font(.subheadline.monospaced()).foregroundStyle(Tema.texto); Spacer()
                                Text(u.lugar).font(.caption).foregroundStyle(Tema.gris).lineLimit(1)
                            }
                        }
                    }
                    Picker("Ciudad de la venta", selection: $v.ciudad) { ForEach(Unidades.ciudades, id: \.self) { Text($0).tag($0) } }
                    DatePicker("Día", selection: $dia, in: ...Date(), displayedComponents: .date)
                    TextField("Nota (sin nombres ni teléfonos)", text: $v.nota)
                } header: { Text("Se completó solo · cámbialo si hace falta") }
            }
            if let g = ganancia {
                Section("Resultado") {
                    let x = final, n = Double(max(x.unidades.count, 1))
                    fila("Ganancia limpia", Tapa.bs(g), g >= 0 ? Tema.verde : Tema.rojo)
                    if n > 1 { fila("Por unidad", Tapa.bs(g / n), Tema.gris) }
                    fila("Margen", Tapa.pct(g / max(x.total, 1) * 100), Tema.gris)
                    if !x.reservada { fila("Entra a la cuenta", Tapa.bs(x.cobradoBs - x.comision), Tema.gris) }
                    if !x.reservada && x.total - x.cobradoBs > 0 { fila("Queda por cobrar", Tapa.bs(x.total - x.cobradoBs), Tema.ambar) }
                    if let p = piso, let pr = Accion.num(v.precioBs), pr < p { Label("Está por debajo de tu piso (\(F.bs(p))).", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Tema.ambar) }
                }
            }
            if let r = repetida { Section { Label(r, systemImage: "doc.on.doc").font(.footnote).foregroundStyle(Tema.ambar) } }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Registrar venta").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            BotonCerrar()
            ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { if let error { store.aviso = "Falta algo: \(error)" } else { confirmar = true } }.disabled(error != nil || guardando) }
        }
        .onAppear {
            guard v.producto.isEmpty else { return }
            if let n = nego {
                persona = n.f["cliente"] ?? ""
                if let m = n.ofertas.last.flatMap({ Accion.num($0["monto_bs"] ?? "") }) { v.precioBs = Accion.n(m) }
                v.canal = ["Marketplace": "Marketplace", "WhatsApp": "WhatsApp", "Grupo de clientes": "WhatsApp", "Conocido": "Conocido", "Tienda": "Tienda"][n.persona?["origen"] ?? ""] ?? "Otro"
                if productos.contains(n.producto) { v.producto = n.producto; tomar(1) }
                return
            }
            if let c = unidad, let u = libres.first(where: { $0.codigo == c }) { v.producto = u.producto; v.unidades = [c]; v.ciudad = ciudadDe(u) }
            else if productos.count == 1 { v.producto = productos[0]; tomar(1) }
        }
        .onChange(of: v.producto) { _, p in if !v.unidades.allSatisfy({ c in delProducto.contains { $0.codigo == c } }) || v.unidades.isEmpty { p.isEmpty ? (v.unidades = []) : tomar(1) } }
        .alert(repetida == nil ? (pago == "reserva" ? "¿Guardar esta reserva?" : "¿Guardar esta venta?") : "Parece repetida", isPresented: $confirmar) {
            Button(repetida == nil ? "Guardar" : "Guardar igual") {
                guardando = true
                Task { if await store.registrarVenta(final) { cerrar() } else { guardando = false } }
            }
            Button("Cancelar", role: .cancel) { }
        } message: { Text(resumen) }
    }

    var repetida: String? { error == nil ? store.parecida(.venta(final)) : nil }
    var resumen: String {
        let x = final
        var t = repetida.map { $0 + " ¿Es otra distinta?\n\n" } ?? ""
        t += "\(x.cantidad) × \(x.producto) a \(F.bs(Accion.num(x.precioBs))) c/u por \(x.canal), \(x.ciudad)."
        if x.comision > 0 { t += " Comisión: \(F.bs(x.comision))." }
        if !x.reservada, x.total - x.cobradoBs > 0 { t += " Quedan por cobrar \(F.bs(x.total - x.cobradoBs))." }
        return t
    }

    func ciudadDe(_ u: Unidad) -> String {
        // en camino: la última ciudad de Bolivia por donde pasó (los kits esperan en Santa Cruz)
        u.ciudad.ifVacio(u.pedido.eventos.reversed().compactMap { e in Unidades.ciudades.first { e.lugar.localizedCaseInsensitiveContains($0) } }.first ?? "Cochabamba")
    }
    func tomar(_ n: Int) {
        v.unidades = Array(delProducto.map(\.codigo).prefix(max(1, n)))
        if let u = delProducto.first { v.ciudad = ciudadDe(u) }
    }
    func alternar(_ c: String) {
        if let i = v.unidades.firstIndex(of: c) { if v.unidades.count > 1 { v.unidades.remove(at: i) } }
        else if v.unidades.count == 1 { v.unidades = [c]; if let u = delProducto.first(where: { $0.codigo == c }) { v.ciudad = ciudadDe(u) } }
        else { v.unidades.append(c) }
    }
    func fila(_ a: String, _ b: String, _ c: Color) -> some View { HStack { Text(a); Spacer(); Text(b).monospacedDigit().foregroundStyle(c) } }
}

// =====================================================================
// Sección Ventas: por cobrar, reservas, por pagar, gastos y todas las ventas
// =====================================================================
struct VentasSeccion: View {
    @Environment(Store.self) var store
    @State private var todas = false
    var body: some View {
        if store.datos != nil {
            let vs = store.ventas, deben = vs.filter { $0.falta > 0 }.sorted { fecha($0) < fecha($1) }
            let reservas = vs.filter { $0.estado == "reservada" }
            let pagar = store.priv?.pendientes ?? [], hechos = store.priv?.hechos ?? []
            let mes = F.bo("yyyy-MM"), gastos = hechos.filter { ($0["pagado"] ?? "").hasPrefix(mes) }
            Tarjeta {
                HStack {
                    cifra(Tapa.bs(deben.reduce(0) { $0 + $1.falta }), "por cobrar", deben.isEmpty ? Tema.texto : Tema.ambar)
                    cifra(Tapa.bs(suma(pagar)), "por pagar", pagar.isEmpty ? Tema.texto : Tema.rojo)
                    cifra(Tapa.bs(suma(gastos)), "gastos del mes")
                }
            }.paseo("ventas")
            AvisoPrivado()
            if !deben.isEmpty { Tarjeta(titulo: "Te deben", icono: "tray.and.arrow.down") { ForEach(deben) { v in enlace(v) { filaDeuda(v) } } } }
            if !reservas.isEmpty { Tarjeta(titulo: "Reservadas", icono: "bookmark") { ForEach(reservas) { v in enlace(v) { filaDeuda(v) } } } }
            PorEntregar()
            if !pagar.isEmpty { Tarjeta(titulo: "Tienes que pagar", icono: "tray.and.arrow.up") { ForEach(pagar, id: \.self) { p in FilaPago(p: p) } } }
            Tarjeta(titulo: "Ventas", icono: "banknote") {
                let l = vs.filter { $0.estado != "reservada" }.reversed()
                if l.isEmpty { Text("Todavía no hay ventas.").font(.subheadline).foregroundStyle(Tema.gris) }
                ForEach(Array(todas ? Array(l) : Array(l.prefix(6)))) { v in enlace(v) { FilaVenta(v: v, ganancia: store.gananciaDe(v)) }.objetivo(v.id == l.first?.id ? "venta-primera" : "venta-" + v.id) }
                if l.count > 6 { Button(todas ? "Ver menos" : "Ver las \(l.count)") { withAnimation { todas.toggle() } }.font(.subheadline.weight(.semibold)) }
            }
            if let d = store.datos { Recorrido(d: d); CompararCompras(d: d); EstimadoReal(d: d) }
            if !hechos.isEmpty { Tarjeta(titulo: "Gastos y pagos hechos", icono: "creditcard") { ForEach(hechos.suffix(8).reversed(), id: \.self) { p in FilaPago(p: p) } } }
            let anulados = (store.priv?.pagos ?? []).filter { $0["estado"] == "anulado" }
            if !anulados.isEmpty { Tarjeta { DisclosureGroup("Pagos anulados (\(anulados.count))") { ForEach(anulados.suffix(10).reversed(), id: \.self) { p in FilaPago(p: p) } }.font(.subheadline).tint(Tema.gris) } }
        }
    }
    func suma(_ l: [Fila]) -> Double { l.reduce(0) { $0 + (Accion.num($1["monto_bs"] ?? "") ?? 0) } }
    func fecha(_ v: VentaReg) -> String { (store.priv?.acuerdo(v.id)?["vence"] ?? "").ifVacio("9999" + v.fecha) }
    func enlace<C: View>(_ v: VentaReg, @ViewBuilder _ c: () -> C) -> some View { NavigationLink { VentaDetalle(ref: v.id) } label: { c() }.buttonStyle(.plain) }
    func filaDeuda(_ v: VentaReg) -> some View {
        let a = store.priv?.acuerdo(v.id), ven = a?["vence"] ?? ""
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text((a?["quien"] ?? "").ifVacio("\(Int(v.cantidad)) × \(G.corto(v.producto))")).font(.subheadline.weight(.semibold))
                Text("\((a?["quien"] ?? "").isEmpty ? "" : "\(Int(v.cantidad)) × \(G.corto(v.producto)) · ")\(Vencimientos.texto(ven, sin: "desde el \(F.dia(v.fecha))"))")
                    .font(.caption).foregroundStyle(!ven.isEmpty && ven < G.hoy ? Tema.rojo : Tema.gris)
            }
            Spacer()
            Text(Tapa.bs(v.estado == "reservada" ? v.total : v.falta)).font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(Tema.ambar)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
        }.padding(.vertical, 3).contentShape(Rectangle())
    }
}

extension Store {
    /// ganancia limpia de una venta, con el costo del pedido del que salió
    func gananciaDe(_ v: VentaReg) -> Double? {
        guard v.estado == "vendida" else { return nil }
        let us = unidades.filter { $0.venta?.id == v.id }
        guard !us.isEmpty, us.count == Int(v.cantidad), us.allSatisfy({ $0.costo != nil }) else { return nil }
        return v.total - us.reduce(0) { $0 + ($1.costo ?? 0) } - (v.comision_bs ?? 0)
    }
}

struct FilaVenta: View {
    var v: VentaReg
    var ganancia: Double?
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(v.cantidad)) × \(G.corto(v.producto))").font(.subheadline.weight(.semibold))
                Text("\(F.dia(v.fecha)) · \(v.canal)\((v.ciudad ?? "").isEmpty ? "" : " · \(v.ciudad!)")").font(.caption).foregroundStyle(Tema.gris)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Tapa.bs(v.total)).font(.subheadline.monospacedDigit())
                if let g = ganancia { Text("\(g >= 0 ? "+" : "−")\(Tapa.bs(abs(g)))").font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(g >= 0 ? Tema.verde : Tema.rojo) }
                else if v.estado != "vendida" { Text(v.estado).font(.caption).foregroundStyle(Tema.gris) }
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
        }.padding(.vertical, 3).contentShape(Rectangle())
    }
}

struct FilaPago: View {
    var p: Fila
    @Environment(Store.self) var store
    @State private var preguntar = false
    @State private var cambiar = false
    var pendiente: Bool { p["estado"] == "pendiente" }
    var body: some View {
        let ven = p["vence"] ?? "", monto = Accion.num(p["monto_bs"] ?? "") ?? 0
        Button { preguntar = true } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p["concepto"] ?? "").font(.subheadline.weight(.semibold))
                    Text([p["a_quien"] ?? "", pendiente ? Vencimientos.texto(ven, sin: "sin fecha") : F.dia(p["pagado"] ?? ""), p["nota"] ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(pendiente && !ven.isEmpty && ven < G.hoy ? Tema.rojo : Tema.gris).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer()
                Text(Tapa.bs(monto)).font(.subheadline.monospacedDigit().weight(.semibold))
                Image(systemName: "ellipsis").font(.caption).foregroundStyle(Tema.gris)
            }.padding(.vertical, 3).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .confirmationDialog("\(p["concepto"] ?? "") · \(Tapa.bs(monto))", isPresented: $preguntar, titleVisibility: .visible) {
            let cuenta = p["cuenta"] == "sí", id = p["id"] ?? "", c = p["concepto"] ?? ""
            if pendiente {
                Button("Ya lo pagué") { _ = store.guardar("pagado: \(c) \(F.bs(monto))", .pagoEstado(id: id, concepto: c, monto: monto, estado: "pagado", cuenta: cuenta)) }
                Button("Cambiar el monto o la fecha") { cambiar = true }
                Button("Ya no hay que pagarlo", role: .destructive) { _ = store.guardar("anulado: \(c)", .pagoEstado(id: id, concepto: c, monto: monto, estado: "anulado", cuenta: false)) }
            } else if p["estado"] == "anulado" {
                Button("Recuperarlo: tengo que pagarlo") { _ = store.guardar("por pagar: \(c)", .pagoEstado(id: id, concepto: c, monto: monto, estado: "pendiente", cuenta: false)) }
            } else {
                Button("Todavía no lo pagué") { _ = store.guardar("vuelve a estar por pagar: \(c)", .pagoEstado(id: id, concepto: c, monto: monto, estado: "pendiente", cuenta: cuenta)) }
                Button("Anularlo (fue un error)", role: .destructive) { _ = store.guardar("anulado: \(c) \(F.bs(monto))", .pagoEstado(id: id, concepto: c, monto: monto, estado: "anulado", cuenta: cuenta)) }
            }
        } message: { Text(pendiente ? (p["cuenta"] == "sí" ? "Al marcarlo pagado se descuenta de la cuenta." : "No se descuenta de la cuenta: ya está en el costo del pedido.") : p["estado"] == "anulado" ? "Está anulado: no cuenta." : p["cuenta"] == "sí" ? "Con cualquiera de las dos, la plata vuelve a la cuenta." : "No cambia la cuenta: ya está en el costo del pedido.") }
        .sheet(isPresented: $cambiar) { NavigationStack { PagoCorregir(p: p).pideOjo() }.environment(store).tint(Tema.bronce).presentationDetents([.medium, .large]) }
    }
}

// ---------- Una venta: cobros, quién debe, reserva y devolución ----------
struct VentaDetalle: View {
    var ref: String
    @Environment(Store.self) var store
    @State private var hoja: String?
    @State private var pregunta: String?

    var body: some View {
        ScrollGuiado {
            if let v = store.ventas.first(where: { $0.id == ref }) {
                let a = store.priv?.acuerdo(ref), us = store.unidades.filter { $0.venta?.id == ref }
                let cobros = (store.priv?.cobros ?? []).filter { $0["venta"] == ref }
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 1).objetivo("venta-detalle").padding(.bottom, -15)
                    Tarjeta {
                        HStack { Text("\(Int(v.cantidad)) × \(v.producto)").font(.title3.weight(.semibold)); Spacer(); Chip(texto: v.estado, color: v.estado == "vendida" ? Tema.verde : v.estado == "reservada" ? Tema.bronce : Tema.gris) }
                        Text("\(F.dia(v.fecha)) · \(v.canal)\((v.ciudad ?? "").isEmpty ? "" : " · \(v.ciudad!)")").font(.caption).foregroundStyle(Tema.gris)
                        Divider().overlay(Tema.linea)
                        fila("Precio", "\(Tapa.bs(v.precio_bs)) c/u · \(Tapa.bs(v.total))")
                        if v.estado == "vendida" { fila("Te pagó", Tapa.bs(v.total - v.falta)) }
                        if (v.comision_bs ?? 0) > 0 { fila("Comisión", "−\(Tapa.bs(v.comision_bs))") }
                        if let g = store.gananciaDe(v) { fila("Ganancia limpia", Tapa.bs(g), g >= 0 ? Tema.verde : Tema.rojo) }
                        if v.falta > 0 { fila("Falta cobrar", Tapa.bs(v.falta), Tema.ambar); ProgressView(value: v.total - v.falta, total: max(v.total, 1)).tint(Tema.verde) }
                    }
                    if v.falta > 0 {
                        Button { hoja = "cobro" } label: { Label("Anotar un cobro", systemImage: "banknote").frame(maxWidth: .infinity).padding(.vertical, 6) }
                            .buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento)
                    }
                    if v.estado == "reservada" {
                        HStack {
                            Button { pregunta = "vendida" } label: { Label("Ya se la llevó", systemImage: "checkmark").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.borderedProminent).tint(Tema.verde)
                            Button { pregunta = "cancelada" } label: { Text("Se cayó").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.rojo)
                        }
                    }
                    if v.falta > 0 || v.estado == "reservada" {
                        Tarjeta(titulo: v.estado == "reservada" ? "Quién la reservó" : "Quién debe", icono: "lock") {
                            if store.privadoListo {
                                Text((a?["quien"] ?? "").ifVacio("Sin anotar")).font(.subheadline.weight(.semibold))
                                Text(Vencimientos.texto(a?["vence"] ?? "", sin: "sin fecha")).font(.caption).foregroundStyle(Tema.gris)
                                Button("Cambiar") { hoja = "acuerdo" }.font(.subheadline.weight(.semibold))
                            } else { Text("Activa el espacio privado para anotar quién y cuándo.").font(.footnote).foregroundStyle(Tema.gris) }
                        }
                    }
                    if !cobros.isEmpty {
                        Tarjeta(titulo: "Cobros", icono: "list.bullet") {
                            ForEach(cobros.reversed(), id: \.self) { c in
                                HStack { VStack(alignment: .leading, spacing: 1) { Text(c["medio"] ?? "").font(.subheadline); Text("\(F.dia(c["fecha"] ?? "")) \(c["hora"] ?? "")\((c["nota"] ?? "").isEmpty ? "" : " · " + c["nota"]!)").font(.caption).foregroundStyle(Tema.gris) }
                                    Spacer(); Text(Tapa.bs(Accion.num(c["monto_bs"] ?? ""))).font(.subheadline.monospacedDigit()).foregroundStyle(Tema.verde)
                                    MenuFila { Button("Anular este cobro", role: .destructive) { _ = store.guardar("cobro anulado: \(F.bs(Accion.num(c["monto_bs"] ?? "")))", .cobroAnular(id: c["id"] ?? "", ref: ref, producto: v.producto, monto: Accion.num(c["monto_bs"] ?? "") ?? 0)) } } }
                            }
                        }
                    }
                    if !us.isEmpty { Tarjeta(titulo: "Unidades", icono: "shippingbox") { ForEach(us) { u in NavigationLink { UnidadFicha(codigo: u.codigo) } label: { FilaUnidad(u: u) }.buttonStyle(.plain) } } }
                    TarjetaCliente(v: v)
                    TarjetaEntrega(v: v).objetivo("venta-entrega")
                    TarjetaGarantia(v: v)
                    TarjetaEvidencias(ref: "venta:\(ref)").objetivo("venta-fotos")
                    Tarjeta(titulo: "Corregir esta venta", icono: "pencil") {
                        Button("Corregir precio, comisión, canal, ciudad o día") { hoja = "corregir" }
                        if v.falta > 0 && v.total - v.falta > 0 { Button("Le perdoné lo que faltaba") { pregunta = "perdonar" } }
                        if v.estado == "vendida" { Button("La devolvió", role: .destructive) { pregunta = "devuelta" }; Button("No se vendió (la anoté por error)", role: .destructive) { pregunta = "error" } }
                        if v.estado == "devuelta" || v.estado == "cancelada" {
                            if store.sePuedeReponer(v) { Button("Me equivoqué: sí se vendió") { cambiar(v, "vendida", nil) }; if v.estado == "cancelada" { Button("Sigue reservada") { cambiar(v, "reservada", nil) } } }
                            else { Text("No se puede volver a poner: esa unidad ya salió en otra venta.").font(.caption).foregroundStyle(Tema.gris) }
                        }
                    }.font(.subheadline).tint(Tema.bronce)
                }.padding(16)
                .sheet(item: Binding(get: { hoja.map { HojaV(id: $0) } }, set: { hoja = $0?.id })) { h in
                    NavigationStack { if h.id == "cobro" { CobroForm(v: v).pideOjo() } else if h.id == "corregir" { VentaCorregir(v: v).pideOjo() } else { AcuerdoForm(v: v, quien: a?["quien"] ?? "", vence: a?["vence"] ?? "") } }
                        .environment(store).tint(Tema.bronce).presentationDetents([.medium, .large])
                }
                .alert(pregunta == "vendida" ? "¿Te pagó todo?" : pregunta == "cancelada" ? "¿La reserva se cayó?" : pregunta == "perdonar" ? "¿Perdonar \(Tapa.bs(v.falta))?" : pregunta == "error" ? "¿Nunca se vendió?" : "¿La devolvió?", isPresented: Binding(get: { pregunta != nil }, set: { if !$0 { pregunta = nil } })) {
                    if pregunta == "vendida" {
                        Button("Sí, pagó \(Tapa.bs(v.total))") { cambiar(v, "vendida", v.total) }
                        Button("Todavía debe") { cambiar(v, "vendida", 0) }
                    } else if pregunta == "perdonar" {
                        Button("Sí, queda pagada") { _ = store.guardar("venta cerrada en \(F.bs(v.total - v.falta))", .ventaEditar(ref: ref, producto: v.producto, cambios: ["precio_bs": Accion.n(((v.total - v.falta) / max(v.cantidad, 1) * 100).rounded() / 100)])) }
                    } else if pregunta == "error" {
                        Button("Sí, quitar la venta", role: .destructive) { cambiar(v, "cancelada", nil) }
                    } else { Button(pregunta == "cancelada" ? "Sí, liberar la unidad" : "Sí, vuelve al stock", role: .destructive) { [p = pregunta] in cambiar(v, p ?? "", nil) } }
                    Button("Volver", role: .cancel) { }
                } message: { Text(pregunta == "vendida" ? "Si te pagó una parte, elige «Todavía debe» y después anota el cobro." : pregunta == "perdonar" ? "El precio de la venta baja a lo que ya te pagó, y tu ganancia también." : pregunta == "devuelta" || pregunta == "error" ? "La venta deja de contar, la plata sale de la cuenta y la unidad vuelve a estar disponible." : "La unidad vuelve a estar disponible.") }
            } else { Vacio(titulo: "No encontré esa venta", texto: "Puede que los datos todavía no se hayan actualizado.", icono: "banknote") }
        }
        .background(Tema.fondo).navigationTitle("Venta").navigationBarTitleDisplayMode(.inline)
    }
    struct HojaV: Identifiable { var id: String }
    func cambiar(_ v: VentaReg, _ e: String, _ pagado: Double?) {
        Task {
            if e == "devuelta" { guard await store.confirmarIdentidad(motivo: "Anotar la devolución") else { return } }
            _ = store.guardar("\(G.corto(v.producto)): \(e)", .ventaEstado(ref: ref, producto: v.producto, estado: e, pagado: pagado))
        }
    }
    func fila(_ a: String, _ b: String, _ c: Color = Tema.texto) -> some View { HStack { Text(a).foregroundStyle(Tema.gris); Spacer(); Text(b).monospacedDigit().foregroundStyle(c) }.font(.subheadline) }
}

struct CobroForm: View {
    var v: VentaReg
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var c = Cobro()
    @State private var monto = ""
    @State private var confirmar = false
    var final: Cobro { var x = c; x.ref = v.id; x.producto = v.producto; x.monto = Accion.num(monto) ?? 0; x.privado = store.privadoListo; return x }
    var vale: Bool { final.monto > 0 && final.monto <= v.falta + 0.01 }
    var body: some View {
        Form {
            Section {
                LabeledContent("Monto (Bs)") { TextField("0", text: $monto).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                Button("Todo lo que falta: \(Tapa.bs(v.falta))") { monto = Accion.n(v.falta) }
                Picker("Cómo pagó", selection: $c.medio) { ForEach(["QR", "Efectivo", "Transferencia", "USDT"], id: \.self) { Text($0).tag($0) } }
                if store.privadoListo { TextField("Nota (opcional)", text: $c.nota) }
            } footer: {
                if final.monto > v.falta + 0.01 { Text("Es más de lo que falta (\(Tapa.bs(v.falta))).").foregroundStyle(Tema.rojo) }
                else if vale { Text("Después de este pago faltan \(Tapa.bs(v.falta - final.monto)).") }
            }
            if vale, let r = store.parecida(.cobro(final)) { Section { Label(r, systemImage: "doc.on.doc").font(.footnote).foregroundStyle(Tema.ambar) } }
        }
        .navigationTitle("Anotar un cobro").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            BotonCerrar()
            ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { if store.parecida(.cobro(final)) != nil { confirmar = true } else if store.registrarCobro(final) { cerrar() } }.disabled(!vale) }
        }
        .alert("Parece repetido", isPresented: $confirmar) { Button("Guardar igual") { if store.registrarCobro(final) { cerrar() } }; Button("Cancelar", role: .cancel) { } } message: { Text(store.parecida(.cobro(final)) ?? "") }
    }
}

struct AcuerdoForm: View {
    var v: VentaReg
    @State var quien: String
    var vence: String
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var conFecha = false
    @State private var dia = Date().addingTimeInterval(7 * 86400)
    var body: some View {
        Form {
            Section { TextField("Nombre", text: $quien); Toggle("Tiene fecha", isOn: $conFecha); if conFecha { DatePicker("Fecha", selection: $dia, displayedComponents: .date) } }
                footer: { Text("Solo queda en el espacio privado. El día que vence, el iPhone te avisa a las 9:00 sin mostrar el nombre.") }
        }
        .navigationTitle("Quién y cuándo").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            BotonCerrar()
            ToolbarItem(placement: .topBarTrailing) { Button("Guardar") {
                if store.guardar("quién y cuándo de una venta", .acuerdo(ref: v.id, quien: quien.trimmingCharacters(in: .whitespaces), vence: conFecha ? F.bo("yyyy-MM-dd", dia) : "", nota: "")) { cerrar() } } }
        }
        .onAppear { if let d = G.d(vence) { conFecha = true; dia = d } }
    }
}

// ---------- Pago o gasto ----------
struct PagoForm: View {
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var p = Pago()
    @State private var otro = ""
    @State private var conFecha = true
    @State private var vence = Date().addingTimeInterval(7 * 86400)
    @State private var confirmar = false
    var final: Pago {
        var x = p
        if p.concepto == "Otro" { x.concepto = otro.trimmingCharacters(in: .whitespaces) }
        x.vence = !p.pagado && conFecha ? F.bo("yyyy-MM-dd", vence) : ""
        x.cuenta = !Pago.yaCuenta(p.concepto)
        return x
    }
    var vale: Bool { store.privadoListo && !final.concepto.isEmpty && (Accion.num(p.monto) ?? 0) > 0 }
    var repetido: String? { vale ? store.parecida(.pago(final)) : nil }
    var body: some View {
        Form {
            if !store.privadoListo { AvisoPrivado().listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            Section {
                Picker("", selection: $p.pagado) { Text("Ya lo pagué").tag(true); Text("Tengo que pagar").tag(false) }.pickerStyle(.segmented)
                Picker("Concepto", selection: $p.concepto) { ForEach(Pago.conceptos, id: \.self) { Text($0).tag($0) } }
                if p.concepto == "Otro" { TextField("¿Qué es?", text: $otro) }
                LabeledContent("Monto (Bs)") { TextField("0", text: $p.monto).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                if !p.pagado { Toggle("Tiene fecha", isOn: $conFecha); if conFecha { DatePicker("Vence el", selection: $vence, displayedComponents: .date) } }
            } footer: {
                Text(Pago.yaCuenta(p.concepto) ? "No se descuenta de la cuenta: esto ya entra en el costo del pedido y se restaría dos veces. Queda anotado para que sepas qué falta pagar." :
                        p.pagado ? "Se descuenta de la cuenta del negocio." : "Se descuenta de la cuenta cuando lo marques pagado.")
            }
            Section { TextField("A quién (opcional, queda en privado)", text: $p.aQuien); TextField("Nota (opcional)", text: $p.nota) }
            if p.concepto == "Otro" { Section { Text("En la parte pública solo se ve el concepto y el monto: no pongas nombres en «¿Qué es?».").font(.footnote).foregroundStyle(Tema.gris) } }
            if let r = repetido { Section { Label(r, systemImage: "doc.on.doc").font(.footnote).foregroundStyle(Tema.ambar) } }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Pago o gasto").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            BotonCerrar()
            ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { if repetido != nil { confirmar = true } else if store.registrarPago(final) { cerrar() } }.disabled(!vale) }
        }
        .alert("Parece repetido", isPresented: $confirmar) { Button("Guardar igual") { if store.registrarPago(final) { cerrar() } }; Button("Cancelar", role: .cancel) { } } message: { Text(repetido ?? "") }
    }
}

// =====================================================================
// Vencimientos: cuántos hay y el aviso del día (sin nombres: se ve en la pantalla bloqueada)
// =====================================================================
enum Vencimientos {
    static func texto(_ f: String, sin: String) -> String {
        guard !f.isEmpty else { return sin }
        let n = G.dias(G.hoy, f)
        return n == 0 ? "vence hoy" : n == 1 ? "vence mañana" : n > 1 ? "vence el \(F.dia(f))" : n == -1 ? "venció ayer" : "venció hace \(-n) días"
    }
    struct Uno { var clave: String; var fecha: String; var titulo: String; var cuerpo: String; var tipo = "venta" }
    @MainActor static func todos(_ s: Store) -> [Uno] {
        guard let p = s.priv else { return [] }
        var out: [Uno] = []
        for v in s.ventas where v.estado == "vendida" { if let e = p.entrega(de: v.id), e["estado"] != "entregada", let f = e["para"], !f.isEmpty { out.append(Uno(clave: "e" + v.id, fecha: f, titulo: "Hoy tienes una entrega", cuerpo: "Entregar \(G.corto(v.producto))")) } }
        for n in p.negos where n.estado == "abierta" && !n.volver.isEmpty { out.append(Uno(clave: n.id, fecha: n.volver, titulo: "Hoy toca escribirle a un interesado", cuerpo: "Escribir al interesado en \(G.corto(n.producto))", tipo: "cliente")) }
        for v in s.ventas where v.falta > 0 || v.estado == "reservada" {
            guard let f = p.acuerdo(v.id)?["vence"], !f.isEmpty else { continue }
            out.append(Uno(clave: v.id, fecha: f, titulo: v.estado == "reservada" ? "Hoy recogen una reserva" : "Hoy te tienen que pagar", cuerpo: "\(G.corto(v.producto)) · \(Tapa.bs(v.estado == "reservada" ? v.total : v.falta))"))
        }
        for x in p.pendientes { if let f = x["vence"], !f.isEmpty { out.append(Uno(clave: x["id"] ?? f, fecha: f, titulo: "Hoy vence un pago", cuerpo: "\(x["concepto"] ?? "") · \(Tapa.bs(Accion.num(x["monto_bs"] ?? "")))")) } }
        return out
    }
    @MainActor static func vencidos(_ s: Store) -> Int { todos(s).filter { $0.fecha <= G.hoy }.count }

    /// un aviso a las 9:00 (hora de Bolivia) del día que vence; se rearman cada vez que llegan datos
    @MainActor static func programar(_ s: Store) async {
        guard !s.practicando else { return }
        let c = UNUserNotificationCenter.current(), l = todos(s).filter { $0.fecha >= G.hoy }
        // informe semanal: todos los domingos a las 20:15, hora de Bolivia
        let s0 = UNMutableNotificationContent(); s0.title = "Tu informe semanal está listo"; s0.body = "Cómo cerró la semana y qué atender."; s0.sound = .default; s0.userInfo = ["tipo": "semana"]
        var dom = DateComponents(); dom.weekday = 1; dom.hour = 20; dom.minute = 15; dom.timeZone = TimeZone(identifier: "America/La_Paz")
        try? await c.add(UNNotificationRequest(identifier: "semana", content: s0, trigger: UNCalendarNotificationTrigger(dateMatching: dom, repeats: true)))
        let viejas = await c.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("vence-") }
        c.removePendingNotificationRequests(withIdentifiers: viejas)
        for x in l.sorted(by: { $0.fecha < $1.fecha }).prefix(30) {
            guard let d = G.d(x.fecha)?.addingTimeInterval(9 * 3600), d > Date() else { continue }
            let n = UNMutableNotificationContent(); n.title = x.titulo; n.body = x.cuerpo; n.sound = .default; n.userInfo = ["tipo": x.tipo]
            var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/La_Paz")!
            var comp = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d); comp.timeZone = cal.timeZone
            try? await c.add(UNNotificationRequest(identifier: "vence-" + x.clave, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comp, repeats: false)))
        }
    }
}

/// en Hoy: lo que vence hoy o ya venció
struct TarjetaVencimientos: View {
    @Environment(Store.self) var store
    var body: some View {
        let l = Vencimientos.todos(store).filter { $0.fecha <= G.sumar(G.hoy, 1) }.sorted { $0.fecha < $1.fecha }
        if !l.isEmpty {
            Button { store.destino = l.allSatisfy { $0.tipo == "cliente" } ? .clientes : .ventas } label: {
                Tarjeta(titulo: "Para hoy y mañana", icono: "calendar.badge.clock") {
                    ForEach(l, id: \.clave) { x in
                        HStack {
                            Text(x.cuerpo).font(.subheadline.weight(.semibold)); Spacer()
                            Text(x.fecha == G.hoy ? "hoy" : x.fecha > G.hoy ? "mañana" : "era el \(F.dia(x.fecha))").font(.caption).foregroundStyle(x.fecha <= G.hoy ? Tema.rojo : Tema.ambar)
                        }
                    }
                }
            }.buttonStyle(.plain)
        }
    }
}

// =====================================================================
// Copias y cambios (ideas 27 y 29)
// =====================================================================
struct CopiasView: View {
    @Environment(Store.self) var store
    @State private var cambios: [GitHub.Cambio] = []
    @State private var error: String?
    @State private var cargando = false
    @State private var archivos: [URL] = []
    @State private var armando = false

    static let publicos = ["ventas.csv", "pedidos.csv", "capital.csv", "seguimiento.csv", "precios-cochabamba.csv", "precios-eeuu.csv", "tipo-cambio.csv", "tiendas-cochabamba.csv", "publicaciones.csv", "plan.csv", "ideas.csv", "necesidades.csv", "memoria-gerente.csv", "vigilar.csv"]

    var body: some View {
        Form {
            Section {
                HStack { Text("Última copia automática"); Spacer(); Text((store.privado?.ultimaCopia ?? "").isEmpty ? "—" : "\(F.dia(store.privado!.ultimaCopia)) \(store.privado!.ultimaCopia.suffix(5))").foregroundStyle(vieja ? Tema.rojo : Tema.gris) }
                if vieja { Label("Hace más de 2 días que no se hace: dile a Claude que la revise.", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Tema.rojo) }
                if archivos.isEmpty {
                    Button { Task { await armar() } } label: { HStack { Label("Preparar una copia para guardar", systemImage: "square.and.arrow.down"); if armando { Spacer(); ProgressView() } } }.disabled(armando || !store.hayClave)
                } else { ShareLink(items: archivos) { Label("Guardar la copia (\(archivos.count) archivos)", systemImage: "square.and.arrow.up") } }
            } header: { Text("Copias de seguridad") } footer: { Text("Todos los días a las 5:00 GitHub guarda una copia de los datos en el espacio privado. También puedes bajar una a Archivos o iCloud; incluye nombres de quien te debe, así que no la compartas.") }
            Section {
                if let error { Text(error).font(.footnote).foregroundStyle(Tema.ambar) }
                if cargando { ProgressView() }
                ForEach(cambios) { c in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: c.repo == "privado" ? "lock.fill" : c.mensaje.hasPrefix("App") ? "iphone" : "person.3").foregroundStyle(Tema.bronce).frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) { Text(c.mensaje).font(.subheadline).lineLimit(3); Text("\(F.bo("dd/MM HH:mm", c.fecha))").font(.caption).foregroundStyle(Tema.gris) }
                    }
                }
            } header: { Text("Últimos cambios") } footer: { Text("Cada cambio queda guardado con su valor anterior. Si algo se borró o se anotó mal, Claude lo puede recuperar.") }
        }
        .navigationTitle("Copias y cambios").navigationBarTitleDisplayMode(.inline)
        .task { await cargar() }.refreshable { await cargar() }
    }
    var vieja: Bool { let u = store.privado?.ultimaCopia ?? ""; return !u.isEmpty && G.dias(u, G.hoy) > 2 }

    func cargar() async {
        guard store.hayClave else { error = "Falta la clave de GitHub (Ajustes)."; return }
        cargando = true; error = nil
        async let a = try? GitHub.cambios(en: .publico)
        async let b = try? GitHub.cambios(en: .privado)
        let pub = await a, priv = await b
        if pub == nil { error = "No pude leer los cambios. Desliza para reintentar." }
        cambios = ((pub ?? []) + (priv ?? [])).filter { !$0.mensaje.hasPrefix("Merge") && !$0.mensaje.hasPrefix("Vivo") }.sorted { $0.fecha > $1.fecha }
        cargando = false
    }
    func armar() async {
        armando = true
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Cargo Brothers \(G.hoy)")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var l: [URL] = [], fallas: [String] = []
        for (r, n) in Self.publicos.map({ (GitHub.Repo.publico, $0) }) + (store.privadoListo ? Privado.archivos.map { (GitHub.Repo.privado, $0) } : []) {
            let u = dir.appendingPathComponent((r == .privado ? "privado-" : "") + n)
            do { try await GitHub.leer(n, en: r).0.write(to: u, atomically: true, encoding: .utf8); l.append(u) } catch { fallas.append(n) }
        }
        armando = false
        // una copia incompleta no sirve: no se ofrece
        if fallas.isEmpty { archivos = l } else { store.aviso = "No se pudo armar la copia: falló \(fallas.joined(separator: ", "))." }
    }
}
