import SwiftUI
import UIKit

// «Aprende a usarla» (Santi, 01/01/2027): el Gerente enseña la app con una manito animada. Santi toca las pantallas de verdad y la guía
// avanza cuando lo hace. Mientras dura, la app está en MODO PRÁCTICA: nada se guarda ni se sube (ver `Store.practicar`).
// Para sumar una lección: marcar los lugares con `.objetivo("clave")` y agregarla en `Leccion.todas`.

struct Paso {
    enum Donde: Equatable { case nada, pestana(Int), seccion(Int, Int), clave(String), mas, guardar }
    enum Gesto { case toca, mira, escribe, desliza }
    enum Hasta { case boton, pestana(Int), seccion(Int, Int), aparece(String), cambia(String), guarda }
    var donde: Donde, gesto: Gesto, texto: String, hasta: Hasta
    /// si el lugar ya tiene algo elegido, el paso sobra
    var siVacio = false
    /// en qué parte del lugar se apoya la manito
    var punto = UnitPoint.center

    static func pestana(_ i: Int, _ t: String) -> Paso { .init(donde: .pestana(i), gesto: .toca, texto: t, hasta: .pestana(i)) }
    static func seccion(_ i: Int, _ j: Int, _ t: String) -> Paso { .init(donde: .seccion(i, j), gesto: .toca, texto: t, hasta: .seccion(i, j)) }
    static func mira(_ c: String, _ t: String) -> Paso { .init(donde: .clave(c), gesto: .mira, texto: t, hasta: .boton) }
    static func di(_ t: String) -> Paso { .init(donde: .nada, gesto: .mira, texto: t, hasta: .boton) }
    static func toca(_ c: String, abre: String, _ t: String) -> Paso { .init(donde: .clave(c), gesto: .toca, texto: t, hasta: .aparece(abre)) }
    static func escribe(_ c: String, _ t: String) -> Paso { .init(donde: .clave(c), gesto: .escribe, texto: t, hasta: .cambia(c), punto: .init(x: 0.85, y: 0.5)) }
    static func elige(_ c: String, _ t: String) -> Paso { .init(donde: .clave(c), gesto: .toca, texto: t, hasta: .cambia(c), siVacio: true, punto: .init(x: 0.8, y: 0.5)) }
}

