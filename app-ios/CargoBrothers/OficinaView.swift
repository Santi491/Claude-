import SwiftUI
import SceneKit

/// La oficina 3D nativa: la nave y los muebles exportados de la oficina web (parte 1), el equipo con sus personajes (parte 2),
/// y las etiquetas redondas con foto que se tocan para abrir la ficha de cada agente (parte 3, 19/11).
/// Lo que viene: en vivo (4), zonas (5), manejar a Santi (6).
struct OficinaView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var cerrar
    @State private var escena: SCNScene?
    @State private var error: String?
    @State private var vista = 0
    @State private var elegido: String?
    @State private var vida: Comportamiento?
    @State private var junta = false
    @State private var santi: Manejo?
    @State private var manejando = false
    @State private var lugar: Lugar3D?
    @State private var escritorioDemo = false

    var body: some View {
        ZStack(alignment: .top) {
            Color(red: 0.07, green: 0.078, blue: 0.09).ignoresSafeArea()
            if let escena {
                VistaSCN(escena: escena, vista: vista, store: store, enfocar: manejando ? nil : elegido, manejo: santi, manejando: manejando, pausado: escritorioDemo || lugar != nil) { elegido = $0 }.ignoresSafeArea()
            }
            else if let error { Text(error).foregroundStyle(.white).padding() }
            else { ProgressView("Armando la oficina…").tint(.white).foregroundStyle(.white) }
            HStack(spacing: 8) {
                Button { cerrar() } label: { Image(systemName: "xmark").font(.headline).padding(11) }
                    .background(.ultraThinMaterial, in: Circle())
                LuzVivo(soloPunto: true).environmentObject(store)
                Spacer()
                if let santi { BotonManejar(manejo: santi) { on in elegido = nil; santi.manejar(on); manejando = on } }
                if vida != nil {
                    Button { junta.toggle(); vida?.junta = junta } label: {
                        Image(systemName: junta ? "person.3.fill" : "person.3").font(.subheadline.weight(.semibold)).padding(10)
                            .foregroundStyle(junta ? Color(red: 0.79, green: 0.64, blue: 0.36) : .white)
                    }
                    .background(.ultraThinMaterial, in: Circle())
                    .accessibilityLabel(junta ? "Terminar junta" : "Llamar a junta")
                }
                Button { elegido = nil; if manejando { santi?.manejar(false); manejando = false }; vista += 1 } label: { Label("Vista general", systemImage: "scope").font(.caption.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 9) }
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .padding(.horizontal, 14).padding(.top, 6)
            if let santi { ControlesSanti(manejo: santi) }
        }
        .preferredColorScheme(.dark)
        .onDisappear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Tema.aplicarModo() } }
        .onAppear { Orientacion.permitir(.allButUpsideDown) }
        .onDisappear { vida?.parar(); Vivo3D.vida = nil; santi?.manejar(false); Orientacion.permitir(.portrait) }
        .onChange(of: store.vivo?.actualizado) { _, _ in if let escena { Vivo3D.aplicar(escena, store) } }
        .onChange(of: store.datos?.generado) { _, _ in if let escena { Vivo3D.aplicar(escena, store) } }
        .sheet(item: Binding(get: { elegido.map { Elegido(id: $0) } }, set: { elegido = $0?.id })) { e in
            FichaAgente(agente: e.id, abrirPC: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { escritorioDemo = true } }).environmentObject(store)
                .presentationDetents([.height(330), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .height(330)))
                .presentationCornerRadius(28)
        }
        .fullScreenCover(isPresented: $escritorioDemo) { EscritorioGerente().environmentObject(store) }
        .sheet(item: $lugar) { HojaLugar3D(lugar: $0).environmentObject(store) }
        .task {
            guard escena == nil, let u = Bundle.main.url(forResource: "Oficina3D", withExtension: nil) else {
                if escena == nil { error = "No encontré el modelo de la oficina." }; return
            }
            let pers = Bundle.main.url(forResource: "Personas", withExtension: nil)
            let e = await Task.detached(priority: .userInitiated) { () -> SCNScene? in
                guard let e = try? Oficina3D.escena(carpeta: u) else { return nil }
                // las personas (solo en la Mac de Santi: son de Mixamo y no van al repo)
                if let pers { Personas3D.sentarEquipo(en: e.rootNode, carpeta: pers); Personas3D.ponerSecretaria(en: e.rootNode, carpeta: pers) }
                return e
            }.value
            if let e {
                escena = e
                if let pers {
                    let c = Comportamiento(escena: e, carpeta: pers)
                    c.animPuesto = { id in Vivo3D.animacion(id, store) }
                    vida = c; Vivo3D.vida = c
                    if let m = Manejo(escena: e, carpeta: pers) {
                        m.vida = c; c.manejo = m
                        m.abrirAgente = { id in elegido = id }
                        m.abrirLugar = { l in if l == .gerente { escritorioDemo = true } else { lugar = l } }   // la computadora del Gerente: su escritorio completo
                        santi = m
                    }
                    // sin reloj propio: la vista 3D los mueve en cada cuadro, junto con la cámara y las etiquetas
                }
                Vivo3D.aplicar(e, store)
                // para probar: abrir la app con -lugar gerente|resumen|tablero|mapa|archivo
                let a = ProcessInfo.processInfo.arguments
                if let i = a.firstIndex(of: "-lugar"), i + 1 < a.count { lugar = Lugar3D(rawValue: a[i + 1]) }
                if a.contains("-escritorio") { escritorioDemo = true }   // demo del escritorio del Gerente (20/11)
            } else { error = "No pude armar la oficina." }
        }
    }
}

