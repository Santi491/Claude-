import SwiftUI

// Cerrar, corregir y anular (Santi, 01/01/2027): todo lo que se anota en la app se puede dar por terminado, corregir o quitar.
// Nada se borra de los archivos: la fila queda con estado «quitada» y deja de mostrarse y de contar.

struct Correccion: Codable, Hashable {
    static let quitada = "quitada"
    var archivo: String
    var privado = true
    /// columna que identifica la fila; "#" = número de fila (ideas y necesidades)
    var clave = "id"
    var valor: String
    /// solo si la fila todavía está así
    var si: [String: String] = [:]
    var cambios: [String: String]
    /// se suma a la columna de notas
    var nota = "", columnaNota = "nota"
    var mensaje = "corrección", actividad = ""
    /// para verlo al instante en lo público
    var marca: String?

    func toca(_ d: [String: String]) -> Bool { d[clave] == valor && si.allSatisfy { d[$0.key] == $0.value } }
    func aplicar(_ d: inout [String: String]) {
        d.merge(cambios) { $1 }
        if !nota.isEmpty, !(d[columnaNota] ?? "").contains(nota) { d[columnaNota] = ((d[columnaNota] ?? "") + " " + nota).trimmingCharacters(in: .whitespaces) }
    }
    func en(_ t: String) throws -> String {
        var csv = try CSV(t)
        for c in cambios.keys.sorted() { csv = try csv.conColumna(c) }
        func es(_ i: Int, _ d: [String: String]) -> Bool { clave == "#" ? String(i + 1) == valor : d[clave] == valor }
        let (n, k) = csv.cambiar(donde: { i, d in es(i, d) && si.allSatisfy { d[$0.key] == $0.value } }) { aplicar(&$0) }
        if k > 0 { return n }
        // ya estaba hecho (reintento)
        if csv.registros.enumerated().contains(where: { i, r in let d = csv.dic(r); return es(i, d) && cambios.allSatisfy { d[$0.key] == $0.value } }) { return t }
        throw GitHubError.datos("eso ya había cambiado: actualiza y mira de nuevo")
    }
}

extension Store {
    /// quita algo del espacio privado (queda en el archivo, marcado)
    @discardableResult func quitar(_ archivo: String, _ id: String, _ que: String, clave: String = "id") -> Bool {
        guardar("quitado: \(que)", .corregir(Correccion(archivo: archivo, clave: clave, valor: id, cambios: ["estado": Correccion.quitada], mensaje: "quita \(archivo)")))
    }
    @discardableResult func corregirPedido(_ p: Pedido, _ titulo: String, _ cambios: [String: String], nota: String, actividad: String, marca: String? = nil) -> Bool {
        let f = F.bo("dd/MM HH:mm")
        return guardar(titulo, .corregir(Correccion(archivo: p.id.hasPrefix("prueba") ? "pedidos-prueba.csv" : "pedidos.csv", privado: false, valor: p.id, cambios: cambios,
                                                   nota: "\(nota) (Santi, app, \(f)).", columnaNota: "notas", mensaje: titulo, actividad: "\(p.id) (\(p.producto)): \(actividad)", marca: marca)))
    }
    /// unidades libres para volver a poner una venta que se había dado de baja
    func sePuedeReponer(_ v: VentaReg) -> Bool {
        let libres = unidades.filter { $0.producto == v.producto && $0.vendible }
        return v.codigos.isEmpty ? libres.count >= Int(v.cantidad) : v.codigos.allSatisfy { c in libres.contains { $0.codigo == c } }
    }
    func incidencia(_ p: Pedido) -> String { marcas["inc-" + p.id] ?? p.incidencia ?? "" }
    func probado(_ p: Pedido) -> Bool { marcas["prob-" + p.id].map { $0 == "sí" } ?? p.probado ?? false }
}

/// los tres puntitos de una fila
struct MenuFila<C: View>: View {
    @ViewBuilder var c: () -> C
    var body: some View {
        Menu { c() } label: { Image(systemName: "ellipsis").font(.subheadline).foregroundStyle(Tema.gris).frame(width: 34, height: 34).contentShape(Rectangle()) }
            .accessibilityLabel("Opciones")
    }
}

