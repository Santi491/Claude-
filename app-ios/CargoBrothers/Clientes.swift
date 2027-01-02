import SwiftUI

// Entrega 4 · Clientes (Santi, 01/01/2027): personas, negociaciones, entregas y caja por responsable.
// TODO vive en el repositorio privado: nombres y teléfonos nunca van al público, ni a la oficina, ni a los mensajes de los commits.

// ---------- lo que se guarda ----------
struct Persona: Codable, Hashable {
    var id = "k" + F.bo("yyMMddHHmmss")
    var nombre = "", contacto = "", ciudad = "Cochabamba", origen = "Marketplace", nota = ""
    static let origenes = ["Marketplace", "WhatsApp", "Grupo de clientes", "Conocido", "Tienda", "Otro"]
    func fila(_ hoy: String, _ hora: String) -> Fila { ["id": id, "fecha": hoy, "hora": hora, "nombre": nombre, "contacto": contacto, "ciudad": ciudad, "origen": origen, "nota": nota] }
}
struct Negociacion: Codable, Hashable {
    var id = "n" + F.bo("yyMMddHHmmss")
    var cliente = "", producto = "", volver = "", nota = ""
    func fila(_ hoy: String, _ hora: String) -> Fila { ["id": id, "fecha": hoy, "hora": hora, "cliente": cliente, "producto": producto, "estado": "abierta", "volver": volver, "nota": nota] }
}
/// un precio dicho en una negociación: por el cliente o por ti
struct OfertaDicha: Codable, Hashable {
    var id = "o" + F.bo("yyMMddHHmmss")
    var negociacion = "", quien = "cliente", nota = ""
    var monto = 0.0
    func fila(_ hoy: String, _ hora: String) -> Fila { ["id": id, "fecha": hoy, "hora": hora, "negociacion": negociacion, "quien": quien, "monto_bs": Accion.n(monto), "nota": nota] }
}
/// un paso de la entrega de una venta (cada cambio es una fila: la última manda)
struct Entrega: Codable, Hashable {
    var id = "e" + F.bo("yyMMddHHmmss")
    var venta = "", estado = "pendiente", para = "", lugar = "", nota = ""
    static let estados = ["pendiente", "preparada", "enviada", "entregada"]
    static let nombres = ["pendiente": "Falta entregar", "preparada": "Preparada", "enviada": "En camino al cliente", "entregada": "Entregada", "problema": "Con problema"]
    func fila(_ hoy: String, _ hora: String) -> Fila { ["id": id, "fecha": hoy, "hora": hora, "venta": venta, "estado": estado, "para": para, "lugar": lugar, "nota": nota] }
}
struct CajaMov: Codable, Hashable, Identifiable {
    var id = "x" + F.bo("yyMMddHHmmss")
    var quien = "", tipo = "recibio", nota = ""
    var monto = 0.0
    static let tipos = [("recibio", "Le di plata"), ("cobro", "Cobró una venta"), ("gasto", "Gastó en el negocio"), ("devolvio", "Me entregó plata")]
    /// + lo que tiene en la mano, − lo que ya justificó o devolvió
    static func signo(_ t: String) -> Double { t == "recibio" || t == "cobro" ? 1 : -1 }
    func fila(_ hoy: String, _ hora: String) -> Fila { ["id": id, "fecha": hoy, "hora": hora, "quien": quien, "tipo": tipo, "monto_bs": Accion.n(monto), "nota": nota] }
}

