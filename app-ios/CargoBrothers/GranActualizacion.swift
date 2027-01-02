import SwiftUI

// La gran actualización (Santi, 01/01/2027): al abrir la app, una presentación animada de todo lo nuevo el índice que lleva a cada tarjeta
// por las pantallas de verdad. Sale una sola vez por versión; se repite desde Ajustes → «Ver la gran actualización».
// Próxima actualización grande: subir `version` y cambiar las láminas y las paradas.

enum GranActualizacion { static let version = 3 }

// =====================================================================
// El recorrido: cada parada es una tarjeta real de la app
// =====================================================================
struct Parada: Identifiable {
    var tab: Int, seccion: Int?, ancla: String, icono: String, titulo: String, texto: String
    var privada = false
    var id: String { ancla }
    static let pestanas = ["Hoy", "Negocio", "Inventario", "Mercado", "Equipo"]
    static let secciones: [Int: [String]] = [1: ["Plata", "Ventas", "Anuncios", "Clientes", "Tiendas"], 2: ["Unidades", "Pedidos", "Garantías", "Proveedores"],
                                             3: ["Qué traer", "¿Lo compro?", "Vendedores", "Simulador", "Gráficos"], 4: ["Equipo", "Decidir", "Control"]]
    var camino: [String] { [Self.pestanas[tab]] + (seccion.flatMap { Self.secciones[tab]?[$0] }.map { [$0] } ?? []) }

    static let todas: [Parada] = [
        .init(tab: 0, seccion: nil, ancla: "semaforo", icono: "heart.text.square", titulo: "El semáforo", texto: "La salud del negocio en un número del 0 al 100. Tócalo para ver por qué."),
        .init(tab: 0, seccion: nil, ancla: "plan", icono: "flag.checkered", titulo: "Plan de venta", texto: "Un espacio por día hasta vender. Cada noche el Gerente te deja una recomendación y tú contestas acá."),
        .init(tab: 0, seccion: nil, ancla: "abierto", icono: "tray.full", titulo: "Lo que tienes abierto", texto: "Todo lo que falta cobrar, pagar, entregar, devolver o resolver, con su botón para cerrarlo."),
        .init(tab: 1, seccion: 0, ancla: "lugares", icono: "mappin.and.ellipse", titulo: "¿Dónde está tu plata?", texto: "En qué banco o billetera está cada boliviano, para que no se te olvide."),
        .init(tab: 1, seccion: 0, ancla: "meta", icono: "target", titulo: "Tu meta del mes", texto: "Pon cuánto quieres ganar y te dice cuántas unidades te faltan. Abajo están «Cuadrar la caja» y «Cierre del mes»."),
        .init(tab: 1, seccion: 0, ancla: "caja", icono: "calendar.badge.clock", titulo: "La caja que viene", texto: "Cuánta plata vas a tener en 7, 15 y 30 días, contando lo que te deben y lo que debes."),
        .init(tab: 1, seccion: 0, ancla: "manos", icono: "person.badge.key", titulo: "Plata en manos de otros", texto: "Si alguien cobra o gasta por ti, acá ves cuánto te tiene que entregar.", privada: true),
        .init(tab: 1, seccion: 1, ancla: "ventas", icono: "banknote", titulo: "Ventas, cobros y pagos", texto: "Lo que te deben, lo que debes y cada venta con su ganancia. Registras todo con el botón + de arriba."),
        .init(tab: 1, seccion: 3, ancla: "personas", icono: "person.2", titulo: "Tus clientes", texto: "Anota quién pregunta y cuánto ofrece. Te avisa cuándo escribirle y cuánto ganarías a ese precio.", privada: true),
        .init(tab: 2, seccion: 0, ancla: "unidades", icono: "shippingbox", titulo: "Cada unidad con su código", texto: "R4-2 es la unidad 2 de tu pedido 4. Toca una para ver dónde está, su historia y sus fotos."),
        .init(tab: 2, seccion: 2, ancla: "garantias", icono: "checkmark.shield", titulo: "Garantías y reclamos", texto: "Hasta cuándo puedes reclamarle a eBay y las garantías que diste tú."),
        .init(tab: 2, seccion: 3, ancla: "proveedores", icono: "star.bubble", titulo: "Proveedores con puntaje", texto: "Marca cómo llegó cada compra y cada vendedor saca su nota.", privada: true),
        .init(tab: 3, seccion: 1, ancla: "locompro", icono: "questionmark.circle", titulo: "¿Lo compro?", texto: "Pones el producto y el precio de eBay. Te contesta sí o no, cuánto ganarías y cuánto pagar como máximo."),
        .init(tab: 3, seccion: 2, ancla: "vendedores", icono: "storefront", titulo: "Vendedores de eBay", texto: "Los más baratos de hoy, comparados: votos, devoluciones y cuántas unidades tienen."),
        .init(tab: 3, seccion: 3, ancla: "simulador", icono: "slider.horizontal.3", titulo: "Simulador de capital", texto: "Mueve la barra de plata y te arma la compra que más deja, o la más segura."),
        .init(tab: 3, seccion: 4, ancla: "generaciones", icono: "chart.bar.xaxis", titulo: "Gráficos nuevos", texto: "Qué generación deja más, lo que no compramos, temporadas y demanda por ciudad."),
        .init(tab: 4, seccion: 2, ancla: "auditor", icono: "magnifyingglass.circle", titulo: "El auditor", texto: "Busca cosas que no cuadran y te avisa. Nunca cambia nada solo."),
        .init(tab: 4, seccion: 2, ancla: "semanal", icono: "doc.text.magnifyingglass", titulo: "Informe semanal", texto: "Cómo cerró la semana, comparada con la anterior. El domingo a las 20:15 te llega el aviso."),
    ]
    static func numero(_ ancla: String) -> Int { todas.firstIndex { $0.ancla == ancla } ?? 0 }
}