// ---------- plata en manos de otros: devolver, cobrar una parte, anular ----------
struct FilaManos: View {
    var quien: String; var saldo: Double; var movs: [Fila]
    @Environment(Store.self) var store
    @State private var abierto = false
    @State private var hoja: CajaMov?
    var cero: Bool { abs(saldo) < 1 }
    func anotar(_ tipo: String, _ nota: String) { var m = CajaMov(); m.quien = quien; m.tipo = tipo; m.monto = (abs(saldo) * 100).rounded() / 100; m.nota = nota; _ = store.guardar("\(quien): cuenta cerrada", .caja(m)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.snappy) { abierto.toggle() } } label: {
                HStack {
                    Text(quien).font(.subheadline.weight(.semibold)).foregroundStyle(Tema.texto); Spacer()
                    Text(cero ? "a mano" : saldo > 0 ? "tiene \(Tapa.bs(saldo))" : "le debes \(Tapa.bs(-saldo))").font(.subheadline.monospacedDigit()).foregroundStyle(cero ? Tema.verde : Tema.ambar)
                    Image(systemName: abierto ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Tema.gris)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if saldo >= 1 {
                HStack {
                    Button { anotar("devolvio", "Devolvió todo") } label: { Text("Me devolvió todo").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.borderedProminent).tint(Tema.verde)
                    Menu {
                        Button("Me devolvió una parte…") { abrir("devolvio") }
                        Button("La gastó en el negocio…") { abrir("gasto") }
                        Button("Le di más plata…") { abrir("recibio") }
                        Button("Cobró otra venta…") { abrir("cobro") }
                    } label: { Text("Otra cosa").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.bordered).tint(Tema.bronce)
                }.font(.subheadline)
            } else if saldo <= -1 {
                Button { anotar("recibio", "Le pagué lo que puso de más") } label: { Text("Ya le pagué").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.borderedProminent).tint(Tema.verde).font(.subheadline)
            }
            if abierto {
                ForEach(movs.reversed(), id: \.self) { m in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) { Text(CajaMov.tipos.first { $0.0 == m["tipo"] }?.1 ?? ""); Text([F.dia(m["fecha"] ?? ""), m["nota"] ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(Tema.gris) }
                        Spacer(); Text(Tapa.signo(CajaMov.signo(m["tipo"] ?? "") * (Accion.num(m["monto_bs"] ?? "") ?? 0))).monospacedDigit()
                        MenuFila { Button("Quitar (fue un error)", role: .destructive) { store.quitar("caja.csv", m["id"] ?? "", "un movimiento de \(quien)") } }
                    }.font(.caption)
                }
            }
        }
        .sheet(item: $hoja) { m in NavigationStack { CajaForm(conocidos: [], inicial: m) }.environment(store).tint(Tema.bronce) }
    }
    func abrir(_ t: String) { var m = CajaMov(); m.quien = quien; m.tipo = t; hoja = m }
}

// ---------- corregir una venta ----------
struct VentaCorregir: View {
    var v: VentaReg
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var precio = ""
    @State private var comision = ""
    @State private var canal = ""
    @State private var ciudad = ""
    @State private var dia = Date()
    @State private var listo = false
    var cambios: [String: String] {
        var c: [String: String] = [:]
        if let p = Accion.num(precio), p != v.precio_bs { c["precio_bs"] = Accion.n(p) }
        if let x = Accion.num(comision.isEmpty ? "0" : comision), x != (v.comision_bs ?? 0) { c["comision_bs"] = Accion.n(x) }
        if canal != v.canal { c["canal"] = canal }
        if ciudad != (v.ciudad ?? "") { c["ciudad"] = ciudad }
        let f = F.bo("yyyy-MM-dd", dia); if f != v.fecha { c["fecha"] = f }
        return c
    }
    var vale: Bool { (Accion.num(precio) ?? 0) > 0 && (Accion.num(comision.isEmpty ? "0" : comision) ?? -1) >= 0 && !cambios.isEmpty }
    var body: some View {
        Form {
            Section("\(Int(v.cantidad)) × \(v.producto)") {
                LabeledContent("Precio c/u (Bs)") { TextField("0", text: $precio).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent("Comisión (Bs)") { TextField("0", text: $comision).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                Picker("Canal", selection: $canal) { ForEach(Array(Set(["Marketplace", "WhatsApp", "Tienda", "Conocido", "Otro", v.canal])).sorted(), id: \.self) { Text($0).tag($0) } }
                Picker("Ciudad", selection: $ciudad) { Text("Sin anotar").tag(""); ForEach(Unidades.ciudades, id: \.self) { Text($0).tag($0) } }
                DatePicker("Día", selection: $dia, in: ...Date(), displayedComponents: .date)
            }
            if cambios["precio_bs"] != nil { Section { Text(v.falta < 0.01 ? "Estaba pagada: al cambiar el precio, la cuenta se ajusta por la diferencia." : "Lo que ya te pagó queda igual; cambia lo que falta.").font(.footnote).foregroundStyle(Tema.gris) } }
        }
        .navigationTitle("Corregir la venta").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { if store.guardar("venta corregida: \(G.corto(v.producto))", .ventaEditar(ref: v.id, producto: v.producto, cambios: cambios)) { cerrar() } }.disabled(!vale) } }
        .onAppear { guard !listo else { return }; listo = true; precio = Accion.n(v.precio_bs ?? 0); comision = Accion.n(v.comision_bs ?? 0); canal = v.canal; ciudad = v.ciudad ?? ""; dia = G.d(v.fecha) ?? Date() }
    }
}

