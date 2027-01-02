import SwiftUI

// ¿Dónde está tu plata? (Santi, 01/01/2027): en qué banco o billetera está lo que hay en la cuenta del negocio.
// Privado: los nombres y saldos viven en cuentas.csv de cargo-privado; en lo público solo queda el total (capital.csv).

struct LugarPlata: Codable, Hashable, Identifiable {
    var id = "c" + UUID().uuidString.prefix(8).lowercased()
    var lugar = "", moneda = "Bs"
    var monto = 0.0
    /// cuántos bolivianos vale una unidad (1 si ya está en bolivianos)
    var cambio = 1.0
    var bs: Double { (monto * (moneda == "Bs" ? 1 : cambio) * 100).rounded() / 100 }
    var icono: String { moneda == "Bs" ? "building.columns.fill" : "dollarsign.circle.fill" }
    func fila(_ hoy: String, _ hora: String) -> Fila { ["id": id, "fecha": hoy, "hora": hora, "lugar": lugar, "moneda": moneda, "monto": Accion.n(monto), "monto_bs": Accion.n(bs)] }

    /// la última fila de cada lugar manda; un lugar en 0 ya no se muestra
    static func ultimos(_ fs: [Fila]) -> [LugarPlata] {
        var orden: [String] = [], por: [String: LugarPlata] = [:]
        for f in fs {
            let l = (f["lugar"] ?? "").trimmingCharacters(in: .whitespaces), k = l.lowercased()
            guard !l.isEmpty else { continue }
            if por[k] == nil { orden.append(k) }
            let m = Accion.num(f["monto"] ?? "") ?? 0, b = Accion.num(f["monto_bs"] ?? "") ?? m
            por[k] = LugarPlata(id: f["id"] ?? "", lugar: l, moneda: f["moneda"] ?? "Bs", monto: m, cambio: m > 0 ? b / m : 1)
        }
        return orden.compactMap { por[$0] }.filter { $0.monto > 0 }.sorted { $0.bs > $1.bs }
    }
    static func actualizado(_ fs: [Fila]) -> String { fs.last.map { "\(F.dia($0["fecha"] ?? "")) \($0["hora"] ?? "")" } ?? "" }
}

/// el logo del banco o billetera con el color de la app. Los dibujos viven en Fotos.xcassets (solo en la Mac, no va al repo) como
/// "lugar-<nombre>" en vector de un solo color; sin dibujo, un ícono común.
struct LogoLugar: View {
    var l: LugarPlata
    @ScaledMetric(relativeTo: .subheadline) private var lado = 34.0
    var body: some View {
        let n = "lugar-" + l.lugar.trimmingCharacters(in: .whitespaces).lowercased().folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: " ", with: "-")
        Group {
            if UIImage(named: n) != nil { Image(n).renderingMode(.template).resizable().scaledToFit().padding(lado * 0.1) }
            else { Image(systemName: l.icono).font(.system(size: lado * 0.45)) }
        }
        .foregroundStyle(Tema.bronce).frame(width: lado, height: lado)
        .background(Tema.bronce.opacity(0.14), in: RoundedRectangle(cornerRadius: lado * 0.27, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct DondePlata: View {
    @Environment(Store.self) var store
    @State private var editar = false
    var body: some View {
        if let cuenta = store.datos?.capital?.cuenta {
            let fs = store.priv?.cuentas ?? [], l = LugarPlata.ultimos(fs), falta = cuenta - l.reduce(0) { $0 + $1.bs }
            Tarjeta(titulo: "¿Dónde está tu plata?", icono: "mappin.and.ellipse") {
                HStack(alignment: .firstTextBaseline) {
                    Text(Tapa.bs(cuenta)).font(.title2.weight(.semibold).monospacedDigit())
                    Text("disponibles").font(.caption).foregroundStyle(Tema.gris)
                }
                if !store.privadoListo {
                    Text("Para ver en qué banco está, activa el espacio privado: agrega cargo-privado a tu clave de GitHub.").font(.footnote).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(l) { x in
                        VStack(spacing: 5) {
                            HStack {
                                LogoLugar(l: x)
                                Text(x.lugar).font(.subheadline.weight(.semibold))
                                Spacer()
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(x.moneda + " " + (Tapa.tapado ? "••••" : Self.dos(x.monto))).font(.subheadline.monospacedDigit())
                                    if x.moneda != "Bs" { Text("≈ \(Tapa.bs(x.bs))").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris) }
                                }
                            }
                            GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Tema.linea); Capsule().fill(Tema.bronce).frame(width: Tapa.tapado ? 0 : max(4, g.size.width * min(1, x.bs / max(cuenta, 1)))) } }.frame(height: 5)
                        }
                    }
                    if l.isEmpty { Text("Anota en qué banco o billetera la tienes, para que no se te olvide.").font(.footnote).foregroundStyle(Tema.gris) }
                    else if abs(falta) >= 1 {
                        Label(falta > 0 ? "\(Tapa.bs(falta)) entraron después: ¿dónde están?" : "\(Tapa.bs(-falta)) salieron después: ¿de dónde?", systemImage: "questionmark.circle").font(.footnote).foregroundStyle(Tema.ambar)
                    }
                    HStack {
                        Button(l.isEmpty ? "Anotar dónde está" : "Actualizar") { editar = true }.font(.subheadline.weight(.semibold))
                        Spacer()
                        if !l.isEmpty { Text("al \(LugarPlata.actualizado(fs))").font(.caption).foregroundStyle(Tema.gris) }
                    }
                }
            }
            .sheet(isPresented: $editar) { NavigationStack { LugaresForm(antes: l).pideOjo() }.environment(store).tint(Tema.bronce) }
        }
    }
    static func dos(_ x: Double) -> String { x.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "es_BO"))) }
}