struct Elegido: Identifiable { let id: String }

/// Etiqueta redonda con foto, como en la idea que eligió Santi: foto, punto de estado y qué hace.
/// `nivel`: 0 solo la foto (de lejos o cuando hay otro al lado), 1 con el nombre, 2 también con lo que hace.
/// La vista 3D las mueve sola en cada cuadro (UIKit), así van pegadas a cada persona.
struct EtiquetaVista: View {
    let id: String
    let nivel: Int
    @ObservedObject var store: Store
    var tocar: () -> Void
    var body: some View {
        Button(action: tocar) { etiqueta(id, nivel: nivel).fixedSize().contentShape(Capsule()) }.buttonStyle(.plain)
    }

    /// de lejos solo la foto con su punto de estado; más cerca, el nombre; bien cerca, también lo que hace
    /// ¿le está escribiendo a Santi? (un mensaje suyo en los últimos 10 minutos, o la ronda dice que está en el chat)
    static func escribiendo(_ id: String, _ store: Store) -> Bool {
        if let t = store.vivo?.agentes?[id], t.estado == "trabajando", t.texto.lowercased().contains("chat") || t.texto.lowercased().contains("santi") { return true }
        let ahora = F.bo("yyyy-MM-dd HH:mm")
        guard let m = (store.datos?.chat ?? []).last(where: { $0.de == id && $0.para == "santi" }) else { return false }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        guard let a = f.date(from: "\(m.fecha) \(m.hora)"), let b = f.date(from: ahora) else { return false }
        return b.timeIntervalSince(a) < 600 && b >= a
    }

    @ViewBuilder func etiqueta(_ id: String, nivel: Int) -> some View {
        let e = EstadoAgente.de(id, store)
        etiquetaBase(id, nivel: nivel, e: e)
            .overlay(alignment: .topTrailing) { if EtiquetaVista.escribiendo(id, store) { Escribiendo().offset(x: 14, y: -16) } }
    }