// ---------- corregir algo por pagar ----------
struct PagoCorregir: View {
    var p: Fila
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var monto = ""
    @State private var quien = ""
    @State private var conFecha = false
    @State private var dia = Date()
    @State private var listo = false
    var body: some View {
        Form { Section(p["concepto"] ?? "") {
            LabeledContent("Monto (Bs)") { TextField("0", text: $monto).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            TextField("A quién (opcional)", text: $quien)
            Toggle("Tiene fecha", isOn: $conFecha); if conFecha { DatePicker("Vence el", selection: $dia, displayedComponents: .date) }
        } }
        .navigationTitle("Cambiar el pago").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") {
            let c = Correccion(archivo: "pagos.csv", valor: p["id"] ?? "", si: ["estado": "pendiente"], cambios: ["monto_bs": Accion.n(Accion.num(monto) ?? 0), "a_quien": quien, "vence": conFecha ? F.bo("yyyy-MM-dd", dia) : ""], mensaje: "pago corregido")
            if store.guardar("pago corregido", .corregir(c)) { cerrar() }
        }.disabled((Accion.num(monto) ?? 0) <= 0) } }
        .onAppear { guard !listo else { return }; listo = true; monto = p["monto_bs"] ?? ""; quien = p["a_quien"] ?? ""; if let d = G.d(p["vence"] ?? "") { conFecha = true; dia = d } }
    }
}

// ---------- una compra: corregirla, cancelarla, pausarla, problemas y prueba ----------
struct CompraCorregir: View {
    var p: Pedido
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var precio = ""
    @State private var envio = ""
    @State private var tc = ""
    @State private var cantidad = 1
    @State private var courier = ""
    @State private var listo = false
    /// no se puede bajar de las que ya salieron
    var minimo: Int { max(1, store.unidades.filter { $0.pedido.id == p.id && $0.venta != nil }.count) }
    var cambios: [String: String] {
        var c: [String: String] = [:]
        if let x = Accion.num(precio), x != p.usd { c["precio_usd"] = Accion.n(x) }
        if envio.isEmpty { if p.envio_usd != nil { c["envio_usd"] = "" } } else if let x = Accion.num(envio), x != p.envio_usd { c["envio_usd"] = Accion.n(x) }
        if let x = Accion.num(tc), x != p.tc { c["tc"] = Accion.n(x) }
        if cantidad != p.cantidad { c["cantidad"] = String(cantidad) }
        if courier != (p.courier ?? "") { c["courier"] = courier }
        return c
    }
    var costo: Double? { guard let a = Accion.num(precio), let t = Accion.num(tc) else { return nil }; return (a + (Accion.num(envio) ?? 0)) * t }
    var vale: Bool { (Accion.num(precio) ?? 0) > 0 && (Accion.num(tc) ?? 0) > 0 && (envio.isEmpty || (Accion.num(envio) ?? -1) >= 0) && !cambios.isEmpty }
    var body: some View {
        Form {
            Section(p.producto) {
                Stepper("Cantidad: \(cantidad)", value: $cantidad, in: minimo...max(minimo, 50))
                LabeledContent("Precio c/u (USD)") { TextField("0", text: $precio).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent("Envío c/u (USD)") { TextField("sin dato", text: $envio).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent("Dólar que pagaste (Bs)") { TextField("0", text: $tc).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                TextField("Courier", text: $courier)
            }
            Section { if let costo { LabeledContent("Cada uno te costó", value: F.bs(costo)) } } footer: { Text("Cambia el costo, la ganancia y la cuenta. Si el saldo de tu banco ya estaba bien, cuádralo después en «¿Dónde está tu plata?».") }
        }
        .navigationTitle("Corregir la compra").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") {
            let que = cambios.keys.sorted().map { "\($0.replacingOccurrences(of: "_usd", with: "")) \(cambios[$0]!.ifVacio("sin dato"))" }.joined(separator: ", ")
            if store.corregirPedido(p, "compra corregida: \(G.corto(p.producto))", cambios, nota: "Compra corregida: \(que)", actividad: "compra corregida (\(que))") { cerrar() }
        }.disabled(!vale) } }
        .onAppear { guard !listo else { return }; listo = true; precio = p.usd.map(Accion.n) ?? ""; envio = p.envio_usd.map(Accion.n) ?? ""; tc = p.tc.map(Accion.n) ?? ""; cantidad = p.cantidad; courier = p.courier ?? "" }
    }
}