extension Store {
    var parada: Parada? { paseo.flatMap { Parada.todas.indices.contains($0) ? Parada.todas[$0] : nil } }
    func empezarPaseo(_ n: Int) {
        if paseo == nil { vistaAntes = UserDefaults.standard.string(forKey: "clientes_vista") ?? "tiendas"; UserDefaults.standard.set("personas", forKey: "clientes_vista") }
        withAnimation(.spring(duration: 0.5)) { verNovedades = false; paseo = n }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }
    /// al salir, Clientes vuelve a mostrar lo que Santi tenía elegido
    func terminarPaseo() {
        if let v = vistaAntes { UserDefaults.standard.set(v, forKey: "clientes_vista"); vistaAntes = nil }
        withAnimation(.spring(duration: 0.4)) { paseo = nil }
    }
}

/// marca una tarjeta para el recorrido: la pantalla baja hasta ella y el borde late mientras se explica
private struct Foco: ViewModifier {
    let clave: String
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var late = false
    func body(content: Content) -> some View {
        let on = store.parada?.ancla == clave
        content.objetivo(clave).overlay {
            if on {
                RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Tema.bronce, lineWidth: late ? 3.5 : 1.5)
                    .shadow(color: Tema.bronce.opacity(late ? 0.8 : 0.2), radius: late ? 12 : 3)
                    .allowsHitTesting(false).transition(.opacity)
                    .onAppear { if quieto { late = true } else { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { late = true } } }
                    .onDisappear { late = false }
            }
        }
    }
}
extension View {
    func paseo(_ clave: String) -> some View { modifier(Foco(clave: clave)) }
    /// dentro de un ScrollViewReader: sigue al recorrido
    func sigueElPaseo(_ px: ScrollViewProxy, _ store: Store) -> some View {
        modifier(SigueElPaseo(px: px))
    }
}
private struct SigueElPaseo: ViewModifier {
    let px: ScrollViewProxy
    @EnvironmentObject var store: Store
    func body(content: Content) -> some View {
        content.task(id: "\(store.paseo ?? -1)") {
            guard let a = store.parada?.ancla else { return }
            // espera a que la sección se dibuje; si los datos tardan en dibujarse, lo intenta otra vez
            for ms in [450, 700] {
                try? await Task.sleep(for: .milliseconds(ms))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.6)) { px.scrollTo("paseo-" + a, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            }
        }
    }
}

/// la tarjeta que acompaña el recorrido, encima de la barra de pestañas
struct GuiaPaseo: View {
    @EnvironmentObject var store: Store
    @State private var fiesta = false
    var body: some View {
        if let n = store.paseo {
            ZStack(alignment: .bottom) {
                if n >= Parada.todas.count { Confeti().allowsHitTesting(false).ignoresSafeArea() }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 4) { ForEach(0..<Parada.todas.count, id: \.self) { i in Capsule().fill(i <= n ? Tema.bronce : Tema.suave).frame(height: 3) } }
                    if let p = store.parada {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: p.icono).font(.title2).foregroundStyle(Tema.bronce).frame(width: 34).symbolEffect(.bounce, value: n)
                            VStack(alignment: .leading, spacing: 4) {
                                Camino(p.camino)
                                Text(p.titulo).font(.headline)
                                Text(p.texto).font(.subheadline).foregroundStyle(Tema.gris).fixedSize(horizontal: false, vertical: true)
                                if p.privada, !store.privadoListo { Label("Se abre cuando agregues cargo-privado a tu clave de GitHub.", systemImage: "lock").font(.caption).foregroundStyle(Tema.ambar).fixedSize(horizontal: false, vertical: true) }
                            }
                            Spacer(minLength: 0)
                            Button { store.terminarPaseo() } label: { Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(Tema.gris).frame(width: 36, height: 36).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Salir del recorrido")
                        }.id(n).transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                        HStack {
                            Button("Atrás") { store.empezarPaseo(n - 1) }.disabled(n == 0).opacity(n == 0 ? 0.3 : 1)
                            Spacer(); Text("\(n + 1) de \(Parada.todas.count)").font(.caption.monospacedDigit()).foregroundStyle(Tema.gris); Spacer()
                            Button { store.empezarPaseo(n + 1) } label: { Text(n + 1 == Parada.todas.count ? "Terminar" : "Siguiente").padding(.horizontal, 18).padding(.vertical, 9).background(Tema.bronce, in: Capsule()).foregroundStyle(Tema.sobreAcento) }.buttonStyle(.plain)
                        }.font(.subheadline.weight(.semibold)).tint(Tema.bronce)
                    } else {
                        VStack(spacing: 8) {
                            Text("Ya la conoces toda").font(.title3.weight(.semibold))
                            Text("Puedes repetirlo cuando quieras en Ajustes → «Aprende a usarla».").font(.subheadline).foregroundStyle(Tema.gris).multilineTextAlignment(.center)
                            Button { store.terminarPaseo(); store.destino = .hoy } label: { Text("Empezar a usarla").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 12).background(Tema.bronce, in: Capsule()).foregroundStyle(Tema.sobreAcento) }.buttonStyle(.plain)
                        }.frame(maxWidth: .infinity)
                    }
                }
                .padding(16).background(Tema.tarjeta, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Tema.bronce.opacity(0.5)))
                .shadow(color: .black.opacity(0.3), radius: 18, y: 6)
                .padding(.horizontal, 12).padding(.bottom, 62)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct Camino: View {
    var l: [String]
    init(_ l: [String]) { self.l = l }
    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(l.enumerated()), id: \.offset) { i, t in
                if i > 0 { Image(systemName: "chevron.right").font(.caption2.weight(.bold)) }
                Text(t)
            }
        }.font(.caption.weight(.semibold)).foregroundStyle(Tema.bronce).accessibilityElement(children: .combine)
    }
}

