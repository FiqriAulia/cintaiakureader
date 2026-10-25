import Foundation

/// Mencari folder game tanpa pemilih (iPad): folder Dokumen aplikasi sendiri (tampil di Files ▸ Di iPad Ini ▸ Majikoi) atau subfolder langsungnya
/// (pengguna biasanya menyalin folder game utuh ke sana).
public enum GameFolderLocator {
    /// Kandidat di bawah `documents`: folder itu sendiri, lalu tiap subfolder langsung (urut nama).
    public static func candidates(in documents: URL) -> [URL] {
        let fm = FileManager.default
        let subs = ((try? fm.contentsOfDirectory(at: documents, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        return [documents] + subs
    }

    /// Kandidat pertama yang cukup untuk memulai game (`GameFolderCheck.canStart`).
    public static func firstStartable(_ candidates: [URL]) -> URL? {
        candidates.first { GameFolderCheck(folder: $0).canStart }
    }

    public static func find(inDocuments documents: URL) -> URL? { firstStartable(candidates(in: documents)) }
}