struct Leccion: Identifiable {
    var id: Int, icono: String, titulo: String, logro: String, pasos: [Paso]
    static let todas: [Leccion] = [
        .init(id: 0, icono: "hand.tap", titulo: "Muévete por la app", logro: "Ya sabes dónde vive cada cosa.", pasos: [
            .di("Hola Santi. Te enseño la app nueva tocándola de verdad. Estás en práctica: nada de lo que hagas aquí se guarda."),
            .pestana(1, "Sigue la manito y toca Negocio: ahí están tu plata, tus ventas y tus clientes."),
            .seccion(1, 1, "Cada pestaña tiene secciones arriba. Toca Ventas."),
            .pestana(2, "Ahora toca Inventario."),
            .mira("unidades", "Aquí está todo lo que tienes, unidad por unidad. Tus pedidos ahora son la sección de al lado."),
            .pestana(3, "Toca Mercado. Es la antigua Precios, con mucho más adentro."),
            .pestana(4, "Toca Equipo: tus agentes, Decidir y el Control nuevo."),
            .pestana(0, "Y vuelve a Hoy. Con eso ya te ubicas."),
        ]),
        .init(id: 1, icono: "banknote", titulo: "Registra una venta", logro: "Producto, precio y canal: eso es todo.", pasos: [
            .init(donde: .mas, gesto: .toca, texto: "Hagamos una venta de mentira. Toca el + y elige «Registrar venta».", hasta: .aparece("venta-producto")),
            .elige("venta-producto", "Toca aquí y elige qué vendiste."),
            .escribe("venta-precio", "Escribe a cuánto lo vendiste. Por ejemplo, 5000."),
            .init(donde: .guardar, gesto: .toca, texto: "El código de la unidad y la ganancia se completaron solos. Toca Guardar y confirma.", hasta: .guarda),
            .pestana(1, "Veamos dónde quedó. Toca Negocio."),
            .seccion(1, 1, "Entra a Ventas."),
            .mira("venta-primera", "Ahí está, con su ganancia al lado. Como es práctica, se borra al terminar."),
        ]),
        .init(id: 2, icono: "target", titulo: "Mira tu plata", logro: "Ya sabes leer tu caja y tu meta.", pasos: [
            .pestana(1, "Toca Negocio."),
            .seccion(1, 0, "Toca Plata."),
            .mira("meta", "Tu meta del mes. Con «Cambiar» pones cuánto quieres ganar y te digo cuántas unidades faltan."),
            .mira("caja", "La plata que vas a tener en 7, 15 y 30 días."),
            .init(donde: .clave("caja-switch"), gesto: .toca, texto: "Toca este interruptor: suma lo que entraría si vendes lo que te queda.", hasta: .cambia("caja-switch"), punto: .init(x: 0.92, y: 0.5)),
            .mira("manos", "Y si alguien cobra por ti, aquí anotas cuánto te tiene que entregar."),
        ]),
        .init(id: 3, icono: "flag.checkered", titulo: "Sigue el plan de venta", logro: "Cada noche te dejo un paso nuevo ahí.", pasos: [
            .pestana(0, "Toca Hoy."),
            .toca("plan", abre: "plan-detalle", "Este es el plan de lo que estás vendiendo. Tócalo."),
            .mira("plan-detalle", "El día en que va, tu precio, cuánto ganas si se vende hoy y tu piso."),
            .mira("plan-diario", "Un cuadro por día. Cuando te deje una recomendación, la aceptas o la descartas aquí mismo."),
        ]),
        .init(id: 4, icono: "cart.badge.questionmark", titulo: "¿Lo compro o no?", logro: "Antes de comprar, pregúntale a la app.", pasos: [
            .pestana(3, "Toca Mercado."),
            .seccion(3, 1, "Entra a «¿Lo compro?»."),
            .mira("locompro-r", "La respuesta sale arriba: si conviene, cuánto ganas y hasta cuánto pagar."),
            .escribe("compro-precio", "Cambia el precio de eBay. Prueba uno alto, como 400."),
            .mira("locompro-r", "¿Viste cómo cambió la respuesta? Así decides en segundos."),
            .seccion(3, 3, "Ahora toca Simulador."),
            .init(donde: .clave("sim-plata"), gesto: .desliza, texto: "Desliza la barra: le dices cuánta plata tienes y te arma la mejor compra.", hasta: .cambia("sim-plata")),
            .mira("sim-r", "Esto es lo que más deja con esa plata, con su peor caso."),
        ]),
        .init(id: 5, icono: "person.2", titulo: "Anota un cliente", logro: "Nunca más se te olvida a quién escribirle.", pasos: [
            .pestana(1, "Toca Negocio."),
            .seccion(1, 3, "Entra a Clientes."),
            .init(donde: .clave("cli-vista"), gesto: .toca, texto: "Toca Personas. Solo tú ves esta parte.", hasta: .cambia("cli-vista"), punto: .init(x: 0.25, y: 0.5)),
            .toca("cli-anotar", abre: "persona-nombre", "Alguien te preguntó por un producto. Toca «Anotar un interesado»."),
            .init(donde: .clave("persona-nombre"), gesto: .escribe, texto: "Escribe un nombre de prueba.", hasta: .cambia("persona-nombre"), punto: .init(x: 0.25, y: 0.5)),
            .elige("nego-producto", "Elige qué le interesa. Por ejemplo, la RTX 4060."),
            .escribe("nego-ofrece", "¿Cuánto te ofrece? Pon 4700."),
            .init(donde: .guardar, gesto: .toca, texto: "Si ya tienes el producto, abajo ves cuánto te deja ese precio. Toca Guardar.", hasta: .guarda),
            .toca("nego-primera", abre: "nego-detalle", "Ya está en tu lista. Tócalo."),
            .mira("nego-detalle", "Tu precio, el suyo y lo que los separa. Más abajo anotas cada oferta, o «Cerró: vender» y la venta se llena sola."),
        ]),
        .init(id: 6, icono: "shippingbox.and.arrow.backward", titulo: "Entregas y fotos", logro: "Todo lo de una venta, en un solo lugar.", pasos: [
            .pestana(1, "Toca Negocio."),
            .seccion(1, 1, "Entra a Ventas."),
            .toca("venta-primera", abre: "venta-detalle", "Toca una venta para abrirla."),
            .mira("venta-entrega", "Aquí sigues la entrega: preparada, en camino, entregada."),
            .mira("venta-fotos", "Y con «Agregar» guardas fotos, videos o comprobantes. También puedes en un pedido o una unidad."),
        ]),
        .init(id: 7, icono: "heart.text.square", titulo: "Controla el negocio", logro: "Con una mirada sabes cómo estás.", pasos: [
            .pestana(4, "Toca Equipo."),
            .seccion(4, 2, "Entra a Control."),
            .init(donde: .clave("luz"), gesto: .toca, texto: "Cada luz es una parte del negocio. Toca esta para ver su regla.", hasta: .cambia("luz")),
            .mira("auditor", "El auditor busca lo que no cuadra. Con el ojito escondes lo que ya viste."),
            .toca("semanal", abre: "semana-detalle", "Y cada semana tienes tu informe. Tócalo."),
            .mira("semana-detalle", "Con las flechas miras semanas anteriores, y abajo lo puedes compartir."),
        ]),
    ]
}