// =====================================================================
// La presentación
// =====================================================================
struct Lamina: Identifiable { var id: Int; var titulo: String; var texto: String; var camino: [String]; var ancla: String }

struct GranActualizacionView: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var quieto
    var cerrar: () -> Void
    @State private var pagina = {
        #if DEBUG
        return UserDefaults.standard.integer(forKey: "novedades-pagina")
        #else
        return 0
        #endif
    }()
    static let laminas: [Lamina] = [
        .init(id: 1, titulo: "Nuevas pestañas", texto: "Nada se perdió: Pedidos, Precios y Decidir ahora viven dentro de las nuevas.", camino: ["Abajo de la pantalla"], ancla: "semaforo"),
        .init(id: 2, titulo: "Vender en segundos", texto: "Producto, precio y canal. El código de la unidad, el costo y la ganancia se completan solos.", camino: ["Hoy", "botón +", "Registrar venta"], ancla: "ventas"),
        .init(id: 3, titulo: "Tu plata, hacia adelante", texto: "Cuánta caja vas a tener en 30 días, tu meta del mes y el cierre listo.", camino: ["Negocio", "Plata"], ancla: "meta"),
        .init(id: 4, titulo: "Un plan para cada día", texto: "El Gerente mira clics, chats y competencia, y te recomienda el próximo paso. Nunca bajo tu piso.", camino: ["Hoy", "Plan de venta"], ancla: "plan"),
        .init(id: 5, titulo: "¿Lo compro? Sí o no", texto: "Pones el precio de eBay y te dice cuánto ganarías y cuánto pagar como máximo.", camino: ["Mercado", "¿Lo compro?"], ancla: "locompro"),
        .init(id: 6, titulo: "Cada cliente, cada oferta", texto: "Quién preguntó, cuánto ofreció y cuándo volver a escribirle. Solo tú lo ves.", camino: ["Negocio", "Clientes", "Personas"], ancla: "personas"),
        .init(id: 7, titulo: "Entregas y fotos", texto: "Sigue cada entrega y guarda fotos, videos y comprobantes en la venta, el pedido o la unidad.", camino: ["Negocio", "Ventas", "toca una venta"], ancla: "ventas"),
        .init(id: 8, titulo: "La app te cuida", texto: "Un semáforo, un auditor que busca errores y un informe cada semana. Este número es el tuyo, de hoy.", camino: ["Equipo", "Control"], ancla: "auditor"),
    ]
    var ultima: Int { Self.laminas.count + 1 }

    var body: some View {
        ZStack {
            Tema.fondo.ignoresSafeArea()
            Aurora(quieta: quieto).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    ForEach(0...ultima, id: \.self) { k in Capsule().fill(k <= pagina ? Tema.bronce : Tema.gris.opacity(0.25)).frame(height: 4) }
                    Button("Saltar") { cerrar() }.fixedSize().font(.subheadline.weight(.semibold)).tint(Tema.gris).padding(.leading, 10).frame(minHeight: 44)
                }.padding(.horizontal, 20)
                TabView(selection: $pagina) {
                    PortadaNueva(activa: pagina == 0 && !store.bloqueada).tag(0)
                    ForEach(Self.laminas) { l in LaminaView(l: l, activa: pagina == l.id && !store.bloqueada).tag(l.id) }
                    IndiceNuevo(activa: pagina == ultima) { n in cerrar(); store.empezarPaseo(n) }.tag(ultima)
                }.tabViewStyle(.page(indexDisplayMode: .never))
                pie.padding(.horizontal, 20).padding(.bottom, 10)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onChange(of: pagina) { _, _ in UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    }

    @ViewBuilder var pie: some View {
        if pagina == ultima {
            boton(Guia.hechas.isEmpty ? "Enséñame a usarla" : "Seguir aprendiendo", "hand.tap.fill") { cerrar(); Guia.shared.empezar(Guia.siguiente) }
        } else {
            HStack(spacing: 10) {
                if let l = Self.laminas.first(where: { $0.id == pagina }) {
                    Button { cerrar(); Guia.shared.empezar(l.id - 1) } label: {
                        Label("Probarlo", systemImage: "hand.tap").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
                            .background(Tema.bronce.opacity(0.16), in: Capsule()).foregroundStyle(Tema.bronce)
                    }.buttonStyle(.plain).transition(.move(edge: .leading).combined(with: .opacity))
                }
                boton(pagina == 0 ? "Mira lo nuevo" : "Siguiente", nil) { withAnimation(.spring(duration: 0.5)) { pagina += 1 } }
            }.animation(.spring(duration: 0.4), value: pagina == 0)
        }
    }
    func boton(_ t: String, _ icono: String?, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { HStack { if let icono { Image(systemName: icono) }; Text(t) }.font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15).background(Tema.bronce, in: Capsule()).foregroundStyle(Tema.sobreAcento) }.buttonStyle(.plain)
    }
}