    @ViewBuilder func etiquetaBase(_ id: String, nivel: Int, e: EstadoAgente) -> some View {
        let bronce = Color(red: 0.79, green: 0.64, blue: 0.36)
        if nivel == 0 {
            Avatar(agente: id, tam: 26)
                .overlay(alignment: .bottomTrailing) { Circle().fill(e.color).frame(width: 9, height: 9).overlay(Circle().stroke(.black, lineWidth: 1.5)) }
                .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
        } else {
            HStack(spacing: 6) {
                Avatar(agente: id, tam: 28)
                Circle().fill(e.color).frame(width: 7, height: 7)
                Text(Equipo.nombre(id)).font(.system(size: 11.5, weight: .semibold))
                if nivel == 2, !e.texto.isEmpty {
                    Text("· " + e.texto).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1).frame(maxWidth: 130, alignment: .leading)
                }
            }
            .foregroundStyle(.white)
            .padding(.leading, 3).padding(.trailing, 10).padding(.vertical, 3)
            .background(Color.black.opacity(0.78), in: Capsule())
            .overlay(Capsule().stroke(bronce.opacity(0.55), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
        }
    }
}

/// Estado de un agente: en vivo si hay ronda; si no, según su última acción (como la oficina web)
struct EstadoAgente {
    var color: Color; var texto: String; var nombreEstado: String
    @MainActor static func de(_ id: String, _ store: Store) -> EstadoAgente {
        if id == "santi" { return EstadoAgente(color: Color(red: 0.95, green: 0.65, blue: 0.25), texto: "el jefe", nombreEstado: "jefe") }
        let rojo = Color(red: 0.93, green: 0.45, blue: 0.45), ambar = Color(red: 0.95, green: 0.65, blue: 0.25), verde = Color(red: 0.36, green: 0.77, blue: 0.56)
        if store.vivo?.enCurso == true, let a = store.vivo?.agentes?[id] {
            let c = a.estado == "trabajando" ? rojo : a.estado == "esperando" ? ambar : verde
            return EstadoAgente(color: c, texto: a.texto, nombreEstado: a.estado)
        }
        let ag = store.datos?.equipo.first { $0.agente == id }
        if let ag, ag.cuando.hasPrefix(F.bo("yyyy-MM-dd")) { return EstadoAgente(color: verde, texto: "trabajó hoy", nombreEstado: "sin trabajo ahora") }
        return EstadoAgente(color: verde, texto: "en espera", nombreEstado: "en espera")
    }
}

/// La ficha que sube al tocar un agente: foto, qué hace, sus números y los mismos botones de Equipo
struct FichaAgente: View {
    var agente: String
    /// el Gerente: "Su pantalla" abre su computadora completa (Santi, 20/11), también desde lejos
    var abrirPC: (() -> Void)? = nil
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var cerrarFicha
    @State private var tarea = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    let e = EstadoAgente.de(agente, store)
                    HStack(spacing: 14) {
                        Avatar(agente: agente, tam: 70)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(Equipo.nombre(agente)).font(.title2.weight(.semibold))
                            Label(e.nombreEstado, systemImage: "circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(e.color).imageScale(.small)
                        }
                    }
                    if let a = store.datos?.equipo.first(where: { $0.agente == agente }) {
                        Text(store.vivo?.enCurso == true ? (store.vivo?.agentes?[agente]?.texto ?? a.ultima) : a.ultima)
                            .font(.subheadline).foregroundStyle(Tema.gris).lineLimit(3)
                    }
                    HStack(spacing: 10) { ForEach(cifras, id: \.1) { v, t in cifra(v, t) } }
                    HStack(spacing: 8) {
                        if agente == "gerente", let abrirPC {
                            Button { cerrarFicha(); abrirPC() } label: { boton("Su pantalla", lleno: true) }
                        } else {
                            NavigationLink { AgenteView(agente: agente) } label: { boton("Su pantalla", lleno: true) }
                        }
                        NavigationLink { ChatView(agente: agente) } label: { boton("Escribirle") }
                        Button { tarea = true } label: { boton("Encargar") }
                    }
                }
                .padding(20)
            }
            .background(Tema.fondo)
            .toolbar(.hidden, for: .navigationBar)
            // X para cerrar (Santi, 19/11: con el iPhone echado la ficha tapa toda la pantalla)
            .overlay(alignment: .topTrailing) {
                Button { cerrarFicha() } label: {
                    Image(systemName: "xmark").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.85))
                        .frame(width: 32, height: 32).background(Color.white.opacity(0.12), in: Circle())
                }
                .padding(.top, 14).padding(.trailing, 16)
                .accessibilityLabel("Cerrar")
            }
        }
        .sheet(isPresented: $tarea) { NavigationStack { TareaForm(agenteInicial: agente) }.environmentObject(store) }
    }

    /// tres números de su trabajo (los mismos que la pantalla de Equipo)
    var cifras: [(String, String)] {
        guard let d = store.datos else { return [] }
        let ag = d.equipo.first { $0.agente == agente }
        var c: [(String, String)] = [("\(ag?.acciones ?? 0)", "acciones en 7 días")]
        switch agente {
        case "wa":
            let w = d.whatsapp
            c += [("\(w?.lista_pedida ?? 0)/\((w?.lista_pedida ?? 0) + (w?.lista_faltan ?? 0))", "lista completa"),
                  (F.pct((w?.tasa_7d ?? 0) * 100), "respuesta 7 días")]
        case "ebay": c += [("\(d.cazador.topes.filter(\.bajo_tope).count)", "bajo el tope hoy"), (F.num(d.dolar.usado), "dólar USDT")]
        case "ana": c += [("\(d.productos.filter { $0.recomendacion == "traer" }.count)", "para traer"), (F.pct(d.productos.first?.margen), "mejor margen")]
        case "pedidos": c += [("\(d.pedidos.filter { !$0.entregado && !$0.esPrueba }.count)", "pedidos en camino"), (d.pedidos.first { !$0.esPrueba }?.estado ?? "—", "estado")]
        case "fin": c += [(F.bs(d.finanzas.invertido_bs), "invertido"), ("\(d.finanzas.unidades_vendidas ?? 0)", "vendidas")]
        case "gerente": c += [("\(d.decidir.count)", "por decidir"), ("\((d.libreta ?? []).filter { $0.estado == "abierta" }.count)", "notas abiertas")]
        default:
            let obs = d.objetivos.filter { $0.agente == agente }
            c += [("\(obs.filter { $0.progreso >= 1 }.count)/\(obs.count)", "objetivos")]
        }
        return c
    }

    func cifra(_ v: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(t).font(.caption2).foregroundStyle(Tema.gris).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10).background(Tema.tarjeta, in: RoundedRectangle(cornerRadius: 12))
    }

    func boton(_ t: String, lleno: Bool = false) -> some View {
        Text(t).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 11)
            .background(lleno ? Tema.bronce : Tema.bronce.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(lleno ? Tema.sobreAcento : Tema.bronce)
    }
}