// ---------- lo recién guardado se ve al instante, antes de que se suba ----------
extension Privado {
    mutating func aplicar(_ p: Pendiente) {
        func poner(_ l: inout [Fila]?, _ f: Fila) { var x = l ?? []; if let i = x.firstIndex(where: { $0["id"] == f["id"] }) { x[i].merge(f) { $1 } } else { x.append(f) }; l = x }
        switch p.op {
        case .persona(let x): poner(&clientes, x.fila(p.hoy, p.hora))
        case .negociacion(let n, let os, let x):
            if let x { poner(&clientes, x.fila(p.hoy, p.hora)) }
            poner(&negociaciones, n.fila(p.hoy, p.hora)); for o in os { poner(&ofertas, o.fila(p.hoy, p.hora)) }
        case .ofertaDicha(let o): poner(&ofertas, o.fila(p.hoy, p.hora))
        case .negociacionEstado(let id, let e, let m, let v): poner(&negociaciones, ["id": id, "estado": e, "motivo": m, "volver": v, "cerrada": e == "abierta" ? "" : p.hoy])
        case .entrega(let e): poner(&entregas, e.fila(p.hoy, p.hora))
        case .evidencia(let e): poner(&evidencias, e.fila(p.hoy, p.hora))
        case .evidenciaQuitar(let id): poner(&evidencias, ["id": id, "estado": "quitada"])
        case .caja(let c): poner(&caja, c.fila(p.hoy, p.hora))
        case .cuentas(let l): for x in l { poner(&cuentas, x.fila(p.hoy, p.hora)) }
        case .ventaCliente(let v, let c): clientesVentas = (clientesVentas ?? []) + [["fecha": p.hoy, "hora": p.hora, "venta": v, "cliente": c]]
        case .venta(let v):
            if let x = v.personaNueva { poner(&clientes, x.fila(p.hoy, p.hora)) }
            for q in v.partes {
                if !v.cliente.isEmpty { clientesVentas = (clientesVentas ?? []) + [["fecha": p.hoy, "hora": p.hora, "venta": q.id, "cliente": v.cliente]] }
                if var e = v.entrega { e.venta = q.id; e.id += "-" + q.id; poner(&entregas, e.fila(p.hoy, p.hora)) }
            }
            if !v.negociacion.isEmpty { poner(&negociaciones, ["id": v.negociacion, "estado": "ganada", "venta": v.id, "cerrada": p.hoy, "volver": ""]) }
        // dinero, garantías y unidades
        case .acuerdo(let r, let q, let v, let n): porCobrar.append(["fecha": p.hoy, "hora": p.hora, "venta": r, "quien": q, "vence": v, "nota": n])
        case .cobro(let c): if c.privado, !cobros.contains(where: { $0["id"] == c.id }) { cobros.append(["id": c.id, "fecha": p.hoy, "hora": p.hora, "venta": c.ref, "monto_bs": Accion.n(c.monto), "medio": c.medio, "nota": c.nota]) }
        case .cobroAnular(let id, _, _, _): cobros.removeAll { $0["id"] == id }
        case .pago(let x): if !pagos.contains(where: { $0["id"] == x.id }) { pagos.append(x.fila(p.hoy, p.hora)) }
        case .pagoEstado(let id, _, _, let e, _): if let i = pagos.firstIndex(where: { $0["id"] == id }) { pagos[i]["estado"] = e; pagos[i]["pagado"] = e == "pagado" ? p.hoy : e == "pendiente" ? "" : pagos[i]["pagado"] }
        case .garantia(let g): poner(&garantias, ["id": g.id, "fecha": p.hoy, "hora": p.hora, "venta": g.venta, "unidades": g.unidades, "hasta": g.hasta, "estado": "vigente", "nota": g.nota])
        case .garantiaEstado(let id, let e, _): poner(&garantias, ["id": id, "estado": e])
        case .movida(let m): for u in m.unidades where !movimientos.contains(where: { $0["id"] == "\(m.id)-\(u)" }) { movimientos.append(["id": "\(m.id)-\(u)", "fecha": p.hoy, "hora": p.hora, "unidad": u, "tipo": m.tipo, "de": m.de, "a": m.a, "responsable": m.responsable, "nota": m.nota]) }
        case .corregir(let c) where c.privado: corregir(c)
        default: break
        }
    }
    mutating func corregir(_ c: Correccion) {
        func f(_ l: inout [Fila]) { l = l.compactMap { d in var d = d; if c.toca(d) { c.aplicar(&d) }; return d["estado"] == Correccion.quitada ? nil : d } }
        func g(_ l: inout [Fila]?) { var x = l ?? []; f(&x); l = x }
        switch c.archivo {
        case "pagos.csv": f(&pagos)
        case "movimientos.csv": f(&movimientos)
        case "cobros.csv": f(&cobros)
        case "garantias.csv": g(&garantias)
        case "clientes.csv": g(&clientes)
        case "negociaciones.csv": g(&negociaciones)
        case "ofertas.csv": g(&ofertas)
        case "entregas.csv": g(&entregas)
        case "caja.csv": g(&caja)
        default: break
        }
    }
    func cliente(de venta: String) -> Fila? { clientesVentas?.last { $0["venta"] == venta }.flatMap { x in clientes?.first { $0["id"] == x["cliente"] } } }
    /// «no hace falta» = se quitó el seguimiento de la entrega
    func entrega(de venta: String) -> Fila? { entregas?.last { $0["venta"] == venta }.flatMap { $0["estado"] == "no hace falta" ? nil : $0 } }
}

/// una negociación con sus precios en orden
struct Nego: Identifiable {
    var f: Fila; var persona: Fila?; var ofertas: [Fila]
    var id: String { f["id"] ?? "" }
    var nombre: String { persona?["nombre"] ?? "Sin nombre" }
    var producto: String { f["producto"] ?? "" }
    var estado: String { f["estado"] ?? "" }
    var volver: String { f["volver"] ?? "" }
    func ultima(_ q: String) -> Double? { ofertas.last { $0["quien"] == q }.flatMap { Accion.num($0["monto_bs"] ?? "") } }
    /// lo más que llegó a ofrecer
    var maximo: Double? { ofertas.filter { $0["quien"] == "cliente" }.compactMap { Accion.num($0["monto_bs"] ?? "") }.max() }
    var color: Color { estado == "ganada" ? Tema.verde : estado == "perdida" ? Tema.gris : Tema.ambar }
    var toca: Bool { estado != "ganada" && !volver.isEmpty && volver <= G.hoy }
}

extension Store {
    /// lo privado con lo que todavía está en la cola
    var priv: Privado? { (privado ?? (practicando ? Privado() : nil)).map { p in (cola + practicaPriv).reduce(into: p) { $0.aplicar($1) } } }
    var negos: [Nego] { priv?.negos ?? [] }
    /// lo que costó la unidad que se vendería ahora
    func costoActual(_ producto: String) -> Double? { unidades.filter { $0.producto == producto && $0.vendible }.sorted { $0.estado == .disponible && $1.estado != .disponible }.first?.costo }
    func piso(_ producto: String) -> Double? { datos?.plan_venta?.first { $0.producto == producto }?.piso }
}
extension Privado {
    var negos: [Nego] {
        let ps = Dictionary((clientes ?? []).map { ($0["id"] ?? "", $0) }, uniquingKeysWith: { _, b in b }), os = Dictionary(grouping: ofertas ?? []) { $0["negociacion"] ?? "" }
        return (negociaciones ?? []).map { Nego(f: $0, persona: ps[$0["cliente"] ?? ""], ofertas: os[$0["id"] ?? ""] ?? []) }.reversed()
    }
}

// =====================================================================
// Negocio → Clientes: las personas (privado) y las tiendas de siempre
// =====================================================================
struct ClientesSeccion: View {
    @AppStorage("clientes_vista") private var vista = "tiendas"
    var body: some View {
        Picker("", selection: $vista) { Text("Personas").tag("personas"); Text("Tiendas").tag("tiendas") }.pickerStyle(.segmented).objetivo("cli-vista", valor: vista)
        if vista == "tiendas" { ClientesView() } else { PersonasView() }
    }
}