/// luces que se mueven despacio y chispas que suben
struct Aurora: View {
    var quieta: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: quieta)) { tl in
            Canvas { c, s in
                let t = quieta ? 0 : tl.date.timeIntervalSinceReferenceDate
                let r = s.width * 0.95
                for (i, color) in [Tema.bronce, Tema.verde, Tema.ambar].enumerated() {
                    let a = t * 0.16 + Double(i) * 2.1
                    let p = CGPoint(x: s.width * (0.5 + 0.45 * cos(a)), y: s.height * (0.34 + 0.26 * sin(a * 1.3)))
                    c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .radialGradient(Gradient(colors: [color.opacity(i == 0 ? 0.26 : 0.10), color.opacity(0)]), center: p, startRadius: 0, endRadius: r))
                }
                guard !quieta else { return }
                for i in 0..<26 {
                    let k = Double(i), v = (t * (0.025 + 0.02 * (k * 0.37).truncatingRemainder(dividingBy: 1)) + k * 0.618).truncatingRemainder(dividingBy: 1)
                    let x = s.width * ((k * 0.381).truncatingRemainder(dividingBy: 1)) + 12 * sin(t * 0.6 + k), y = s.height * (1 - v), d = 1.5 + 2 * (k * 0.53).truncatingRemainder(dividingBy: 1)
                    c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(Tema.bronce.opacity(0.7 * sin(v * .pi))))
                }
            }
        }.accessibilityHidden(true)
    }
}

struct Confeti: View {
    @State private var inicio = Date()
    @Environment(\.accessibilityReduceMotion) private var quieto
    var body: some View {
        if !quieto {
            TimelineView(.animation) { tl in
                Canvas { c, s in
                    let t = tl.date.timeIntervalSince(inicio); guard t < 4 else { return }
                    let cs = [Tema.bronce, Tema.verde, Tema.ambar, Tema.texto]
                    for i in 0..<90 {
                        let k = Double(i), ang = -Double.pi / 2 + (((k * 0.618).truncatingRemainder(dividingBy: 1)) - 0.5) * 1.9, v = 480 + 520 * ((k * 0.377).truncatingRemainder(dividingBy: 1))
                        let x = s.width / 2 + cos(ang) * v * t * 0.6, y = s.height * 0.75 + sin(ang) * v * t + 420 * t * t
                        var g = c; g.translateBy(x: x, y: y); g.rotate(by: .radians(t * 5 + k)); g.opacity = max(0, 1 - t / 3.6)
                        g.fill(Path(CGRect(x: -4, y: -2.5, width: 8, height: 5)), with: .color(cs[i % 4]))
                    }
                }
            }
        }
    }
}

// ---------- portada ----------
struct PortadaNueva: View {
    var activa: Bool
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var p = 0
    @State private var gira = false
    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle().trim(from: 0, to: p > 0 ? 0.82 : 0).stroke(AngularGradient(colors: [Tema.bronce.opacity(0), Tema.bronce], center: .center), style: StrokeStyle(lineWidth: 2.5 - CGFloat(i) * 0.6, lineCap: .round))
                        .frame(width: 176 + CGFloat(i) * 38).rotationEffect(.degrees(gira ? (i % 2 == 0 ? 360 : -360) : 0))
                        .animation(quieto ? nil : .linear(duration: 9 + Double(i) * 5).repeatForever(autoreverses: false), value: gira)
                }
                Image("Logo").resizable().renderingMode(.template).scaledToFit().frame(width: 124).foregroundStyle(Tema.texto)
                    .scaleEffect(p > 0 ? 1 : 0.4).opacity(p > 0 ? 1 : 0).rotation3DEffect(.degrees(p > 0 ? 0 : 90), axis: (0, 1, 0))
            }.frame(height: 260)
            VStack(spacing: 10) {
                Text("LA GRAN ACTUALIZACIÓN").font(.caption.weight(.bold)).tracking(p > 1 ? 3.5 : 12).foregroundStyle(Tema.bronce).lineLimit(1).entra(p > 1)
                Text("Tu negocio entero,\nen una sola app").font(.system(size: 34, weight: .bold, design: .rounded)).multilineTextAlignment(.center).entra(p > 2)
                Text("Te muestro qué cambió y dónde está cada cosa.").font(.subheadline).foregroundStyle(Tema.gris).multilineTextAlignment(.center).entra(p > 3)
            }
            HStack(spacing: 0) {
                dato(36, "ideas tuyas", 4); dato(5, "pestañas", 5); dato(GranActualizacionView.laminas.count, "cosas grandes", 6)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .task(id: activa) {
            guard activa else { return }
            gira = true
            if quieto { p = 7; return }
            for k in 1...7 { guard p < k else { continue }; try? await Task.sleep(for: .milliseconds(k == 1 ? 250 : 380)); if Task.isCancelled { return }; withAnimation(.spring(duration: 0.8, bounce: 0.25)) { p = k } }
        }
    }
    func dato(_ n: Int, _ t: String, _ k: Int) -> some View {
        VStack(spacing: 2) { Text("\(p > k ? n : 0)").font(.title.weight(.bold).monospacedDigit()).contentTransition(.numericText(value: Double(p > k ? n : 0))).foregroundStyle(Tema.bronce); Text(t).font(.caption).foregroundStyle(Tema.gris) }
            .frame(maxWidth: .infinity).entra(p > k - 1)
    }
}
extension View {
    /// aparece subiendo y enfocándose
    func entra(_ on: Bool) -> some View { opacity(on ? 1 : 0).offset(y: on ? 0 : 18).blur(radius: on ? 0 : 6) }
}

