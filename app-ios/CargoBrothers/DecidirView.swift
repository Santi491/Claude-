import SwiftUI

struct DecidirView: View {
    @Environment(Store.self) var store
    @State private var vista = 0
    var body: some View {
        Pantalla(titulo: "Decidir") {
            EquipoTab.secciones(store)
            if let d = store.datos {
                let vencidas = d.decidir.filter(\.vencida), pendientes = d.decidir.filter { !$0.vencida }
                Picker("", selection: $vista) {
                    Text("Por decidir (\(pendientes.count))").tag(0); Text("Vencidas (\(vencidas.count))").tag(1); Text("Decididas").tag(2)
                }.pickerStyle(.segmented)
                switch vista {
                case 0:
                    Text("Lo que apruebes o rechaces queda guardado al instante y el equipo lo hace en su próxima ronda.")
                        .font(.footnote).foregroundStyle(Tema.gris).frame(maxWidth: .infinity, alignment: .leading)
                    if pendientes.isEmpty {
                        ContentUnavailableView("Nada pendiente", systemImage: "checkmark.seal", description: Text("El equipo no espera ninguna decisión tuya."))
                    }
                    ForEach(pendientes) { item in tarjeta(item) }
                case 1:
                    Text("Tareas cuya fecha ya pasó sin decisión: apruébalas si todavía sirven o recházalas para limpiar.")
                        .font(.footnote).foregroundStyle(Tema.gris).frame(maxWidth: .infinity, alignment: .leading)
                    if vencidas.isEmpty { ContentUnavailableView("Nada vencido", systemImage: "calendar.badge.checkmark") }
                    ForEach(vencidas) { item in tarjeta(item) }
                default:
                    Text("Lo decidido en los últimos 30 días: en la app, la oficina, por Telegram o en el Doc.")
                        .font(.footnote).foregroundStyle(Tema.gris).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(d.decididas ?? []) { x in
                        Tarjeta {
                            HStack {
                                Chip(texto: etiqueta(x.tipo), color: Tema.bronce)
                                Chip(texto: x.estado, color: ["aprobado", "aprobada", "hecho", "hecha", "resuelta"].contains(x.estado) ? Tema.verde : Tema.rojo)
                                Spacer()
                                Text(F.dia(x.fecha)).font(.caption).foregroundStyle(Tema.gris)
                            }
                            Text(Tapa.t(x.titulo)).font(.subheadline).lineLimit(3)
                            Text("\(nombre(x.agente))\(x.decision.isEmpty ? "" : " · \(x.decision)")").font(.caption).foregroundStyle(Tema.gris).lineLimit(2)
                            if let m = store.marcas["dec-" + x.id] { Text("Ahora: \(m)").font(.caption.weight(.semibold)).foregroundStyle(Tema.verde) }
                            else { HStack(spacing: 16) { ForEach(opciones(x), id: \.1) { t, e in Button(t) { cambiar(x, e) } } }.font(.caption.weight(.semibold)).buttonStyle(.borderless) }
                        }
                    }
                }
            }
        }
    }

    /// lo decidido se puede cerrar o cambiar
    func opciones(_ x: Decidida) -> [(String, String)] {
        switch (x.tipo, x.estado) {
        case ("plan", "aprobado"): return [("Ya está hecha", "hecho"), ("Cancelarla", "rechazado")]
        case ("plan", "rechazado"): return [("Mejor sí: aprobarla", "aprobado")]
        case ("idea", "aprobada"): return [("Ya está hecha", "hecha"), ("Mejor no", "rechazada")]
        case ("idea", "rechazada"): return [("Mejor sí: aprobarla", "aprobada")]
        case ("necesidad", _): return [("No estaba resuelta", "abierta")]
        default: return []
        }
    }
    func cambiar(_ x: Decidida, _ e: String) {
        let nec = x.tipo == "necesidad"
        let c = Correccion(archivo: x.tipo == "plan" ? "plan.csv" : nec ? "necesidades.csv" : "ideas.csv", privado: false, clave: x.tipo == "plan" ? "id" : "#", valor: x.ref, si: ["estado": x.estado],
                           cambios: nec ? ["estado": e, "resuelto": ""] : ["estado": e, "decision": store.sello], mensaje: "\(x.tipo) \(x.ref) \(e)", actividad: "\(x.tipo) \(x.ref): ahora \(e)", marca: "dec-" + x.id)
        _ = store.guardar("\(etiqueta(x.tipo).lowercased()) \(x.ref): \(e)", .corregir(c))
    }

    func tarjeta(_ x: Decision) -> some View {
        let enviada = store.enviadas[x.id]
        return Tarjeta {
            HStack {
                Chip(texto: etiqueta(x.tipo), color: Tema.bronce)
                Text(nombre(x.agente)).font(.caption).foregroundStyle(Tema.gris)
                Spacer()
                Text(F.dia(x.fecha)).font(.caption).foregroundStyle(Tema.gris)
            }
            Text(Tapa.t(x.titulo)).font(.subheadline.weight(.semibold))
            if !x.detalle.isEmpty { Text(Tapa.t(x.detalle)).font(.footnote).foregroundStyle(Tema.gris).lineLimit(4) }
            if let enviada {
                Label("Mandaste \"\(enviada)\". Esperando que la Raspberry lo anote.", systemImage: "paperplane")
                    .font(.footnote).foregroundStyle(Tema.verde)
            } else if x.tipo == "necesidad" {
                Button { Task { await store.decidir(x, accion: "resuelta") } } label: {
                    Text("Ya está resuelto").frame(maxWidth: .infinity)
                }.buttonStyle(.bordered).tint(Tema.verde)
            } else {
                HStack {
                    Button { Task { await store.decidir(x, accion: "aprobar") } } label: { Text("Aprobar").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(Tema.verde)
                    Button { Task { await store.decidir(x, accion: "rechazar") } } label: { Text("Rechazar").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered).tint(Tema.rojo)
                }
            }
        }
    }

    func etiqueta(_ t: String) -> String { ["plan": "Tarea", "idea": "Idea", "necesidad": "Necesidad"][t] ?? t }
    func nombre(_ a: String) -> String {
        ["gerente": "Gerente", "wa": "WhatsApp", "mkt": "Marketplace", "ebay": "Rastreador eBay", "ana": "Analista",
         "pedidos": "Pedidos", "fin": "Finanzas", "dem": "Demanda", "local": "PC / Oficina", "nube": "Nube"][a] ?? a
    }
}
