import SwiftUI
import Charts

// Entrega 3 · Compras (Santi, 01/01/2027): "¿Lo compro?", comparador de vendedores de eBay, simulador de capital, proveedores,
// pedidos incompletos, reposición y comparación entre compras. Nada de esto compra: solo calcula y anota.

// =====================================================================
// La cuenta: la misma regla del Analista y del cazador
// =====================================================================
enum Decidir3 {
    enum Resp { case si, espera, no
        var texto: String { self == .si ? "Sí, conviene" : self == .espera ? "Espera" : "No lo compres" }
        var color: Color { self == .si ? Tema.verde : self == .espera ? Tema.ambar : Tema.rojo }
        var icono: String { self == .si ? "checkmark.seal.fill" : self == .espera ? "hourglass" : "xmark.octagon.fill" }
    }
    static let gananciaGrande = 700.0, meta = 0.15   // comparar.GANANCIA_GRANDE y cazador.MARGEN_META

    /// analista.analizar: traer si aguanta el peor caso o deja Bs 700 por unidad, con 2 tiendas recientes
    static func respuesta(_ c: Calculo, tiendas: Int) -> (Resp, String) {
        guard let g = c.gananciaUnidad, let m = c.margen, let p = c.peor else { return (.espera, "falta el precio de Cochabamba: sin eso no se sabe") }
        let grande = g >= gananciaGrande
        if !grande && (g / c.costoBs < 0.10 || m < 0.05) { return (.no, g < 0 ? "perderías \(F.bs(-g)) por unidad" : "deja muy poco: \(F.bs(g)) por unidad") }
        if (grande || p >= 0.05) && tiendas >= 2 { return (.si, p >= 0.05 ? "aguanta hasta el peor caso" : "deja \(F.bs(g)) por unidad; ojo, en el peor caso casi no queda nada") }
        if tiendas < 2 { return (.espera, "falta confirmar el precio de acá: \(tiendas == 0 ? "ninguna tienda" : "una sola tienda") en 14 días") }
        return (.espera, "si algo sale mal, casi no queda ganancia")
    }

    /// lo máximo a pagar en eBay (con envío) para que deje 15 % o Bs 700 por unidad: igual que cazador.topes
    static func maximo(peso: Double, cant: Int, tc: Double, mediana: Double?, real: Double?, k: Constantes) -> Double? {
        guard mediana != nil else { return nil }
        func alcanza(_ u: Double) -> Bool {
            let c = Calculo.hacer(usd: u, envio: 0, peso: peso, cant: cant, tc: tc, mediana: mediana, real: real, k: k)
            return (c.margen ?? -1) >= meta || (c.gananciaUnidad ?? -1) >= gananciaGrande
        }
        guard alcanza(1) else { return nil }
        var lo = 0.0, hi = 20000.0
        for _ in 0..<40 { let m = (lo + hi) / 2; if alcanza(m) { lo = m } else { hi = m } }
        return lo.rounded(.down)
    }

    /// tiendas de acá con precio en los últimos 14 días
    static func tiendas(_ d: Datos, _ p: String) -> Int {
        Set((d.locales?[p] ?? []).filter { $0.cuenta && $0.bs != nil && G.dias($0.fecha, G.hoy) <= 14 }.map(\.vendedor)).count
    }
    /// qué parte de lo calculado se ganó de verdad en las compras que ya tienen ventas
    static func acierto(_ d: Datos) -> (parte: Double, compras: Int)? {
        var esp = 0.0, real = 0.0, n = 0
        for c in d.compras where c.nVendidas > 0 {
            guard let g = c.ganancia, let v = d.estadisticas?.estimado.first(where: { x in c.pedidos.contains { $0.id == x.pedido } })?.venta else { continue }
            let e = v - c.invertido / Double(max(c.unidades, 1)); guard e > 0 else { continue }
            esp += e * Double(c.nVendidas); real += g; n += 1
        }
        return n > 0 && esp > 0 ? (real / esp, n) : nil
    }
}

// =====================================================================
// ¿Lo compro?
// =====================================================================
struct LoCompro: View {
    var incrustada = false
    @Environment(Store.self) var store
    @State private var producto: String
    @State private var usd: String
    @State private var envio: String
    @State private var cant = 2
    @State private var tc = ""
    @State private var mediana = ""
    @State private var peso = "350"
    @State private var registrar = false
    @State private var preguntar = false
    @FocusState private var foco: Bool
    var link: String

    init(producto: String = "", usd: Double? = nil, envio: Double? = nil, link: String = "", incrustada: Bool = false) {
        self.incrustada = incrustada; self.link = link
        _producto = State(initialValue: producto)
        _usd = State(initialValue: usd.map(Self.dec) ?? "")
        _envio = State(initialValue: envio.map(Self.dec) ?? "")
    }

    var vig: Vigilado? { store.datos?.vigilar?.first { $0.producto == producto } }
    var med: Double? { producto.isEmpty ? Accion.num(mediana) : vig?.mediana_bs }
    var gramos: Double { producto.isEmpty ? (Accion.num(peso) ?? 350) : (vig?.peso_g ?? 350) }
    var calculo: Calculo? {
        guard let k = store.datos?.constantes, let u = Accion.num(usd), u > 0, let t = Accion.num(tc), t > 0 else { return nil }
        return Calculo.hacer(usd: u, envio: Accion.num(envio) ?? 0, peso: gramos, cant: cant, tc: t, mediana: med, real: vig?.venta_real_bs, k: k)
    }

    var body: some View {
        if incrustada { contenido } else {
            ScrollView { contenido.padding(16) }.background(Tema.fondo).navigationTitle("¿Lo compro?").navigationBarTitleDisplayMode(.inline)
        }
    }