// ---------- cada lámina: la escena animada arriba, la explicación abajo ----------
struct LaminaView: View {
    var l: Lamina; var activa: Bool
    @State private var on = false
    var body: some View {
        GeometryReader { g in
            let alto = min(g.size.height * 0.58, 400)
            VStack(spacing: 24) {
                Spacer(minLength: 0)
                Group {
                    switch l.id {
                    case 1: EscenaPestanas(activa: activa)
                    case 2: EscenaVenta(activa: activa)
                    case 3: EscenaPlata(activa: activa)
                    case 4: EscenaPlan(activa: activa)
                    case 5: EscenaCompra(activa: activa)
                    case 6: EscenaCliente(activa: activa)
                    case 7: EscenaEntrega(activa: activa)
                    default: EscenaControl(activa: activa)
                    }
                }
                .frame(width: 330, height: 350).scaleEffect(min(1.12, min(alto / 350, (g.size.width - 32) / 330)))
                .frame(height: alto).accessibilityHidden(true)
                VStack(spacing: 10) {
                    Text(l.titulo).font(.system(size: 30, weight: .bold, design: .rounded)).multilineTextAlignment(.center).entra(on)
                    Text(l.texto).font(.body).foregroundStyle(Tema.gris).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).entra(on)
                    Camino(l.camino).padding(.horizontal, 14).padding(.vertical, 8).background(Tema.bronce.opacity(0.14), in: Capsule()).padding(.top, 4).entra(on)
                }.padding(.horizontal, 24)
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity)
        }
        .task(id: activa) { if activa { try? await Task.sleep(for: .milliseconds(150)); if Task.isCancelled { return } }; withAnimation(.spring(duration: 0.7)) { on = activa } }
    }
}