struct PersonasView: View {
    @EnvironmentObject var store: Store
    @State private var nueva = false
    @State private var busca = ""
    var body: some View {
        VStack(spacing: 14) {
            AvisoPrivado()
            if store.privadoListo, let p = store.priv {
                let ns = p.negos, abiertas = ns.filter { $0.estado == "abierta" }, perdidas = ns.filter { $0.estado == "perdida" }, hoy = ns.filter(\.toca)
                let ps = (p.clientes ?? []).sorted { ($0["nombre"] ?? "").localizedCaseInsensitiveCompare($1["nombre"] ?? "") == .orderedAscending }
                let compraron = Set((p.clientesVentas ?? []).compactMap { $0["cliente"] })
                Tarjeta {
                    HStack { cifra("\(ps.count)", "personas"); cifra("\(abiertas.count)", "negociando", abiertas.isEmpty ? Tema.texto : Tema.ambar); cifra("\(ps.filter { compraron.contains($0["id"] ?? "") }.count)", "compraron", Tema.verde) }
                    Button { nueva = true } label: { Label("Anotar un interesado", systemImage: "person.badge.plus").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento).objetivo("cli-anotar")
                    Label("Solo tú ves esto: está en tu espacio privado.", systemImage: "lock").font(.caption).foregroundStyle(Tema.gris)
                }.paseo("personas")
                if !hoy.isEmpty { Tarjeta(titulo: "Hoy toca escribirles", icono: "bell") { ForEach(hoy) { fila($0) } } }
                let resto = abiertas.filter { !$0.toca }
                if !resto.isEmpty { Tarjeta(titulo: "Negociando", icono: "bubble.left.and.bubble.right") { ForEach(resto) { n in fila(n).objetivo(n.id == resto.first?.id ? "nego-primera" : "nego-" + n.id) } } }
                LoQueOfrecen(ns: ns)
                if !perdidas.isEmpty {
                    Tarjeta(titulo: "No compraron", icono: "person.fill.xmark") {
                        let g = Dictionary(grouping: perdidas) { ($0.f["motivo"] ?? "").ifVacio("Sin motivo") }.map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
                        ForEach(g, id: \.0) { m, n in BarraFila(nombre: m, partes: [(Double(n), Tema.bronce, "\(n)")], tope: Double(g.first?.1 ?? 1)) }
                        Divider().overlay(Tema.linea)
                        ForEach(perdidas.prefix(8)) { fila($0) }
                    }
                }
                if !ps.isEmpty {
                    Tarjeta(titulo: "Todas las personas", icono: "person.2") {
                        if ps.count > 6 { TextField("Buscar por nombre", text: $busca).textFieldStyle(.roundedBorder).font(.subheadline) }
                        ForEach(ps.filter { busca.isEmpty || ($0["nombre"] ?? "").localizedCaseInsensitiveContains(busca) }, id: \.self) { c in
                            NavigationLink { PersonaFicha(id: c["id"] ?? "") } label: { FilaPersona(c: c, compro: compraron.contains(c["id"] ?? "")) }.buttonStyle(.plain)
                        }
                    }
                } else { Vacio(titulo: "Todavía no hay personas", texto: "Cuando alguien pregunte por un producto, anótalo: te recuerda volver a escribirle y ves cuánto te ofrecen.", icono: "person.2") }
            }
        }
        .sheet(isPresented: $nueva) { NavigationStack { NegociacionForm() }.environmentObject(store).tint(Tema.bronce) }
    }
    func fila(_ n: Nego) -> some View { NavigationLink { NegociacionDetalle(id: n.id) } label: { FilaNego(n: n) }.buttonStyle(.plain) }
}

struct FilaPersona: View {
    var c: Fila; var compro = false
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) { Text(c["nombre"] ?? "").font(.subheadline.weight(.semibold)); Text([c["origen"] ?? "", c["ciudad"] ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(Tema.gris) }
            Spacer(); if compro { Chip(texto: "compró", color: Tema.verde) }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
        }.padding(.vertical, 3).contentShape(Rectangle())
    }
}
struct FilaNego: View {
    var n: Nego; var conNombre = true
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(conNombre ? n.nombre : G.corto(n.producto)).font(.subheadline.weight(.semibold))
                Text([conNombre ? G.corto(n.producto) : "", n.estado == "perdida" ? n.f["motivo"] ?? "" : "", n.estado != "ganada" && !n.volver.isEmpty ? (n.toca ? "toca escribirle" : "escribirle el \(F.dia(n.volver))") : ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(n.toca ? Tema.rojo : Tema.gris)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let o = n.ultima("cliente") { Text("ofrece \(F.bs(o))").font(.subheadline.monospacedDigit()) }
                if let m = n.ultima("yo") { Text("tú \(F.bs(m))").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris) }
                if n.ofertas.isEmpty || !conNombre { Chip(texto: n.estado, color: n.color) }
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
        }.padding(.vertical, 3).contentShape(Rectangle())
    }
}

/// a cuánto te compran de verdad: lo más que ofreció cada persona que todavía no compró
struct LoQueOfrecen: View {
    var ns: [Nego]
    @EnvironmentObject var store: Store
    var body: some View {
        let v = ns.filter { $0.estado != "ganada" && $0.maximo != nil }
        let ps = Array(Set(v.map(\.producto))).sorted()
        if !ps.isEmpty {
            Tarjeta(titulo: "Cuánto te ofrecen", icono: "chart.bar") {
                ForEach(ps, id: \.self) { p in
                    let l = v.filter { $0.producto == p }.sorted { $0.maximo! > $1.maximo! }, piso = store.piso(p), tope = max(l[0].maximo!, piso ?? 0)
                    Text(G.corto(p)).font(.subheadline.weight(.semibold))
                    ForEach(l.prefix(5)) { n in BarraFila(nombre: n.nombre, partes: [(n.maximo!, piso.map { n.maximo! >= $0 } ?? true ? Tema.verde : Tema.ambar, F.bs(n.maximo))], tope: tope) }
                    if let c = store.costoActual(p), let mejor = l[0].maximo {
                        Text("La mejor oferta te deja \(G.signo(mejor - c))\(piso.map { mejor < $0 ? ", \(F.bs($0 - mejor)) bajo tu piso" : "" } ?? "").").font(.caption).foregroundStyle(Tema.gris)
                    }
                }
            }
        }
    }
}

