import SwiftUI

/// las secciones de una pestaña: se recuerda cuál quedó abierta y un aviso puede abrir una
struct Secciones: View {
    var tab: Int
    var nombres: [String]
    var globos: [Int: Int]
    @ObservedObject private var guia = Guia.shared
    init(tab: Int, nombres: [String], globos: [Int: Int] = [:]) { self.tab = tab; self.nombres = nombres; self.globos = globos }
    @Environment(Store.self) var store
    var body: some View {
        ScrollViewReader { px in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(nombres.indices, id: \.self) { i in
                        let on = (store.seccion[tab] ?? 0) == i
                        Button { withAnimation(.snappy) { store.seccion[tab] = i }; UISelectionFeedbackGenerator().selectionChanged() } label: {
                            HStack(spacing: 6) {
                                Text(nombres[i])
                                if let n = globos[i], n > 0 { Text("\(n)").font(.caption2.weight(.bold)).padding(.horizontal, 6).padding(.vertical, 2).background(Tema.rojo, in: Capsule()).foregroundStyle(.white) }
                            }
                            .font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 9)
                            .background(on ? Tema.bronce : Tema.tarjeta, in: Capsule()).foregroundStyle(on ? Tema.sobreAcento : Tema.texto)
                            .overlay(Capsule().stroke(Tema.linea))
                        }.buttonStyle(.plain).objetivo("sec-\(tab)-\(i)", id: false).id(i).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }.padding(.vertical, 2)
            }
            .onAppear { px.scrollTo(store.seccion[tab] ?? 0) }
            .task(id: "\(guia.leccion ?? -1)-\(guia.n)") { if case .seccion(tab, let j)? = guia.paso?.donde { withAnimation { px.scrollTo(j) } } }
            .onChange(of: store.seccion[tab]) { _, v in withAnimation { px.scrollTo(v ?? 0) } }
        }
    }
}

struct EquipoTab: View {
    @Environment(Store.self) var store
    var body: some View { if store.seccion[4] == 1 { DecidirView() } else if store.seccion[4] == 2 { ControlView() } else { EquipoView() } }
    static func secciones(_ s: Store) -> some View {
        Secciones(tab: 4, nombres: ["Equipo", "Decidir", "Control"], globos: [1: s.datos.map { $0.decidir.filter { s.enviadas[$0.id] == nil }.count } ?? 0, 2: s.hallazgos.filter { $0.gravedad == "alta" && !(UserDefaults.standard.string(forKey: "auditor_vistos") ?? "").contains($0.id) }.count])
    }
}

// =====================================================================
// Pestaña Inventario: cada unidad y cada pedido
// =====================================================================
struct InventarioTab: View {
    @Environment(Store.self) var store
    @State private var mover = false
    var body: some View {
        Pantalla(titulo: "Inventario") {
            Secciones(tab: 2, nombres: ["Unidades", "Pedidos", "Garantías", "Proveedores"])
            if store.seccion[2] == 1 { PedidosLista(); ComprasCanceladas() } else if store.seccion[2] == 2 { GarantiasLista() } else if store.seccion[2] == 3 { ProveedoresLista() } else { UnidadesLista(mover: $mover) }
        } barra: {
            Button { mover = true } label: { Image(systemName: "arrow.left.arrow.right.circle") }.accessibilityLabel("Anotar un movimiento")
        }
        .sheet(isPresented: $mover) { NavigationStack { MovidaForm() }.environment(store).tint(Tema.bronce) }
    }
}