/// SCNView con cámara tipo juego de estrategia (Santi, 19/11: "como el Clash of Clans"): un dedo arrastra el piso (con
/// inercia), pellizcar acerca hacia los dedos, dos dedos giran. La inclinación cambia sola con el zoom: de lejos se ve desde
/// arriba y de cerca más de costado. Manejando a Santi, un dedo gira alrededor de él y pellizcar acerca. Tocar a una persona la elige.
struct VistaSCN: UIViewRepresentable {
    let escena: SCNScene
    var vista: Int
    var store: Store
    var enfocar: String?
    var manejo: Manejo?
    var manejando: Bool
    /// con una pantalla encima (la computadora del Gerente, el resumen…) la oficina deja de dibujarse: todo va más fluido
    var pausado: Bool = false
    var elegir: (String) -> Void

    static let objetivo = SCNVector3(-1, 0, 4)

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = escena
        v.backgroundColor = .clear
        v.pointOfView = escena.rootNode.childNode(withName: "camara", recursively: false)
        v.allowsCameraControl = false
        v.showsStatistics = UserDefaults.standard.bool(forKey: "oficina_fps")
        v.delegate = context.coordinator
        v.isPlaying = true
        if let cam = v.pointOfView?.camera { cam.projectionDirection = .horizontal; cam.fieldOfView = 62 }
        Calidad.actual.aplicar(v)
        let co = context.coordinator
        co.vista = v; co.store = store; co.elegir = elegir
        let pan = UIPanGestureRecognizer(target: co, action: #selector(Coord.arrastrar(_:))); pan.maximumNumberOfTouches = 1
        let pel = UIPinchGestureRecognizer(target: co, action: #selector(Coord.pellizcar(_:)))
        let rot = UIRotationGestureRecognizer(target: co, action: #selector(Coord.rotar(_:)))
        let toque = UITapGestureRecognizer(target: co, action: #selector(Coord.tocar(_:)))
        let doble = UITapGestureRecognizer(target: co, action: #selector(Coord.dobleToque(_:))); doble.numberOfTapsRequired = 2
        toque.require(toFail: doble)
        for g in [pan, pel, rot, toque, doble] as [UIGestureRecognizer] { g.delegate = co; v.addGestureRecognizer(g) }
        co.inicio()
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let co = context.coordinator
        co.elegir = elegir; co.manejo = manejo
        let fps = UserDefaults.standard.bool(forKey: "oficina_fps"); if v.showsStatistics != fps { v.showsStatistics = fps }
        if co.pausado != pausado { co.pausado = pausado; v.isPlaying = !pausado; v.scene?.isPaused = pausado }
        if v.bounds.size.width > 0 { co.tamano = v.bounds.size }
        if manejando != co.manejando {
            co.manejando = manejando
            if !manejando { co.leerCamara(); co.irAInicio() }
        }
        if vista != co.ultima { co.ultima = vista; co.irAInicio() }
        // al elegir un agente, la cámara vuela hasta él
        if let id = enfocar, id != co.enfocado,
           let n = escena.rootNode.childNode(withName: "persona-\(id)", recursively: false) ?? escena.rootNode.childNode(withName: "puesto-\(id)", recursively: false) {
            co.enfocado = id
            co.volar(a: SIMD2(Float(n.position.x), Float(n.position.z) + 0.6), dist: 7.5)
        }
        if enfocar == nil { co.enfocado = nil }
    }

    func makeCoordinator() -> Coord { Coord() }

    final class Coord: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
        var ultima = 0; var enfocado: String?; var manejando = false; var pausado = false
        weak var vista: SCNView?
        weak var store: Store?
        var elegir: ((String) -> Void)?
        weak var manejo: Manejo?

        // ---------- la cámara: mira a un punto del piso desde una distancia y un giro ----------
        var obj = SIMD2<Float>(-1, 4), dist: Float = 29, giro: Float = 0.53
        var objD = SIMD2<Float>(-1, 4), distD: Float = 29, giroD: Float = 0.53
        var vel = SIMD2<Float>(0, 0)
        private var link: CADisplayLink?, ultimoT: CFTimeInterval = 0, ultimoReloj = 0
        static let DMIN: Float = 4.5, DMAX: Float = 46
        @MainActor var apaisado: Bool { guard let b = vista?.bounds, b.width > 0 else { return false }; return b.width > b.height }
        private var eraApaisado: Bool?
        func inclinacion(_ d: Float) -> Float { 0.55 + (min(max(d, Self.DMIN), Self.DMAX) - Self.DMIN) / (Self.DMAX - Self.DMIN) * 0.55 }

        @MainActor func inicio() {
            irAInicio(); obj = objD; dist = distD; giro = giroD; aplicar()
            let l = CADisplayLink(target: self, selector: #selector(tic(_:))); l.preferredFrameRateRange = Calidad.actual.rango
            l.add(to: .main, forMode: .common); link = l
        }
        @MainActor func irAInicio() { objD = SIMD2(-1, 4); distD = apaisado ? 30 : 29; giroD = 0.53; vel = .zero }
        @MainActor func volar(a p: SIMD2<Float>, dist d: Float) { objD = p; distD = d; vel = .zero }
        func limitar(_ p: SIMD2<Float>) -> SIMD2<Float> { SIMD2(min(30, max(-16, p.x)), min(20, max(-17, p.y))) }

        @MainActor @objc func tic(_ l: CADisplayLink) {
            guard vista?.window != nil else { if vista == nil { l.invalidate() }; return }
            let dt = Float(ultimoT == 0 ? 1.0 / 60 : min(0.05, l.timestamp - ultimoT)); ultimoT = l.timestamp
            if pausado { return }
            // todo en el mismo cuadro: primero los agentes (y la cámara de Santi), después la cámara, al final las etiquetas
            Vivo3D.vida?.paso(l.timestamp)
            if Int(l.timestamp) % 20 == 0, Int(l.timestamp) != ultimoReloj, let r = vista?.scene?.rootNode.childNode(withName: "relojes", recursively: false) {
                ultimoReloj = Int(l.timestamp); Relojes3D.actualizar(r)
            }
            defer { etiquetas() }
            guard !manejando else { return }
            if simd_length(vel) > 0.01 { objD = limitar(objD + vel * dt); vel *= exp(-dt * 3.2) } else { vel = .zero }
            let k = 1 - exp(-dt * 9)
            obj += (objD - obj) * k; dist += (distD - dist) * k
            var dg = giroD - giro; dg = atan2(sin(dg), cos(dg)); giro += dg * k
            aplicar()
        }
        @MainActor func aplicar() {
            guard let c = vista?.pointOfView else { return }
            // vertical: el ángulo se mide a lo ancho; echado, a lo alto (si no, se ve todo muy de cerca)
            let ap = apaisado
            if ap != eraApaisado, let cam = c.camera {
                if eraApaisado != nil { distD = ap ? 30 : 29 }
                eraApaisado = ap
                cam.projectionDirection = ap ? .vertical : .horizontal
                cam.fieldOfView = ap ? 50 : 62
            }
            let inc = inclinacion(dist)
            c.position = SCNVector3(obj.x + sin(giro) * cos(inc) * dist, sin(inc) * dist, obj.y + cos(giro) * cos(inc) * dist)
            c.look(at: SCNVector3(obj.x, 0, obj.y), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        }
        /// al dejar de manejar: arranca desde donde quedó la cámara detrás de Santi, sin saltos
        @MainActor func leerCamara() {
            guard let c = vista?.pointOfView, let p = suelo(CGPoint(x: tamano.width / 2, y: tamano.height / 2)) else { return }
            let cp = SIMD3<Float>(Float(c.position.x), Float(c.position.y), Float(c.position.z))
            obj = p; dist = min(Self.DMAX, max(Self.DMIN, simd_length(cp - SIMD3(p.x, 0, p.y)))); giro = atan2(cp.x - p.x, cp.z - p.y)
            objD = obj; distD = dist; giroD = giro
        }
        /// el punto del piso que está debajo de un punto de la pantalla
        @MainActor func suelo(_ s: CGPoint) -> SIMD2<Float>? {
            guard let v = vista else { return nil }
            let a = v.unprojectPoint(SCNVector3(Float(s.x), Float(s.y), 0)), b = v.unprojectPoint(SCNVector3(Float(s.x), Float(s.y), 1))
            let dy = Float(b.y - a.y); guard dy < -0.0001 else { return nil }
            let t = -Float(a.y) / dy
            return SIMD2(Float(a.x) + Float(b.x - a.x) * t, Float(a.z) + Float(b.z - a.z) * t)
        }

        // ---------- gestos ----------
        private var ultimoDedo: CGPoint = .zero, distInicial: Float = 29, giroInicial: Float = 0
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool {
            (g is UIPinchGestureRecognizer && o is UIRotationGestureRecognizer) || (g is UIRotationGestureRecognizer && o is UIPinchGestureRecognizer)
        }
        @MainActor @objc func arrastrar(_ g: UIPanGestureRecognizer) {
            guard let v = vista else { return }
            if manejando, let m = manejo {   // alrededor de Santi
                let d = g.translation(in: v); g.setTranslation(.zero, in: v)
                m.giro -= Float(d.x) * 0.008
                m.alto = min(1.25, max(0.08, m.alto + Float(d.y) * 0.005))
                return
            }
            let p = g.location(in: v)
            switch g.state {
            case .began: ultimoDedo = p; vel = .zero; objD = obj; distD = dist; giroD = giro
            case .changed:
                // el piso que tocaste queda debajo del dedo
                if let a = suelo(ultimoDedo), let b = suelo(p) { obj = limitar(obj + (a - b)); objD = obj; aplicar() }
                ultimoDedo = p
            case .ended, .cancelled:
                let vp = g.velocity(in: v), c = CGPoint(x: p.x, y: p.y)
                if let a = suelo(c), let b = suelo(CGPoint(x: c.x + vp.x * 0.1, y: c.y + vp.y * 0.1)) { vel = (a - b) * 10 * 0.55 }
                let lim: Float = 40; if simd_length(vel) > lim { vel = simd_normalize(vel) * lim }
            default: break
            }
        }
        @MainActor @objc func pellizcar(_ g: UIPinchGestureRecognizer) {
            if manejando, let m = manejo {
                if g.state == .began { distInicial = m.dist }
                m.dist = min(14, max(2.5, distInicial / Float(g.scale))); return
            }
            guard let v = vista else { return }
            switch g.state {
            case .began: distInicial = dist; vel = .zero
            case .changed:
                // acerca hacia los dedos: el punto entre los dedos se queda quieto en la pantalla
                let c = g.location(in: v), antes = suelo(c)
                dist = min(Self.DMAX, max(Self.DMIN, distInicial / Float(g.scale))); distD = dist; aplicar()
                if let a = antes, let b = suelo(c) { obj = limitar(obj + (a - b)); objD = obj; aplicar() }
            default: break
            }
        }
        @MainActor @objc func rotar(_ g: UIRotationGestureRecognizer) {
            if manejando, let m = manejo { m.giro -= Float(g.rotation); g.rotation = 0; return }
            guard let v = vista else { return }
            let c = g.location(in: v), antes = suelo(c)
            giro -= Float(g.rotation); g.rotation = 0; giroD = giro; aplicar()
            if let a = antes, let b = suelo(c) { obj = limitar(obj + (a - b)); objD = obj; aplicar() }
        }
        /// doble toque: acerca ahí (o se aleja si ya está cerca)
        @MainActor @objc func dobleToque(_ g: UITapGestureRecognizer) {
            guard !manejando, let v = vista, let p = suelo(g.location(in: v)) else { return }
            volar(a: limitar(p), dist: dist > 12 ? 9 : 24)
        }

        /// tamaño de la pantalla
        var tamano = CGSize(width: 400, height: 870)

        // ---------- etiquetas: vistas de UIKit encima de la 3D, movidas en cada cuadro ----------
        private var tarjetas: [String: (h: UIHostingController<EtiquetaVista>, nivel: Int)] = [:]
        private var refresco = 0
        @MainActor func etiquetas() {
            guard let v = vista, let store, let cam = v.pointOfView else { return }
            let b = v.bounds
            refresco += 1
            let renovar = refresco % 60 == 0   // una vez por segundo se rehace el contenido (estado, qué hace)
            var pts: [(String, CGPoint, Float, Bool)] = []
            let cp = cam.position
            for (id, x, z) in Detalle3D.puestos + [("santi", Manejo.SILLA.0, Manejo.SILLA.1)] {
                let base = v.scene?.rootNode.childNode(withName: "persona-\(id)", recursively: false)
                guard base != nil || id != "santi" else { continue }
                let cabeza = base.map { SCNVector3($0.position.x, 1.55, $0.position.z) } ?? SCNVector3(x, 1.5, z + 0.9)
                let p = v.projectPoint(cabeza)
                let d = SCNVector3(cabeza.x - cp.x, cabeza.y - cp.y, cabeza.z - cp.z)
                let dist = Float(sqrt(d.x * d.x + d.y * d.y + d.z * d.z))
                let vis = p.z > 0 && p.z < 1 && p.x > -40 && p.y > 40 && CGFloat(p.x) < b.width + 40 && CGFloat(p.y) < b.height - 20
                pts.append((id, CGPoint(x: CGFloat(p.x), y: CGFloat(p.y)), dist, vis))
            }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for (id, pt, dist, vis) in pts {
                // con otro al lado (junta, sofá): solo la foto, para que no se tapen los nombres
                let junto = pts.contains { $0.0 != id && $0.3 && abs($0.1.x - pt.x) < 150 && abs($0.1.y - pt.y) < 40 }
                let nivel = (dist > 22 || junto) ? 0 : dist < 12 ? 2 : 1
                var t = tarjetas[id]
                if t == nil {
                    let h = UIHostingController(rootView: EtiquetaVista(id: id, nivel: nivel, store: store) { [weak self] in self?.elegir?(id) })
                    h.view.backgroundColor = .clear
                    if #available(iOS 16.4, *) { h.safeAreaRegions = [] }
                    v.addSubview(h.view)
                    t = (h, -1)
                }
                guard var tt = t else { continue }
                if tt.nivel != nivel || renovar {
                    tt.h.rootView = EtiquetaVista(id: id, nivel: nivel, store: store) { [weak self] in self?.elegir?(id) }
                    tt.h.view.bounds.size = tt.h.sizeThatFits(in: CGSize(width: 400, height: 80))
                    tt.nivel = nivel
                }
                tarjetas[id] = tt
                tt.h.view.isHidden = !vis
                tt.h.view.center = CGPoint(x: pt.x, y: pt.y - 18)
                tt.h.view.layer.zPosition = CGFloat(-dist)   // los cercanos quedan encima
            }
            CATransaction.commit()
        }

        func renderer(_ r: SCNSceneRenderer, updateAtTime t: TimeInterval) {}

        /// tocar el cuerpo de un agente o su escritorio lo elige
        @MainActor @objc func tocar(_ g: UITapGestureRecognizer) {
            guard let v = vista else { return }
            let hits = v.hitTest(g.location(in: v), options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .ignoreHiddenNodes: true])
            for h in hits {
                var n: SCNNode? = h.node
                while let x = n {
                    if let nm = x.name, nm != "persona-santi", nm.hasPrefix("persona-") || nm.hasPrefix("puesto-") {
                        elegir?(String(nm.split(separator: "-", maxSplits: 1)[1])); return
                    }
                    n = x.parent
                }
            }
        }
    }
}

/// Parte 4 (19/11): cada agente hace lo que de verdad está haciendo y su monitor muestra sus datos.
@MainActor
enum Vivo3D {
    static var actual: [String: String] = [:]
    static weak var vida: Comportamiento?

    /// ¿está en su puesto o anda libre? (como la oficina web: el Gerente siempre en su puesto; en ronda, todos a trabajar)
    static func destino(_ id: String, _ store: Store) -> String {
        if id == "gerente" || store.vivo?.enCurso == true { return "puesto" }
        return "lugar"
    }

    /// qué animación toca: teclear si trabaja; si espera o no tiene trabajo, relajado en la silla (a veces café o risa)
    static func animacion(_ id: String, _ store: Store) -> String {
        if store.vivo?.enCurso == true {
            switch store.vivo?.agentes?[id]?.estado {
            case "trabajando": return "teclear"
            case "esperando": return "sentado"
            default: return "reir_sentado"
            }
        }
        return id == "gerente" ? "teclear" : "sentado"   // el Gerente siempre está en su puesto, como en la oficina web
    }

    static var habiaRonda: Bool?
    static func aplicar(_ e: SCNScene, _ store: Store) {
        let pers = Bundle.main.url(forResource: "Personas", withExtension: nil)
        // terminó una ronda: los que estaban en su puesto aplauden antes de irse
        let ronda = store.vivo?.enCurso == true
        if habiaRonda == true, !ronda, let v = vida { v.aplausos = Set(v.agentes.values.filter { $0.donde == "puesto" && $0.id != "gerente" }.map(\.id)) }
        habiaRonda = ronda
        for (k, (id, _, _)) in Detalle3D.puestos.enumerated() {
            if let v = vida { v.quiere[id] = destino(id, store) }
            else if let pers, let p = e.rootNode.childNode(withName: "persona-\(id)", recursively: false) {
                let a = animacion(id, store)
                if actual[id] != a { Personas3D.animar(p, a, carpeta: pers, desfase: Double(k) * 0.77); actual[id] = a }
            }
            // monitor con sus datos
            if let scr = e.rootNode.childNode(withName: "pantalla-\(id)-0", recursively: true), let img = pantalla(id, store) {
                scr.geometry?.firstMaterial?.diffuse.contents = img
                scr.geometry?.firstMaterial?.emission.contents = img
            }
        }
    }

    /// la pantalla del puesto: nombre, estado, lo último que hizo y sus acciones de la semana
    static func pantalla(_ id: String, _ store: Store) -> UIImage? {
        let est = EstadoAgente.de(id, store)
        let ag = store.datos?.equipo.first { $0.agente == id }
        let tam = CGSize(width: 640, height: 360)
        return UIGraphicsImageRenderer(size: tam).image { c in
            UIColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: tam))
            let bronce = UIColor(red: 0.79, green: 0.64, blue: 0.36, alpha: 1)
            bronce.setFill(); c.fill(CGRect(x: 0, y: 0, width: tam.width, height: 6))
            (Equipo.nombre(id).uppercased() as NSString).draw(at: CGPoint(x: 28, y: 26), withAttributes: [.font: UIFont.systemFont(ofSize: 30, weight: .bold), .foregroundColor: UIColor.white])
            UIColor(est.color).setFill(); c.cgContext.fillEllipse(in: CGRect(x: 30, y: 80, width: 16, height: 16))
            (est.nombreEstado as NSString).draw(at: CGPoint(x: 56, y: 74), withAttributes: [.font: UIFont.systemFont(ofSize: 22, weight: .semibold), .foregroundColor: UIColor(est.color)])
            let texto = (store.vivo?.enCurso == true ? store.vivo?.agentes?[id]?.texto : nil) ?? ag?.ultima ?? ""
            (texto as NSString).draw(in: CGRect(x: 28, y: 116, width: tam.width - 56, height: 120),
                                     withAttributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor(white: 0.75, alpha: 1)])
            // barras: acciones de los últimos 7 días
            let serie = ag?.serie ?? []
            let maxV = CGFloat(max(serie.max() ?? 1, 1))
            for (i, v) in serie.enumerated() {
                let h = CGFloat(v) / maxV * 80
                (i == serie.count - 1 ? bronce : UIColor(red: 0.31, green: 0.82, blue: 0.91, alpha: 1)).setFill()
                c.fill(CGRect(x: 28 + CGFloat(i) * 46, y: 330 - h, width: 32, height: max(h, 3)))
            }
            ("\(ag?.acciones ?? 0) acciones en 7 días" as NSString).draw(at: CGPoint(x: 370, y: 300), withAttributes: [.font: UIFont.systemFont(ofSize: 18, weight: .medium), .foregroundColor: bronce])
        }
    }
}

/// Botón "Manejar a Santi" de la barra de arriba
struct BotonManejar: View {
    @ObservedObject var manejo: Manejo
    var cambiar: (Bool) -> Void
    var body: some View {
        Button { cambiar(!manejo.manejando) } label: {
            Image(systemName: manejo.manejando ? "figure.walk.circle.fill" : "figure.walk").font(.subheadline.weight(.semibold)).padding(10)
                .foregroundStyle(manejo.manejando ? Color(red: 0.79, green: 0.64, blue: 0.36) : .white)
        }
        .background(.ultraThinMaterial, in: Circle())
        .accessibilityLabel(manejo.manejando ? "Dejar de manejar a Santi" : "Manejar a Santi")
    }
}

/// Joystick abajo a la izquierda y el botón de lo que hay cerca, abajo al centro
struct ControlesSanti: View {
    @ObservedObject var manejo: Manejo
    var body: some View {
        if manejo.manejando {
            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    Joystick { manejo.joy = $0 }
                    Spacer(minLength: 8)
                    // lo que hay cerca: chico y abajo, entre el joystick y Correr (Santi, 19/11: "que no salga en toda la cara")
                    if let o = manejo.opcion {
                        Button { manejo.usarOpcion() } label: {
                            Text(o.texto).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(o.activa ? Color(red: 0.95, green: 0.65, blue: 0.25) : Color.gray.opacity(0.5), in: Capsule())
                                .foregroundStyle(Color(red: 0.06, green: 0.06, blue: 0.06))
                                .shadow(color: .black.opacity(0.4), radius: 5, y: 2)
                        }
                        .disabled(!o.activa)
                        .padding(.bottom, 22)
                        .transition(.opacity)
                        Spacer(minLength: 8)
                    }
                    Button { manejo.corriendo.toggle() } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "figure.run").font(.title2.weight(.semibold))
                            Text(manejo.corriendo ? "Corriendo" : "Correr").font(.caption2.weight(.semibold))
                        }
                        .frame(width: 84, height: 84)
                        .foregroundStyle(manejo.corriendo ? Color(red: 0.06, green: 0.06, blue: 0.06) : .white)
                        .background(manejo.corriendo ? AnyShapeStyle(Color(red: 0.95, green: 0.65, blue: 0.25)) : AnyShapeStyle(.ultraThinMaterial), in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .sensoryFeedback(.selection, trigger: manejo.corriendo)
                    .accessibilityLabel(manejo.corriendo ? "Dejar de correr" : "Correr")
                    .padding(.bottom, 16)
                }
                .padding(.horizontal, 24).padding(.bottom, 30)
            }
        }
    }
}


/// globito con tres puntitos que suben y bajan: el agente le está escribiendo a Santi
struct Escribiendo: View {
    @State private var fase = false
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3) { k in
                Circle().fill(Color(red: 0.12, green: 0.12, blue: 0.13)).frame(width: 5, height: 5)
                    .offset(y: fase ? -2.5 : 1.5)
                    .animation(.easeInOut(duration: 0.45).repeatForever().delay(Double(k) * 0.15), value: fase)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Color.white, in: Capsule())
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        .onAppear { fase = true }
    }
}