// ---------- la ficha de una persona ----------
struct PersonaFicha: View {
    var id: String
    @EnvironmentObject var store: Store
    @State private var editar = false
    @State private var negociar = false
    @State private var quitar = false
    @Environment(\.dismiss) private var cerrar
    static func digitos(_ s: String) -> String? { let d = s.filter(\.isNumber); return d.count == 8 ? "591" + d : d.count >= 10 ? d : nil }
    var body: some View {
        ScrollView {
            if let p = store.priv, let c = p.clientes?.first(where: { $0["id"] == id }) {
                let refs = Set((p.clientesVentas ?? []).filter { x in x["cliente"] == id && p.cliente(de: x["venta"] ?? "")?["id"] == id }.compactMap { $0["venta"] })
                let vs = store.ventas.filter { refs.contains($0.id) }, ns = p.negos.filter { $0.f["cliente"] == id }
                VStack(alignment: .leading, spacing: 14) {
                    Tarjeta {
                        Text(c["nombre"] ?? "").font(.title2.weight(.semibold))
                        Text([c["origen"] ?? "", c["ciudad"] ?? "", "desde el \(F.dia(c["fecha"] ?? ""))"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(Tema.gris)
                        if !(c["contacto"] ?? "").isEmpty { Text(c["contacto"]!).font(.subheadline).textSelection(.enabled) }
                        if !(c["nota"] ?? "").isEmpty { Text(c["nota"]!).font(.subheadline) }
                        let buenas = vs.filter { $0.estado == "vendida" }
                        if !buenas.isEmpty { HStack { cifra("\(Int(buenas.reduce(0) { $0 + $1.cantidad }))", "compró"); cifra(F.bs(buenas.reduce(0) { $0 + $1.total }), "en total"); cifra(F.bs(buenas.compactMap { store.gananciaDe($0) }.reduce(0, +)), "te dejó", Tema.verde) } }
                        if let d = Self.digitos(c["contacto"] ?? "") {
                            HStack {
                                if let u = URL(string: "https://wa.me/\(d)") { Link(destination: u) { Label("WhatsApp", systemImage: "message").frame(maxWidth: .infinity).padding(.vertical, 4) }.buttonStyle(.bordered) }
                                if let u = URL(string: "tel:+\(d)") { Link(destination: u) { Label("Llamar", systemImage: "phone").frame(maxWidth: .infinity).padding(.vertical, 4) }.buttonStyle(.bordered) }
                            }.font(.subheadline).tint(Tema.bronce)
                        }
                    }
                    Button { negociar = true } label: { Label("Le interesa algo", systemImage: "plus.bubble").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento)
                    if !ns.isEmpty { Tarjeta(titulo: "Negociaciones", icono: "bubble.left.and.bubble.right") { ForEach(ns) { n in NavigationLink { NegociacionDetalle(id: n.id) } label: { FilaNego(n: n, conNombre: false) }.buttonStyle(.plain) } } }
                    if !vs.isEmpty { Tarjeta(titulo: "Sus compras", icono: "bag") { ForEach(vs) { v in NavigationLink { VentaDetalle(ref: v.id) } label: { FilaVenta(v: v, ganancia: store.gananciaDe(v)) }.buttonStyle(.plain) } } }
                }.padding(16)
                .sheet(isPresented: $editar) { NavigationStack { PersonaForm(p: Persona(id: id, nombre: c["nombre"] ?? "", contacto: c["contacto"] ?? "", ciudad: c["ciudad"] ?? "", origen: c["origen"] ?? "", nota: c["nota"] ?? "")) }.environmentObject(store).tint(Tema.bronce) }
                .sheet(isPresented: $negociar) { NavigationStack { NegociacionForm(persona: id) }.environmentObject(store).tint(Tema.bronce) }
            } else { Vacio(titulo: "No encontré a esta persona", texto: "Puede que los datos todavía no se hayan actualizado.", icono: "person") }
        }
        .background(Tema.fondo).navigationTitle("Persona").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu { Button("Editar") { editar = true }; Button("Quitar a esta persona", role: .destructive) { quitar = true } } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Opciones") } }
        .confirmationDialog("¿Quitar a esta persona?", isPresented: $quitar, titleVisibility: .visible) {
            Button("Sí, quitarla", role: .destructive) {
                let n = (store.priv?.negociaciones ?? []).contains { $0["cliente"] == id }
                if store.quitar("clientes.csv", id, "una persona") { if n { store.quitar("negociaciones.csv", id, "sus negociaciones", clave: "cliente") }; cerrar() }
            }
        } message: { Text("También se quitan sus negociaciones. Las ventas que le hiciste quedan, sin su nombre.") }
    }
}

struct CamposPersona: View {
    @Binding var p: Persona
    var body: some View {
        TextField("Nombre", text: $p.nombre).textContentType(.name).objetivo("persona-nombre", valor: p.nombre)
        TextField("Teléfono o contacto (opcional)", text: $p.contacto)
        Picker("De dónde viene", selection: $p.origen) { ForEach(Persona.origenes, id: \.self) { Text($0).tag($0) } }
        Picker("Ciudad", selection: $p.ciudad) { ForEach(Unidades.ciudades, id: \.self) { Text($0).tag($0) } }
    }
}
struct PersonaForm: View {
    @State var p: Persona
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var cerrar
    var body: some View {
        Form { Section { CamposPersona(p: $p); TextField("Nota (qué busca, qué prefiere)", text: $p.nota, axis: .vertical) } footer: { Text("Queda solo en tu espacio privado.") } }
            .navigationTitle("Persona").navigationBarTitleDisplayMode(.inline)
            .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { if store.guardar("datos de una persona", .persona(p)) { cerrar() } }.disabled(p.nombre.trimmingCharacters(in: .whitespaces).isEmpty) } }
    }
}

