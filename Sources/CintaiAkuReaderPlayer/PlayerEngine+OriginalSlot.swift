import Foundation
import CintaiAkuReader

/// Pemulihan simpanan slot ASLI Majikoi S dengan memainkan ulang skrip dari awal sampai posisinya (`OriginalSaveImport.SSave`): game asli menyimpan
/// label (`(29, N)` terakhir yang dijalankan) + variabel, bukan keadaan grafis, jadi adegan dibangun lagi oleh skrip itu sendiri [D: perilaku muat asli disimpulkan dari isi simpanan].
extension PlayerEngine {
    /// Label `(29, N)` terakhir sebelum `pc` pada kode utama skrip aktif (nil bila belum ada).
    func lastLabel(before pc: Int, in code: [VMInstruction]) -> Int? {
        var i = min(pc, code.count) - 1
        while i >= 0 { if code[i].opcode == 29 { return Int(code[i].operand) }; i -= 1 }
        return nil
    }

    /// Mainkan `script` dari `entry` (efek instan, klik otomatis) sampai menunggu klik tepat setelah label `label`; pilihan dicoba berurutan (kembali ke keadaan sebelum memilih bila cabangnya meleset).
    /// `true` = mesin kini berada di posisi simpanan. `budget` membatasi jumlah langkah total.
    public func replayToLabel(script: String, entry: Int32, label: Int, choices: [Int] = [], budget: Int = 600_000) -> Bool {
        // label naik sepanjang alur lurus: cabang yang sudah melewati label sasaran dibuang (sasaran ada di cabang pilihan lain); bila gagal total, coba tanpa pemangkasan
        replay(script: script, entry: entry, label: label, choices: choices, budget: budget, prune: true) || replay(script: script, entry: entry, label: label, choices: choices, budget: budget, prune: false)
    }

    private func replay(script: String, entry: Int32, label: Int, choices: [Int], budget: Int, prune: Bool) -> Bool {
        guard start(script: script, entry: entry) else { return false }
        resume()
        let wasRealtime = realtime; realtime = false
        defer { realtime = wasRealtime }
        var steps = 0, taken = 0
        func run() -> Bool {
            while steps < budget {
                steps += 1
                advance(frames: 1)
                switch status {
                case .waitingClick:
                    if let c = ctx, let l = lastLabel(before: c.vm.pc, in: c.vm.mainCode) {
                        if l == label { return true }
                        if prune, l > label { return false }
                    }
                    click()
                case .waitingChoice:
                    if let c = ctx, lastLabel(before: c.vm.pc, in: c.vm.mainCode) == label { return true }      // simpanan otomatis tepat di menu pilihan
                    if taken < choices.count, let menu = choiceMenu {          // pilihan diketahui dari riwayat simpanan: ikuti persis
                        let keys = menu.slots.keys.sorted(); let k = choices[taken]; taken += 1
                        guard k < keys.count else { return false }
                        choose(keys[k]); continue
                    }
                    guard let menu = choiceMenu, !menu.slots.isEmpty, let snap = makeSave(includeReadKeys: false, force: true) else { return false }
                    for slot in menu.slots.keys.sorted() {
                        choose(slot)
                        if run() { return true }
                        _ = load(snap); status = .waitingChoice
                    }
                    return false
                case .stopped, .ended, .quit: return false
                case .waitingMovie: finishMovie()
                default: break
                }
            }
            return false
        }
        return run()
    }
}
