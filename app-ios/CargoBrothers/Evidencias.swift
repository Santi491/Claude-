import SwiftUI
import PhotosUI
import AVFoundation
import QuickLook
import UniformTypeIdentifiers

// Evidencias (idea 26, entrega 4): fotos, videos, comprobantes y documentos de una compra, una venta o una unidad.
// Van al repositorio privado, en evidencias/AAAA-MM/. Las fotos se achican y se les quita la ubicación antes de subirlas.

struct Evidencia: Codable, Hashable {
    var id = "", ref = "", tipo = "foto", archivo = "", nota = ""
    func fila(_ hoy: String, _ hora: String) -> Fila { ["id": id, "fecha": hoy, "hora": hora, "ref": ref, "tipo": tipo, "archivo": archivo, "nota": nota, "estado": "vigente"] }
}

enum Evidencias {
    static let topeMB = 20
    /// copia en el teléfono: lo que espera subir y lo que ya se vio
    static func local(_ archivo: String) -> URL {
        let c = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("evidencias")
        try? FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
        return c.appendingPathComponent(archivo.replacingOccurrences(of: "/", with: "_"))
    }
    static func escribir(_ d: Data, _ archivo: String) throws { try d.write(to: local(archivo), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    /// el archivo listo para ver: el del teléfono o, si no está, el de GitHub
    static func traer(_ archivo: String) async throws -> URL {
        let u = local(archivo)
        if !FileManager.default.fileExists(atPath: u.path) { try escribir(try await GitHub.bajarArchivo(archivo), archivo) }
        return u
    }
    /// volver a dibujarla quita la ubicación y los datos de la cámara
    static func achicar(_ i: UIImage, lado: CGFloat = 1600) -> Data? {
        let k = min(1, lado / max(i.size.width, i.size.height)), t = CGSize(width: i.size.width * k, height: i.size.height * k)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: t, format: f).image { _ in UIColor.white.setFill(); UIRectFill(CGRect(origin: .zero, size: t)); i.draw(in: CGRect(origin: .zero, size: t)) }.jpegData(compressionQuality: 0.72)
    }
    static func comprimirVideo(_ d: Data) async -> Data? {
        let t = FileManager.default.temporaryDirectory, a = t.appendingPathComponent(UUID().uuidString + ".mov"), b = t.appendingPathComponent(UUID().uuidString + ".mp4")
        defer { try? FileManager.default.removeItem(at: a); try? FileManager.default.removeItem(at: b) }
        guard (try? d.write(to: a)) != nil, let s = AVAssetExportSession(asset: AVURLAsset(url: a), presetName: AVAssetExportPreset1280x720) else { return nil }
        s.outputURL = b; s.outputFileType = .mp4; s.shouldOptimizeForNetworkUse = true; s.metadataItemFilter = .forSharing()
        await s.export()
        return s.status == .completed ? try? Data(contentsOf: b) : nil
    }
}

extension GitHub {
    /// sube un archivo nuevo al repositorio privado (fotos, videos, PDF). Si ya estaba (un reintento), no hace nada.
    static func subirArchivo(_ ruta: String, _ d: Data, mensaje: String) async throws {
        if let p = pruebas {
            let u = p.appendingPathComponent(Repo.privado.carpeta).appendingPathComponent(ruta)
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try d.write(to: u); return
        }
        let cuerpo = try JSONSerialization.data(withJSONObject: ["message": mensaje, "content": d.base64EncodedString(), "branch": Repo.privado.rama])
        for i in 0..<5 {
            let (r, c) = try await archivo(ruta, "PUT", cuerpo)
            if (200..<300).contains(c) { return }
            if c == 422, String(data: r, encoding: .utf8)?.contains("sha") == true { return }   // ya estaba subido
            guard c == 409, i < 4 else { throw GitHubError.http(c, String(data: r, encoding: .utf8)?.prefix(120).description ?? "") }
            try await Task.sleep(for: .seconds(1.5 * Double(i + 1)))
        }
    }
    static func bajarArchivo(_ ruta: String) async throws -> Data {
        if let p = pruebas { guard let d = try? Data(contentsOf: p.appendingPathComponent(Repo.privado.carpeta).appendingPathComponent(ruta)) else { throw GitHubError.http(404, "") }; return d }
        let (d, c) = try await archivo(ruta, "GET", nil)
        guard c == 200 else { throw GitHubError.http(c, "") }
        return d
    }
    private static func archivo(_ ruta: String, _ metodo: String, _ cuerpo: Data?) async throws -> (Data, Int) {
        guard let t = Llavero.token, !t.isEmpty else { throw GitHubError.sinClave }
        let base = "https://api.github.com/repos/\(Repo.privado.rawValue)/contents/\(ruta)"
        var r = URLRequest(url: URL(string: metodo == "GET" ? base + "?ref=\(Repo.privado.rama)" : base)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 180)
        r.httpMethod = metodo; r.httpBody = cuerpo
        r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization"); r.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        r.setValue(metodo == "GET" ? "application/vnd.github.raw+json" : "application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (d, resp) = try await URLSession.shared.data(for: r)
        return (d, (resp as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

extension Store {
    func agregarEvidencia(_ d: Data, ext: String, tipo: String, ref: String) -> Bool {
        if practicando { aviso = "No se guardó: estás en práctica. Sal de la guía para agregar archivos."; return false }
        guard d.count <= Evidencias.topeMB * 1_000_000 else { aviso = "No se puede guardar: pesa \(d.count / 1_000_000) MB y el máximo es \(Evidencias.topeMB)."; return false }
        var e = Evidencia(); e.id = "f" + F.bo("yyMMddHHmmss") + String(UUID().uuidString.prefix(4)).lowercased()
        e.ref = ref; e.tipo = tipo; e.archivo = "evidencias/\(F.bo("yyyy-MM"))/\(e.id).\(ext)"
        do { try Evidencias.escribir(d, e.archivo) } catch { aviso = "No se pudo guardar el archivo en el teléfono."; return false }
        return guardar(tipo == "foto" ? "la foto" : "el \(tipo)", .evidencia(e))
    }
}

struct TarjetaEvidencias: View {
    /// venta:v3 · pedido:real-4 · unidad:R4-1
    var ref: String
    @EnvironmentObject var store: Store
    @State private var fotos: [PhotosPickerItem] = []
    @State private var elegirFoto = false
    @State private var camara = false
    @State private var archivo = false
    @State private var trabajando = false
    @State private var ver: URL?
    var body: some View {
        if store.privadoListo {
            let l = (store.priv?.evidencias ?? []).filter { $0["ref"] == ref && $0["estado"] != "quitada" }
            Tarjeta(titulo: "Fotos y comprobantes", icono: "paperclip") {
                if l.isEmpty { Text("Nada guardado todavía.").font(.subheadline).foregroundStyle(Tema.gris) }
                else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                        ForEach(l, id: \.self) { f in
                            Miniatura(f: f) { u in ver = u }
                                .contextMenu { Button("Quitar", role: .destructive) { _ = store.guardar("evidencia quitada", .evidenciaQuitar(id: f["id"] ?? "")) } }
                        }
                    }
                }
                HStack {
                    Menu {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button { camara = true } label: { Label("Sacar foto", systemImage: "camera") } }
                        Button { elegirFoto = true } label: { Label("Fotos o videos", systemImage: "photo.on.rectangle") }
                        Button { archivo = true } label: { Label("PDF o archivo", systemImage: "doc") }
                    } label: { Label("Agregar", systemImage: "plus") }.font(.subheadline.weight(.semibold)).disabled(trabajando)
                    if trabajando { ProgressView().padding(.leading, 6) }
                    Spacer()
                    if !l.isEmpty { Text("Mantén apretada una para quitarla").font(.caption2).foregroundStyle(Tema.gris) }
                }
            }
            .photosPicker(isPresented: $elegirFoto, selection: $fotos, maxSelectionCount: 5, matching: .any(of: [.images, .videos]))
            .onChange(of: fotos) { _, x in guard !x.isEmpty else { return }; fotos = []; Task { await guardar(x) } }
            .fullScreenCover(isPresented: $camara) { Camara { i in if let d = Evidencias.achicar(i) { _ = store.agregarEvidencia(d, ext: "jpg", tipo: "foto", ref: ref) } }.ignoresSafeArea() }
            .fileImporter(isPresented: $archivo, allowedContentTypes: [.pdf, .image]) { r in
                guard case .success(let u) = r else { return }
                let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
                guard let d = try? Data(contentsOf: u) else { store.aviso = "No se pudo leer ese archivo."; return }
                if u.pathExtension.lowercased() == "pdf" { _ = store.agregarEvidencia(d, ext: "pdf", tipo: "documento", ref: ref) }
                else if let i = UIImage(data: d), let j = Evidencias.achicar(i) { _ = store.agregarEvidencia(j, ext: "jpg", tipo: "foto", ref: ref) }
                else { store.aviso = "No se pudo leer ese archivo." }
            }
            .quickLookPreview($ver)
        }
    }
    func guardar(_ l: [PhotosPickerItem]) async {
        trabajando = true; defer { trabajando = false }
        var fallas = 0
        for x in l {
            guard let d = try? await x.loadTransferable(type: Data.self) else { fallas += 1; continue }
            if x.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                if let v = await Evidencias.comprimirVideo(d) { _ = store.agregarEvidencia(v, ext: "mp4", tipo: "video", ref: ref) } else { fallas += 1 }
            } else if let i = UIImage(data: d), let j = Evidencias.achicar(i) { _ = store.agregarEvidencia(j, ext: "jpg", tipo: "foto", ref: ref) } else { fallas += 1 }
        }
        if fallas > 0 { store.aviso = "No se pudo leer \(fallas == 1 ? "1 archivo" : "\(fallas) archivos")." }
    }
}

struct Miniatura: View {
    var f: Fila
    var abrir: (URL) -> Void
    @State private var img: UIImage?
    @State private var falla = false
    @State private var url: URL?
    var body: some View {
        Button { if let url { abrir(url) } else { Task { await cargar() } } } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Tema.suave)
                if let img { Image(uiImage: img).resizable().scaledToFill() }
                else if falla { Label("Reintentar", systemImage: "arrow.clockwise").labelStyle(.iconOnly).foregroundStyle(Tema.ambar) }
                else if url == nil { ProgressView() }
                else { Image(systemName: "doc.text").font(.title2).foregroundStyle(Tema.bronce) }
                if f["tipo"] == "video" { Image(systemName: "play.circle.fill").font(.title).foregroundStyle(.white).shadow(radius: 3) }
            }.frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(f["tipo"] ?? "archivo") del \(F.dia(f["fecha"] ?? ""))").task { await cargar() }
    }
    func cargar() async {
        falla = false
        do {
            let u = try await Evidencias.traer(f["archivo"] ?? ""); url = u
            if f["tipo"] == "foto" { img = await UIImage(contentsOfFile: u.path)?.byPreparingThumbnail(ofSize: CGSize(width: 252, height: 252)) }
            else if f["tipo"] == "video" { let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 252, height: 252); img = (try? await g.image(at: .zero)).map { UIImage(cgImage: $0.image) } }
        } catch { falla = true }
    }
}

struct Camara: UIViewControllerRepresentable {
    var listo: (UIImage) -> Void
    @Environment(\.dismiss) var cerrar
    func makeUIViewController(context: Context) -> UIImagePickerController { let c = UIImagePickerController(); c.sourceType = .camera; c.delegate = context.coordinator; return c }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) { }
    func makeCoordinator() -> Coord { Coord(self) }
    final class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let p: Camara; init(_ p: Camara) { self.p = p }
        func imagePickerController(_ c: UIImagePickerController, didFinishPickingMediaWithInfo i: [UIImagePickerController.InfoKey: Any]) { if let x = i[.originalImage] as? UIImage { p.listo(x) }; p.cerrar() }
        func imagePickerControllerDidCancel(_ c: UIImagePickerController) { p.cerrar() }
    }
}
