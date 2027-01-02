import SwiftUI
import Charts
import Observation

// =====================================================================
// El ojito (Santi 01/01/2027): tapa tu plata en toda la app. Taparla es al toque; destaparla pide Face ID.
// Solo cambia lo que se MUESTRA: lo que se guarda en los archivos usa F.bs, nunca Tapa.bs.
// Quedan a la vista los precios de Mercado, de los anuncios y de las tiendas, que son públicos.
// =====================================================================
@Observable final class Ojo {
    static let uno = Ojo()
    private(set) var tapado = UserDefaults.standard.bool(forKey: "ocultar_invertido")
    func poner(_ v: Bool) { tapado = v; UserDefaults.standard.set(v, forKey: "ocultar_invertido") }
    @MainActor func tocar(_ store: Store) async {
        if tapado { guard await store.confirmarIdentidad(motivo: "Ver tu plata") else { return } }
        withAnimation(.easeInOut(duration: 0.2)) { poner(!tapado) }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

/// las cifras de tu plata, para mostrar
enum Tapa {
    static var tapado: Bool { Ojo.uno.tapado }
    static func bs(_ v: Double?) -> String { tapado && v != nil ? "Bs ••••" : F.bs(v) }
    static func usd(_ v: Double?) -> String { tapado && v != nil ? "USD ••••" : F.usd(v) }
    static func pct(_ v: Double?) -> String { tapado && v != nil ? "•• %" : F.pct(v) }
    static func signo(_ v: Double) -> String { tapado ? "••••" : G.signo(v) }
    static func miles(_ v: Double) -> String { tapado ? "••" : G.miles(v) }
    /// un texto que escribió el equipo: tapa los montos que nombra
    static func t(_ s: String) -> String {
        guard tapado else { return s }
        return s.replacingOccurrences(of: #"(?i)\b(Bs|USD)\.?\s?[−-]?\d+([.,]\d+)*"#, with: "$1 ••••", options: .regularExpression)
            .replacingOccurrences(of: #"(?<![\d.])\d{1,3}(\.\d{3})+(?!\d)"#, with: "••••", options: .regularExpression)
            .replacingOccurrences(of: #"[+−-]?\d+([.,]\d+)?\s?%"#, with: "•• %", options: .regularExpression)
    }
}

struct BotonOjo: View {
    @Environment(Store.self) var store
    var body: some View {
        Button { Task { await Ojo.uno.tocar(store) } } label: { Image(systemName: Tapa.tapado ? "eye.slash" : "eye") }
            .accessibilityLabel(Tapa.tapado ? "Mostrar tu plata" : "Ocultar tu plata")
    }
}

extension View {
    /// el eje de la plata desaparece con el ojito
    func ejePlata() -> some View { chartYAxis(Tapa.tapado ? .hidden : .automatic) }
    /// pantallas que traen tus montos ya escritos (saldos, correcciones, cierres): con la plata tapada, primero hay que destaparla
    func pideOjo() -> some View { modifier(PideOjo()) }
}
private struct PideOjo: ViewModifier {
    @Environment(Store.self) var store
    func body(content: Content) -> some View {
        if Tapa.tapado {
            Vacio(titulo: "Tu plata está tapada", texto: "Aquí se ven tus montos. Destápala para entrar.", icono: "eye.slash", boton: "Destapar") { Task { await Ojo.uno.tocar(store) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Tema.fondo)
        } else { content }
    }
}