struct UnidadesLista: View {
    @Environment(Store.self) var store
    @Binding var mover: Bool
    @State private var filtro: EstadoUnidad?
    var body: some View {
        let us = store.unidades
        let quedan = us.filter { $0.estado != .vendida }
        if us.isEmpty {
            Vacio(titulo: "Sin unidades todavía", texto: "Cuando registres una compra, cada unidad aparece acá con su código.", icono: "shippingbox")
        } else {
            Tarjeta(titulo: "Lo que tienes", icono: "shippingbox") {
                HStack {
                    cifra("\(quedan.count)", "sin vender")
                    cifra(Tapa.bs(quedan.reduce(0) { $0 + ($1.costo ?? 0) }), "a lo que costó")
                    cifra("\(us.count - quedan.count)", "vendidas", Tema.verde)
                }
                if !quedan.isEmpty {
                    let lugares = Dictionary(grouping: quedan, by: \.lugar).sorted { $0.value.count > $1.value.count }
                    ForEach(lugares, id: \.key) { l, x in
                        HStack { Image(systemName: "mappin.circle.fill").foregroundStyle(Tema.bronce); Text(l.prefix(1).uppercased() + l.dropFirst()).font(.subheadline); Spacer(); Text("\(x.count)").font(.subheadline.monospacedDigit().weight(.semibold)) }
                    }
                }
            }.paseo("unidades")
            AvisoPrivado()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    chip("Sin vender", nil, quedan.count)
                    ForEach(EstadoUnidad.allCases) { e in let n = us.filter { $0.estado == e }.count; if n > 0 { chip(e.plural, e, n) } }
                }
            }
            let vis = filtro.map { f in us.filter { $0.estado == f } } ?? quedan
            if vis.isEmpty { Vacio(titulo: "Nada por acá", texto: "No hay unidades en este estado.", icono: "tray") }
            ForEach(Array(Set(vis.map(\.producto))).sorted(), id: \.self) { p in
                Tarjeta(titulo: p, icono: "cpu") {
                    ForEach(vis.filter { $0.producto == p }) { u in
                        NavigationLink { UnidadFicha(codigo: u.codigo) } label: { FilaUnidad(u: u) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
    func chip(_ t: String, _ e: EstadoUnidad?, _ n: Int) -> some View {
        Button { withAnimation(.snappy) { filtro = e } } label: {
            Text("\(t) \(n)").font(.footnote.weight(.semibold)).padding(.horizontal, 11).padding(.vertical, 7)
                .background(filtro == e ? (e?.color ?? Tema.bronce).opacity(0.25) : Tema.tarjeta, in: Capsule())
                .foregroundStyle(Tema.texto).overlay(Capsule().stroke(filtro == e ? (e?.color ?? Tema.bronce) : Tema.linea))
        }.buttonStyle(.plain)
    }
}

struct FilaUnidad: View {
    var u: Unidad
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: u.estado.icono).foregroundStyle(u.estado.color).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(u.codigo).font(.subheadline.weight(.semibold).monospaced())
                Text(u.lugar.prefix(1).uppercased() + u.lugar.dropFirst()).font(.caption).foregroundStyle(Tema.gris).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let g = u.ganancia { Text("\(g >= 0 ? "+" : "−")\(Tapa.bs(abs(g)))").font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(g >= 0 ? Tema.verde : Tema.rojo) }
                else { Text(Tapa.bs(u.costo)).font(.subheadline.monospacedDigit()) }
                Text(u.estado.nombre).font(.caption).foregroundStyle(u.estado.color)
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
        }.padding(.vertical, 3).contentShape(Rectangle())
    }
}

/// la ficha de una unidad: costo, dónde está, qué le pasó y qué dejó
struct UnidadFicha: View {
    var codigo: String
    @Environment(Store.self) var store
    @State private var mover = false
    @State private var vender = false