/// elegir una persona ya anotada o escribir una nueva
struct ElegirPersona: View {
    @Binding var id: String          // "" = nadie, "nueva" = la de abajo
    @Binding var nueva: Persona
    var vacio: String? = nil
    @EnvironmentObject var store: Store
    var body: some View {
        let ps = (store.priv?.clientes ?? []).sorted { ($0["nombre"] ?? "") < ($1["nombre"] ?? "") }
        Picker("Persona", selection: $id) {
            if let vacio { Text(vacio).tag("") }
            Text("Nueva…").tag("nueva")
            ForEach(ps, id: \.self) { Text($0["nombre"] ?? "").tag($0["id"] ?? "") }
        }
        if id == "nueva" {
            CamposPersona(p: $nueva)
            if let x = ps.first(where: { ($0["nombre"] ?? "").localizedCaseInsensitiveCompare(nueva.nombre.trimmingCharacters(in: .whitespaces)) == .orderedSame || (PersonaFicha.digitos(nueva.contacto) != nil && PersonaFicha.digitos($0["contacto"] ?? "") == PersonaFicha.digitos(nueva.contacto)) }), !nueva.nombre.isEmpty {
                Button { id = x["id"] ?? "" } label: { Label("Ya tienes a \(x["nombre"] ?? ""): usar esa", systemImage: "person.fill.checkmark").font(.footnote) }
            }
        }
    }
}