    var contenido: some View {
        VStack(spacing: 14) {
            if let c = calculo { resultado(c).objetivo("locompro-r") }
            else { Tarjeta { Label("Elige el producto y pon el precio de eBay: te digo si conviene y hasta cuánto pagar.", systemImage: "cart.badge.questionmark").font(.subheadline).foregroundStyle(Tema.gris) } }
            datos
            if let c = calculo, let d = store.datos { detalle(c, d) }
        }
        .onAppear {
            if tc.isEmpty, let u = store.datos?.dolar.usado { tc = F.num(u) }
            if producto.isEmpty, usd.isEmpty, let p = mejorDeHoy { producto = p.producto; poner(p.producto) }
        }
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Listo") { foco = false } } }
        .sheet(isPresented: $registrar) { NavigationStack { CompraForm(inicial) }.environment(store).tint(Tema.bronce) }
        .sheet(isPresented: $preguntar) { NavigationStack { PreguntarAnalista(tema: tema) }.environment(store).tint(Tema.bronce).presentationDetents([.medium]) }
    }
    var mejorDeHoy: Producto? { store.datos?.productos.first { $0.condicion == "nuevo" && $0.ebay_usd != nil } }
    static func dec(_ v: Double) -> String { String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",") }
    /// el vendedor más barato de hoy, con su envío aparte
    func poner(_ p: String) {
        if let o = store.datos?.ofertas(p, "nuevo").first { usd = Self.dec(o.precio); envio = o.envio.map(Self.dec) ?? "" }
        else if let x = store.datos?.productos.first(where: { $0.producto == p && $0.condicion == "nuevo" })?.ebay_usd { usd = Self.dec(x); envio = "" }
        else { usd = ""; envio = "" }
    }
    var tema: String { "\(producto.isEmpty ? "un producto fuera de la lista" : producto) a USD \(usd)\(envio.isEmpty ? "" : " + \(envio) de envío"), \(cant) unidades" }
    var inicial: Compra { var c = Compra(); c.producto = producto.isEmpty ? "__otro" : producto; c.cantidad = cant; c.precioUSD = usd; c.envioUSD = envio; c.tc = tc; c.courier = (calculo?.via ?? "").hasPrefix("Courier A") ? "Courier A" : "Courier B"; return c }

    var datos: some View {
        Tarjeta(titulo: "La oferta", icono: "cart") {
            HStack {
                Text("Producto"); Spacer()
                Picker("Producto", selection: Binding(get: { producto }, set: { producto = $0; if !$0.isEmpty { poner($0) } else { usd = ""; envio = "" } })) {
                    Text("Otro").tag("")
                    ForEach(store.datos?.vigilar ?? []) { Text($0.producto).tag($0.producto) }
                }.tint(Tema.bronce)
            }
            if producto.isEmpty { campo("Se vende acá a (Bs)", $mediana, "0"); campo("Peso con caja (g)", $peso, "350") }
            campo("Precio en eBay (USD)", $usd, "0").objetivo("compro-precio", valor: usd); campo("Envío en EE.UU. (USD)", $envio, "0")
            Stepper("Unidades: \(cant)", value: $cant, in: 1...20)
            campo("Dólar USDT (Bs)", $tc, "0")
        }.font(.subheadline)
    }
    func campo(_ t: String, _ v: Binding<String>, _ p: String) -> some View {
        HStack { Text(t); Spacer(); TextField(p, text: v).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($foco).frame(width: 110).padding(.vertical, 6).padding(.horizontal, 10).background(Tema.fondo, in: RoundedRectangle(cornerRadius: 10)) }
    }

    func resultado(_ c: Calculo) -> some View {
        let (r, por) = Decidir3.respuesta(c, tiendas: producto.isEmpty ? (med == nil ? 0 : 2) : store.datos.map { Decidir3.tiendas($0, producto) } ?? 0)
        let pago = (Accion.num(usd) ?? 0) + (Accion.num(envio) ?? 0)
        let maxi = store.datos?.constantes.flatMap { Decidir3.maximo(peso: gramos, cant: cant, tc: Accion.num(tc) ?? 12, mediana: med, real: vig?.venta_real_bs, k: $0) }
        return Tarjeta {
            HStack(spacing: 12) {
                Image(systemName: r.icono).font(.system(size: 34)).foregroundStyle(r.color)
                VStack(alignment: .leading, spacing: 2) { Text(r.texto).font(.title2.weight(.semibold)).foregroundStyle(r.color); Text(por.prefix(1).uppercased() + por.dropFirst()).font(.footnote).foregroundStyle(Tema.gris) }
            }
            HStack {
                cifra(c.gananciaUnidad.map { G.signo($0) } ?? "—", "por unidad", (c.gananciaUnidad ?? 0) >= 0 ? Tema.verde : Tema.rojo)
                cifra(c.margen.map { F.pct($0 * 100) } ?? "—", "margen"); cifra(c.peor.map { F.pct($0 * 100) } ?? "—", "peor caso", (c.peor ?? 0) >= 0.05 ? Tema.texto : Tema.rojo)
            }
            if let m = maxi {
                VStack(alignment: .leading, spacing: 5) {
                    HStack { Text("Paga hasta \(F.usd(m))").font(.headline); Spacer(); Text("piden \(F.usd(pago))").font(.subheadline.monospacedDigit()).foregroundStyle(pago <= m ? Tema.verde : Tema.rojo) }
                    GeometryReader { g in
                        let tope = max(m, pago) * 1.1
                        ZStack(alignment: .leading) {
                            Capsule().fill(Tema.rojo.opacity(0.25)); Capsule().fill(Tema.verde.opacity(0.5)).frame(width: g.size.width * CGFloat(m / tope))
                            Circle().fill(Tema.texto).frame(width: 14, height: 14).offset(x: g.size.width * CGFloat(pago / tope) - 7)
                        }
                    }.frame(height: 14)
                    Text("Con envío en EE.UU. Hasta ahí deja 15 % o Bs 700 por unidad.").font(.caption).foregroundStyle(Tema.gris)
                }.accessibilityElement(children: .combine)
            } else if med != nil { Text("Con el precio de acá, ni regalado dejaría 15 % o Bs 700 por unidad.").font(.footnote).foregroundStyle(Tema.rojo) }
        }
    }

    @ViewBuilder func detalle(_ c: Calculo, _ d: Datos) -> some View {
        let total = c.costoBs * Double(cant)
        Tarjeta(titulo: "La cuenta", icono: "function") {
            fila("Puesto en Cochabamba", "\(F.bs(c.costoBs)) c/u"); fila("Courier", "\(F.usd(c.courierUSD)) c/u · \(c.via)")
            if let v = c.ventaBs { fila(vig?.venta_real_bs == nil ? "Venta (5 % bajo la mediana)" : "Venta (según lo que ya vendiste)", F.bs(v)); fila("Ganancia de las \(cant)", F.bs((c.gananciaUnidad ?? 0) * Double(cant)), (c.gananciaUnidad ?? 0) >= 0 ? Tema.verde : Tema.rojo) }
            fila("Necesitas", F.bs(total))
            if let q = d.capital?.cuenta { fila(q >= total ? "Te quedaría en la cuenta" : "Te falta", Tapa.bs(abs(q - total)), q >= total ? Tema.texto : Tema.rojo) }
        }
        let av = avisos(c, d)
        if !av.isEmpty { Tarjeta(titulo: "Antes de decidir", icono: "exclamationmark.bubble") { ForEach(av, id: \.self) { a in HStack(alignment: .top, spacing: 8) { Circle().fill(Tema.ambar).frame(width: 6, height: 6).padding(.top, 7); Text(a).font(.subheadline).fixedSize(horizontal: false, vertical: true) } } } }
        VStack(spacing: 10) {
            if !producto.isEmpty, !d.ofertas(producto, "nuevo").isEmpty { NavigationLink { ScrollView { Vendedores(producto: producto).padding(16) }.background(Tema.fondo).navigationTitle("Vendedores").navigationBarTitleDisplayMode(.inline) } label: { Label("Comparar vendedores", systemImage: "person.2").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered) }
            if let u = URL(string: link), !link.isEmpty { Link(destination: u) { Label("Ver el anuncio en eBay", systemImage: "arrow.up.right.square").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered) }
            HStack(spacing: 10) {
                Button { preguntar = true } label: { Text("Preguntar al Analista").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered)
                Button { registrar = true } label: { Text("Ya lo compré").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.bordered)
            }
            Text("La app no compra: tú compras en eBay y después lo anotas.").font(.caption).foregroundStyle(Tema.gris)
        }.font(.subheadline).tint(Tema.bronce)
    }

    func avisos(_ c: Calculo, _ d: Datos) -> [String] {
        guard !producto.isEmpty else { return ["Este producto no está en la lista: el precio de acá lo pusiste tú."] }
        var l: [String] = []
        let quedan = store.unidades.filter { $0.producto == producto && $0.estado != .vendida }.count
        if quedan > 0 { l.append("Ya tienes \(quedan) sin vender o en camino.") }
        if let x = d.cambio_local?.first(where: { $0.producto == producto }), x.pct <= -3 { l.append("En Cochabamba está bajando: \(F.pct(abs(x.pct))) menos en \(x.tiendas) tiendas.") }
        if vig?.venta_real_bs == nil, let a = Decidir3.acierto(d), a.parte < 0.9, let g = c.gananciaUnidad, g > 0 {
            l.append("Nunca vendiste este producto. En tus \(a.compras) compras anteriores ganaste el \(F.pct(a.parte * 100)) de lo calculado: si se repite, aquí quedarían unos \(F.bs(g * a.parte)) por unidad.")
        }
        if let o = d.ofertas(producto, "nuevo").first(where: { abs($0.precio - (Accion.num(usd) ?? 0)) < 0.01 }) {
            if o.devolucion == 0 { l.append("Ese vendedor no acepta devoluciones: solo te cubre la garantía de eBay si llega mal.") }
            if let s = o.stock, s < cant { l.append("Ese vendedor tiene solo \(s): las demás te saldrían más caras.") }
        }
        if let m = d.demanda?.first(where: { $0.producto == producto }), let n = m.desaparecidos { l.append(n > 0 ? "Se mueve: \(Int(n)) anuncios parecidos salieron de Marketplace en la última revisión." : "En la última revisión de Marketplace no salió ningún anuncio de este producto.") }
        l.append("Un pedido de EE.UU. tarda unas 5 semanas: el precio de acá puede cambiar.")
        return l
    }
    func fila(_ a: String, _ b: String, _ c: Color = Tema.texto) -> some View { HStack { Text(a).foregroundStyle(Tema.gris); Spacer(); Text(b).monospacedDigit().foregroundStyle(c).multilineTextAlignment(.trailing) }.font(.subheadline) }
}