struct AccionesPedido: View {
    var p: Pedido
    @Environment(Store.self) var store
    @State private var hoja: String?
    @State private var cancelar = false
    struct H: Identifiable { var id: String }
    var body: some View {
        let inc = store.incidencia(p), us = store.unidades.filter { $0.pedido.id == p.id }, enPausa = store.marcas["pausa-" + p.id].map { $0 == "sí" } ?? (p.pausa != nil)
        VStack(alignment: .leading, spacing: 14) {
            if !inc.isEmpty {
                Tarjeta(titulo: "Problema abierto", icono: "exclamationmark.triangle") {
                    Text(inc).font(.subheadline)
                    Button { store.corregirPedido(p, "problema resuelto", ["incidencia": ""], nota: "Problema resuelto: \(inc)", actividad: "problema resuelto", marca: "inc-" + p.id) } label: { Text("Ya se resolvió").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.borderedProminent).tint(Tema.verde).font(.subheadline)
                }
            }
            if let r = p.reclamo_hasta, !r.isEmpty, !p.esPrueba { TarjetaProbado(p: p, hasta: r) }
            Tarjeta(titulo: "Corregir este pedido", icono: "pencil") {
                boton("Corregir la compra (precio, envío, dólar, cantidad)", "dollarsign.arrow.circlepath") { hoja = "compra" }
                boton("La etapa está mal", "arrow.uturn.backward") { hoja = "etapa" }
                if !p.entregado {
                    boton(enPausa ? "Terminar la pausa: sigue su camino" : "Ponerlo en pausa (por ejemplo, estás de viaje)", enPausa ? "play.circle" : "pause.circle") {
                        let ids = (store.datos?.pedidos ?? []).filter { $0.producto == p.producto && $0.fecha_compra == p.fecha_compra && $0.estado == p.estado }.map(\.id)
                        if store.guardar(enPausa ? "pausa terminada" : "pedido en pausa", .pausa(pedidos: ids, producto: p.producto, abrir: !enPausa)) { for i in ids { store.marcas["pausa-" + i] = enPausa ? "no" : "sí" } }
                    }
                }
                if store.marcas["borr-" + p.id] != nil { Text("Cancelada: se está actualizando.").font(.footnote).foregroundStyle(Tema.gris) }
                else if us.allSatisfy({ $0.venta == nil }) { boton("La compra se canceló o te devolvieron la plata", "xmark.circle", Tema.rojo) { cancelar = true } }
            }
        }
        .sheet(item: Binding(get: { hoja.map { H(id: $0) } }, set: { hoja = $0?.id })) { h in NavigationStack { if h.id == "compra" { CompraCorregir(p: p).pideOjo() } else { EtapaCorregir(p: p) } }.environment(store).tint(Tema.bronce) }
        .alert("¿Cancelar esta compra?", isPresented: $cancelar) {
            Button("Sí, se canceló", role: .destructive) { Task {
                guard await store.confirmarIdentidad(motivo: "Cancelar la compra") else { return }
                store.corregirPedido(p, "compra cancelada: \(G.corto(p.producto))", ["estado": "cancelado"], nota: "Compra cancelada; estaba: \(p.estado)", actividad: "compra cancelada", marca: "borr-" + p.id)
            } }
            Button("Volver", role: .cancel) { }
        } message: { Text("Deja de contar en tu inventario y la plata vuelve a la cuenta. La puedes recuperar en Inventario → Pedidos.") }
    }
    func boton(_ t: String, _ i: String, _ c: Color = Tema.texto, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { HStack(spacing: 10) { Image(systemName: i).foregroundStyle(c == Tema.rojo ? c : Tema.bronce).frame(width: 24); Text(t).foregroundStyle(c).multilineTextAlignment(.leading); Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris) }.font(.subheadline).padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}

/// el plazo de eBay de un pedido: probado, reclamo abierto o todavía nada
struct TarjetaProbado: View {
    var p: Pedido; var hasta: String
    @Environment(Store.self) var store
    var body: some View {
        let q = G.dias(G.hoy, hasta), ok = store.probado(p)
        if ok || q >= 0 {
            Tarjeta(titulo: "Plazo para reclamarle a eBay", icono: "shield.lefthalf.filled") {
                Text(ok ? "Lo probaste y está bien." : q == 0 ? "Vence hoy" : "Quedan \(q) días (hasta el \(F.dia(hasta)))").font(.subheadline.weight(.semibold)).foregroundStyle(ok ? Tema.verde : q <= 10 ? Tema.rojo : Tema.texto)
                BotonesProbado(ps: [p])
            }
        }
    }
}
struct BotonesProbado: View {
    var ps: [Pedido]
    @Environment(Store.self) var store
    var body: some View {
        let ok = ps.allSatisfy { store.probado($0) }
        HStack {
            if ok { Button("Todavía no lo probé") { marcar(false) }.foregroundStyle(Tema.gris) }
            else {
                Button { marcar(true) } label: { Text("Ya lo probé: está bien").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.borderedProminent).tint(Tema.verde)
                if ps.contains(where: { !store.incidencia($0).contains("Reclamo a eBay") }) {
                    Button { for p in ps { let a = store.incidencia(p); store.corregirPedido(p, "reclamo a eBay anotado", ["incidencia": (a.isEmpty ? "" : a + "; ") + "Reclamo a eBay abierto el \(F.dia(G.hoy))"], nota: "Santi le reclamó a eBay", actividad: "reclamo a eBay abierto", marca: "inc-" + p.id) } } label: { Text("Ya le reclamé").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.bordered).tint(Tema.rojo)
                }
            }
        }.font(.subheadline)
    }
    func marcar(_ si: Bool) { Self.marcar(ps, si, store) }
    @MainActor static func marcar(_ ps: [Pedido], _ si: Bool, _ store: Store) { for p in ps { if store.corregirPedido(p, si ? "probado: está bien" : "falta probarlo", [:], nota: si ? "Probado: está bien" : "Sin probar todavía", actividad: si ? "probado, está bien" : "falta probarlo") { store.marcas["prob-" + p.id] = si ? "sí" : "no" } } }
}

struct EtapaCorregir: View {
    var p: Pedido
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var todo = true
    var body: some View {
        Form {
            Section { ForEach(Array(p.etapas.enumerated()), id: \.offset) { i, e in
                Button { Task { guard await store.confirmarIdentidad(motivo: "Corregir la etapa") else { return }; if await store.cambiarEtapa(p, a: e, todoElPaquete: todo) { cerrar() } } } label: {
                    HStack { Text(e.prefix(1).uppercased() + e.dropFirst()).foregroundStyle(i == p.etapa ? Tema.gris : Tema.texto); Spacer(); if i == p.etapa { Chip(texto: "ahora", color: Tema.bronce) } }
                }.disabled(i == p.etapa)
            } } header: { Text("¿En qué etapa está de verdad?") } footer: { Text("Si vuelve atrás, los avisos de más dejan de contar en el mapa y en los días de viaje.") }
            if store.totalUnidades(p) > p.cantidad { Section { Toggle("Todo el paquete", isOn: $todo) } }
        }.navigationTitle("Corregir la etapa").navigationBarTitleDisplayMode(.inline).toolbar { BotonCerrar() }
    }
}

/// las compras que se cancelaron, para recuperarlas si fue un error
struct ComprasCanceladas: View {
    @Environment(Store.self) var store
    var body: some View {
        let l = (store.datos?.cancelados ?? []).filter { store.marcas["canc-" + $0.id] == nil }
        if !l.isEmpty { Tarjeta(titulo: "Compras canceladas", icono: "xmark.circle") { ForEach(l) { c in
            HStack { VStack(alignment: .leading, spacing: 2) { Text("\(c.cantidad) × \(G.corto(c.producto))").font(.subheadline.weight(.semibold)); Text("\(c.id) · comprada el \(F.dia(c.fecha))").font(.caption).foregroundStyle(Tema.gris) }; Spacer()
                Button("Recuperar") { _ = store.guardar("compra recuperada", .corregir(Correccion(archivo: "pedidos.csv", privado: false, valor: c.id, cambios: ["estado": c.antes.ifVacio("comprado")], nota: "Compra recuperada (Santi, app, \(F.bo("dd/MM HH:mm"))).", columnaNota: "notas", mensaje: "compra recuperada", actividad: "\(c.id) (\(c.producto)): compra recuperada", marca: "canc-" + c.id))) }.buttonStyle(.bordered).tint(Tema.bronce).font(.subheadline) }
        } } }
    }
}

// =====================================================================
// Lo que tienes abierto: todo lo que espera un cierre, en un solo lugar y con su botón
// =====================================================================
struct Abierto: Identifiable {
    enum Destino { case venta(String), nego(String), unidad(String), pedido(Pedido), manos, nada }
    var id: String, grupo: String, icono: String, titulo: String, detalle: String
    var fecha = "", destino = Destino.nada
    var boton = "", confirma = ""
    var hacer: (@MainActor () -> Void)?