// ---------- una negociación ----------
struct NegociacionForm: View {
    var persona = ""
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var cerrar
    @State private var id = "nueva"
    @State private var nueva = Persona()
    @State private var n = Negociacion()
    @State private var ofrece = ""
    @State private var mio = ""
    @State private var conFecha = true
    @State private var dia = Date().addingTimeInterval(2 * 86400)
    var stock: [String] { Array(Set(store.unidades.filter(\.vendible).map(\.producto))).sorted() }
    var vale: Bool { store.privadoListo && !n.producto.isEmpty && (id == "nueva" ? !nueva.nombre.trimmingCharacters(in: .whitespaces).isEmpty : !id.isEmpty) && [ofrece, mio].allSatisfy { $0.isEmpty || (Accion.num($0) ?? 0) > 0 } }
    var body: some View {
        Form {
            if !store.privadoListo { AvisoPrivado().listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            Section("Quién") { ElegirPersona(id: $id, nueva: $nueva) }
            Section("Qué le interesa") {
                Picker("Producto", selection: $n.producto) {
                    Text("Elegir…").tag("")
                    ForEach(stock, id: \.self) { Text($0).tag($0) }
                    ForEach((store.datos?.vigilar ?? []).map(\.producto).filter { !stock.contains($0) }, id: \.self) { Text("\($0) (por pedido)").tag($0) }
                }.objetivo("nego-producto", valor: n.producto)
                LabeledContent("Le dijiste (Bs)") { TextField("0", text: $mio).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent("Te ofrece (Bs)") { TextField("0", text: $ofrece).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }.objetivo("nego-ofrece", valor: ofrece)
                CuantoDeja(producto: n.producto, precio: Accion.num(ofrece))
            }
            Section { Toggle("Recordarme escribirle", isOn: $conFecha); if conFecha { DatePicker("El", selection: $dia, in: Date()..., displayedComponents: .date) }; TextField("Nota (opcional)", text: $n.nota, axis: .vertical) }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Interesado").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { guardar() }.disabled(!vale) } }
        .onAppear { if !persona.isEmpty { id = persona }; if n.producto.isEmpty, stock.count == 1 { n.producto = stock[0] }; if mio.isEmpty, let p = store.datos?.plan_venta?.first(where: { $0.producto == n.producto })?.precio { mio = Accion.n(p) } }
    }
    func guardar() {
        var x = n; x.cliente = id == "nueva" ? nueva.id : id; x.volver = conFecha ? F.bo("yyyy-MM-dd", dia) : ""
        var os: [OfertaDicha] = []
        if let m = Accion.num(mio) { var o = OfertaDicha(); o.id += "a"; o.negociacion = x.id; o.quien = "yo"; o.monto = m; os.append(o) }
        if let m = Accion.num(ofrece) { var o = OfertaDicha(); o.id += "b"; o.negociacion = x.id; o.monto = m; os.append(o) }
        if store.guardar("interesado en \(G.corto(x.producto))", .negociacion(x, os, id == "nueva" ? nueva : nil)) { cerrar() }
    }
}

/// qué te queda si aceptas ese precio
struct CuantoDeja: View {
    var producto: String; var precio: Double?
    @EnvironmentObject var store: Store
    var body: some View {
        if let p = precio, p > 0, let c = store.costoActual(producto) {
            let piso = store.piso(producto)
            VStack(alignment: .leading, spacing: 3) {
                Text("A ese precio te deja \(G.signo(p - c))").font(.footnote.weight(.semibold)).foregroundStyle(p >= c ? Tema.verde : Tema.rojo)
                if let piso, p < piso { Text("Está \(F.bs(piso - p)) por debajo de tu piso (\(F.bs(piso))).").font(.caption).foregroundStyle(Tema.ambar) }
            }
        }
    }
}

struct NegociacionDetalle: View {
    var id: String
    @EnvironmentObject var store: Store
    @State private var oferta = false
    @State private var vender = false
    @State private var perder = false
    @State private var fecha = false
    @Environment(\.dismiss) private var cerrar
    static let motivos = ["Le pareció caro", "Compró en otro lado", "Dejó de contestar", "Buscaba otra cosa", "Otro motivo"]
    var body: some View {
        ScrollView {
            if let n = store.negos.first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 14) {
                    Tarjeta {
                        HStack { Text(n.nombre).font(.title3.weight(.semibold)); Spacer(); Chip(texto: n.estado, color: n.color) }
                        Text(n.producto).font(.subheadline).foregroundStyle(Tema.gris)
                        HStack { cifra(F.bs(n.ultima("yo")), "tu precio"); cifra(F.bs(n.ultima("cliente")), "te ofrece", Tema.ambar)
                            if let a = n.ultima("yo"), let b = n.ultima("cliente") { cifra(F.bs(max(a - b, 0)), "los separa") } }
                        if n.estado == "abierta" { CuantoDeja(producto: n.producto, precio: n.ultima("cliente")) }
                        if n.estado == "perdida" { Text("No compró: \((n.f["motivo"] ?? "").lowercased())").font(.subheadline) }
                        if !(n.f["nota"] ?? "").isEmpty { Text(n.f["nota"]!).font(.subheadline) }
                        if n.estado != "ganada" { HStack { Text(n.volver.isEmpty ? "Sin recordatorio" : n.toca ? "Hoy toca escribirle" : "Escribirle el \(F.dia(n.volver))").font(.caption).foregroundStyle(n.toca ? Tema.rojo : Tema.gris); Spacer(); Button("Cambiar fecha") { fecha = true }.font(.caption.weight(.semibold)) } }
                    }.objetivo("nego-detalle")
                    if n.estado == "abierta" {
                        Button { oferta = true } label: { Label("Anotar un precio nuevo", systemImage: "plus.bubble").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.borderedProminent).tint(Tema.bronce).foregroundStyle(Tema.sobreAcento)
                        HStack {
                            Button { vender = true } label: { Text("Cerró: vender").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.verde).disabled(store.costoActual(n.producto) == nil)
                            Button { perder = true } label: { Text("No compró").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.rojo)
                        }
                    } else if n.estado == "perdida" {
                        Button { estado(n, "abierta", "") } label: { Text("Volvió a preguntar (abrirla de nuevo)").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.bronce)
                    } else if n.estado == "ganada" {
                        Button { estado(n, "abierta", "") } label: { Text("La venta no se hizo: abrirla de nuevo").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.bordered).tint(Tema.bronce)
                    }
                    Tarjeta(titulo: "Lo que se dijeron", icono: "text.bubble") {
                        if n.ofertas.isEmpty { Text("Todavía no hablaron de precio.").font(.subheadline).foregroundStyle(Tema.gris) }
                        ForEach(n.ofertas, id: \.self) { o in
                            let yo = o["quien"] == "yo"
                            HStack {
                                if yo { Spacer(minLength: 50) }
                                VStack(alignment: yo ? .trailing : .leading, spacing: 2) {
                                    Text(F.bs(Accion.num(o["monto_bs"] ?? ""))).font(.headline.monospacedDigit())
                                    if !(o["nota"] ?? "").isEmpty { Text(o["nota"]!).font(.caption) }
                                    Text("\(yo ? "tú" : "ofreció") · \(F.dia(o["fecha"] ?? "")) \(o["hora"] ?? "")").font(.caption2).foregroundStyle(Tema.gris)
                                }.padding(10).background((yo ? Tema.bronce : Tema.gris).opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                                MenuFila { Button("Quitar este precio (fue un error)", role: .destructive) { store.quitar("ofertas.csv", o["id"] ?? "", "un precio") } }
                                if !yo { Spacer(minLength: 50) }
                            }
                        }
                    }
                    if let c = n.f["cliente"] { NavigationLink { PersonaFicha(id: c) } label: { Tarjeta { HStack { Label("Ver a \(n.nombre)", systemImage: "person").font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").foregroundStyle(Tema.gris) } } }.buttonStyle(.plain) }
                }.padding(16)
                .sheet(isPresented: $oferta) { NavigationStack { OfertaForm(n: n) }.environmentObject(store).tint(Tema.bronce).presentationDetents([.medium, .large]) }
                .sheet(isPresented: $vender) { NavigationStack { VentaForm(nego: n) }.environmentObject(store).tint(Tema.bronce) }
                .sheet(isPresented: $fecha) { NavigationStack { FechaVolver(inicial: n.volver) { estado(n, n.estado, n.f["motivo"] ?? "", $0) } }.tint(Tema.bronce).presentationDetents([.medium, .large]) }
                .confirmationDialog("¿Por qué no compró?", isPresented: $perder, titleVisibility: .visible) { ForEach(Self.motivos, id: \.self) { m in Button(m) { estado(n, "perdida", m, "") } } }
            } else { Vacio(titulo: "No encontré esta negociación", texto: "Puede que los datos todavía no se hayan actualizado.", icono: "bubble.left") }
        }
        .background(Tema.fondo).navigationTitle("Negociación").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu { Button("Quitar (fue un error)", role: .destructive) { if store.quitar("negociaciones.csv", id, "una negociación") { cerrar() } } } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Opciones") } }
    }
    func estado(_ n: Nego, _ e: String, _ m: String, _ v: String? = nil) { _ = store.guardar(e == n.estado ? "recordatorio de una negociación" : "negociación \(e)", .negociacionEstado(id: n.id, estado: e, motivo: m, volver: v ?? n.volver)) }
}

struct FechaVolver: View {
    var inicial: String
    var listo: (String) -> Void
    @Environment(\.dismiss) var cerrar
    @State private var dia = Date().addingTimeInterval(86400)
    var body: some View {
        Form {
            DatePicker("Escribirle el", selection: $dia, in: Date()..., displayedComponents: .date)
            if !inicial.isEmpty { Button("Quitar el recordatorio", role: .destructive) { listo(""); cerrar() } }
        }.navigationTitle("Recordatorio").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { listo(F.bo("yyyy-MM-dd", dia)); cerrar() } } }
        .onAppear { if let d = G.d(inicial), d > Date() { dia = d } }
    }
}

struct OfertaForm: View {
    var n: Nego
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var cerrar
    @State private var o = OfertaDicha()
    @State private var monto = ""
    var body: some View {
        Form {
            Section {
                Picker("", selection: $o.quien) { Text("Me ofreció").tag("cliente"); Text("Le dije").tag("yo") }.pickerStyle(.segmented)
                LabeledContent("Precio (Bs)") { TextField("0", text: $monto).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                CuantoDeja(producto: n.producto, precio: Accion.num(monto))
                TextField("Nota (opcional)", text: $o.nota)
            }
        }.navigationTitle("Precio nuevo").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { var x = o; x.negociacion = n.id; x.monto = Accion.num(monto) ?? 0; if store.guardar("precio anotado: \(F.bs(x.monto))", .ofertaDicha(x)) { cerrar() } }.disabled((Accion.num(monto) ?? 0) <= 0) } }
    }
}

// =====================================================================
// En una venta: quién la compró y cómo va la entrega
// =====================================================================
struct TarjetaCliente: View {
    var v: VentaReg
    @EnvironmentObject var store: Store
    @State private var elegir = false
    var body: some View {
        if store.privadoListo {
            Tarjeta(titulo: "Cliente", icono: "person") {
                if let c = store.priv?.cliente(de: v.id) { HStack { NavigationLink { PersonaFicha(id: c["id"] ?? "") } label: { FilaPersona(c: c) }.buttonStyle(.plain)
                    MenuFila { Button("Cambiar") { elegir = true }; Button("Quitar de esta venta", role: .destructive) { _ = store.guardar("cliente quitado de la venta", .ventaCliente(venta: v.id, cliente: "")) } } } }
                else { HStack { Text("Sin anotar").font(.subheadline).foregroundStyle(Tema.gris); Spacer(); Button("Elegir") { elegir = true }.font(.subheadline.weight(.semibold)) } }
            }.sheet(isPresented: $elegir) { NavigationStack { ClienteDeVenta(v: v) }.environmentObject(store).tint(Tema.bronce) }
        }
    }
}
struct ClienteDeVenta: View {
    var v: VentaReg
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var cerrar
    @State private var id = "nueva"
    @State private var nueva = Persona()
    var body: some View {
        Form { Section { ElegirPersona(id: $id, nueva: $nueva) } footer: { Text("Queda solo en tu espacio privado.") } }
            .navigationTitle("Quién compró").navigationBarTitleDisplayMode(.inline)
            .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") {
                if id == "nueva" { guard store.guardar("datos de una persona", .persona(nueva)) else { return } }
                if store.guardar("cliente de una venta", .ventaCliente(venta: v.id, cliente: id == "nueva" ? nueva.id : id)) { cerrar() }
            }.disabled(id == "nueva" && nueva.nombre.trimmingCharacters(in: .whitespaces).isEmpty) } }
    }
}