struct PreguntarAnalista: View {
    var tema: String
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var texto = "¿Conviene? Revisa el precio de acá y si algo no cuadra."
    var body: some View {
        Form {
            Section { Text(tema).font(.footnote).foregroundStyle(Tema.gris) }
            Section { TextField("Tu pregunta", text: $texto, axis: .vertical).lineLimit(3...6) } footer: { Text("Te contesta en el chat del equipo.") }
        }
        .navigationTitle("Preguntar al Analista").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Enviar") { Task { if await store.escribir(a: "ana", "Sobre comprar \(tema): \(texto)") { cerrar() } } }.disabled(texto.trimmingCharacters(in: .whitespaces).isEmpty) } }
    }
}

// =====================================================================
// Vendedores de eBay, uno al lado del otro
// =====================================================================
extension Datos {
    func ofertas(_ p: String, _ c: String) -> [Oferta] { vendedores?.first { $0.producto == p && $0.condicion == c }?.ofertas ?? [] }
}
extension Oferta {
    /// un vendedor en el que se puede confiar: acepta devoluciones o tiene miles de ventas, y casi nadie se queja
    var seguro: Bool { pct >= 99 && votos >= 100 && ((devolucion ?? 0) > 0 || votos >= 5000) }
}

struct Vendedores: View {
    @Environment(Store.self) var store
    @State private var producto: String
    @State private var cond = "nuevo"
    @State private var cant = 2
    init(producto: String = "") { _producto = State(initialValue: producto) }

    var body: some View {
        let todos = store.datos?.vendedores ?? []
        VStack(spacing: 14) {
            if todos.isEmpty { Tarjeta { Label("Los vendedores aparecen después de la próxima búsqueda en eBay (todos los días a las 7:52).", systemImage: "person.2").font(.subheadline).foregroundStyle(Tema.gris) } }
            else {
                Tarjeta {
                    HStack { Text("Producto"); Spacer(); Picker("Producto", selection: $producto) { ForEach(Array(Set(todos.map(\.producto))).sorted(), id: \.self) { Text($0).tag($0) } }.tint(Tema.bronce) }
                    Picker("", selection: $cond) { Text("Nuevo").tag("nuevo"); Text("Usado").tag("usado") }.pickerStyle(.segmented)
                    Stepper("Quiero \(cant)", value: $cant, in: 1...20)
                }.font(.subheadline).paseo("vendedores")
                lista
            }
        }.onAppear { if producto.isEmpty { producto = store.datos?.productos.first { p in p.condicion == "nuevo" && todos.contains { $0.producto == p.producto } }?.producto ?? todos.first?.producto ?? "" } }
    }