    struct Hito: Identifiable { var cuando: String; var titulo: String; var detalle: String; var icono: String; var color: Color; var mov = ""; let id = UUID() }
    func hitos(_ u: Unidad) -> [Hito] {
        var h = [Hito(cuando: u.pedido.fecha_compra, titulo: "Compra", detalle: "\(Tapa.bs(u.costo)) · pedido \(u.pedido.id)", icono: "cart", color: Tema.ambar)]
        h += u.pedido.eventos.map { Hito(cuando: "\($0.fecha) \($0.hora)", titulo: $0.lugar, detalle: $0.evento, icono: "shippingbox", color: Tema.bronce) }
        h += u.movs.map { m in
            let t = ["recibida": "Recibida en \(m["a"] ?? "")", "traslado": "Sale de \(m["de"] ?? "") a \(m["a"] ?? "")", "falla": "Con falla", "reparada": "Ya está bien", "nota": "Nota"][m["tipo"] ?? ""] ?? (m["tipo"] ?? "")
            let costo = Accion.num(m["costo_bs"] ?? "")
            let d = [m["responsable"] ?? "", costo.map { Tapa.bs($0) } ?? "", m["nota"] ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
            return Hito(cuando: "\(m["fecha"] ?? "") \(m["hora"] ?? "")", titulo: t, detalle: d, icono: m["tipo"] == "falla" ? "exclamationmark.triangle" : "arrow.left.arrow.right", color: m["tipo"] == "falla" ? Tema.rojo : Tema.bronce, mov: m["id"] ?? "")
        }
        if let v = u.venta { h.append(Hito(cuando: v.fecha + " 99", titulo: v.estado == "vendida" ? "Vendida" : "Reservada", detalle: "\(Tapa.bs(v.precio_bs)) por \(v.canal)", icono: "banknote", color: Tema.verde)) }
        return h.sorted { $0.cuando < $1.cuando }
    }

    var body: some View {
        ScrollView {
            if let u = store.unidades.first(where: { $0.codigo == codigo }) {
                VStack(alignment: .leading, spacing: 14) {
                    Tarjeta {
                        HStack { Text(u.codigo).font(.title2.weight(.bold).monospaced()); Spacer(); Chip(texto: u.estado.nombre, color: u.estado.color) }
                        Text(u.producto).font(.headline)
                        Label(u.lugar.prefix(1).uppercased() + u.lugar.dropFirst(), systemImage: "mappin.and.ellipse").font(.subheadline).foregroundStyle(Tema.gris)
                        Divider().overlay(Tema.linea)
                        HStack {
                            cifra(Tapa.bs(u.costo), "costó")
                            if let v = u.venta { cifra(Tapa.bs(v.precio_bs), v.estado == "vendida" ? "se vendió" : "reservada a") }
                            if let g = u.ganancia { cifra(Tapa.bs(g), "dejó limpio", g >= 0 ? Tema.verde : Tema.rojo) }
                            else { cifra("\(G.dias(u.pedido.fecha_compra, G.hoy))", "días desde la compra") }
                        }
                    }
                    if u.estado != .vendida {
                        HStack(spacing: 10) {
                            if u.vendible { Button { vender = true } label: { Label("Vender", systemImage: "banknote").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento) }
                            Button { mover = true } label: { Label("Anotar algo", systemImage: "square.and.pencil").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.bronce)
                        }
                    }
                    if u.estado == .fallada { Button { store.anotarUnidad(u, "reparada") } label: { Label("Ya está bien", systemImage: "checkmark").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.borderedProminent).tint(Tema.verde) }
                    if u.estado == .camino, u.movs.last(where: { ["traslado", "recibida"].contains($0["tipo"] ?? "") })?["tipo"] == "traslado" {
                        Button { store.anotarUnidad(u, "recibida") } label: { Label("Ya llegó", systemImage: "checkmark").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.borderedProminent).tint(Tema.verde)
                    }
                    if let v = u.venta {
                        NavigationLink { VentaDetalle(ref: v.id) } label: { Tarjeta { HStack { Label("Ver la venta", systemImage: "doc.text").font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").foregroundStyle(Tema.gris) } } }.buttonStyle(.plain)
                    }
                    TarjetaEvidencias(ref: "unidad:\(codigo)")
                    Tarjeta(titulo: "Su historia", icono: "clock") {
                        ForEach(hitos(u).reversed()) { x in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: x.icono).foregroundStyle(x.color).frame(width: 22)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(alignment: .top) { Text(Tapa.t(x.titulo)).font(.subheadline.weight(.semibold)); Spacer(); Text(F.dia(x.cuando)).font(.caption).foregroundStyle(Tema.gris) }
                                    if !x.detalle.isEmpty { Text(Tapa.t(x.detalle)).font(.caption).foregroundStyle(Tema.gris) }
                                }
                                if !x.mov.isEmpty { MenuFila { Button("Quitar (fue un error)", role: .destructive) { store.quitar("movimientos.csv", x.mov, "un movimiento de \(codigo)") } } }
                            }.padding(.vertical, 2)
                        }
                        if u.movs.contains(where: { (Accion.num($0["costo_bs"] ?? "") ?? 0) > 0 }) { Text("Si quitas un traslado que costó plata, anula también el gasto en Negocio → Ventas.").font(.caption).foregroundStyle(Tema.gris) }
                    }
                }.padding(16)
                .sheet(isPresented: $mover) { NavigationStack { MovidaForm(inicial: [codigo]) }.environment(store).tint(Tema.bronce) }
                .sheet(isPresented: $vender) { NavigationStack { VentaForm(unidad: codigo) }.environment(store).tint(Tema.bronce) }
            } else { Vacio(titulo: "No encontré \(codigo)", texto: "Puede que los datos todavía no se hayan actualizado.", icono: "shippingbox") }
        }
        .background(Tema.fondo).navigationTitle("Unidad").navigationBarTitleDisplayMode(.inline)
    }
}

// ---------- Anotar qué pasó con una o más unidades ----------
struct MovidaForm: View {
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    var inicial: [String] = []
    @State private var m = Movida()
    @State private var elegidas: Set<String> = []
    @State private var ciudad = "Cochabamba"