// =====================================================================
// Dónde está cada cosa en la pantalla
// =====================================================================
private final class Sonda: UIView { var clave = "", valor = "" }
private struct SondaVista: UIViewRepresentable {
    var clave: String, valor: String
    func makeUIView(context: Context) -> Sonda { let s = Sonda(); s.isUserInteractionEnabled = false; s.clave = clave; s.valor = valor; Sondas.agregar(s); return s }
    func updateUIView(_ s: Sonda, context: Context) { s.clave = clave; s.valor = valor }
}
@MainActor private enum Sondas {
    static let todas = NSHashTable<Sonda>.weakObjects()
    static func agregar(_ s: Sonda) { todas.add(s) }
    static func viva(_ clave: String) -> Sonda? { todas.allObjects.first { $0.clave == clave && $0.window != nil && $0.bounds.width > 1 } }
    static func marco(_ clave: String) -> CGRect? { viva(clave).map { $0.convert($0.bounds, to: nil) } }
}
extension View {
    /// un lugar que la guía puede señalar; con `valor`, también sabe si Santi lo cambió
    @ViewBuilder func objetivo(_ clave: String, valor: String = "", id: Bool = true) -> some View {
        if id { background(SondaVista(clave: clave, valor: valor)).id("paseo-" + clave) } else { background(SondaVista(clave: clave, valor: valor)) }
    }
}
/// un ScrollView que baja solo hasta lo que la guía señala
struct ScrollGuiado<C: View>: View {
    @ViewBuilder var c: C
    @Environment(Store.self) var store
    var body: some View { ScrollViewReader { px in ScrollView { c }.sigueElPaseo(px, store) } }
}

// =====================================================================
// El motor: mira 12 veces por segundo dónde está el objetivo y si Santi ya hizo el paso
// =====================================================================
@MainActor final class GuiaVivo: ObservableObject {
    @Published var marco: CGRect?
    @Published var bien = false
    @Published var tarda = false
    /// hasta dónde llega el teclado (0 = cerrado)
    @Published var teclado: CGFloat = 0
}
@MainActor final class Guia: ObservableObject {
    static let shared = Guia()
    let vivo = GuiaVivo()
    @Published private(set) var leccion: Int?
    @Published private(set) var n = 0
    private var ventana: VentanaGuia?
    private var motor: Task<Void, Never>?
    fileprivate var guardo = false
    private var store: Store { .compartido }

    var activa: Bool { leccion != nil }
    var actual: Leccion? { leccion.flatMap { Leccion.todas.indices.contains($0) ? Leccion.todas[$0] : nil } }
    var paso: Paso? { actual.flatMap { $0.pasos.indices.contains(n) ? $0.pasos[n] : nil } }
    var terminada: Bool { actual.map { n >= $0.pasos.count } ?? false }
    var clave: String? { if case .clave(let c)? = paso?.donde { return c }; return nil }
    static var hechas: Set<Int> { Set(UserDefaults.standard.array(forKey: "lecciones_hechas") as? [Int] ?? []) }
    static var siguiente: Int { Leccion.todas.first { !hechas.contains($0.id) }?.id ?? 0 }