    @ViewBuilder var lista: some View {
        if let d = store.datos, let k = d.constantes {
            let os = d.ofertas(producto, cond), v = d.vigilar?.first { $0.producto == producto }
            let barato = os.first, seguro = os.first { $0.seguro && ($0.stock ?? 99) >= cant }
            if os.isEmpty { Tarjeta { Text("Hoy no hay vendedores de este producto \(cond) que pasen los filtros.").font(.subheadline).foregroundStyle(Tema.gris) } }
            else {
                Tarjeta(titulo: "En corto", icono: "lightbulb") {
                    if let b = barato {
                        if b.seguro, let n = b.stock, n < cant {
                            Text("El más barato, \(b.vendedor), es de confianza pero tiene solo \(n)." + (seguro.map { " Con las \(cant) juntas: \($0.vendedor), \(F.usd($0.total - b.total)) más por unidad." } ?? "")).font(.subheadline)
                        }
                        else if let s = seguro, s.id != b.id { Text("Por \(F.usd(s.total - b.total)) más por unidad, **\(s.vendedor)** es más seguro que el más barato.").font(.subheadline) }
                        else if seguro != nil { Text("El más barato, **\(b.vendedor)**, también es de confianza.").font(.subheadline) }
                        else { Text("Ninguno de estos reúne todo: que alcance para \(cant), casi sin quejas, y que acepte devoluciones o tenga miles de ventas. Lo que llegue, pruébalo apenas lo tengas.").font(.subheadline) }
                    }
                }
                ForEach(os) { o in
                    let c = Calculo.hacer(usd: o.precio, envio: o.envio ?? 0, peso: v?.peso_g ?? 350, cant: cant, tc: d.dolar.usado ?? 12, mediana: cond == "nuevo" ? v?.mediana_bs : nil, real: cond == "nuevo" ? v?.venta_real_bs : nil, k: k)
                    NavigationLink { LoCompro(producto: cond == "nuevo" ? producto : "", usd: o.precio, envio: o.envio, link: o.link) } label: { ficha(o, c, barato: o.id == barato?.id) }.buttonStyle(.plain)
                }
                Text("Los 5 más baratos de \(F.dia(String((d.vendedores?.first { $0.producto == producto && $0.condicion == cond }?.cuando ?? "").prefix(10)))), con envío a Miami. Solo vendedores con 98 % o más de votos buenos.\(cond == "usado" ? " Un usado se vende más barato que uno nuevo: por eso aquí no se calcula la ganancia." : "")").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }

    func ficha(_ o: Oferta, _ c: Calculo, barato: Bool) -> some View {
        Tarjeta {
            HStack(alignment: .firstTextBaseline) {
                Text(o.vendedor).font(.headline).lineLimit(1)
                Spacer(); Text(F.usd(o.total)).font(.headline.monospacedDigit())
            }
            if barato || o.seguro { HStack { if barato { Chip(texto: "más barato", color: Tema.bronce) }; if o.seguro { Chip(texto: "de confianza", color: Tema.verde) } } }
            HStack(spacing: 14) {
                dato(o.devolucion == nil ? "questionmark.circle" : o.devolucion! > 0 ? "arrow.uturn.left.circle.fill" : "xmark.circle", o.devolucion == nil ? "devolución: no dice" : o.devolucion! > 0 ? "devolución \(o.devolucion!) días" : "sin devolución", (o.devolucion ?? 0) > 0 ? Tema.verde : Tema.gris)
                dato("shippingbox", o.stock.map { $0 < cant ? "solo \($0)" : "tiene \($0)" } ?? "tiene varias", (o.stock ?? 99) < cant ? Tema.rojo : Tema.gris)
                if !o.llega.isEmpty { dato("calendar", "Miami \(F.dia(o.llega))", Tema.gris) }
            }
            HStack {
                Text("\(F.pct(o.pct)) buenos · \(o.votos.formatted(.number.locale(Locale(identifier: "es_BO")))) votos").font(.caption).foregroundStyle(Tema.gris)
                Spacer()
                Text("puesto \(F.bs(c.costoBs))" + (c.gananciaUnidad.map { " · \(Tapa.signo($0))" } ?? "")).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle((c.gananciaUnidad ?? 0) >= 0 ? Tema.texto : Tema.rojo)
            }
            if o.veces > 1 { Text("Fue el más barato \(o.veces) días de los que buscamos.").font(.caption).foregroundStyle(Tema.gris) }
        }
    }
    func dato(_ i: String, _ t: String, _ c: Color) -> some View { Label(t, systemImage: i).font(.caption).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.8).labelStyle(.titleAndIcon) }
}

// =====================================================================
// Simulador de capital
// =====================================================================
enum Simulador {
    /// un producto que se puede traer; `precios` es lo que cuesta cada unidad en orden (al acabarse un vendedor, sigue el otro)
    struct Cand: Identifiable, Sendable { var producto: String; var peso: Double; var precios: [Double]; var venta: Double; var ventaPeor: Double; var id: String { producto } }
    struct Linea: Identifiable, Hashable, Sendable { var producto: String; var cant: Int; var porB: Bool; var id: String { producto } }
    struct Plan: Sendable { var lineas: [Linea]; var costo: Double; var ganancia: Double; var peor: Double; var kg: Double
        var unidades: Int { lineas.reduce(0) { $0 + $1.cant } } }

    static func candidatos(_ d: Datos, _ max: Int = 20) -> [Cand] {
        (d.vigilar ?? []).compactMap { v in
            guard let venta = Calculo.venta(mediana: v.mediana_bs, real: v.venta_real_bs), let peor = Calculo.venta(mediana: v.mediana_bs, factor: 0.9, real: v.venta_real_bs) else { return nil }
            var l: [Double] = []
            for o in d.ofertas(v.producto, "nuevo") { l += Array(repeating: o.total, count: min(o.stock ?? max, max - l.count)); if l.count >= max { break } }
            if l.isEmpty, let p = d.productos.first(where: { $0.producto == v.producto && $0.condicion == "nuevo" })?.ebay_usd { l = Array(repeating: p, count: max) }
            return l.isEmpty ? nil : Cand(producto: v.producto, peso: v.peso_g, precios: l, venta: venta, ventaPeor: peor)
        }
    }
    static func kilos(_ g: Double, _ k: Constantes) -> Double { g <= 0 ? 0 : max(k.b_min_kg, ((g + k.caja_g) / 1000 / k.b_paso_kg - 1e-9).rounded(.up) * k.b_paso_kg) }

    /// costo, ganancia y peor caso de una lista ya elegida (nil si no hay tantas unidades a la venta)
    static func medir(_ ls: [Linea], _ cs: [Cand], tc: Double, k: Constantes) -> Plan? {
        var usd = 0.0, cour = 0.0, gr = 0.0, venta = 0.0, peor = 0.0
        for l in ls {
            guard let c = cs.first(where: { $0.producto == l.producto }), c.precios.count >= l.cant else { return nil }
            let p = c.precios.prefix(l.cant).reduce(0, +)
            usd += p; venta += c.venta * Double(l.cant); peor += c.ventaPeor * Double(l.cant)
            if l.porB { gr += c.peso * Double(l.cant) } else { cour += k.a_usd * Double(l.cant) + p * k.a_tax }
        }
        let kg = kilos(gr, k); cour += kg * k.b_usd_kg
        let costo = (usd + cour) * tc
        return Plan(lineas: ls, costo: costo, ganancia: venta - costo, peor: peor - (usd + cour * 1.2) * tc * 1.03, kg: kg)
    }
    /// la misma lista con cada producto por el courier que salga más barato
    static func mejorCourier(_ ls: [Linea], _ cs: [Cand], tc: Double, k: Constantes) -> Plan? {
        guard !ls.isEmpty, ls.count <= 10 else { return nil }
        return (0..<(1 << ls.count)).compactMap { m in medir(ls.indices.map { Linea(producto: ls[$0].producto, cant: ls[$0].cant, porB: m & (1 << $0) != 0) }, cs, tc: tc, k: k) }.min { $0.costo < $1.costo }
    }