/// repite una animación por pasos mientras la lámina está a la vista
struct Escena<C: View>: View {
    var activa: Bool; var pasos: Int; var ritmo = 0.9; var pausa = 2.2; var ejemplo = true
    @ViewBuilder var c: (Int) -> C
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var k = 0
    var body: some View {
        c(k).frame(maxWidth: .infinity, maxHeight: .infinity).padding(18)
            .background(Tema.tarjeta, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(LinearGradient(colors: [Tema.bronce.opacity(0.6), Tema.linea], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(alignment: .topTrailing) { if ejemplo { Text("EJEMPLO").font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(Tema.gris).padding(14) } }
            .shadow(color: .black.opacity(0.18), radius: 20, y: 10)
            .task(id: activa) {
                guard activa else { k = 0; return }
                if quieto { k = pasos; return }
                while !Task.isCancelled {
                    for i in 1...pasos { try? await Task.sleep(for: .seconds(i == 1 ? 0.5 : ritmo)); if Task.isCancelled { return }; withAnimation(.spring(duration: 0.6, bounce: 0.25)) { k = i } }
                    try? await Task.sleep(for: .seconds(pausa)); if Task.isCancelled { return }
                    withAnimation(.easeInOut(duration: 0.35)) { k = 0 }
                }
            }
    }
}

struct EscenaPestanas: View {
    var activa: Bool
    @Namespace private var ns
    private let nuevas = [("house", "Hoy", "semáforo y plan", ""), ("banknote", "Negocio", "plata, ventas, clientes", ""), ("shippingbox", "Inventario", "unidades, garantías", "Pedidos"), ("chart.line.uptrend.xyaxis", "Mercado", "¿lo compro?, simulador", "Precios"), ("person.3", "Equipo", "control y auditor", "Decidir")]
    var body: some View {
        Escena(activa: activa, pasos: 7, ritmo: 0.55, pausa: 3.2, ejemplo: false) { k in
            VStack(spacing: 9) {
                HStack(spacing: 8) { Text("Antes").font(.caption).foregroundStyle(Tema.gris); ForEach(["Pedidos", "Precios", "Decidir"], id: \.self) { t in if k < destino(t) { vieja(t) } }; Spacer(minLength: 0) }.frame(height: 30)
                ForEach(Array(nuevas.enumerated()), id: \.offset) { i, n in
                    HStack(spacing: 12) {
                        Image(systemName: n.0).font(.headline).foregroundStyle(Tema.sobreAcento).frame(width: 40, height: 40).background(Tema.bronce, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 1) { HStack(spacing: 6) { Text(n.1).font(.subheadline.weight(.bold)); if i == 1 || i == 2 || i == 3 { Text("NUEVA").font(.system(size: 8, weight: .heavy)).padding(.horizontal, 5).padding(.vertical, 2).background(Tema.verde.opacity(0.2), in: Capsule()).foregroundStyle(Tema.verde) } }; Text(n.2).font(.caption2).foregroundStyle(Tema.gris).lineLimit(1) }
                        Spacer(minLength: 0)
                        if !n.3.isEmpty, k >= destino(n.3) { vieja(n.3) }
                    }.frame(height: 44).opacity(k > i / 2 ? 1 : 0).offset(x: k > i / 2 ? 0 : 60)
                }
            }
        }
    }
    func destino(_ t: String) -> Int { t == "Pedidos" ? 5 : t == "Precios" ? 6 : 7 }
    func vieja(_ t: String) -> some View { Text(t).font(.caption2.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 5).background(Tema.suave, in: Capsule()).fixedSize().matchedGeometryEffect(id: t, in: ns) }
}

struct EscenaVenta: View {
    var activa: Bool
    var body: some View {
        Escena(activa: activa, pasos: 6, ritmo: 0.75) { k in
            VStack(spacing: 12) {
                fila("Producto", "RTX 4060", k > 0); fila("Precio", "Bs 4.950", k > 1); fila("Canal", "Marketplace", k > 2)
                Text(k > 3 ? "Guardado" : "Guardar").font(.subheadline.weight(.bold)).contentTransition(.opacity).frame(maxWidth: .infinity).padding(.vertical, 11).background(k > 3 ? Tema.verde : Tema.bronce, in: Capsule()).foregroundStyle(Tema.sobreAcento).scaleEffect(k == 4 ? 0.95 : 1)
                HStack(spacing: 12) {
                    Image(systemName: k > 4 ? "checkmark.seal.fill" : "shippingbox.fill").font(.title2).contentTransition(.symbolEffect(.replace)).foregroundStyle(k > 4 ? Tema.verde : Tema.bronce)
                    VStack(alignment: .leading, spacing: 1) { Text("R3-1").font(.headline.monospaced()); Text(k > 4 ? "Vendida" : "En stock").font(.caption).foregroundStyle(Tema.gris).contentTransition(.opacity) }
                    Spacer()
                    Text("+Bs 400").font(.title2.weight(.bold)).foregroundStyle(Tema.verde).scaleEffect(k > 5 ? 1 : 0.2).opacity(k > 5 ? 1 : 0)
                }.padding(14).background(Tema.suave.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
            }.padding(.top, 14)
        }
    }
    func fila(_ a: String, _ b: String, _ on: Bool) -> some View {
        HStack { Text(a).foregroundStyle(Tema.gris); Spacer(); Text(b).fontWeight(.semibold).opacity(on ? 1 : 0).offset(x: on ? 0 : 24) }.font(.subheadline).padding(.vertical, 9).overlay(alignment: .bottom) { Rectangle().fill(Tema.linea).frame(height: 1) }
    }
}

private struct Curva: Shape {
    func path(in r: CGRect) -> Path {
        let ys: [CGFloat] = [0.72, 0.60, 0.68, 0.42, 0.50, 0.22, 0.10]
        var p = Path(); let pts = ys.enumerated().map { CGPoint(x: r.width * CGFloat($0.offset) / CGFloat(ys.count - 1), y: r.height * $0.element) }
        p.move(to: pts[0])
        for i in 1..<pts.count { let a = pts[i - 1], b = pts[i], m = (a.x + b.x) / 2; p.addCurve(to: b, control1: CGPoint(x: m, y: a.y), control2: CGPoint(x: m, y: b.y)) }
        return p
    }
}
struct EscenaPlata: View {
    var activa: Bool
    var body: some View {
        Escena(activa: activa, pasos: 4, ritmo: 1.1) { k in
            VStack(alignment: .leading, spacing: 14) {
                Text("La caja que viene").font(.caption.weight(.semibold)).foregroundStyle(Tema.gris)
                let v = [6200, 6200, 7900, 9400, 11800][min(k, 4)]
                Text(F.bs(Double(v))).font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit()).contentTransition(.numericText(value: Double(v)))
                Curva().trim(from: 0, to: CGFloat(k) / 4).stroke(Tema.verde, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).frame(height: 92)
                HStack { ForEach(["hoy", "7 días", "15 días", "30 días"], id: \.self) { Text($0).frame(maxWidth: .infinity) } }.font(.caption2).foregroundStyle(Tema.gris)
                HStack(spacing: 14) {
                    ZStack { Circle().stroke(Tema.suave, lineWidth: 8); Circle().trim(from: 0, to: CGFloat(k) / 4 * 0.72).stroke(Tema.bronce, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90)); Image(systemName: "target").foregroundStyle(Tema.bronce) }.frame(width: 62, height: 62)
                    VStack(alignment: .leading, spacing: 2) { Text("Meta del mes").font(.subheadline.weight(.semibold)); Text("te faltan 2 unidades").font(.caption).foregroundStyle(Tema.gris) }
                }
            }
        }
    }
}

struct EscenaPlan: View {
    var activa: Bool
    var body: some View {
        Escena(activa: activa, pasos: 7, ritmo: 0.6) { k in
            VStack(alignment: .leading, spacing: 16) {
                Text("Día \(k)").font(.system(size: 34, weight: .bold, design: .rounded)).contentTransition(.numericText(value: Double(k)))
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(1...7, id: \.self) { i in VStack(spacing: 5) { RoundedRectangle(cornerRadius: 6).fill(i == k ? Tema.bronce : Tema.bronce.opacity(0.35)).frame(height: k >= i ? CGFloat([30, 62, 44, 88, 58, 96, 74][i - 1]) : 6); Text("\(i)").font(.caption2).foregroundStyle(i == k ? Tema.bronce : Tema.gris) } }
                }.frame(height: 116, alignment: .bottom)
                GeometryReader { g in
                    Capsule().fill(LinearGradient(colors: [Tema.verde, Tema.ambar, Tema.rojo], startPoint: .leading, endPoint: .trailing)).frame(height: 7).frame(maxHeight: .infinity)
                    Circle().fill(Tema.texto).frame(width: 18).offset(x: (g.size.width - 18) * min(CGFloat(k) / 7, 0.86)).frame(maxHeight: .infinity)
                }.frame(height: 20)
                HStack { Text("arranque"); Spacer(); Text("tu piso") }.font(.caption2).foregroundStyle(Tema.gris)
                HStack(spacing: 10) { Image("foto-gerente").resizable().scaledToFill().frame(width: 32, height: 32).clipShape(Circle()); Text(k < 4 ? "Espera: hoy subieron los clics" : "Mañana, súmalo a más grupos").font(.footnote.weight(.semibold)).contentTransition(.opacity) }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Tema.bronce.opacity(0.14), in: RoundedRectangle(cornerRadius: 14)).opacity(k > 1 ? 1 : 0).offset(y: k > 1 ? 0 : 16)
            }
        }
    }
}