struct TarjetaEntrega: View {
    var v: VentaReg
    @EnvironmentObject var store: Store
    @State private var detalle = false
    var body: some View {
        if store.privadoListo, v.estado == "vendida" || v.estado == "reservada" {
            let pasos = (store.priv?.entregas ?? []).filter { $0["venta"] == v.id }, u = pasos.last.flatMap { $0["estado"] == "no hace falta" ? nil : $0 }, e = u?["estado"] ?? ""
            Tarjeta(titulo: "Entrega", icono: "shippingbox.and.arrow.backward") {
                if let u {
                    let i = Entrega.estados.firstIndex(of: e) ?? Entrega.estados.firstIndex(of: pasos.dropLast().last { Entrega.estados.contains($0["estado"] ?? "") }?["estado"] ?? "") ?? 0
                    HStack { Text(Entrega.nombres[e] ?? e).font(.headline).foregroundStyle(e == "problema" ? Tema.rojo : e == "entregada" ? Tema.verde : Tema.texto); Spacer(); if !(u["para"] ?? "").isEmpty, e != "entregada" { Text(Vencimientos.texto(u["para"]!, sin: "").replacingOccurrences(of: "vence", with: "es").replacingOccurrences(of: "venció", with: "era")).font(.caption).foregroundStyle(u["para"]! < G.hoy ? Tema.rojo : Tema.gris) } }
                    Pasos(etapa: i, total: 4)
                    if !(u["lugar"] ?? "").isEmpty { Label(u["lugar"]!, systemImage: "mappin").font(.caption).foregroundStyle(Tema.gris) }
                    if !(u["nota"] ?? "").isEmpty { Text(u["nota"]!).font(.caption).foregroundStyle(Tema.gris) }
                    if e != "entregada" {
                        HStack {
                            Button { mover(u, "entregada") } label: { Text("Ya se lo entregué").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.borderedProminent).tint(Tema.verde)
                            Menu {
                                if e != "preparada" { Button("Está preparada") { mover(u, "preparada") } }
                                if e != "enviada" { Button("Va en camino") { mover(u, "enviada") } }
                                Button("Fecha, lugar o problema…") { detalle = true }
                                Button("No hace falta entregarla", role: .destructive) { mover(u, "no hace falta") }
                            } label: { Text("Otro paso").frame(maxWidth: .infinity).padding(.vertical, 3) }.buttonStyle(.bordered).tint(Tema.bronce)
                        }.font(.subheadline)
                    } else { Button("Todavía no se la entregué") { mover(u, "pendiente") }.font(.subheadline) }
                    if pasos.count > 1 { Text(pasos.map { "\(Entrega.nombres[$0["estado"] ?? ""] ?? "") \(F.dia($0["fecha"] ?? ""))" }.joined(separator: " → ")).font(.caption2).foregroundStyle(Tema.gris) }
                } else {
                    HStack { Text("Sin seguimiento").font(.subheadline).foregroundStyle(Tema.gris); Spacer(); Button("Falta entregarla") { detalle = true }.font(.subheadline.weight(.semibold)) }
                }
            }.sheet(isPresented: $detalle) { NavigationStack { EntregaForm(v: v, antes: u) }.environmentObject(store).tint(Tema.bronce).presentationDetents([.medium, .large]) }
        }
    }
    func mover(_ u: Fila, _ e: String) { var x = Entrega(); x.venta = v.id; x.estado = e; x.para = u["para"] ?? ""; x.lugar = u["lugar"] ?? ""; _ = store.guardar("entrega: \((Entrega.nombres[e] ?? e).lowercased())", .entrega(x)) }
}
struct EntregaForm: View {
    var v: VentaReg; var antes: Fila?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var cerrar
    @State private var e = Entrega()
    @State private var conFecha = true
    @State private var dia = Date()
    var body: some View {
        Form { Section {
            Picker("Estado", selection: $e.estado) { ForEach(Entrega.estados + ["problema"], id: \.self) { Text(Entrega.nombres[$0] ?? $0).tag($0) } }
            Toggle("Tiene fecha", isOn: $conFecha); if conFecha { DatePicker("Entregar el", selection: $dia, displayedComponents: .date) }
            TextField("Lugar (opcional)", text: $e.lugar); TextField(e.estado == "problema" ? "Qué pasó" : "Nota (opcional)", text: $e.nota, axis: .vertical)
        } footer: { Text("El día de la entrega el iPhone te avisa a las 9:00, sin nombre ni lugar.") } }
        .navigationTitle("Entrega").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { var x = e; x.venta = v.id; x.para = conFecha ? F.bo("yyyy-MM-dd", dia) : ""; if store.guardar("entrega: \((Entrega.nombres[x.estado] ?? "").lowercased())", .entrega(x)) { cerrar() } }.disabled(e.estado == "problema" && e.nota.isEmpty) } }
        .onAppear { if let a = antes { e.estado = a["estado"] ?? "pendiente"; e.lugar = a["lugar"] ?? ""; if let d = G.d(a["para"] ?? "") { dia = d } else { conFecha = false } } }
    }
}
/// en Negocio → Ventas: lo vendido que todavía no está en manos del cliente
struct PorEntregar: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let p = store.priv, l = store.ventas.compactMap { v in p?.entrega(de: v.id).map { (v, $0) } }.filter { $0.1["estado"] != "entregada" && ["vendida", "reservada"].contains($0.0.estado) }.sorted { ($0.1["para"] ?? "").ifVacio("9") < ($1.1["para"] ?? "").ifVacio("9") }
        if !l.isEmpty {
            Tarjeta(titulo: "Por entregar", icono: "shippingbox.and.arrow.backward") {
                ForEach(l, id: \.0.id) { v, e in
                    NavigationLink { VentaDetalle(ref: v.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) { Text(p?.cliente(de: v.id)?["nombre"] ?? "\(Int(v.cantidad)) × \(G.corto(v.producto))").font(.subheadline.weight(.semibold)); Text([p?.cliente(de: v.id) == nil ? "" : G.corto(v.producto), (e["para"] ?? "").isEmpty ? "sin fecha" : "para el \(F.dia(e["para"]!))"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(!(e["para"] ?? "").isEmpty && e["para"]! <= G.hoy ? Tema.rojo : Tema.gris) }
                            Spacer(); Chip(texto: Entrega.nombres[e["estado"] ?? ""] ?? "", color: e["estado"] == "problema" ? Tema.rojo : Tema.ambar)
                        }.padding(.vertical, 3).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

// =====================================================================
// Caja por responsable (idea 28): cuánta plata del negocio tiene cada persona y por qué
// =====================================================================
struct CajaResponsables: View {
    @EnvironmentObject var store: Store
    @State private var anotar = false
    static func saldos(_ c: [Fila]) -> [(quien: String, saldo: Double, movs: [Fila])] {
        Dictionary(grouping: c) { ($0["quien"] ?? "").trimmingCharacters(in: .whitespaces) }.map { ($0.key, $0.value.reduce(0) { $0 + CajaMov.signo($1["tipo"] ?? "") * (Accion.num($1["monto_bs"] ?? "") ?? 0) }, $0.value) }.sorted { abs($0.saldo) > abs($1.saldo) }
    }
    var body: some View {
        if store.privadoListo {
            let l = Self.saldos(store.priv?.caja ?? [])
            Tarjeta(titulo: "Plata en manos de otros", icono: "person.badge.key") {
                if l.isEmpty { Text("Si alguien cobra por ti o le das plata para el negocio, anótalo acá y ves cuánto te debe entregar.").font(.subheadline).foregroundStyle(Tema.gris) }
                let vivas = l.filter { abs($0.saldo) >= 1 }, cerradas = l.filter { abs($0.saldo) < 1 }
                ForEach(vivas, id: \.quien) { x in FilaManos(quien: x.quien, saldo: x.saldo, movs: x.movs); Divider().overlay(Tema.linea) }
                if !cerradas.isEmpty { DisclosureGroup("Ya cerradas (\(cerradas.count))") { ForEach(cerradas, id: \.quien) { x in FilaManos(quien: x.quien, saldo: x.saldo, movs: x.movs) } }.font(.subheadline).tint(Tema.gris) }
                Button("Anotar un movimiento") { anotar = true }.font(.subheadline.weight(.semibold))
                Text("Es un control aparte: no cambia tu cuenta ni la ganancia.").font(.caption).foregroundStyle(Tema.gris)
            }.sheet(isPresented: $anotar) { NavigationStack { CajaForm(conocidos: l.map(\.quien)) }.environmentObject(store).tint(Tema.bronce) }
        }
    }
}
struct CajaForm: View {
    var conocidos: [String]
    var inicial: CajaMov? = nil
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var cerrar
    @State private var c = CajaMov()
    @State private var monto = ""
    var body: some View {
        Form { Section {
            TextField("Quién", text: $c.quien)
            if !conocidos.isEmpty && !conocidos.contains(c.quien) { ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(conocidos, id: \.self) { q in Button(q) { c.quien = q }.buttonStyle(.bordered) } } } }
            Picker("Qué pasó", selection: $c.tipo) { ForEach(CajaMov.tipos, id: \.0) { Text($0.1).tag($0.0) } }
            LabeledContent("Monto (Bs)") { TextField("0", text: $monto).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            TextField("Nota (opcional)", text: $c.nota)
        } footer: { Text("Si lo que gastó es un gasto del negocio, anótalo también en «Pago o gasto» para que baje de la cuenta.") } }
        .navigationTitle("Plata en manos de otros").navigationBarTitleDisplayMode(.inline)
        .onAppear { if let i = inicial, c.quien.isEmpty { c = i } }
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { var x = c; x.quien = c.quien.trimmingCharacters(in: .whitespaces); x.monto = Accion.num(monto) ?? 0; if store.guardar("caja: \(F.bs(x.monto))", .caja(x)) { cerrar() } }.disabled(c.quien.trimmingCharacters(in: .whitespaces).isEmpty || (Accion.num(monto) ?? 0) <= 0) } }
    }
}