    static let tipos = [("recibida", "La recibieron"), ("traslado", "Sale a otra ciudad"), ("falla", "Tiene una falla"), ("reparada", "Ya está bien"), ("nota", "Solo una nota")]
    var conCiudad: Bool { m.tipo == "recibida" || m.tipo == "traslado" }
    var lista: [Unidad] { store.unidades.filter { $0.estado != .vendida && (m.tipo != "reparada" || $0.estado == .fallada) } }
    var falta: String? {
        if !store.privadoListo { return "Primero activa el espacio privado." }
        if elegidas.isEmpty { return "Elige al menos una unidad." }
        if m.tipo == "falla" && m.nota.trimmingCharacters(in: .whitespaces).isEmpty { return "Escribe qué falla tiene." }
        if m.tipo == "nota" && m.nota.trimmingCharacters(in: .whitespaces).isEmpty { return "Escribe la nota." }
        if !m.costo.isEmpty && (Accion.num(m.costo) ?? -1) < 0 { return "El costo no es un número." }
        return nil
    }

    var body: some View {
        Form {
            if !store.privadoListo { AvisoPrivado().listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            Section("¿Qué pasó?") {
                Picker("Qué pasó", selection: $m.tipo) { ForEach(Self.tipos, id: \.0) { Text($0.1).tag($0.0) } }
                if conCiudad {
                    Picker(m.tipo == "recibida" ? "En" : "Hacia", selection: $ciudad) { ForEach(Unidades.ciudades, id: \.self) { Text($0).tag($0) } }
                }
            }
            Section("¿Cuáles?") {
                if lista.isEmpty { Text(m.tipo == "reparada" ? "No hay unidades con falla." : "No hay unidades sin vender.").foregroundStyle(Tema.gris) }
                ForEach(lista) { u in
                    Button { if elegidas.contains(u.codigo) { elegidas.remove(u.codigo) } else { elegidas.insert(u.codigo) } } label: {
                        HStack {
                            Image(systemName: elegidas.contains(u.codigo) ? "checkmark.circle.fill" : "circle").foregroundStyle(elegidas.contains(u.codigo) ? Tema.bronce : Tema.gris)
                            VStack(alignment: .leading, spacing: 1) { Text("\(u.codigo) · \(G.corto(u.producto))").foregroundStyle(Tema.texto); Text(u.lugar).font(.caption).foregroundStyle(Tema.gris) }
                        }
                    }
                }
            }
            Section {
                if conCiudad { TextField(m.tipo == "recibida" ? "Quién la tiene (opcional)" : "Quién la lleva (opcional)", text: $m.responsable) }
                if m.tipo == "traslado" { LabeledContent("Costo del envío (Bs)") { TextField("0", text: $m.costo).keyboardType(.decimalPad).multilineTextAlignment(.trailing) } }
                TextField(m.tipo == "falla" ? "Qué falla tiene" : m.tipo == "nota" ? "Nota" : "Nota (opcional)", text: $m.nota, axis: .vertical)
            } header: { Text("Detalles") } footer: {
                Text(m.tipo == "falla" ? "Deja de aparecer como disponible para vender." : m.tipo == "traslado" ? "Queda en camino hasta que anotes que la recibieron. El costo se descuenta de la cuenta." : "Esto se guarda en el espacio privado.")
            }
        }
        .navigationTitle("Anotar un movimiento").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button("Cerrar") { cerrar() } }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Guardar") {
                    if let falta { store.aviso = falta.hasPrefix("Falta") ? falta : "Falta algo: \(falta)"; return }
                    var x = m
                    x.unidades = lista.map(\.codigo).filter(elegidas.contains)
                    x.a = conCiudad ? ciudad : ""
                    if m.tipo != "traslado" { x.costo = "" }
                    if m.tipo == "traslado" { x.de = Array(Set(lista.filter { elegidas.contains($0.codigo) }.map(\.ciudad).filter { !$0.isEmpty })).sorted().joined(separator: " y ") }
                    if store.registrarMovida(x) { cerrar() }
                }.disabled(falta != nil)
            }
        }
        .onAppear { if elegidas.isEmpty { elegidas = Set(inicial) } }
        .onChange(of: m.tipo) { _, _ in elegidas = elegidas.intersection(lista.map(\.codigo)) }
    }
}