    /// qué traer con esta plata para ganar más (en total, o en el peor caso). Mochila con dos límites: la plata y el peso de la
    /// caja del courier B, que se paga por tramos de medio kilo. Los costos se redondean para arriba: nunca se pasa de la plata.
    static func mejor(_ cs: [Cand], plata: Double, tope: Int, cuidar: Bool, tc: Double, k: Constantes) -> Plan? {
        let paso = max(plata / 300, 5), B = Int(plata / paso), W = 100, g = 50.0   // hasta 5 kg en saltos de 50 g
        guard B > 0 else { return nil }
        let n = (W + 1) * (B + 1), nada = -Double.infinity
        struct Op { var i: Int; var cant: Int; var porB: Bool; var b: Int; var w: Int; var v: Double }
        var val = [Double](repeating: nada, count: n); val[0] = 0
        var capas: [[Int16]] = [], ops: [[Op]] = []
        for (i, c) in cs.enumerated() {
            var os: [Op] = []
            for q in 1...max(1, min(tope, c.precios.count)) {
                let p = c.precios.prefix(q).reduce(0, +), a = k.a_usd * Double(q) + p * k.a_tax
                for porB in [false, true] {
                    let gasto = (p + (porB ? 0 : a)) * tc
                    let v = cuidar ? c.ventaPeor * Double(q) - (p + (porB ? 0 : a * 1.2)) * tc * 1.03 : c.venta * Double(q) - gasto
                    let w = porB ? Int((c.peso * Double(q) / g).rounded(.up)) : 0, b = Int((gasto / paso).rounded(.up))
                    if v > 0, b <= B, w <= W { os.append(Op(i: i, cant: q, porB: porB, b: b, w: w, v: v)) }
                }
            }
            var nuevo = val, elige = [Int16](repeating: -1, count: n)
            val.withUnsafeBufferPointer { viejo in
                for (j, o) in os.enumerated() {
                    for w in 0...(W - o.w) { let base = w * (B + 1), dest = (w + o.w) * (B + 1) + o.b
                        for b in 0...(B - o.b) { let x = viejo[base + b]; if x > nada, x + o.v > nuevo[dest + b] { nuevo[dest + b] = x + o.v; elige[dest + b] = Int16(j) } }
                    }
                }
            }
            val = nuevo; capas.append(elige); ops.append(os)
        }
        var mejorV = 0.0, pos = -1
        for w in 0...W {
            let caja = kilos(Double(w) * g, k) * k.b_usd_kg * tc
            for b in 0...B where val[w * (B + 1) + b] > nada && Double(b) * paso + caja <= plata + 0.001 {
                let v = val[w * (B + 1) + b] - caja * (cuidar ? 1.236 : 1)
                if v > mejorV + 0.001 { mejorV = v; pos = w * (B + 1) + b }
            }
        }
        guard pos >= 0 else { return nil }
        var ls: [Linea] = []
        for c in stride(from: capas.count - 1, through: 0, by: -1) {
            let j = Int(capas[c][pos]); guard j >= 0 else { continue }
            let o = ops[c][j]; ls.append(Linea(producto: cs[o.i].producto, cant: o.cant, porB: o.porB)); pos -= o.w * (B + 1) + o.b
        }
        return medir(ls.reversed(), cs, tc: tc, k: k)
    }
}

struct SimuladorView: View {
    @Environment(Store.self) var store
    @State private var plata = 0.0
    @State private var tope = 3
    @State private var cuidar = false
    @State private var plan: Simulador.Plan?
    @State private var pensando = true
    @State private var a: [Simulador.Linea] = []
    @State private var b: [Simulador.Linea] = []

    var body: some View {
        if let d = store.datos, let k = d.constantes {
            let tc = d.dolar.usado ?? 12, cs = Simulador.candidatos(d), cuenta = max(d.capital?.cuenta ?? 0, 0)
            VStack(spacing: 14) {
                Tarjeta(titulo: "Con cuánta plata", icono: "banknote") {
                    HStack(alignment: .firstTextBaseline) { Text(F.bs(plata)).font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit()); Spacer(); Button("Mi cuenta") { plata = (cuenta / 100).rounded(.down) * 100 }.font(.subheadline) }
                    Slider(value: $plata, in: 1000...30000, step: 100).tint(Tema.bronce).objetivo("sim-plata", valor: plata == 0 ? "" : "\(plata)")
                    Stepper("Máximo \(tope) de cada producto", value: $tope, in: 1...10).font(.subheadline)
                    Toggle("Buscar lo más seguro (mirando el peor caso)", isOn: $cuidar).font(.subheadline).tint(Tema.bronce)
                }.paseo("simulador")
                Tarjeta(titulo: cuidar ? "Lo más seguro" : "Lo que más deja", icono: "sparkles") {
                    if let p = plan { resultado(p, cs) }
                    else if pensando { ProgressView().frame(maxWidth: .infinity) }
                    else { Text("Con esa plata, hoy no hay nada que deje ganancia\(cuidar ? " en el peor caso" : "").").font(.subheadline).foregroundStyle(Tema.gris) }
                }.objetivo("sim-r")
                comparar(cs, tc, k)
                Text("Precios de eBay de hoy, contando cuántas unidades tiene cada vendedor, y venta al precio de los cálculos. No dice cuánto tarda en venderse: pocas unidades de varios productos suelen salir más rápido que muchas de uno.").font(.caption).foregroundStyle(Tema.gris)
            }
            .onAppear {
                if plata == 0 { plata = min(max((cuenta / 100).rounded(.down) * 100, 1000), 30000) }
                if a.isEmpty, b.isEmpty {
                    let ram = cs.first { c in c.producto.contains("DDR5") && d.comprados.contains(c.producto) } ?? cs.first { $0.producto.contains("DDR5") }, cpu = cs.filter { c in !c.producto.contains("DDR") && !c.producto.contains("SSD") }.max { $0.venta / $0.precios[0] < $1.venta / $1.precios[0] }
                    if let r = ram { a = [.init(producto: r.producto, cant: 3, porB: true)] }
                    if let c = cpu { b = [.init(producto: c.producto, cant: 5, porB: true)] }
                }
            }
            .task(id: "\(plata)|\(tope)|\(cuidar)|\(d.generado)") {
                pensando = true
                try? await Task.sleep(for: .milliseconds(200)); if Task.isCancelled { return }   // espera a que suelte la barra
                let (p, t, c) = (plata, tope, cuidar)
                let r = await Task.detached(priority: .userInitiated) { Simulador.mejor(cs, plata: p, tope: t, cuidar: c, tc: tc, k: k) }.value
                if !Task.isCancelled { withAnimation { plan = r; pensando = false } }
            }
        }
    }