struct LugaresForm: View {
    var antes: [LugarPlata]
    @Environment(Store.self) var store
    @Environment(\.dismiss) var cerrar
    struct Renglon: Identifiable { var id = UUID(); var lugar = "", moneda = "Bs", monto = "", cambio = "12"; var nuevo = true }
    @State private var rs: [Renglon] = []

    func lugar(_ r: Renglon) -> LugarPlata? {
        let n = r.lugar.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, let m = Accion.num(r.monto), m >= 0 else { return nil }
        guard r.moneda != "Bs" else { return LugarPlata(lugar: n, monto: m) }
        guard let c = Accion.num(r.cambio), c > 0 else { return nil }
        return LugarPlata(lugar: n, moneda: r.moneda, monto: m, cambio: c)
    }
    var repetido: Bool { let l = rs.map { $0.lugar.trimmingCharacters(in: .whitespaces).lowercased() }; return Set(l).count < l.count }
    var body: some View {
        let ls = rs.compactMap(lugar), total = ls.reduce(0) { $0 + $1.bs }, dice = store.datos?.capital?.cuenta ?? 0
        Form {
            ForEach($rs) { $r in
                Section {
                    if r.nuevo { TextField("Banco o billetera", text: $r.lugar) } else { HStack { LogoLugar(l: LugarPlata(lugar: r.lugar, moneda: r.moneda)); Text(r.lugar).font(.headline) } }
                    Picker("Moneda", selection: $r.moneda) { Text("Bs").tag("Bs"); Text("USD").tag("USD") }.pickerStyle(.segmented)
                    LabeledContent("Cuánto hay (\(r.moneda))") { TextField("0", text: $r.monto).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    if r.moneda != "Bs" { LabeledContent("1 USD = Bs") { TextField("12", text: $r.cambio).keyboardType(.decimalPad).multilineTextAlignment(.trailing) } }
                }
            }
            Section { Button { withAnimation { rs.append(Renglon()) } } label: { Label("Agregar otro lugar", systemImage: "plus") } } footer: { Text("Si ya no tienes plata en uno, ponlo en 0 y deja de mostrarse.") }
            Section {
                LabeledContent("Suma", value: F.bs(total))
                LabeledContent("La app dice", value: F.bs(dice))
                if abs(total - dice) >= 1 { Label(total > dice ? "Sobran \(F.bs(total - dice))" : "Faltan \(F.bs(dice - total))", systemImage: "exclamationmark.triangle").foregroundStyle(Tema.ambar) }
                else { Label("Cuadra.", systemImage: "checkmark.circle.fill").foregroundStyle(Tema.verde) }
            } footer: {
                if !store.cola.isEmpty { Text("Espera unos segundos: se está subiendo lo anterior.") }
                else if repetido { Text("Hay dos lugares con el mismo nombre.") }
                else if abs(total - dice) >= 1 { Text("Al guardar, el saldo de la app pasa a esta suma. Si es un gasto o una venta sin anotar, anótalo primero.") }
            }
        }
        .navigationTitle("¿Dónde está tu plata?").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            BotonCerrar()
            ToolbarItem(placement: .topBarTrailing) {
                Button("Guardar") {
                    guard let c = store.datos?.capital else { return }
                    guard store.guardar("dónde está la plata", .cuentas(ls)) else { return }
                    if abs(total - dice) >= 1 {
                        let n = "Cuadre: \(total < dice ? "faltaban" : "sobraban") Bs \(Accion.n(abs(total - dice).rounded()))"
                        _ = store.guardar("saldo: \(F.bs(total))", .capital(tipo: "saldo_cuenta", monto: (total * 100).rounded() / 100, nota: n, costo: c.invertido_acumulado, cobrado: c.cobrado_acumulado))
                    }
                    cerrar()
                }.disabled(rs.isEmpty || ls.count < rs.count || repetido || !store.cola.isEmpty)
            }
        }
        .onAppear { if rs.isEmpty { rs = antes.map { Renglon(lugar: $0.lugar, moneda: $0.moneda, monto: Accion.n($0.monto), cambio: Accion.n(($0.cambio * 100).rounded() / 100), nuevo: false) }; if rs.isEmpty { rs = [Renglon()] } } }
    }
}