    @MainActor static func todos(_ s: Store) -> [Abierto] {
        var l: [Abierto] = []
        let p = s.priv
        for v in s.ventas {
            let n = p?.cliente(de: v.id)?["nombre"] ?? p?.acuerdo(v.id)?["quien"] ?? "", que = "\(Int(v.cantidad)) × \(G.corto(v.producto))"
            if v.falta > 0 { l.append(.init(id: "d" + v.id, grupo: "Te deben", icono: "tray.and.arrow.down", titulo: n.ifVacio(que), detalle: Tapa.bs(v.falta), fecha: p?.acuerdo(v.id)?["vence"] ?? "", destino: .venta(v.id), boton: "Ya pagó") {
                var c = Cobro(); c.ref = v.id; c.producto = v.producto; c.monto = v.falta; c.privado = s.privadoListo; c.medio = "Sin anotar"; _ = s.registrarCobro(c) }) }
            if v.estado == "reservada" { l.append(.init(id: "r" + v.id, grupo: "Reservadas", icono: "bookmark", titulo: n.ifVacio(que), detalle: Tapa.bs(v.total), fecha: p?.acuerdo(v.id)?["vence"] ?? "", destino: .venta(v.id))) }
            if ["vendida", "reservada"].contains(v.estado), let e = p?.entrega(de: v.id), e["estado"] != "entregada" { l.append(.init(id: "e" + v.id, grupo: "Por entregar", icono: "shippingbox.and.arrow.backward", titulo: n.ifVacio(que), detalle: Entrega.nombres[e["estado"] ?? ""] ?? "", fecha: e["para"] ?? "", destino: .venta(v.id), boton: "Entregado") {
                var x = Entrega(); x.venta = v.id; x.estado = "entregada"; x.para = e["para"] ?? ""; x.lugar = e["lugar"] ?? ""; _ = s.guardar("entrega: entregada", .entrega(x)) }) }
        }
        for x in p?.pendientes ?? [] { let m = Accion.num(x["monto_bs"] ?? "") ?? 0, c = x["concepto"] ?? ""
            l.append(.init(id: "p" + (x["id"] ?? ""), grupo: "Tienes que pagar", icono: "tray.and.arrow.up", titulo: c, detalle: Tapa.bs(m), fecha: x["vence"] ?? "", boton: "Ya pagué") { _ = s.guardar("pagado: \(c) \(F.bs(m))", .pagoEstado(id: x["id"] ?? "", concepto: c, monto: m, estado: "pagado", cuenta: x["cuenta"] == "sí")) }) }
        for c in CajaResponsables.saldos(p?.caja ?? []) where abs(c.saldo) >= 1 {
            l.append(.init(id: "c" + c.quien, grupo: "Plata en manos de otros", icono: "person.badge.key", titulo: c.quien, detalle: c.saldo > 0 ? "tiene \(Tapa.bs(c.saldo))" : "le debes \(Tapa.bs(-c.saldo))", destino: .manos, boton: c.saldo > 0 ? "Me devolvió" : "Le pagué", confirma: c.saldo > 0 ? "Me devolvió todo" : "Ya le pagué") {
                var m = CajaMov(); m.quien = c.quien; m.tipo = c.saldo > 0 ? "devolvio" : "recibio"; m.monto = (abs(c.saldo) * 100).rounded() / 100; m.nota = c.saldo > 0 ? "Devolvió todo" : "Le pagué lo que puso de más"; _ = s.guardar("\(c.quien): cuenta cerrada", .caja(m)) }) }
        for n in p?.negos ?? [] where n.estado == "abierta" { l.append(.init(id: n.id, grupo: "Negociando", icono: "bubble.left.and.bubble.right", titulo: n.nombre, detalle: G.corto(n.producto), fecha: n.volver, destino: .nego(n.id))) }
        for u in s.unidades where u.venta == nil {
            if u.estado == .fallada { l.append(.init(id: "f" + u.codigo, grupo: "Con falla", icono: "exclamationmark.triangle", titulo: G.corto(u.producto), detalle: u.codigo, destino: .unidad(u.codigo), boton: "Ya está bien") { s.anotarUnidad(u, "reparada") }) }
            else if u.estado == .camino, u.movs.last(where: { ["traslado", "recibida"].contains($0["tipo"] ?? "") })?["tipo"] == "traslado" { l.append(.init(id: "t" + u.codigo, grupo: "De una ciudad a otra", icono: "truck.box", titulo: G.corto(u.producto), detalle: u.lugar, destino: .unidad(u.codigo), boton: "Ya llegó") { s.anotarUnidad(u, "recibida") }) }
        }
        for g in p?.garantias ?? [] where g["estado"] == "reclamo" { if let v = s.ventas.first(where: { $0.id == g["venta"] }) { l.append(.init(id: g["id"] ?? "", grupo: "Te reclamaron la garantía", icono: "checkmark.shield", titulo: G.corto(v.producto), detalle: "garantía hasta el \(F.dia(g["hasta"] ?? ""))", destino: .venta(v.id), boton: "Resuelto") { _ = s.guardar("garantía: resuelta", .garantiaEstado(id: g["id"] ?? "", estado: "resuelta", nota: "")) }) } }
        for x in s.datos?.reales ?? [] {
            let inc = s.incidencia(x), quedan = s.unidades.filter { $0.pedido.id == x.id && $0.venta?.estado != "vendida" }.count, que = "\(quedan) × \(G.corto(x.producto))"
            if !inc.isEmpty { l.append(.init(id: "i" + x.id, grupo: "Problemas con un pedido", icono: "exclamationmark.bubble", titulo: que, detalle: inc, destino: .pedido(x), boton: "Resuelto") { s.corregirPedido(x, "problema resuelto", ["incidencia": ""], nota: "Problema resuelto: \(inc)", actividad: "problema resuelto", marca: "inc-" + x.id) }) }
            if let r = x.reclamo_hasta, !r.isEmpty, r >= G.hoy, quedan > 0, !s.probado(x) { l.append(.init(id: "q" + x.id, grupo: "Falta probar", icono: "shield.lefthalf.filled", titulo: que, detalle: "eBay acepta reclamos hasta el \(F.dia(r))", destino: .pedido(x), boton: "Está bien", confirma: "Ya lo probé: está bien") { BotonesProbado.marcar([x], true, s) }) }
            if s.marcas["pausa-" + x.id].map({ $0 == "sí" }) ?? (x.pausa != nil), !x.entregado { l.append(.init(id: "z" + x.id, grupo: "En pausa", icono: "pause.circle", titulo: que, detalle: "desde el \(F.dia(x.pausa?.desde ?? G.hoy))", destino: .pedido(x), boton: "Seguir") { if s.guardar("pausa terminada", .pausa(pedidos: [x.id], producto: x.producto, abrir: false)) { s.marcas["pausa-" + x.id] = "no" } }) }
        }
        return l
    }
}

extension Store {
    /// la unidad llegó a donde iba, o ya está bien
    func anotarUnidad(_ u: Unidad, _ tipo: String) {
        var m = Movida(); m.unidades = [u.codigo]; m.tipo = tipo
        if tipo == "recibida" { m.a = u.movs.last { $0["tipo"] == "traslado" }?["a"] ?? "Cochabamba" }
        _ = registrarMovida(m)
    }
}

/// en Hoy: cuántas cosas están abiertas
struct TarjetaAbierto: View {
    @Environment(Store.self) var store
    var body: some View {
        let l = Abierto.todos(store), tarde = l.filter { !$0.fecha.isEmpty && $0.fecha < G.hoy }.count
        if !l.isEmpty {
            NavigationLink { AbiertoView() } label: {
                Tarjeta { HStack {
                    Image(systemName: "tray.full").font(.title3).foregroundStyle(Tema.bronce)
                    VStack(alignment: .leading, spacing: 2) { Text("Lo que tienes abierto").font(.headline); Text(tarde > 0 ? "\(l.count) cosas por cerrar, \(tarde) con la fecha pasada" : l.count == 1 ? "1 cosa por cerrar" : "\(l.count) cosas por cerrar").font(.caption).foregroundStyle(tarde > 0 ? Tema.rojo : Tema.gris) }
                    Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
                } }
            }.buttonStyle(.plain)
        }
    }
}

struct AbiertoView: View {
    @Environment(Store.self) var store
    @State private var preguntar: Abierto?
    var body: some View {
        let l = Abierto.todos(store)
        let grupos = l.reduce(into: [String]()) { if !$0.contains($1.grupo) { $0.append($1.grupo) } }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                AvisoPrivado()
                if l.isEmpty { Vacio(titulo: "Todo cerrado", texto: "No tienes nada pendiente de cobrar, pagar, entregar ni resolver.", icono: "checkmark.seal") }
                ForEach(grupos, id: \.self) { g in
                    let xs = l.filter { $0.grupo == g }
                    Tarjeta(titulo: g, icono: xs[0].icono) { ForEach(xs) { fila($0) } }
                }
                if !l.isEmpty { Text("Toca el nombre para ver el detalle y las demás opciones. Si te equivocas, «Deshacer» aparece 5 segundos.").font(.caption).foregroundStyle(Tema.gris) }
            }.padding(16)
        }
        .background(Tema.fondo).navigationTitle("Lo que tienes abierto").navigationBarTitleDisplayMode(.inline)
        .alert(preguntar?.titulo ?? "", isPresented: Binding(get: { preguntar != nil }, set: { if !$0 { preguntar = nil } }), presenting: preguntar) { x in
            Button(x.confirma.ifVacio(x.boton)) { x.hacer?() }
            Button("Cancelar", role: .cancel) { }
        } message: { Text($0.detalle) }
    }
    func fila(_ x: Abierto) -> some View {
        HStack {
            Group {
                switch x.destino {
                case .venta(let r): NavigationLink { VentaDetalle(ref: r) } label: { texto(x, true) }
                case .nego(let i): NavigationLink { NegociacionDetalle(id: i) } label: { texto(x, true) }
                case .unidad(let c): NavigationLink { UnidadFicha(codigo: c) } label: { texto(x, true) }
                case .pedido(let p): NavigationLink { PedidoDetalle(pedido: p) } label: { texto(x, true) }
                case .manos: NavigationLink { ScrollView { CajaResponsables().padding(16) }.background(Tema.fondo).navigationTitle("Plata en manos de otros").navigationBarTitleDisplayMode(.inline) } label: { texto(x, true) }
                case .nada: texto(x, false)
                }
            }.buttonStyle(.plain)
            if x.hacer != nil { Button(x.boton) { preguntar = x }.buttonStyle(.bordered).tint(Tema.verde).font(.subheadline) }
        }.padding(.vertical, 2)
    }
    func texto(_ x: Abierto, _ flecha: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(x.titulo).font(.subheadline.weight(.semibold)).foregroundStyle(Tema.texto)
                Text([x.detalle, x.fecha.isEmpty ? "" : x.fecha < G.hoy ? "era el \(F.dia(x.fecha))" : x.fecha == G.hoy ? "hoy" : "el \(F.dia(x.fecha))"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(!x.fecha.isEmpty && x.fecha <= G.hoy ? Tema.rojo : Tema.gris).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 6); if flecha { Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris) }
        }.contentShape(Rectangle())
    }
}