struct EscenaCompra: View {
    var activa: Bool
    var body: some View {
        Escena(activa: activa, pasos: 5, ritmo: 0.9) { k in
            VStack(spacing: 14) {
                Text("Ryzen 5 9600X").font(.headline)
                let v = k == 0 ? 0 : k == 1 ? 190 : 150
                Text("USD \(v)").font(.system(size: 42, weight: .bold, design: .rounded).monospacedDigit()).contentTransition(.numericText(value: Double(v)))
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Tema.suave).frame(height: 12)
                        Capsule().fill(v > 175 ? Tema.rojo : Tema.verde).frame(width: g.size.width * CGFloat(v) / 220, height: 12)
                        Rectangle().fill(Tema.texto).frame(width: 2.5, height: 28).offset(x: g.size.width * 175 / 220)
                    }.frame(maxHeight: .infinity)
                }.frame(height: 30)
                Text("máximo USD 175").font(.caption).foregroundStyle(Tema.gris).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 10)
                Text(k < 3 ? (k == 1 ? "Está caro" : " ") : "SÍ, CONVIENE").font(.title2.weight(.heavy)).tracking(k < 3 ? 0 : 1).foregroundStyle(k < 3 ? Tema.rojo : Tema.verde).padding(.horizontal, 20).padding(.vertical, 10)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.verde, lineWidth: 3).opacity(k < 3 ? 0 : 1)).rotationEffect(.degrees(k < 3 ? 0 : -6)).scaleEffect(k == 2 ? 1.7 : 1).opacity(k == 2 ? 0 : 1)
                HStack { Label("ganas", systemImage: "arrow.up.right"); Spacer(); Text("+Bs 700 por unidad").fontWeight(.bold) }.font(.subheadline).foregroundStyle(Tema.verde).entra(k > 3)
            }.padding(.top, 10)
        }
    }
}

