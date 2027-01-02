import SwiftUI

#if DEBUG
/// cronómetro del simulador: `-velocidad` recorre las pestañas y deja en velocidad.txt cuánto trabajo le cuesta a la app
/// cada cambio (ms ocupada) y el freno más largo (ms sin poder contestar un toque)
@MainActor enum Velocidad {
    private static var ocupada = 0.0, freno = 0.0, desde: CFTimeInterval?
    private static func escuchar() {
        let o = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity([.afterWaiting, .beforeWaiting]).rawValue, true, .max) { _, a in
            MainActor.assumeIsolated {
                if a == .afterWaiting { desde = CACurrentMediaTime() }
                else if let d = desde { let t = (CACurrentMediaTime() - d) * 1000; ocupada += t; freno = max(freno, t); desde = nil }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
    }
    static func correr(_ s: Store) async {
        guard ProcessInfo.processInfo.arguments.contains("-velocidad"), let raiz = GitHub.pruebas else { return }
        try? await Task.sleep(for: .seconds(3)); escuchar(); s.pararReloj()
        var l: [String] = []
        func mide(_ n: String, _ f: @escaping () -> Void) async {
            try? await Task.sleep(for: .milliseconds(300)); ocupada = 0; freno = 0
            f(); try? await Task.sleep(for: .milliseconds(1300))
            l.append("\(n.padding(toLength: 34, withPad: " ", startingAt: 0)) \(Int(ocupada)) ms · freno \(Int(freno)) ms\(freno > (n.hasPrefix("primera") ? 350 : 260) ? "  ← LENTA" : "")")
        }
        let t = ["Hoy", "Negocio", "Inventario", "Mercado", "Equipo"]
        for i in [1, 2, 3, 4, 0] { await mide("primera vez \(t[i])") { s.pestana = i } }
        for i in [1, 2, 3, 4, 0] { await mide("otra vez \(t[i])") { s.pestana = i } }
        s.pestana = 1; try? await Task.sleep(for: .seconds(1))
        for (i, n) in ["Plata", "Ventas", "Anuncios", "Clientes", "Tiendas"].enumerated().dropFirst() { await mide("sección \(n)") { s.seccion[1] = i } }
        await mide("sección Plata") { s.seccion[1] = 0 }
        await mide("revisar la ronda") { s.vivo = s.vivo }
        await mide("llegan datos") { s.datos = s.datos }
        await mide("mensaje de guardado") { s.toast = Toast(texto: "Prueba", tipo: .info) }
        await mide("quieta") { }
        try? l.joined(separator: "\n").write(to: raiz.appendingPathComponent("velocidad.txt"), atomically: true, encoding: .utf8)
    }
}
#endif

#if DEBUG
/// `-fugas`: abre cada pantalla entera con la plata tapada y deja en fugas.txt toda cifra de plata que siga a la vista
@MainActor enum Fugas {
    static func correr(_ s: Store) async {
        guard ProcessInfo.processInfo.arguments.contains("-fugas"), let raiz = GitHub.pruebas, let d = s.datos,
              let e = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let antes = Ojo.uno.tapado; Ojo.uno.poner(true); defer { Ojo.uno.poner(antes) }
        try? await Task.sleep(for: .seconds(2))
        func col(_ v: some View) -> AnyView { AnyView(ScrollView { VStack(spacing: 14) { v } }) }
        var l: [(String, AnyView)] = [
            ("Plata", col(NegocioView(incrustada: true))), ("Ventas", col(VentasSeccion())), ("Personas", col(PersonasView())), ("Clientes tiendas", col(ClientesView())),
            ("Unidades", col(UnidadesLista(mover: .constant(false)))), ("Pedidos", col(PedidosLista())), ("Garantías", col(GarantiasLista())), ("Proveedores", col(ProveedoresLista())),
            ("Semáforo", col(SemaforoDetalle())), ("Auditor", col(AuditorTarjeta())), ("Decisiones", col(DecisionesResultado())), ("Predicciones", col(Predicciones(d: d))),
            ("Invertido", AnyView(InvertidoDetalle())), ("Finanzas", AnyView(FinanzasView())), ("Abierto", AnyView(AbiertoView())), ("Libreta", AnyView(LibretaView())), ("Reposición", col(Reposicion())),
            ("Simulador", col(SimuladorView().pideOjo())), ("Hoy", AnyView(HoyView())), ("Decidir", AnyView(DecidirView())), ("Equipo", AnyView(EquipoView())), ("Chat", AnyView(ChatView(agente: "gerente")))]
        for p in d.plan_venta ?? [] { l.append(("Plan \(p.producto)", AnyView(PlanVentaDetalle(p: p)))) }
        for p in d.comprados { l.append(("Ventas de \(p)", AnyView(VentasDetalle(producto: p)))); l.append(("Stock \(p)", AnyView(StockDetalle(producto: p)))) }
        for c in d.compras { l.append(("Compra \(c.id)", AnyView(CompraDetalle(c: c)))) }
        for p in d.reales { l.append(("Pedido \(p.id)", AnyView(PedidoDetalle(pedido: p)))) }
        for v in s.ventas { l.append(("Venta \(v.id)", AnyView(VentaDetalle(ref: v.id)))) }
        for u in s.unidades { l.append(("Unidad \(u.codigo)", AnyView(UnidadFicha(codigo: u.codigo)))) }
        for c in s.priv?.clientes ?? [] { l.append(("Persona", AnyView(PersonaFicha(id: c["id"] ?? "")))) }
        for n in s.negos { l.append(("Negociación", AnyView(NegociacionDetalle(id: n.id)))) }
        var out: [String] = [], vistos = 0
        for (n, v) in l {
            let w = UIWindow(windowScene: e); w.frame = CGRect(x: 0, y: 0, width: 440, height: 9000); w.windowLevel = .normal - 1
            w.rootViewController = UIHostingController(rootView: n == "Hoy" || n == "Decidir" || n == "Equipo" ? AnyView(v.environment(s)) : AnyView(NavigationStack { v }.environment(s)))
            w.isHidden = false; w.layoutIfNeeded(); try? await Task.sleep(for: .milliseconds(350))
            var textos = Set<String>(), paso = 0
            func baja(_ o: NSObject) {
                paso += 1; if paso > 6000 { return }
                for t in [o.accessibilityLabel, o.accessibilityValue] { if let t, !t.isEmpty { textos.insert(t) } }
                if let es = o.accessibilityElements { for x in es { if let x = x as? NSObject { baja(x) } } }
                else if let v = o as? UIView { v.subviews.forEach(baja) }
            }
            baja(w); vistos += textos.count
            for t in textos.sorted() where t.range(of: #"(Bs|USD) ?[−-]?\d|\d{1,3}\.\d{3}|\d ?%"#, options: .regularExpression) != nil { out.append("\(n) → \(t.prefix(170))") }
            w.isHidden = true; w.rootViewController = nil
        }
        out.append("\(l.count) pantallas, \(vistos) textos")
        try? out.joined(separator: "\n").write(to: raiz.appendingPathComponent("fugas.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