    @ViewBuilder func resultado(_ p: Simulador.Plan, _ cs: [Simulador.Cand]) -> some View {
        ForEach(p.lineas) { l in
            HStack { Text("\(l.cant) × \(G.corto(l.producto))").font(.headline); Spacer(); Text(l.porB ? "courier B" : "courier A").font(.caption).foregroundStyle(Tema.gris) }
        }
        Divider().overlay(Tema.linea)
        numeros(p)
        if let d = store.datos, let a = Decidir3.acierto(d), a.parte < 0.9, p.ganancia > 0 {
            Label("En tus \(a.compras) compras anteriores ganaste el \(F.pct(a.parte * 100)) de lo calculado. Si se repite, aquí quedarían unos \(F.bs(p.ganancia * a.parte)).", systemImage: "exclamationmark.bubble").font(.caption).foregroundStyle(Tema.ambar).fixedSize(horizontal: false, vertical: true)
        }
        if plata - p.costo >= 1 { Text("Te sobran \(F.bs(plata - p.costo)).").font(.caption).foregroundStyle(Tema.gris) }
    }
    func numeros(_ p: Simulador.Plan) -> some View {
        VStack(spacing: 8) {
            HStack { cifra(F.bs(p.costo), "pones"); cifra(Tapa.signo(p.ganancia), "ganarías", p.ganancia >= 0 ? Tema.verde : Tema.rojo); cifra(F.pct(p.ganancia / max(p.costo, 1) * 100), "sobre lo que pones") }
            HStack { cifra(Tapa.signo(p.peor), "peor caso", p.peor >= 0 ? Tema.texto : Tema.rojo); cifra("\(p.unidades)", "por vender"); cifra(Tapa.signo(p.ganancia / Double(max(p.unidades, 1))), "por unidad") }
        }
    }