struct EscenaCliente: View {
    var activa: Bool
    var body: some View {
        Escena(activa: activa, pasos: 6, ritmo: 0.85) { k in
            VStack(spacing: 10) {
                HStack(spacing: 10) { Image(systemName: "person.fill").foregroundStyle(Tema.sobreAcento).frame(width: 36, height: 36).background(Tema.bronce, in: Circle()); VStack(alignment: .leading, spacing: 0) { Text("Un interesado").font(.subheadline.weight(.bold)); Text("quiere la RTX 4060").font(.caption2).foregroundStyle(Tema.gris) }; Spacer() }
                globo("Está en 4.950", yo: true, k > 0); globo("Te doy 4.700", yo: false, k > 1)
                Text("A ese precio ganas Bs 150").font(.caption.weight(.semibold)).foregroundStyle(Tema.ambar).entra(k > 2)
                globo("4.950 con pasta térmica", yo: true, k > 3); globo("¡Trato!", yo: false, k > 4)
                Label("Vendida", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(Tema.verde).scaleEffect(k > 5 ? 1 : 0.3).opacity(k > 5 ? 1 : 0)
            }
        }
    }
    func globo(_ t: String, yo: Bool, _ on: Bool) -> some View {
        Text(t).font(.subheadline.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 9).background(yo ? Tema.bronce.opacity(0.25) : Tema.suave, in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(on ? 1 : 0.3, anchor: yo ? .bottomTrailing : .bottomLeading).opacity(on ? 1 : 0).frame(maxWidth: .infinity, alignment: yo ? .trailing : .leading)
    }
}

struct EscenaEntrega: View {
    var activa: Bool
    var body: some View {
        Escena(activa: activa, pasos: 7, ritmo: 0.7) { k in
            VStack(spacing: 18) {
                let e = min(max(k - 1, 0), 3)
                Text(["Falta entregar", "Preparada", "En camino", "Entregada"][e]).font(.title3.weight(.bold)).foregroundStyle(e == 3 ? Tema.verde : Tema.texto).contentTransition(.opacity)
                GeometryReader { g in
                    Capsule().fill(Tema.suave).frame(height: 6).frame(maxHeight: .infinity)
                    Capsule().fill(Tema.verde).frame(width: 30 + (g.size.width - 44) * CGFloat(e) / 3, height: 6).frame(maxHeight: .infinity)
                    Image(systemName: e == 3 ? "house.fill" : "shippingbox.fill").contentTransition(.symbolEffect(.replace)).foregroundStyle(Tema.sobreAcento).frame(width: 44, height: 44).background(e == 3 ? Tema.verde : Tema.bronce, in: Circle()).offset(x: (g.size.width - 44) * CGFloat(e) / 3)
                }.frame(height: 46)
                ZStack {
                    foto("cpu", -14, -78, k > 4); foto("doc.text", 12, 78, k > 5); foto("play.fill", -2, 0, k > 6)
                }.frame(height: 130)
                Text("fotos · videos · comprobantes").font(.caption).foregroundStyle(Tema.gris).entra(k > 6)
            }.padding(.top, 12)
        }
    }
    func foto(_ i: String, _ g: Double, _ x: CGFloat, _ on: Bool) -> some View {
        Image(systemName: i).font(.largeTitle).foregroundStyle(Tema.bronce).frame(width: 96, height: 112).background(Tema.fondo, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Tema.texto.opacity(0.7), lineWidth: 3)).shadow(radius: 6)
            .rotationEffect(.degrees(on ? g : 40)).offset(x: on ? x : 0, y: on ? 0 : 160).opacity(on ? 1 : 0)
    }
}

struct EscenaControl: View {
    var activa: Bool
    @EnvironmentObject var store: Store
    var body: some View {
        let l = Semaforo.senales(store), nota = Semaforo.nota(l)
        Escena(activa: activa, pasos: 7, ritmo: 0.5, pausa: 4, ejemplo: nota == nil) { k in
            VStack(spacing: 16) {
                let n = k > 0 ? (nota ?? 75) : 0, c = Semaforo.general(nota ?? 75).0.color
                ZStack { Circle().stroke(Tema.suave, lineWidth: 12); Circle().trim(from: 0, to: CGFloat(n) / 100).stroke(c, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90)); Text("\(n)").font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit()).contentTransition(.numericText(value: Double(n))) }.frame(width: 132, height: 132)
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array((l.isEmpty ? Self.muestra : l).enumerated()), id: \.offset) { i, x in
                        HStack(spacing: 10) { Circle().fill(k > i + 1 ? (x.luz?.color ?? Tema.gris) : Tema.suave).frame(width: 13, height: 13).shadow(color: k > i + 1 ? (x.luz?.color ?? .clear) : .clear, radius: 6); Text(x.nombre).font(.subheadline.weight(.semibold)); Spacer() }.opacity(k > i + 1 ? 1 : 0.35)
                    }
                }.padding(.horizontal, 50)
            }
        }
    }
    static let muestra = ["Liquidez", "Rotación", "Ganancia", "Inventario", "Pedidos"].map { Senal(nombre: $0, icono: "", luz: .verde, texto: "", regla: "") }
}

// ---------- el índice: todo lo nuevo y dónde está ----------
struct IndiceNuevo: View {
    var activa: Bool
    var ir: (Int) -> Void
    @State private var on = false
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) { Text("Todo lo nuevo").font(.system(size: 32, weight: .bold, design: .rounded)); Text("Toca una para verla en la app de verdad.").font(.subheadline).foregroundStyle(Tema.gris) }.entra(on)
                ForEach(0..<5, id: \.self) { t in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Parada.pestanas[t].uppercased()).font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(Tema.bronce).padding(.bottom, 6)
                        ForEach(Array(Parada.todas.enumerated()).filter { $0.element.tab == t }, id: \.element.id) { n, p in
                            Button { ir(n) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: p.icono).foregroundStyle(Tema.bronce).frame(width: 28)
                                    VStack(alignment: .leading, spacing: 1) { Text(p.titulo).font(.subheadline.weight(.semibold)).foregroundStyle(Tema.texto); if p.camino.count > 1 { Text(p.camino[1]).font(.caption).foregroundStyle(Tema.gris) } }
                                    Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.gris)
                                }.padding(.vertical, 9).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(16).background(Tema.tarjeta.opacity(0.85), in: RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Tema.linea))
                    .entra(on).animation(.spring(duration: 0.6).delay(0.08 * Double(t + 1)), value: on)
                }
            }.padding(20)
        }
        .task(id: activa) { if activa { try? await Task.sleep(for: .milliseconds(150)); if Task.isCancelled { return } }; on = activa }
    }
}