    func empezar(_ k: Int) {
        limpiarPantalla()
        store.verNovedades = false; store.paseo = nil
        if store.vistaAntes == nil { store.vistaAntes = UserDefaults.standard.string(forKey: "clientes_vista") ?? "tiendas" }
        UserDefaults.standard.set("tiendas", forKey: "clientes_vista")
        store.pestana = 0; store.seccion = k == 2 ? [1: 1] : [:]
        n = 0; leccion = k; store.pulso += 1
        mostrarVentana(); arrancar()
    }
    /// sale de la práctica: cierra lo que esté abierto ANTES de volver a guardar de verdad
    func salir() {
        motor?.cancel(); motor = nil
        limpiarPantalla()
        if let v = store.vistaAntes { UserDefaults.standard.set(v, forKey: "clientes_vista"); store.vistaAntes = nil }
        store.seccion = [:]; store.pestana = 0
        leccion = nil; n = 0; store.pulso += 1
        ventana?.isHidden = true; ventana = nil
    }
    private func limpiarPantalla() {
        store.practicaPriv = []; store.practicaVentas = []; store.toast = nil
        for w in ventanas where !(w is VentanaGuia) { w.endEditing(true); w.rootViewController?.dismiss(animated: false) }
        store.raiz += 1
    }
    func avanzar() {
        vivo.bien = false; vivo.tarda = false
        for w in ventanas where !(w is VentanaGuia) { w.endEditing(true) }
        // antes de dibujar el final, para que su estrella ya salga pintada
        if let l = actual, n + 1 == l.pasos.count { UserDefaults.standard.set(Array(Self.hechas.union([l.id])).sorted(), forKey: "lecciones_hechas") }
        withAnimation(.spring(duration: 0.45)) { n += 1 }
        if terminada {
            withAnimation { vivo.marco = nil }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else { arrancar() }
    }
    /// lo que se intenta guardar en la práctica
    func practicaGuardada() { guardo = true }

    func frena(_ p: CGPoint) -> Bool {
        guard activa, !store.bloqueada else { return false }
        guard let x = paso else { return true }
        // al escribir, elegir en un menú o confirmar una alerta hay que poder tocar otras partes
        if x.gesto == .escribe || x.siVacio || x.donde == .mas || x.donde == .guardar { return false }
        return !(vivo.marco?.insetBy(dx: -10, dy: -10).contains(p) ?? false)
    }
    /// si Santi no está donde toca este paso, lo lleva: la última pestaña y sección que la lección ya visitó
    private func volverAlCamino() {
        guard let l = actual else { return }
        var t: Int?, sec: (Int, Int)?
        for p in l.pasos.prefix(n + 1) { if case .pestana(let i) = p.donde { if p.donde != paso?.donde { t = i } }; if case .seccion(let a, let b) = p.donde { t = a; if p.donde != paso?.donde { sec = (a, b) } } }
        if let t, store.pestana != t { store.pestana = t }
        if let sec, sec.0 == t, (store.seccion[sec.0] ?? 0) != sec.1 { store.seccion[sec.0] = sec.1 }
    }

    /// la pestaña o la sección, sin buscarla
    func hazlo() {
        switch paso?.donde { case .pestana(let i): store.pestana = i; case .seccion(let t, let i): withAnimation { store.seccion[t] = i }; default: avanzar() }
    }

    private func arrancar() {
        motor?.cancel(); guardo = false; vivo.marco = nil
        motor = Task { [weak self] in
            let inicio = Date(); var valor: String?, ultimo: String?, quieto = Date(), volvio = false, vueltas = 0
            while let self, !Task.isCancelled, let p = self.paso {
                let m = self.buscar(p.donde)
                if let m, self.vivo.marco.map({ abs($0.minX - m.minX) + abs($0.minY - m.minY) + abs($0.width - m.width) + abs($0.height - m.height) > 1.5 }) ?? true { withAnimation(.spring(duration: 0.4)) { self.vivo.marco = m } }
                else if m == nil, self.vivo.marco != nil { withAnimation { self.vivo.marco = nil } }
                let t = Date().timeIntervalSince(inicio)
                if let c = self.clave, t > 0.4 + Double(vueltas) * 0.9, vueltas < 5, self.vivo.teclado == 0 { vueltas += 1; self.acercar(c) }
                if m == nil, p.donde != .nada, t > 2, !volvio { volvio = true; self.volverAlCamino() }
                if m == nil, t > 5, !self.vivo.tarda { self.vivo.tarda = true } else if m != nil, self.vivo.tarda { self.vivo.tarda = false }
                var listo = false
                switch p.hasta {
                case .boton: break
                case .pestana(let i): listo = self.store.pestana == i
                case .seccion(let a, let b): listo = (self.store.seccion[a] ?? 0) == b
                case .aparece(let c): listo = Sondas.viva(c) != nil
                case .guarda: listo = self.guardo
                case .cambia(let c):
                    if let v = Sondas.viva(c)?.valor {
                        if valor == nil { valor = v; if p.siVacio, !v.isEmpty { self.avanzar(); return } }
                        if v != ultimo { ultimo = v; quieto = Date() }
                        // al escribir, espera a que termine
                        listo = v != valor && !v.isEmpty && Date().timeIntervalSince(quieto) > (p.gesto == .toca ? 0.25 : 1.3)
                    }
                }
                if listo {
                    // si ya estaba donde tenía que estar, no lo hace repetir
                    if t < 0.25 { self.avanzar(); return }
                    withAnimation(.spring(duration: 0.3, bounce: 0.5)) { self.vivo.bien = true }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    try? await Task.sleep(for: .milliseconds(650)); if Task.isCancelled { return }
                    self.avanzar(); return
                }
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    // ---------- dónde señalar ----------
    private var ventanas: [UIWindow] { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows) }
    private func buscar(_ d: Paso.Donde) -> CGRect? {
        guard let w = ventanas.first(where: { !($0 is VentanaGuia) && $0.rootViewController != nil }) else { return nil }
        let pantalla = w.bounds, arriba = w.safeAreaInsets.top
        func visible(_ r: CGRect?) -> CGRect? {
            guard let x = r?.intersection(pantalla.inset(by: .init(top: arriba, left: 0, bottom: 0, right: 0))), !x.isNull, x.height > 8 else { return nil }; return x
        }
        switch d {
        case .nada: return nil
        case .clave(let c):
            // con la lista de opciones abierta, la luz no la tapa
            if paso?.siVacio == true, hay("ContextMenu", en: ventanas) { return nil }
            return visible(Sondas.marco(c))
        case .seccion(let t, let i): return visible(Sondas.marco("sec-\(t)-\(i)"))
        case .mas:
            // con el menú abierto, la manito salta a la opción
            for v in ventanas where !(v is VentanaGuia) { if let x = letrero("Registrar venta", en: v) { return x.insetBy(dx: -34, dy: -5) } }
            return CGRect(x: pantalla.width - 68, y: arriba + 1, width: 46, height: 42)
        case .guardar:
            // si la app pide confirmar, la manito pasa al «Guardar» de la pregunta
            var c = w.rootViewController
            while let x = c?.presentedViewController { c = x }
            if let a = c as? UIAlertController { return letrero("Guardar", en: a.view).map { $0.insetBy(dx: -24, dy: -8) } }
            return CGRect(x: pantalla.width - 118, y: arriba + 20, width: 98, height: 46)
        case .pestana(let i):
            var bs: [CGRect] = []
            func bajar(_ v: UIView, _ dentro: Bool) {
                let d = dentro || v is UITabBar, n = String(describing: type(of: v))
                if d, n.contains("TabButton") || n.contains("TabBarButton") { let r = v.convert(v.bounds, to: nil); if r.width > 30, !bs.contains(where: { abs($0.midX - r.midX) < 10 }) { bs.append(r) }; return }
                v.subviews.forEach { bajar($0, d) }
            }
            bajar(w, false); bs.sort { $0.midX < $1.midX }
            if bs.count == 5 { return bs[i].insetBy(dx: 2, dy: 0) }
            let c = 67 + CGFloat(i) * (pantalla.width - 134) / 4
            return CGRect(x: c - 40, y: pantalla.height - 79, width: 80, height: 54)
        }
    }

    /// baja o sube la pantalla hasta que se vea bien lo que hay que señalar
    private func acercar(_ c: String) {
        guard let s = Sondas.viva(c), let w = s.window else { return }
        var v: UIView? = s.superview
        while let x = v, !((x as? UIScrollView).map { $0.bounds.height > 300 } ?? false) { v = x.superview }
        guard let sc = v as? UIScrollView else { return }
        let r = s.convert(s.bounds, to: nil), techo = w.safeAreaInsets.top + 60
        // ya se ve entero entre el título y la tarjeta
        if r.minY > techo, r.maxY < w.bounds.height * 0.66 { return }
        if r.minY > techo, r.minY < techo + 90 { return }
        let tope = max(-sc.adjustedContentInset.top, sc.contentSize.height + sc.adjustedContentInset.bottom - sc.bounds.height)
        let y = min(max(sc.contentOffset.y + r.minY - techo - 24, -sc.adjustedContentInset.top), tope)
        if abs(y - sc.contentOffset.y) > 4 { sc.setContentOffset(CGPoint(x: sc.contentOffset.x, y: y), animated: true) }
    }
    private func letrero(_ t: String, en v: UIView) -> CGRect? {
        if let l = v as? UILabel, l.text == t, l.window != nil { return l.convert(l.bounds, to: nil) }
        for h in v.subviews { if let x = letrero(t, en: h) { return x } }
        return nil
    }
    private func hay(_ clase: String, en vs: [UIView]) -> Bool { vs.contains { !($0 is VentanaGuia) && (String(describing: type(of: $0)).contains(clase) || hay(clase, en: $0.subviews)) } }

    private func mostrarVentana() {
        guard ventana == nil, let e = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = VentanaGuia(windowScene: e); w.windowLevel = .normal + 1; w.backgroundColor = .clear
        let h = UIHostingController(rootView: GuiaCapa().environment(store)); h.view.backgroundColor = .clear; w.rootViewController = h
        w.isHidden = false; ventana = w; Tema.aplicarModo()
    }
}
/// por encima de todo (también de las hojas), pero solo la tarjeta recibe toques: lo demás llega a la app
final class VentanaGuia: UIWindow {
    var tarjeta = CGRect.zero
    /// además de la tarjeta, frena los toques fuera de lo iluminado: así nadie se pierde a mitad de una lección
    override func point(inside p: CGPoint, with e: UIEvent?) -> Bool { tarjeta.contains(p) || Guia.shared.frena(p) }
    override var canBecomeKey: Bool { false }
}

// ---------- modo práctica: nada sale del teléfono ----------
extension Store {
    var practicando: Bool { _ = pulso; return Guia.shared.activa }
    /// guarda de mentira: se ve en la app mientras dura la lección y desaparece al terminar
    func practicar(_ titulo: String, _ op: Op) -> Bool {
        switch op {
        case .venta(let v): practicaVentas += v.registros(hoy); practicaPriv.append(Pendiente(op: op, titulo: titulo, hoy: hoy, hora: hora, sello: ""))
        case .persona, .negociacion, .ofertaDicha, .negociacionEstado, .ventaCliente, .entrega, .caja, .cuentas: practicaPriv.append(Pendiente(op: op, titulo: titulo, hoy: hoy, hora: hora, sello: ""))
        default: aviso = "No se guardó: estás en práctica. Sal de la guía para hacerlo de verdad."; return false
        }
        mostrar(Toast(texto: "Práctica: así se guardaría. No se subió nada.", tipo: .ok)); Guia.shared.practicaGuardada()
        return true
    }
}

// =====================================================================
// Lo que se ve: luz sobre el objetivo, la manito y el Gerente explicando
// =====================================================================
struct GuiaCapa: View {
    @ObservedObject private var g = Guia.shared
    @ObservedObject private var vivo = Guia.shared.vivo
    @Environment(Store.self) var store
    var body: some View {
        GeometryReader { geo in
            let alto = geo.size.height, m = vivo.marco, luz = m?.insetBy(dx: -7, dy: -7)
            // la tarjeta va del lado contrario a lo que hay que tocar
            // con el teclado abierto va entre el campo y las teclas, si entra
            let cabe = vivo.teclado > 0 && (luz?.maxY ?? 0) + 165 < alto - vivo.teclado
            let arriba = vivo.teclado > 0 ? !cabe : (m.map { $0.midY > alto * 0.52 } ?? false)
            ZStack(alignment: .top) {
                if !store.bloqueada, g.activa {
                    ZStack {
                        Color.black.opacity(oscuro)
                        if let luz { RoundedRectangle(cornerRadius: min(24, luz.height / 2), style: .continuous).frame(width: luz.width, height: luz.height).position(x: luz.midX, y: luz.midY).blendMode(.destinationOut) }
                    }.compositingGroup().allowsHitTesting(false)
                    if let luz, let p = g.paso { Borde(r: luz, bien: vivo.bien); if p.gesto != .mira || p.donde == .nada { Manito(r: luz, gesto: p.gesto, punto: p.punto, bien: vivo.bien).id("\(g.leccion ?? 0)-\(g.n)") } }
                    if g.terminada { Confeti().id(g.leccion).allowsHitTesting(false) }
                    TarjetaGuia(leccion: g.leccion, n: g.n, tarda: vivo.tarda, bien: vivo.bien)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in (ventana as? VentanaGuia)?.tarjeta = r }
                        .padding(.horizontal, 12)
                        .frame(maxHeight: .infinity, alignment: arriba ? .top : .bottom)
                        .padding(.top, arriba ? (esGuardar ? 130 : 66) : 0).padding(.bottom, arriba ? 0 : vivo.teclado > 0 ? vivo.teclado + 8 : 104)
                        .animation(.spring(duration: 0.5), value: arriba)
                }
            }.frame(width: geo.size.width, height: alto)
        }
        .ignoresSafeArea().ignoresSafeArea(.keyboard)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { a in withAnimation { vivo.teclado = (a.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 300 } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation { vivo.teclado = 0 } }
        // si el campo ya tenía algo, queda marcado para escribir encima
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { a in
            guard g.paso?.gesto == .escribe, let c = a.object as? UITextField else { return }
            DispatchQueue.main.async { c.selectAll(nil) }
        }
        .onChange(of: store.bloqueada) { _, b in if b { (ventana as? VentanaGuia)?.tarjeta = .zero } }
    }
    var esGuardar: Bool { g.paso?.donde == .guardar }
    /// con un menú o una alerta por abrir, se oscurece menos
    var oscuro: Double { guard let p = g.paso else { return 0.55 }; if p.donde == .mas || p.donde == .guardar { return 0.18 }; return vivo.teclado > 0 || p.siVacio ? 0.22 : p.donde == .nada ? 0.55 : 0.5 }
    var ventana: UIWindow? { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0 is VentanaGuia } }
}

private struct Borde: View {
    var r: CGRect; var bien: Bool
    @State private var late = false
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        RoundedRectangle(cornerRadius: min(24, r.height / 2), style: .continuous).stroke(bien ? Tema.verde : Tema.bronce, lineWidth: 3)
            .shadow(color: (bien ? Tema.verde : Tema.bronce).opacity(0.9), radius: late ? 14 : 4).scaleEffect(late && !bien ? 1.02 : 1)
            .frame(width: r.width, height: r.height)
            .overlay { if bien { Image(systemName: "checkmark.circle.fill").font(.system(size: 40)).foregroundStyle(.white, Tema.verde).transition(.scale.combined(with: .opacity)) } }
            .position(x: r.midX, y: r.midY).allowsHitTesting(false)
            .onAppear { guard !quieto else { return }; withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { late = true } }
    }
}

/// la manito: llega, toca (con una onda), espera y vuelve a empezar
private struct Manito: View {
    var r: CGRect; var gesto: Paso.Gesto; var punto: UnitPoint; var bien: Bool
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        let p = CGPoint(x: r.minX + r.width * punto.x, y: r.minY + r.height * punto.y)
        TimelineView(.animation(paused: quieto)) { tl in
            let t = quieto ? 0.55 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.9) / 1.9
            let llega = suave(t / 0.35), aprieta = t > 0.35 && t < 0.52, onda = max(0, min(1, (t - 0.38) / 0.45)), lleva = gesto == .desliza ? suave((t - 0.4) / 0.45) : 0
            let dx = (1 - llega) * 46 + lleva * r.width * 0.28 - (gesto == .desliza ? r.width * 0.14 : 0), dy = (1 - llega) * 60
            ZStack {
                if onda > 0, onda < 1, gesto != .desliza { Circle().stroke(Tema.bronce, lineWidth: 3).frame(width: 16 + 62 * onda, height: 16 + 62 * onda).opacity(1 - onda).position(p) }
                Image(systemName: "hand.point.up.left.fill").font(.system(size: 42)).foregroundStyle(.white).shadow(color: .black.opacity(0.55), radius: 5, y: 3)
                    .scaleEffect(aprieta || lleva > 0 && lleva < 1 ? 0.82 : 1, anchor: .topLeading).position(x: p.x + 19 + dx, y: p.y + 21 + dy)
            }.opacity(bien ? 0 : t > 0.92 ? (1 - t) / 0.08 : min(1, t / 0.08))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    func suave(_ x: Double) -> Double { let v = max(0, min(1, x)); return v * v * (3 - 2 * v) }
}

private struct TarjetaGuia: View {
    /// el paso llega como dato desde la capa: así el texto, los puntos y la luz cambian siempre juntos
    var leccion: Int?, n: Int, tarda: Bool, bien: Bool
    private var g: Guia { .shared }
    private var actual: Leccion? { leccion.map { Leccion.todas[$0] } }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let l = actual {
                if n >= l.pasos.count { fin(l) } else { let p = l.pasos[n]
                    HStack(spacing: 8) {
                        Text("LECCIÓN \(l.id + 1) DE \(Leccion.todas.count)").font(.caption2.weight(.bold)).tracking(1).foregroundStyle(Tema.bronce)
                        Text("PRÁCTICA").font(.system(size: 9, weight: .heavy)).padding(.horizontal, 6).padding(.vertical, 3).background(Tema.verde.opacity(0.18), in: Capsule()).foregroundStyle(Tema.verde).accessibilityLabel("Modo práctica: no se guarda nada")
                        Spacer()
                        Button { g.salir() } label: { Text("Salir").font(.caption.weight(.semibold)).foregroundStyle(Tema.gris).frame(width: 44, height: 32, alignment: .trailing).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Avatar(agente: "gerente", tam: 46)
                        VStack(alignment: .leading, spacing: 3) { Text(l.titulo).font(.caption).foregroundStyle(Tema.gris); Hablando(texto: p.texto).id("\(l.id)-\(n)") }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 4) {
                        ForEach(l.pasos.indices, id: \.self) { i in Capsule().fill(i < n || (i == n && bien) ? Tema.verde : i == n ? Tema.bronce : Tema.suave).frame(width: i == n ? 18 : 7, height: 5) }
                        Spacer(minLength: 10)
                        switch p.hasta {
                        case .boton: boton("Entendido") { g.avanzar() }
                        case .pestana, .seccion: suelto("Hazlo por mí") { g.hazlo() }
                        default: if tarda { suelto("Saltar este paso") { g.avanzar() } } else { Text(p.gesto == .escribe ? "escribe tú" : p.gesto == .desliza ? "desliza tú" : "toca tú").font(.caption).foregroundStyle(Tema.gris) }
                        }
                    }.frame(minHeight: 36)
                }
            }
        }
        .padding(16).background(Tema.tarjeta, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Tema.bronce.opacity(0.5))).shadow(color: .black.opacity(0.35), radius: 18, y: 6)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge).tint(Tema.bronce)
    }
    func fin(_ l: Leccion) -> some View {
        let todas = Guia.hechas.count == Leccion.todas.count, sig = l.id + 1
        return VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 44)).foregroundStyle(Tema.verde).symbolEffect(.bounce, value: n)
            Text(todas ? "¡Ya sabes usar toda la app!" : "¡Bien hecho!").font(.title3.weight(.bold))
            Text(l.logro).font(.subheadline).foregroundStyle(Tema.gris).multilineTextAlignment(.center)
            HStack(spacing: 5) { ForEach(Leccion.todas) { x in Image(systemName: Guia.hechas.contains(x.id) ? "star.fill" : "star").font(.caption).foregroundStyle(Tema.bronce) } }.accessibilityLabel("\(Guia.hechas.count) de \(Leccion.todas.count) lecciones")
            if sig < Leccion.todas.count { Button { g.empezar(sig) } label: { Text("Siguiente: \(Leccion.todas[sig].titulo.lowercased())").font(.headline).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).padding(.vertical, 13).padding(.horizontal, 12).background(Tema.bronce, in: Capsule()).foregroundStyle(Tema.sobreAcento) }.buttonStyle(.plain) }
            Button(sig < Leccion.todas.count ? "Seguir después" : "Empezar a usarla") { g.salir() }.font(.subheadline.weight(.semibold)).frame(minHeight: 40)
            if sig < Leccion.todas.count { Text("Las encuentras en Ajustes → «Aprende a usarla».").font(.caption).foregroundStyle(Tema.gris) }
        }.frame(maxWidth: .infinity)
    }
    func boton(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).font(.subheadline.weight(.semibold)).padding(.horizontal, 18).padding(.vertical, 9).background(Tema.bronce, in: Capsule()).foregroundStyle(Tema.sobreAcento) }.buttonStyle(.plain) }
    func suelto(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(t).font(.caption.weight(.semibold)).foregroundStyle(Tema.bronce).frame(minHeight: 36).contentShape(Rectangle()) }.buttonStyle(.plain) }
}