    @ViewBuilder func comparar(_ cs: [Simulador.Cand], _ tc: Double, _ k: Constantes) -> some View {
        let pa = Simulador.mejorCourier(a, cs, tc: tc, k: k), pb = Simulador.mejorCourier(b, cs, tc: tc, k: k)
        Tarjeta(titulo: "Comparar dos compras", icono: "arrow.left.arrow.right") {
            opcion("Opción A", $a, pa, cs); Divider().overlay(Tema.linea); opcion("Opción B", $b, pb, cs)
            if let x = pa, let y = pb {
                Divider().overlay(Tema.linea)
                let m = x.ganancia >= y.ganancia
                Label("La \(m ? "A" : "B") deja \(F.bs(abs(x.ganancia - y.ganancia))) más" + (abs(x.costo - y.costo) < 1 ? "." : (x.costo > y.costo) == m ? ", pero necesita \(F.bs(abs(x.costo - y.costo))) más." : " y necesita \(F.bs(abs(x.costo - y.costo))) menos."), systemImage: "trophy").font(.subheadline.weight(.semibold)).foregroundStyle(Tema.bronce)
                let rx = x.ganancia / max(x.costo, 1), ry = y.ganancia / max(y.costo, 1)
                Text("Por cada Bs 100 que pones: A deja \(Tapa.signo(rx * 100)), B deja \(Tapa.signo(ry * 100)).").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
    @ViewBuilder func opcion(_ t: String, _ ls: Binding<[Simulador.Linea]>, _ p: Simulador.Plan?, _ cs: [Simulador.Cand]) -> some View {
        HStack {
            Text(t).font(.subheadline.weight(.semibold)); Spacer()
            Menu { ForEach(cs.filter { c in !ls.wrappedValue.contains { $0.producto == c.producto } }) { c in Button(c.producto) { ls.wrappedValue.append(.init(producto: c.producto, cant: 1, porB: true)) } } } label: { Label("Agregar", systemImage: "plus") }.font(.subheadline).disabled(ls.wrappedValue.count >= 6)
        }
        ForEach(ls) { $l in
            HStack {
                Stepper("\(l.cant) × \(G.corto(l.producto))", value: $l.cant, in: 1...20).font(.subheadline)
                Button { let id = l.producto; ls.wrappedValue.removeAll { $0.producto == id } } label: { Image(systemName: "trash").foregroundStyle(Tema.gris) }.buttonStyle(.plain).accessibilityLabel("Quitar")
            }
        }
        if let p { numeros(p) }
        else if !ls.wrappedValue.isEmpty { Text("No hay tantas unidades a la venta hoy en eBay con vendedores confiables.").font(.caption).foregroundStyle(Tema.rojo) }
    }
}

// =====================================================================
// Reposición, comparación entre compras y precio de acá
// =====================================================================
struct Reposicion: View {
    @Environment(Store.self) var store
    static let minimo = 20, viaje = 35   // el primer pedido tardó 35 días
    var body: some View {
        if let d = store.datos {
            let vendidas = d.compras.reduce(0) { $0 + $1.nVendidas }
            let ps = Array(Set(d.compras.filter { $0.nVendidas > 0 }.map(\.producto))).sorted()
            if !ps.isEmpty {
                Tarjeta(titulo: "¿Cuándo volver a comprar?", icono: "arrow.clockwise.circle") {
                    ForEach(ps, id: \.self) { p in
                        let cs = d.compras.filter { $0.producto == p && $0.nVendidas > 0 }
                        let n = cs.reduce(0) { $0 + $1.nVendidas }
                        let viajan = cs.contains { $0.llegada == nil }
                        let dias = cs.reduce(0) { $0 + max(G.dias(min($1.llegada ?? $1.fecha, $1.ultimaVenta ?? G.hoy), $1.todoVendido ? ($1.ultimaVenta ?? G.hoy) : G.hoy), 1) }
                        let quedan = store.unidades.filter { $0.producto == p && $0.vendible }.count, sem = Double(n) / Double(max(dias, 1)) * 7
                        VStack(alignment: .leading, spacing: 3) {
                            HStack { Text(G.corto(p)).font(.subheadline.weight(.semibold)); Spacer(); Text("quedan \(quedan)").font(.subheadline.monospacedDigit()).foregroundStyle(quedan == 0 ? Tema.rojo : Tema.texto) }
                            Text(viajan ? "Vendiste \(n) antes de que el pedido llegue a Cochabamba." : "Vendiste \(n) en \(dias) días a la venta.").font(.caption).foregroundStyle(Tema.gris)
                            if vendidas >= Self.minimo, n >= 3, !viajan {
                                let falta = Int((sem * Double(Self.viaje) / 7).rounded(.up)) - quedan
                                Text(falta > 0 ? "A ese ritmo, pide \(falta) ya: un pedido tarda unos \(Self.viaje) días." : "Te alcanza hasta que llegue otro pedido.").font(.footnote.weight(.semibold)).foregroundStyle(falta > 0 ? Tema.ambar : Tema.verde)
                            }
                        }.padding(.vertical, 2)
                    }
                    if vendidas < Self.minimo { PocosDatos(texto: "Faltan datos: \(vendidas) de \(Self.minimo) ventas. Desde ahí te dice cuánto pedir y cuándo.") }
                }
            }
        }
    }
}

struct CompararCompras: View {
    var d: Datos
    @State private var por = "unidad"
    func valor(_ c: Lote) -> Double? {
        guard let g = c.ganancia else { return nil }
        switch por { case "pct": return c.pct; case "mes": return g / Double(c.dias) * 30; case "dias": return Double(c.dias); default: return g / Double(max(c.nVendidas, 1)) }
    }
    func texto(_ v: Double) -> String { por == "pct" ? Tapa.pct(v) : por == "dias" ? "\(Int(v)) días" : Tapa.bs(v) }
    var body: some View {
        let cs = d.compras.compactMap { c in valor(c).map { (c, $0) } }.sorted { por == "dias" ? $0.1 < $1.1 : $0.1 > $1.1 }
        if cs.count > 1 {
            let tope = cs.map { abs($0.1) }.max() ?? 1
            Tarjeta(titulo: "¿Qué compra rindió más?", icono: "medal") {
                Picker("", selection: $por) { Text("Por unidad").tag("unidad"); Text("%").tag("pct"); Text("Al mes").tag("mes"); Text("Días").tag("dias") }.pickerStyle(.segmented)
                ForEach(cs, id: \.0.id) { c, v in
                    NavigationLink { CompraDetalle(c: c) } label: {
                        BarraFila(nombre: "\(G.corto(c.producto)) · \(F.dia(c.fecha))", partes: [(v, por == "dias" ? Tema.bronce : v >= 0 ? Tema.verde : Tema.rojo, texto(v))], tope: tope, nota: c.todoVendido ? "\(c.unidades) vendidas" : "\(c.nVendidas) de \(c.unidades)")
                    }.buttonStyle(.plain)
                }
                Text(por == "mes" ? "Lo ganado, repartido en los días con la plata puesta, por 30." : por == "dias" ? "De la compra a la última venta (o hasta hoy si queda alguna)." : por == "pct" ? "Ganancia sobre lo que costó lo vendido." : "Ganancia limpia por unidad vendida.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}

struct PrecioDeAca: View {
    var d: Datos
    @State private var abierto: String?
    var body: some View {
        if let l = d.cambio_local, !l.isEmpty {
            Tarjeta(titulo: "Cómo va el precio de acá", icono: "chart.line.downtrend.xyaxis") {
                let mueve = l.filter { abs($0.pct) >= 1 }
                if mueve.isEmpty { Text("Ningún precio se movió en las tiendas que seguimos.").font(.subheadline) }
                ForEach(mueve) { x in
                    Button { withAnimation(.snappy) { abierto = abierto == x.id ? nil : x.id } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack { Text(G.corto(x.producto)).font(.subheadline.weight(.semibold)); Spacer(); Text("\(x.pct < 0 ? "↓" : "↑") \(F.pct(abs(x.pct)))").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(x.pct < 0 ? Tema.rojo : Tema.verde) }
                            Text("\(x.tiendas) tiendas · de \(F.bs(x.antes)) a \(F.bs(x.ahora))").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris)
                            if abierto == x.id { ForEach(x.detalle, id: \.self) { t in HStack { Text(t.tienda).lineLimit(1); Spacer(); Text("\(G.miles2(t.antes)) → \(G.miles2(t.ahora))").monospacedDigit() }.font(.caption) } }
                        }.contentShape(Rectangle()).padding(.vertical, 2)
                    }.buttonStyle(.plain)
                }
                let quietos = l.filter { abs($0.pct) < 1 }.map { G.corto($0.producto) }
                if !quietos.isEmpty { Text("Sin cambios: \(quietos.joined(separator: ", ")).").font(.caption).foregroundStyle(Tema.gris) }
                Text("Cada tienda contra ella misma: las últimas 2 semanas y las 6 anteriores. Si un producto baja 7 % o más te avisamos por Telegram. Los demás no tienen 2 tiendas para comparar.").font(.caption).foregroundStyle(Tema.gris)
            }
        }
    }
}

// =====================================================================
// Proveedores: a quién le compraste y cómo llegó
// =====================================================================
/// cómo llegó una compra (privado: proveedores.csv). Si faltó algo o vino mal, queda la incidencia en el pedido, sin nombres.
struct Revision: Codable, Hashable {
    var id = "r" + F.bo("yyMMddHHmmss")
    var pedidos: [String] = []
    var producto = "", vendedor = "", nota = ""
    var pedidas = 1, llegaron = 1
    /// al corregir: el problema que se había anotado antes
    var antes: String?
    var estado = "bien"          // bien | distinto | falla
    var incidencia: String? {
        var l: [String] = []
        if llegaron < pedidas { l.append("llegaron \(llegaron) de \(pedidas)") }
        if estado == "distinto" { l.append("llegó un producto distinto") }
        if estado == "falla" { l.append("llegó con falla") }
        return l.isEmpty ? nil : l.joined(separator: " y ")
    }
}

struct Proveedor: Identifiable {
    var nombre: String; var compras: [(Lote, Fila?)]
    var id: String { nombre }
    var gastado: Double { compras.reduce(0) { $0 + $1.0.invertido } }
    var unidades: Int { compras.reduce(0) { $0 + $1.0.unidades } }
    var ganancia: Double? { let g = compras.compactMap(\.0.ganancia); return g.isEmpty ? nil : g.reduce(0, +) }
    /// 0 a 100: llegó completo (40), llegó bien (40) y rápido (20). nil si nadie dijo todavía cómo llegó
    var puntaje: Int? {
        let p = compras.compactMap { c, r in r.map { Self.puntos(c, $0) } }
        return p.isEmpty ? nil : Int((p.reduce(0, +) / Double(p.count)).rounded())
    }
    static func puntos(_ c: Lote, _ r: Fila) -> Double {
        let ped = Double(r["pedidas"] ?? "") ?? 1, lleg = Double(r["llegaron"] ?? "") ?? ped
        let dias = Double(c.llegada.map { G.dias(c.fecha, $0) } ?? 60)
        return 40 * min(lleg / max(ped, 1), 1) + (r["estado"] == "bien" ? 40 : r["estado"] == "falla" ? 10 : 0) + 20 * min(max((60 - dias) / 30, 0), 1)
    }
    @MainActor static func lista(_ s: Store) -> [Proveedor] {
        let rs = s.privado?.proveedores ?? []
        var g: [String: [(Lote, Fila?)]] = [:]
        for c in s.datos?.compras ?? [] {
            let r = rs.last { f in let ids = (f["pedidos"] ?? "").split(separator: " ").map(String.init); return c.pedidos.contains { ids.contains($0.id) } }
            let n = (r?["vendedor"] ?? "").ifVacio((c.pedidos.first?.tienda ?? "").ifVacio("Sin anotar"))
            g[n, default: []].append((c, r))
        }
        return g.map { Proveedor(nombre: $0, compras: $1) }.sorted { $0.gastado > $1.gastado }
    }
}

struct ProveedoresLista: View {
    @Environment(Store.self) var store
    @State private var revisar: Lote?
    var body: some View {
        let ps = Proveedor.lista(store)
        let faltan = ps.flatMap(\.compras).filter { $0.1 == nil && !$0.0.enCamino && $0.0.pedidos.allSatisfy(\.entregado) }.map(\.0)
        VStack(spacing: 14) {
            AvisoPrivado()
            if store.privadoListo, !faltan.isEmpty {
                Tarjeta(titulo: "Dime cómo llegó", icono: "shippingbox.and.arrow.backward") {
                    ForEach(faltan) { c in
                        HStack { VStack(alignment: .leading, spacing: 2) { Text("\(c.unidades) × \(G.corto(c.producto))").font(.subheadline.weight(.semibold)); Text("comprado el \(F.dia(c.fecha))").font(.caption).foregroundStyle(Tema.gris) }; Spacer(); Button("Revisar") { revisar = c }.buttonStyle(.bordered).tint(Tema.bronce) }
                    }
                    Text("Con eso sale el puntaje de cada proveedor.").font(.caption).foregroundStyle(Tema.gris)
                }.paseo("proveedores")
            }
            if ps.isEmpty { Tarjeta { Text("Aquí aparecen cuando registres una compra.").font(.subheadline).foregroundStyle(Tema.gris) } }
            ForEach(ps) { p in
                Tarjeta {
                    HStack(alignment: .top) {
                        Text(p.nombre).font(.headline).fixedSize(horizontal: false, vertical: true); Spacer()
                        if let n = p.puntaje { Text("\(n)").font(.title2.weight(.semibold).monospacedDigit()).foregroundStyle(n >= 80 ? Tema.verde : n >= 50 ? Tema.ambar : Tema.rojo) + Text(" /100").font(.caption).foregroundStyle(Tema.gris) }
                        else { Chip(texto: "sin puntaje", color: Tema.gris) }
                    }
                    HStack { cifra(Tapa.bs(p.gastado), "le compraste"); cifra("\(p.unidades)", "unidades"); cifra(p.ganancia.map { Tapa.bs($0) } ?? "—", "te dejó", p.ganancia.map { $0 >= 0 ? Tema.verde : Tema.rojo } ?? Tema.gris) }
                    ForEach(p.compras, id: \.0.id) { c, r in
                        NavigationLink { CompraDetalle(c: c) } label: {
                            HStack { VStack(alignment: .leading, spacing: 1) { Text("\(c.unidades) × \(G.corto(c.producto)) · \(F.dia(c.fecha))").font(.subheadline); Text(estado(c, r)).font(.caption).foregroundStyle(r.map { $0["estado"] == "bien" && $0["pedidas"] == $0["llegaron"] } ?? true ? Tema.gris : Tema.rojo) }; Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris) }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if r != nil { Button("Corregir cómo llegó") { revisar = c }.font(.caption.weight(.semibold)) }
                    }
                }
            }
            Text("Puntaje: si llegó completo (40), si llegó bien (40) y si fue rápido (20; menos de 30 días desde la compra). Con una o dos compras es solo una primera impresión.").font(.caption).foregroundStyle(Tema.gris)
        }
        .sheet(item: $revisar) { c in NavigationStack { RevisionForm(c: c) }.environment(store).tint(Tema.bronce) }
    }
    func estado(_ c: Lote, _ r: Fila?) -> String {
        guard let r else { return c.enCamino ? "en camino hace \(G.dias(c.fecha, G.hoy)) días" : "falta decir cómo llegó" }
        let viaje = c.llegada.map { " · \(G.dias(c.fecha, $0)) días" } ?? ""
        return "llegaron \(r["llegaron"] ?? "") de \(r["pedidas"] ?? "") · \(["bien": "todo bien", "distinto": "producto distinto", "falla": "con falla"][r["estado"] ?? ""] ?? "")\(viaje)"
    }
}

struct RevisionForm: View {
    var c: Lote
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    @State private var r = Revision()
    var body: some View {
        Form {
            Section("\(c.unidades) × \(c.producto)") {
                Stepper("Llegaron \(r.llegaron) de \(c.unidades)", value: $r.llegaron, in: 0...c.unidades)
                Picker("Cómo llegó", selection: $r.estado) { Text("Todo bien").tag("bien"); Text("Producto distinto").tag("distinto"); Text("Con falla").tag("falla") }
            }
            Section { TextField("Vendedor", text: $r.vendedor).autocorrectionDisabled(); TextField("Nota (opcional)", text: $r.nota, axis: .vertical) } footer: { Text("El vendedor y la nota quedan en tu espacio privado.") }
            if let i = r.incidencia {
                let plazo = c.pedidos.compactMap(\.reclamo_hasta).filter { !$0.isEmpty }.min()
                Section { Label(plazo.map { $0 >= G.hoy ? "Puedes reclamarle a eBay hasta el \(F.dia($0))." : "El plazo para reclamarle a eBay venció el \(F.dia($0))." } ?? "No hay plazo de reclamo anotado.", systemImage: "shield.lefthalf.filled").font(.subheadline).foregroundStyle(Tema.ambar) } footer: { Text("En el pedido va a quedar: \(i). El equipo lo ve, sin el nombre del vendedor.") }
            }
        }
        .navigationTitle("¿Cómo llegó?").navigationBarTitleDisplayMode(.inline)
        .toolbar { BotonCerrar(); ToolbarItem(placement: .topBarTrailing) { Button("Guardar") { if store.guardar("cómo llegó: \(G.corto(c.producto))", .revision(r)) { cerrar() } } } }
        .onAppear { if r.pedidos.isEmpty { r.pedidos = c.pedidos.map(\.id); r.producto = c.producto; r.pedidas = c.unidades; r.llegaron = c.unidades; r.vendedor = c.pedidos.first?.tienda ?? ""
            if let a = store.privado?.proveedores?.last(where: { f in let ids = (f["pedidos"] ?? "").split(separator: " ").map(String.init); return c.pedidos.contains { ids.contains($0.id) } }) {
                r.llegaron = Int(a["llegaron"] ?? "") ?? r.llegaron; r.estado = (a["estado"] ?? "").ifVacio("bien"); r.vendedor = (a["vendedor"] ?? "").ifVacio(r.vendedor); r.nota = a["nota"] ?? ""; r.antes = r.incidencia
            } } }
    }
}
