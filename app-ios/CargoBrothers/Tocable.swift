import SwiftUI
import Charts

// Santi 14/12: todos los gráficos se tocan. Apoyas el dedo, lo mueves por las fechas (o las barras) y aparece una
// burbuja con los datos en grande; la línea sigue al dedo y vibra suave en cada punto.

struct Lectura {
    var titulo: String
    var filas: [(String, String, Color)]
    init(_ titulo: String, _ filas: [(String, String, Color)]) { self.titulo = titulo; self.filas = filas }
}

struct Burbuja: View {
    var l: Lectura
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l.titulo).font(.caption.weight(.semibold)).foregroundStyle(Tema.gris)
            ForEach(Array(l.filas.enumerated()), id: \.offset) { _, f in
                HStack(spacing: 6) {
                    Circle().fill(f.2).frame(width: 7, height: 7)
                    Text(f.0).font(.caption).foregroundStyle(Tema.gris)
                    Spacer(minLength: 8)
                    Text(f.1).font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Tema.texto).lineLimit(1).fixedSize()
                }
            }
        }
        .padding(10)
        .frame(minWidth: 140, maxWidth: 260)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Tema.linea))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }
}

/// la línea y la burbuja sobre el gráfico, en la posición x elegida
private struct Marca<X: Plottable>: View {
    var proxy: ChartProxy; var x: X; var l: Lectura
    var body: some View {
        GeometryReader { g in
            if let plot = proxy.plotFrame, let px = proxy.position(forX: x) {
                let r = g[plot], X = r.minX + px, izq = X < g.size.width / 2
                Rectangle().fill(Tema.texto.opacity(0.35)).frame(width: 1.5, height: r.height).position(x: X, y: r.midY)
                Burbuja(l: l)
                    .frame(maxWidth: .infinity, alignment: izq ? .leading : .trailing)
                    .padding(.leading, izq ? X + 10 : 0).padding(.trailing, izq ? 0 : g.size.width - X + 10)
                    .padding(.top, r.minY + 2)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }.allowsHitTesting(false)
    }
}

/// eje de fechas: el dedo salta al día con datos más cercano
struct TocableFecha: ViewModifier {
    var fechas: [Date]
    var lectura: (Date) -> Lectura?
    @State private var sel: Date?
    @State private var fijo: Date?
    func body(content: Content) -> some View {
        let x = (sel ?? fijo).flatMap { s in fechas.min { abs($0.timeIntervalSince(s)) < abs($1.timeIntervalSince(s)) } }
        content
            .chartXSelection(value: $sel)
            .onChange(of: sel) { _, n in if let n { fijo = n } }
            .chartOverlay { p in if let x, let l = lectura(x) { Marca(proxy: p, x: x, l: l) } }
            .onChange(of: x) { _, n in if n != nil { UISelectionFeedbackGenerator().selectionChanged() } }
    }
}

/// eje de categorías (barras con nombre o con el día escrito)
struct TocableCategoria: ViewModifier {
    var lectura: (String) -> Lectura?
    @State private var sel: String?
    @State private var fijo: String?
    func body(content: Content) -> some View {
        content
            .chartXSelection(value: $sel)
            .chartOverlay { p in if let x = sel ?? fijo, let l = lectura(x) { Marca(proxy: p, x: x, l: l) } }
            .onChange(of: sel) { _, n in if let n { fijo = n; UISelectionFeedbackGenerator().selectionChanged() } }
    }
}

/// eje de números (precio, cantidad): salta al valor con datos más cercano
struct TocableNumero: ViewModifier {
    var valores: [Double]
    var lectura: (Double) -> Lectura?
    @State private var sel: Double?
    @State private var fijo: Double?
    func body(content: Content) -> some View {
        let x = (sel ?? fijo).flatMap { s in valores.min { abs($0 - s) < abs($1 - s) } }
        content
            .chartXSelection(value: $sel)
            .onChange(of: sel) { _, n in if let n { fijo = n } }
            .chartOverlay { p in if let x, let l = lectura(x) { Marca(proxy: p, x: x, l: l) } }
            .onChange(of: x) { _, n in if n != nil { UISelectionFeedbackGenerator().selectionChanged() } }
    }
}

/// barras horizontales con nombre en el eje Y: tocas una y se ve su dato arriba
struct TocableFila: ViewModifier {
    var lectura: (String) -> Lectura?
    @State private var sel: String?
    @State private var fijo: String?
    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let s = sel ?? fijo, let l = lectura(s) { Burbuja(l: l).transition(.opacity) }
            else { Text("Toca una barra para ver sus números").font(.caption).foregroundStyle(Tema.gris) }
            content.chartYSelection(value: $sel)
                .onChange(of: sel) { _, n in if let n { fijo = n; UISelectionFeedbackGenerator().selectionChanged() } }
        }.animation(.snappy, value: sel ?? fijo)
    }
}

extension View {
    /// aplica un modificador solo si se cumple la condición (los gráficos de las tarjetas que ya son un link no se tocan)
    @ViewBuilder func si<V: View>(_ c: Bool, _ f: (Self) -> V) -> some View { if c { f(self) } else { self } }
    func tocable(fechas: [Date], _ lectura: @escaping (Date) -> Lectura?) -> some View { modifier(TocableFecha(fechas: fechas, lectura: lectura)) }
    func tocable(categoria lectura: @escaping (String) -> Lectura?) -> some View { modifier(TocableCategoria(lectura: lectura)) }
    func tocable(numeros: [Double], _ lectura: @escaping (Double) -> Lectura?) -> some View { modifier(TocableNumero(valores: numeros, lectura: lectura)) }
    func tocable(fila lectura: @escaping (String) -> Lectura?) -> some View { modifier(TocableFila(lectura: lectura)) }
}

/// para los gráficos de puntos (oportunidades): tocas cerca de un punto y lo elige
struct TocablePunto<P: Identifiable>: ViewModifier {
    var puntos: [P]
    var xy: (P) -> (Double, Double)
    var lectura: (P) -> Lectura
    @State private var sel: P.ID?
    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { g in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                        guard let plot = proxy.plotFrame else { return }
                        let r = g[plot]
                        let cerca = puntos.min { a, b in
                            func d(_ p: P) -> CGFloat {
                                let (x, y) = xy(p)
                                guard let px = proxy.position(forX: x), let py = proxy.position(forY: y) else { return .infinity }
                                return hypot(r.minX + px - v.location.x, r.minY + py - v.location.y)
                            }
                            return d(a) < d(b)
                        }
                        if let c = cerca, c.id != sel { sel = c.id; UISelectionFeedbackGenerator().selectionChanged() }
                    })
                if let s = sel, let p = puntos.first(where: { $0.id == s }), let plot = proxy.plotFrame,
                   let px = proxy.position(forX: xy(p).0), let py = proxy.position(forY: xy(p).1) {
                    let r = g[plot], X = r.minX + px, Y = r.minY + py, izq = X < g.size.width / 2
                    Circle().stroke(Tema.texto, lineWidth: 2).frame(width: 26, height: 26).position(x: X, y: Y).allowsHitTesting(false)
                    Burbuja(l: lectura(p))
                        .frame(maxWidth: .infinity, alignment: izq ? .leading : .trailing)
                        .padding(.leading, izq ? X + 16 : 0).padding(.trailing, izq ? 0 : g.size.width - X + 16)
                        .padding(.top, max(Y - 40, 0)).frame(maxHeight: .infinity, alignment: .top)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}