/// el texto aparece como si lo fuera diciendo
private struct Hablando: View {
    var texto: String
    @State private var k = 0
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        Text(armado).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true).accessibilityLabel(texto)
            .task { if quieto { k = texto.count; return }; while k < texto.count, !Task.isCancelled { k += 1; try? await Task.sleep(for: .milliseconds(16)) } }
    }
    var armado: AttributedString {
        var a = AttributedString(texto.prefix(k)), b = AttributedString(texto.dropFirst(k)); a.foregroundColor = Tema.texto; b.foregroundColor = .clear; return a + b
    }
}

/// Ajustes → Aprende a usarla
struct LeccionesView: View {
    @Environment(Store.self) var store
    var body: some View {
        let h = Guia.hechas
        List {
            Section { ForEach(Leccion.todas) { l in
                Button { Guia.shared.empezar(l.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: l.icono).foregroundStyle(Tema.bronce).frame(width: 30)
                        VStack(alignment: .leading, spacing: 1) { Text(l.titulo).font(.subheadline.weight(.semibold)).foregroundStyle(Tema.texto); Text("\(l.pasos.count) pasos").font(.caption).foregroundStyle(Tema.gris) }
                        Spacer(); Image(systemName: h.contains(l.id) ? "checkmark.circle.fill" : "play.circle").foregroundStyle(h.contains(l.id) ? Tema.verde : Tema.bronce)
                    }.padding(.vertical, 4)
                }
            } } footer: { Text("Practicas en la app de verdad, pero nada se guarda ni se sube.") }
        }.navigationTitle("Aprende a usarla").navigationBarTitleDisplayMode(.inline)
    }
}
