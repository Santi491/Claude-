#if DEBUG
import Foundation
import UIKit

/// Autoprueba de lo que escribe la app, solo en el simulador y solo sobre una copia (-repos-carpeta … -autoprueba).
/// Deja el resultado en <carpeta>/resultado.txt.
enum Pruebas {
    @MainActor static func correr(_ s: Store) async {
        guard let raiz = GitHub.pruebas, ProcessInfo.processInfo.arguments.contains("-autoprueba") else { return }
        var l: [String] = []
        func vale(_ n: String, _ ok: Bool, _ d: String = "") { l.append("\(ok ? "ok   " : "FALLA") \(n)\(ok ? "" : " → \(d)")") }
        func filas(_ f: String, _ r: GitHub.Repo = .publico) async -> [Fila] { ((try? await GitHub.leer(f, en: r).0).flatMap { try? Privado.filas($0) }) ?? [] }
        func hacer(_ op: Op) async -> String? { do { try await s.ejecutar(op, hoy: "2027-01-02", hora: "10:00", sello: "App prueba"); return nil } catch { return error.localizedDescription } }

        // todo se prueba con la plata tapada: el ojito cambia lo que se ve, nunca lo que se guarda
        let ojoAntes = Ojo.uno.tapado; Ojo.uno.poner(true)
        // reparto por pedido: cada uno con su parte de lo cobrado y de la comisión
        var v = Venta(); v.id = "t1"; v.producto = "Ryzen 7 7700X"; v.precioBs = "1000"; v.unidades = ["R1-1", "R1-2", "R2-1"]; v.cantidad = 3; v.cobrado = false; v.pagado = 2500; v.comision = 50; v.fecha = "2027-01-02"; v.ciudad = "Cochabamba"
        let p = v.partes
        vale("partes", p.count == 2 && p[0].pedido == "real-1" && p[0].cobrado == 2000 && p[1].cobrado == 500 && p[0].id == "t1" && p[1].id == "t1-2", "\(p)")
        vale("comisión sin perder centavos", abs(p.reduce(0) { $0 + $1.comision } - 50) < 0.001, "\(p)")
        // una venta guardada por la versión anterior de la app se puede leer
        let vieja = #"{"producto":"X","cantidad":2,"precioBs":"10","canal":"Tienda","cobrado":true,"reservada":false,"pedidoID":"","nota":""}"#
        let w = try? JSONDecoder().decode(Venta.self, from: Data(vieja.utf8))
        vale("venta de la versión anterior", w?.cantidad == 2 && w?.cobradoBs == 20 && w?.partes.count == 1)

        let n0 = await filas("ventas.csv").count
        v.quien = "Persona de prueba"; v.vence = "2027-01-05"
        var e = await hacer(.venta(v)); let e2 = await hacer(.venta(v))
        var vs = await filas("ventas.csv")
        vale("venta en dos pedidos, sin duplicar al reintentar", e == nil && e2 == nil && vs.count == n0 + 2, "\(e ?? "") \(vs.count - n0)")
        let texto = (try? await GitHub.leer("ventas.csv").0) ?? ""
        vale("el nombre no está en lo público", !texto.contains("Persona de prueba"))
        vale("quién debe, solo en la parte con saldo", await filas("por-cobrar.csv", .privado).filter { ($0["venta"] ?? "").hasPrefix("t1") }.map { $0["venta"] ?? "" } == ["t1-2"])

        var c = Cobro(); c.id = "ct1"; c.ref = "t1-2"; c.producto = v.producto; c.monto = 300; c.privado = true
        e = await hacer(.cobro(c)); _ = await hacer(.cobro(c))
        vs = await filas("ventas.csv")
        vale("cobro parcial, sin duplicar", e == nil && vs.last?["cobrado_bs"] == "800", "\(e ?? "") \(vs.last ?? [:])")
        c.id = "ct2"; c.monto = 999
        vale("no deja cobrar de más", await hacer(.cobro(c)) != nil)
        vs = await filas("ventas.csv"); vale("y no cambia la venta", vs.last?["cobrado_bs"] == "800")

        var r = Venta(); r.id = "t2"; r.producto = "RTX 4060 8GB"; r.precioBs = "4950"; r.unidades = ["R3-1"]; r.reservada = true
        _ = await hacer(.venta(r))
        vs = await filas("ventas.csv"); vale("reserva sin cobro", vs.last?["estado"] == "reservada" && vs.last?["cobrado_bs"] == "0", "\(vs.last ?? [:])")
        _ = await hacer(.ventaEstado(ref: "t2", producto: r.producto, estado: "vendida", pagado: 4950))
        vs = await filas("ventas.csv"); vale("reserva que se concreta", vs.last?["estado"] == "vendida" && vs.last?["cobrado_bs"] == "4950" && vs.last?["fecha"] == "2027-01-02")
        _ = await hacer(.ventaEstado(ref: "t2", producto: r.producto, estado: "devuelta", pagado: nil))
        vs = await filas("ventas.csv"); vale("devolución", vs.last?["estado"] == "devuelta")
        vale("venta que no existe", await hacer(.ventaEstado(ref: "nada", producto: "", estado: "vendida", pagado: 0)) != nil)

        var g = Pago(); g.id = "pt1"; g.concepto = "Publicidad"; g.monto = "70"; g.aQuien = "Persona de prueba"
        _ = await hacer(.pago(g)); _ = await hacer(.pago(g))
        var cap = await filas("capital.csv")
        vale("gasto descontado una vez", cap.filter { ($0["nota"] ?? "").contains("#pt1") }.count == 1 && cap.last?["tipo"] == "gasto" && cap.last?["monto_bs"] == "70")
        vale("a quién se pagó no sale en lo público", !((try? await GitHub.leer("capital.csv").0) ?? "").contains("Persona de prueba"))
        _ = await hacer(.pagoEstado(id: "pt1", concepto: "Publicidad", monto: 70, estado: "anulado", cuenta: true))
        cap = await filas("capital.csv"); vale("gasto anulado: vuelve la plata", cap.last?["monto_bs"] == "-70")
        var q = Pago(); q.id = "pt2"; q.concepto = "Courier de un pedido"; q.monto = "500"; q.pagado = false; q.cuenta = false; q.vence = "2027-01-03"
        let antes = cap.count
        _ = await hacer(.pago(q)); _ = await hacer(.pagoEstado(id: "pt2", concepto: q.concepto, monto: 500, estado: "pagado", cuenta: false))
        vale("el courier no se resta dos veces", await filas("capital.csv").count == antes)
        vale("y queda pagado", await filas("pagos.csv", .privado).last { $0["id"] == "pt2" }?["estado"] == "pagado")

        var m = Movida(); m.id = "mt1"; m.unidades = ["R4-2", "R4-3"]; m.a = "Santa Cruz"; m.responsable = "Familiar"
        _ = await hacer(.movida(m)); _ = await hacer(.movida(m))
        vale("movimiento de 2 unidades, sin duplicar", await filas("movimientos.csv", .privado).filter { ($0["id"] ?? "").hasPrefix("mt1") }.count == 2)

        // entrega 2: plan de venta, garantías, meta y caja
        e = await hacer(.planDia(id: "901", producto: "RTX 4060 8GB", estado: "aceptada")); _ = await hacer(.planDia(id: "901", producto: "RTX 4060 8GB", estado: "descartada"))
        let pv = await filas("plan-venta.csv")
        vale("recomendación aceptada, y la primera respuesta manda", e == nil && pv.first { $0["id"] == "901" }?["estado"] == "aceptada" && pv.first { $0["id"] == "902" }?["estado"] == "propuesta", "\(e ?? "") \(pv)")
        vale("recomendación que no existe", await hacer(.planDia(id: "x", producto: "", estado: "aceptada")) != nil)
        var ga = Garantia(); ga.id = "gt1"; ga.venta = "t1"; ga.hasta = "2027-04-02"
        _ = await hacer(.garantia(ga)); _ = await hacer(.garantia(ga)); _ = await hacer(.garantiaEstado(id: "gt1", estado: "reclamo", nota: "")); _ = await hacer(.garantiaEstado(id: "gt1", estado: "reclamo", nota: ""))
        let gf = await filas("garantias.csv", .privado).filter { $0["id"] == "gt1" }
        vale("garantía con reclamo, sin duplicar", gf.count == 1 && gf[0]["estado"] == "reclamo" && (gf[0]["nota"] ?? "").components(separatedBy: "reclamo").count == 2, "\(gf)")
        _ = await hacer(.meta(3000)); vale("meta", await filas("metas.csv", .privado).last?["meta_bs"] == "3000")
        let mv = [CajaProyectada.Mov(dia: 3, bs: 500, que: ""), .init(dia: 10, bs: -200, que: "")]
        vale("caja proyectada", CajaProyectada.saldo(1000, mv, 2) == 1000 && CajaProyectada.saldo(1000, mv, 7) == 1500 && CajaProyectada.saldo(1000, mv, 30) == 1300)
        vale("lunes de la semana", G.lunes("2027-01-01") == "2026-12-28" && G.lunes("2026-12-28") == "2026-12-28" && G.lunes("2027-01-03") == "2026-12-28")
        if let d = s.datos {
            let an = anuncios(d)
            vale("anuncios: sin borradores ni ofertas de la semana", an.count == 2 && an.filter(\.activo).count == 1, "\(an.map(\.id)) \(an.filter(\.activo).count)")
            vale("capital: termina en el de hoy", d.estadisticas?.capital.last?.bs == d.capital?.hoy)
            vale("plan: un espacio por día", (d.plan_venta ?? []).allSatisfy { $0.dias.count == $0.dia && $0.dias.first?.dia == $0.dia })
        }

        // entrega 3: compras
        if let d = s.datos, let k = d.constantes, let tc = d.dolar.usado {
            let malos = (d.vigilar ?? []).filter { v in Decidir3.maximo(peso: v.peso_g, cant: 2, tc: tc, mediana: v.mediana_bs, real: v.venta_real_bs, k: k).map { abs($0 - (v.tope_usd ?? -1)) > 1 } ?? (v.tope_usd != nil) }
            vale("máximo a pagar = tope del cazador", malos.isEmpty, malos.map { "\($0.producto) \($0.tope_usd ?? 0) vs \(Decidir3.maximo(peso: $0.peso_g, cant: 2, tc: tc, mediana: $0.mediana_bs, real: $0.venta_real_bs, k: k) ?? 0)" }.joined(separator: "; "))
            let cs = [Simulador.Cand(producto: "A", peso: 350, precios: [200, 200, 230], venta: 3300, ventaPeor: 2950), .init(producto: "B", peso: 200, precios: [400, 410], venta: 5850, ventaPeor: 5300), .init(producto: "C", peso: 100, precios: [90, 90, 90], venta: 1400, ventaPeor: 1250)]
            for (plata, cuidar) in [(6000.0, false), (9000, false), (14000, false), (9000, true)] {
                // fuerza bruta: todas las cantidades por los dos couriers
                var fb: Simulador.Plan?
                for a in 0...3 { for b in 0...2 { for c in 0...3 { for m in 0..<8 {
                    let ls = [("A", a), ("B", b), ("C", c)].enumerated().filter { $0.element.1 > 0 }.map { Simulador.Linea(producto: $0.element.0, cant: $0.element.1, porB: m & (1 << $0.offset) != 0) }
                    if let p = Simulador.medir(ls, cs, tc: tc, k: k), p.costo <= plata, (cuidar ? p.peor : p.ganancia) > (fb.map { cuidar ? $0.peor : $0.ganancia } ?? 0) { fb = p }
                } } } }
                let r = Simulador.mejor(cs, plata: plata, tope: 3, cuidar: cuidar, tc: tc, k: k)
                let x = r.map { cuidar ? $0.peor : $0.ganancia } ?? 0, y = fb.map { cuidar ? $0.peor : $0.ganancia } ?? 0
                vale("simulador con Bs \(Int(plata))\(cuidar ? " seguro" : "")", (r?.costo ?? 0) <= plata && x >= y * 0.97 && x <= y + 0.5, "\(x) vs \(y)")
            }
            let t0 = Date(); let real = Simulador.mejor(Simulador.candidatos(d), plata: 20000, tope: 5, cuidar: false, tc: tc, k: k)
            vale("simulador con los productos de hoy", real != nil && real!.costo <= 20000, "\(String(describing: real))")
            l.append("     (simulador: \(Int(Date().timeIntervalSince(t0) * 1000)) ms; \(real?.lineas.map { "\($0.cant) \(G.corto($0.producto))" }.joined(separator: " + ") ?? "") deja \(Int(real?.ganancia ?? 0)))")
            vale("vendedores", (d.vendedores ?? []).count > 20)
        }
        var rv = Revision(); rv.id = "rt1"; rv.pedidos = ["real-1", "real-2"]; rv.producto = "Ryzen 7 7700X"; rv.vendedor = "Persona de prueba"; rv.pedidas = 4; rv.llegaron = 3
        e = await hacer(.revision(rv)); _ = await hacer(.revision(rv))
        let pr = await filas("proveedores.csv", .privado), pe = await filas("pedidos.csv").first { $0["id"] == "real-1" }
        vale("pedido incompleto, sin duplicar", e == nil && pr.filter { $0["id"] == "rt1" }.count == 1 && (pe?["incidencia"] ?? "").components(separatedBy: "llegaron 3 de 4").count == 2, "\(e ?? "") \(pr) \(pe?["incidencia"] ?? "")")
        let p1 = (try? await GitHub.leer("pedidos.csv").0) ?? "", p2 = (try? await GitHub.leer("actividad.csv").0) ?? ""
        vale("el vendedor no sale en lo público", !p1.contains("Persona de prueba") && !p2.contains("Persona de prueba"))

        // entrega 4: clientes, entregas, evidencias y caja
        var pe1 = Persona(); pe1.id = "kt1"; pe1.nombre = "Persona de prueba"; pe1.contacto = "70000000"
        var ng = Negociacion(); ng.id = "nt1"; ng.cliente = "kt1"; ng.producto = "RTX 4060 8GB"; ng.volver = "2027-01-01"
        var o1 = OfertaDicha(); o1.id = "ot1"; o1.negociacion = "nt1"; o1.quien = "yo"; o1.monto = 4950
        var o2 = o1; o2.id = "ot2"; o2.quien = "cliente"; o2.monto = 4700
        e = await hacer(.negociacion(ng, [o1, o2], pe1)); _ = await hacer(.negociacion(ng, [o1, o2], pe1))
        let nf = await filas("negociaciones.csv", .privado), of = await filas("ofertas.csv", .privado), kf = await filas("clientes.csv", .privado)
        vale("negociación con persona nueva, sin duplicar", e == nil && nf.count == 1 && of.count == 2 && kf.count == 1 && kf[0]["nombre"] == "Persona de prueba", "\(e ?? "") \(nf.count) \(of.count) \(kf.count)")
        pe1.nota = "Busca para jugar"; _ = await hacer(.persona(pe1))
        vale("editar una persona no la duplica", await filas("clientes.csv", .privado).map { $0["nota"] ?? "" } == ["Busca para jugar"])
        _ = await hacer(.negociacionEstado(id: "nt1", estado: "perdida", motivo: "Le pareció caro", volver: ""))
        vale("no compró, con motivo", await filas("negociaciones.csv", .privado).first?["motivo"] == "Le pareció caro")
        var vc = Venta(); vc.id = "t3"; vc.producto = "RTX 4060 8GB"; vc.precioBs = "4950"; vc.unidades = ["R3-1"]; vc.cliente = "kt1"; vc.negociacion = "nt1"; vc.nota = ""
        var en = Entrega(); en.id = "et3"; en.para = "2027-01-02"; en.lugar = "Lugar de prueba"; vc.entrega = en
        e = await hacer(.venta(vc)); _ = await hacer(.venta(vc))
        let vcf = await filas("clientes-ventas.csv", .privado), ef = await filas("entregas.csv", .privado), ng2 = await filas("negociaciones.csv", .privado).first
        vale("venta con cliente, entrega y negociación ganada, sin duplicar", e == nil && vcf.count == 1 && vcf[0]["cliente"] == "kt1" && ef.count == 1 && ef[0]["venta"] == "t3" && ng2?["estado"] == "ganada" && ng2?["venta"] == "t3", "\(e ?? "") \(vcf) \(ef) \(ng2 ?? [:])")
        var en2 = Entrega(); en2.id = "et4"; en2.venta = "t3"; en2.estado = "entregada"; _ = await hacer(.entrega(en2))
        vale("la última fila de la entrega manda", await filas("entregas.csv", .privado).last?["estado"] == "entregada")
        // lo que está en la cola se ve igual que lo que después baja de GitHub
        if let base0 = s.privado {
            let cola0 = [Op.negociacion(ng, [o1, o2], pe1), .venta(vc), .entrega(en2)].map { Pendiente(op: $0, titulo: "", hoy: "2027-01-02", hora: "10:00", sello: "") }
            let q = cola0.reduce(into: base0) { $0.aplicar($1) }
            vale("se ve al instante", q.cliente(de: "t3")?["id"] == "kt1" && q.entrega(de: "t3")?["estado"] == "entregada" && q.negos.first?.estado == "ganada" && q.negos.first?.maximo == 4700, "\(q.negos.map(\.estado))")
        }
        let img = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 1500)).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 3000, height: 1500)) }
        if let j = Evidencias.achicar(img) {
            vale("foto achicada", UIImage(data: j).map { max($0.size.width, $0.size.height) <= 1600 } == true)
            var ev = Evidencia(); ev.id = "ft1"; ev.ref = "venta:t3"; ev.archivo = "evidencias/2027-01/ft1.jpg"; try? Evidencias.escribir(j, ev.archivo)
            e = await hacer(.evidencia(ev)); _ = await hacer(.evidencia(ev))
            let bajada = try? await GitHub.bajarArchivo(ev.archivo)
            vale("evidencia subida, sin duplicar", e == nil && bajada == j, e ?? "")
            _ = await hacer(.evidenciaQuitar(id: "ft1")); let x = await filas("evidencias.csv", .privado)
            vale("evidencia quitada sin borrar la fila", x.count == 1 && x[0]["estado"] == "quitada")
            try? FileManager.default.removeItem(at: Evidencias.local(ev.archivo)); ev.id = "ft2"; ev.archivo = "evidencias/2027-01/ft2.jpg"
            vale("sin el archivo no queda una fila suelta", await hacer(.evidencia(ev)) != nil)
            let quedaron = await filas("evidencias.csv", .privado).count; vale("y no la anota", quedaron == 1)
        }
        var cj = CajaMov(); cj.id = "xt1"; cj.quien = "Familiar"; cj.tipo = "recibio"; cj.monto = 500; _ = await hacer(.caja(cj)); _ = await hacer(.caja(cj))
        cj.id = "xt2"; cj.tipo = "gasto"; cj.monto = 120; _ = await hacer(.caja(cj)); cj.id = "xt3"; cj.tipo = "devolvio"; cj.monto = 300; _ = await hacer(.caja(cj))
        vale("caja por responsable", CajaResponsables.saldos(await filas("caja.csv", .privado)).first?.saldo == 80)
        let lp = [LugarPlata(id: "l1", lugar: "Banco A", moneda: "Bs", monto: 6276.8, cambio: 1), LugarPlata(id: "l2", lugar: "Billetera", moneda: "USD", monto: 10, cambio: 12)]
        _ = await hacer(.cuentas(lp)); _ = await hacer(.cuentas(lp)); _ = await hacer(.cuentas([LugarPlata(id: "l3", lugar: "Banco A", moneda: "Bs", monto: 6000, cambio: 1)]))
        let dl = LugarPlata.ultimos(await filas("cuentas.csv", .privado))
        vale("dónde está la plata: vale lo último de cada lugar", dl.map(\.bs) == [6000, 120])
        // nada de lo privado aparece en ningún archivo público
        var filtrado: [String] = []
        for a in (try? FileManager.default.contentsOfDirectory(atPath: raiz.appendingPathComponent("publico").path)) ?? [] where a.hasSuffix(".csv") {
            let x = (try? await GitHub.leer(a).0) ?? ""; if ["Persona de prueba", "70000000", "Lugar de prueba"].contains(where: x.contains) { filtrado.append(a) }
        }
        vale("clientes, teléfonos y lugares: nada en lo público", filtrado.isEmpty, filtrado.joined(separator: ", "))

        // entrega 5: semáforo, auditor e informe
        vale("luces", Semaforo.liquidez(2000, 10000) == .verde && Semaforo.liquidez(999, 10000) == .rojo && Semaforo.rotacion(14) == .verde && Semaforo.rotacion(31) == .rojo && Semaforo.ganancia(14) == .ambar && Semaforo.inventario(0.1, fallas: 1) == .rojo)
        vale("semáforo con los datos de hoy", Semaforo.senales(s).count == 5 && Semaforo.nota(Semaforo.senales(s)) != nil)
        var pr1 = Privado(); pr1.cobros = [["venta": "a", "monto_bs": "900"]]; pr1.pagos = [["concepto": "Publicidad", "monto_bs": "70", "vence": "2026-12-01", "estado": "pendiente"]]; pr1.entregas = [["venta": "b", "estado": "entregada"]]; pr1.caja = [["quien": "Familiar", "tipo": "gasto", "monto_bs": "50"]]
        func vr(_ id: String, _ est: String, _ cob: Double) -> VentaReg { var x = VentaReg(fecha: "2026-12-30", producto: "X", cantidad: 1, precio_bs: 1000, canal: "", pedido_id: "", estado: est); x.ref = id; x.cobrado_bs = cob; return x }
        let ha = Auditor.privados(pr1, ventas: [vr("a", "vendida", 800), vr("b", "reservada", 0)]).map(\.titulo)
        vale("auditor privado encuentra lo que no cuadra", ha.count == 5, "\(ha)")
        vale("auditor privado: si todo cuadra, no dice nada", Auditor.privados(Privado(), ventas: [vr("a", "vendida", 1000)]).isEmpty)
        vale("generaciones", Familia.de("Ryzen 7 7700X") == "Ryzen 7000" && Familia.de("Intel Core i5-14400F") == "Intel 14ª generación" && Familia.de("Corsair Vengeance RGB DDR5 32GB (2x16) 6000") == "RAM DDR5" && Familia.de("Intel Core Ultra 7 265K") == "Intel Core Ultra")
        if let d = s.datos { vale("datos del auditor, lo no comprado y las temporadas", d.auditor != nil && (d.perdidas ?? []).count > 5 && (d.temporadas ?? []).count >= 3) }

        // cerrar, corregir y anular (01/01/2027)
        func corr(_ a: String, _ v: String, _ c: [String: String], clave: String = "id", privado: Bool = true, si: [String: String] = [:], nota: String = "", col: String = "nota") -> Op { .corregir(Correccion(archivo: a, privado: privado, clave: clave, valor: v, si: si, cambios: c, nota: nota, columnaNota: col)) }
        func venta(_ id: String) async -> Fila { await filas("ventas.csv").last { $0["id"] == id } ?? [:] }
        let fuera = ["estado": "quitada"]
        e = await hacer(corr("caja.csv", "xt3", fuera)); let e3 = await hacer(corr("caja.csv", "xt3", fuera))
        let cjv = await filas("caja.csv", .privado)
        vale("quitar un movimiento de caja: queda en el archivo y deja de contar", e == nil && e3 == nil && cjv.contains { $0["id"] == "xt3" } && CajaResponsables.saldos(cjv.filter { $0["estado"] != "quitada" }).first?.saldo == 380, "\(e ?? "") \(e3 ?? "") \(cjv)")
        cj.id = "xt4"; cj.tipo = "devolvio"; cj.monto = 380; _ = await hacer(.caja(cj))
        let baj = try? await Privado.bajar()
        vale("me devolvió todo: queda a mano, y lo quitado no se baja", CajaResponsables.saldos(baj?.caja ?? []).first?.saldo == 0 && baj?.caja?.count == 3, "\(baj?.caja ?? [])")
        vale("corregir algo que no existe avisa", await hacer(corr("caja.csv", "nada", fuera)) != nil)
        e = await hacer(.cobroAnular(id: "ct1", ref: "t1-2", producto: "X", monto: 300)); _ = await hacer(.cobroAnular(id: "ct1", ref: "t1-2", producto: "X", monto: 300))
        let t12 = await venta("t1-2"); vale("cobro anulado una sola vez", e == nil && t12["cobrado_bs"] == "500", "\(e ?? "") \(t12)")
        vale("y se quita de la lista de cobros", await filas("cobros.csv", .privado).last { $0["id"] == "ct1" }?["estado"] == "quitada")
        e = await hacer(.ventaEditar(ref: "t3", producto: "X", cambios: ["precio_bs": "4900", "ciudad": "La Paz"])); _ = await hacer(.ventaEditar(ref: "t3", producto: "X", cambios: ["precio_bs": "4900", "ciudad": "La Paz"]))
        var vt = await venta("t3")
        vale("corregir el precio de una venta pagada: sigue pagada, una sola nota", e == nil && vt["precio_bs"] == "4900" && vt["cobrado_bs"] == "4900" && vt["ciudad"] == "La Paz" && (vt["notas"] ?? "").components(separatedBy: "Corregida").count == 2, "\(e ?? "") \(vt)")
        _ = await hacer(.ventaEditar(ref: "t1-2", producto: "X", cambios: ["precio_bs": "500"]))
        vt = await venta("t1-2"); vale("perdonar lo que falta", vt["precio_bs"] == "500" && vt["cobrado_bs"] == "500")
        _ = await hacer(.ventaEstado(ref: "t3", producto: "X", estado: "devuelta", pagado: nil)); _ = await hacer(.ventaEstado(ref: "t3", producto: "X", estado: "vendida", pagado: nil))
        vt = await venta("t3"); vale("deshacer una devolución", vt["estado"] == "vendida" && vt["cobrado_bs"] == "4900")
        var g2 = Pago(); g2.id = "pt9"; g2.concepto = "Publicidad"; g2.monto = "70"; _ = await hacer(.pago(g2))
        func neto() async -> Double { await filas("capital.csv").filter { ($0["nota"] ?? "").contains("#pt9") }.reduce(0) { $0 + (Accion.num($1["monto_bs"] ?? "") ?? 0) } }
        let n1 = await neto(); _ = await hacer(.pagoEstado(id: "pt9", concepto: "Publicidad", monto: 70, estado: "pendiente", cuenta: true)); _ = await hacer(.pagoEstado(id: "pt9", concepto: "Publicidad", monto: 70, estado: "pendiente", cuenta: true))
        let n2 = await neto(); _ = await hacer(.pagoEstado(id: "pt9", concepto: "Publicidad", monto: 70, estado: "pagado", cuenta: true)); _ = await hacer(.pagoEstado(id: "pt9", concepto: "Publicidad", monto: 70, estado: "pagado", cuenta: true)); let n3 = await neto()
        vale("pagado, por pagar y pagado de nuevo: la cuenta cuadra", n1 == 70 && n2 == 0 && n3 == 70, "\(n1) \(n2) \(n3)")
        for (a, i) in [("garantias.csv", "gt1"), ("ofertas.csv", "ot2"), ("negociaciones.csv", "nt1"), ("clientes.csv", "kt1"), ("movimientos.csv", "mt1-R4-2")] { e = await hacer(corr(a, i, fuera)); let fq = await filas(a, .privado); vale("quitar de \(a)", e == nil && fq.first { $0["id"] == i }?["estado"] == "quitada", e ?? "") }
        rv.id = "rt2"; rv.llegaron = 4; rv.antes = "llegaron 3 de 4"; e = await hacer(.revision(rv))
        func pedido(_ id: String) async -> Fila { await filas("pedidos.csv").first { $0["id"] == id } ?? [:] }
        func evs() async -> [String] { await filas("seguimiento.csv").filter { $0["id"] == "real-4" && ($0["fuente"] ?? "").hasPrefix("Santi (app)") && $0["fecha"] == "2027-01-02" }.map { $0["evento"] ?? "" } }
        let p1i = await pedido("real-1"); vale("corregir cómo llegó: se cierra el problema", e == nil && p1i["incidencia"] == "", e ?? "")
        let et0 = await pedido("real-4")["estado"] ?? ""
        _ = await hacer(.etapa(ids: ["real-4"], archivo: "pedidos.csv", producto: "X", etapa: "en Cochabamba")); let ev1 = await evs()
        e = await hacer(.etapa(ids: ["real-4"], archivo: "pedidos.csv", producto: "X", etapa: "en camino a Cochabamba")); let ev2 = await evs(), et1 = await pedido("real-4")["estado"]
        vale("la etapa vuelve atrás y el aviso de más deja de contar", e == nil && et0 == "en camino a Cochabamba" && et1 == et0 && ev1.count == 1 && ev2.count == 1 && ev2[0].hasPrefix("Anulado"), "\(e ?? "") \(ev1) \(ev2)")
        e = await hacer(.pausa(pedidos: ["real-4"], producto: "X", abrir: false)); let pz = await filas("pausas.csv"); vale("terminar la pausa", e == nil && pz.last { $0["pedido_id"] == "real-4" }?["hasta"] == "2027-01-02")
        _ = await hacer(.pausa(pedidos: ["real-4"], producto: "X", abrir: true)); _ = await hacer(.pausa(pedidos: ["real-4"], producto: "X", abrir: true))
        vale("poner en pausa, sin duplicar", await filas("pausas.csv").filter { $0["pedido_id"] == "real-4" && ($0["hasta"] ?? "").isEmpty }.count == 1)
        e = await hacer(corr("pedidos.csv", "real-4", ["estado": "cancelado"], privado: false, nota: "Compra cancelada; estaba: en camino a Cochabamba (x).", col: "notas"))
        let pc = await pedido("real-4"); vale("compra cancelada, con su nota", e == nil && pc["estado"] == "cancelado" && (pc["notas"] ?? "").contains("Compra cancelada; estaba"), e ?? "")
        vale("si ya cambió, no lo pisa", await hacer(corr("pedidos.csv", "real-4", ["tc": "1"], privado: false, si: ["estado": "comprado"])) != nil)
        let ideas0 = await filas("ideas.csv"), ix = (ideas0.firstIndex { $0["estado"] == "aprobada" } ?? 0) + 1
        e = await hacer(corr("ideas.csv", String(ix), ["estado": "hecha"], clave: "#", privado: false, si: ["estado": "aprobada"])); let ideas1 = await filas("ideas.csv")
        vale("idea marcada hecha: solo esa fila", e == nil && zip(ideas0, ideas1).filter { $0 != $1 }.count == 1 && ideas1[ix - 1]["estado"] == "hecha" && ideas0.count == ideas1.count, e ?? "")
        var loc = VentaReg(fecha: "2027-01-02", producto: "X", cantidad: 1, precio_bs: 1000, canal: "", pedido_id: "", estado: "vendida"); loc.cobrado_bs = 1000
        vale("corrección de una venta al instante", CambioVenta(id: UUID(), ref: "z", editar: ["precio_bs": "900"]).aplicar(loc).cobrado_bs == 900 && CambioVenta(id: UUID(), ref: "z", cobrado: 400, exacto: true).aplicar(loc).falta == 600)
        vale("lo abierto no repite nada", { let l = Abierto.todos(s).map(\.id); return Set(l).count == l.count }())

        vale("ojito: tapa montos, dólares y porcentajes", Tapa.bs(5850) == "Bs ••••" && Tapa.usd(10) == "USD ••••" && Tapa.bs(nil) == "—" && Tapa.t("deja Bs 1.250,50 (19,5 %) y a 4.900 quedan USD 30 el 31/12 por 1 Ryzen 7 7700X") == "deja Bs •••• (•• %) y a •••• quedan USD •••• el 31/12 por 1 Ryzen 7 7700X", Tapa.t("deja Bs 1.250,50 (19,5 %) y a 4.900 quedan USD 30 el 31/12 por 1 Ryzen 7 7700X"))
        var sucios: [String] = []
        for c in ["publico", "privado"] { let d = raiz.appendingPathComponent(c); for f in (try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? [] where f.hasSuffix(".csv") { if (try? String(contentsOf: d.appendingPathComponent(f), encoding: .utf8))?.contains("••") == true { sucios.append(f) } } }
        vale("ojito: ningún archivo se guarda tapado", sucios.isEmpty, sucios.joined(separator: " "))
        Ojo.uno.poner(false); vale("ojito: destapado se ve todo", Tapa.bs(5850) == F.bs(5850) && Tapa.t("Bs 10") == "Bs 10"); Ojo.uno.poner(ojoAntes)
        // dónde queda cada unidad
        if let d = s.datos, let ped = d.pedidos.first(where: { $0.id == "real-4" }) {
            func sit(_ f: [Fila]) -> (EstadoUnidad, String) { Unidades.situacion(ped, f) }
            let rec = ["fecha": "2027-01-02", "hora": "10:00", "tipo": "recibida", "a": "Santa Cruz"], tras = ["fecha": "2027-01-03", "hora": "10:00", "tipo": "traslado", "de": "Santa Cruz", "a": "Cochabamba"]
            vale("en camino", sit([]).0 == .camino)
            vale("recibida en Santa Cruz", sit([rec]) == (.disponible, "Santa Cruz"))
            vale("trasladándose", sit([rec, tras]).0 == .camino)
            vale("con falla no es vendible", sit([rec, ["tipo": "falla"]]).0 == .fallada)
            vale("reparada", sit([rec, ["tipo": "falla"], ["tipo": "reparada"]]).0 == .disponible)
            var llego = ped; llego.etapa = 5; llego.eventos.append(Evento(fecha: "2027-01-04", hora: "09:00", lugar: "Cochabamba", evento: "llegó"))
            vale("el pedido llegó: está en Cochabamba", Unidades.situacion(llego, [rec, tras]) == (.disponible, "Cochabamba"))
            // ventas sin código (Telegram) toman una unidad libre y nunca dos veces la misma
            let suelta = VentaReg(fecha: "2027-01-02", producto: ped.producto, cantidad: 2, precio_bs: 6000, canal: "telegram", pedido_id: "", estado: "vendida")
            let us = Unidades.armar(d, nil, ventas: (d.ventas ?? []).filter { $0.ref == "v3" } + [suelta]).filter { $0.pedido.id == "real-4" }
            vale("ventas sin código", us.allSatisfy { $0.estado == .vendida } && us[0].venta?.ref == "v3", "\(us.map(\.estado))")
        }
        // lo recién guardado se ve al instante y no se cuenta dos veces cuando llegan los datos
        var base = VentaReg(fecha: "2027-01-02", producto: "X", cantidad: 1, precio_bs: 1000, canal: "", pedido_id: "", estado: "vendida"); base.cobrado_bs = 400
        let k = CambioVenta(id: UUID(), ref: "z", cobrado: 700)
        vale("cobro al instante", k.aplicar(base).falta == 300 && k.aplicar(k.aplicar(base)).falta == 300)
        vale("el precio real manda", Calculo.venta(mediana: 7460, real: 5850) == 5850 && Calculo.venta(mediana: 3000, real: 5850) == 2850 && Calculo.venta(mediana: 7460) == 7080)
        // la guía: en modo práctica se ve en la app, pero no se guarda, no se encola y no se sube nada
        func todo() -> [String: Date] {
            var m: [String: Date] = [:]
            for c in ["publico", "privado"] { let d = raiz.appendingPathComponent(c); for f in (FileManager.default.enumerator(at: d, includingPropertiesForKeys: [.contentModificationDateKey])?.allObjects as? [URL]) ?? [] { m[f.path] = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate } }
            return m
        }
        let fotoAntes = todo(), colaAntes = s.cola.count, ventasAntes = s.ventas.count, persAntes = s.priv?.clientes?.count ?? 0
        Guia.shared.empezar(1)
        var vp = Venta(); vp.producto = "RTX 4060 8GB"; vp.precioBs = "5000"
        let vpOk = await s.registrarVenta(vp)
        var pp = Persona(); pp.nombre = "Persona de práctica"; _ = s.guardar("persona", .persona(pp))
        vale("práctica: la venta y la persona se ven", vpOk && s.ventas.count == ventasAntes + 1 && s.priv?.clientes?.count == persAntes + 1)
        let chatNo = await s.escribir(a: "gerente", "hola")
        vale("práctica: lo demás avisa y no se guarda", !s.guardar("x", .ventaEstado(ref: "v3", producto: "", estado: "devuelta", pagado: nil)) && !s.agregarEvidencia(Data([1]), ext: "jpg", tipo: "foto", ref: "venta:v3") && !chatNo)
        s.encolar(.persona(pp), titulo: "directo")
        try? await Task.sleep(for: .seconds(1))
        vale("práctica: nada en la cola ni en los archivos", s.cola.count == colaAntes && todo() == fotoAntes)
        Guia.shared.salir()
        vale("práctica: al salir, todo queda como estaba", !s.practicando && s.ventas.count == ventasAntes && (s.priv?.clientes?.count ?? 0) == persAntes)
        vale("lecciones completas", Leccion.todas.enumerated().allSatisfy { $0.offset == $0.element.id && !$0.element.pasos.isEmpty })
        try? l.joined(separator: "\n").write(to: raiz.appendingPathComponent("resultado.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
