import XCTest
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

/// Kartu tanggal (`callEffect(Effect.bin, 31, bulan, hari, pekan)`; contoh footage: "April 21st (Tue)"): `EF_00_day` dan `EF_00_week` dibuat dengan `0x45`
/// tanpa `0x64` sesudahnya, jadi harus terlihat penuh (alfa implisit seperti `0x44`).
@MainActor final class DateCardTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func runToDateCard() -> (PlayerEngine, GameAssets) {
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
        e.start(script: "act_a_op.bin", entry: 10); e.resume()
        var n = 0
        while e.currentScriptName.lowercased() != "effect.bin", n < 20000 {
            if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }
            n += 1
        }
        return (e, a)
    }

    func testDayAndWeekdayImagesVisibleWithoutFadeCall() throws {
        let (e, a) = runToDateCard()
        XCTAssertEqual(e.currentScriptName.lowercased(), "effect.bin")
        for _ in 0..<240 { e.advance(frames: 1) }
        let day = try XCTUnwrap(e.scene.images[100]), week = try XCTUnwrap(e.scene.images[101])
        XCTAssertEqual(day.file, "EF_00_day.spm"); XCTAssertEqual(day.spmGroup, 20)       // tanggal 21 → grup 20
        XCTAssertEqual(week.file, "EF_00_week.spm")
        XCTAssertEqual(day.alpha, 1); XCTAssertEqual(week.alpha, 1)
        // piksel: area "21st" berubah dibanding adegan tanpa layer itu
        let opts = SceneRenderer.Options(labels: false, message: false, waitIcon: false, toolbar: false)
        let with = try XCTUnwrap(SceneRenderer.composite(e.scene, assets: a, options: opts))
        var bare = e.scene; bare.images[100] = nil; bare.images[101] = nil
        let without = try XCTUnwrap(SceneRenderer.composite(bare, assets: a, options: opts))
        func dark(_ im: CGImage) -> Int { var n = 0; for y in 400..<470 { for x in 300..<470 where im.rgba(at: x, y).0 < 80 { n += 1 } }; return n }
        XCTAssertGreaterThan(dark(with), dark(without) + 300, "huruf '21st' hitam harus tergambar")
    }

    /// Teks tanggal ikut tertutup fade ke hitam (dulu tetap tampil di atas layar hitam sampai `0x4e`).
    func testDateTextIsCoveredWhenSceneFadesToBlack() throws {
        let (e, a) = runToDateCard()
        var covered = false
        for _ in 0..<900 {
            e.advance(frames: 1)
            guard e.scene.images[100] != nil, e.scene.overlayAlpha >= 0.999 else { continue }
            covered = true
            let img = try XCTUnwrap(SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)))
            var mx = 0
            for y in stride(from: 400, to: 470, by: 3) { for x in stride(from: 300, to: 470, by: 3) { let p = img.rgba(at: x, y); mx = max(mx, p.0, p.1, p.2) } }
            XCTAssertLessThanOrEqual(mx, 3, "area tanggal harus hitam penuh saat penutup 100%")
            break
        }
        XCTAssertTrue(covered, "tidak ada frame dengan penutup penuh sementara gambar tanggal masih ada")
    }

    /// Sesudah fade ke hitam kartu tanggal, latar bulan tidak boleh muncul lagi (`0xaf` menghapus latar; exe `FUN_00450310`).
    func testMonthBackgroundDoesNotReappearAfterFadeToBlack() throws {
        let (e, a) = runToDateCard()
        var sawCover = false, frames = 0
        while e.currentScriptName.lowercased() == "effect.bin", frames < 1500 {
            e.advance(frames: 1); frames += 1
            if e.scene.overlayAlpha >= 0.999, e.scene.images[100] != nil { sawCover = true }
            guard sawCover, e.currentScriptName.lowercased() == "effect.bin", e.scene.background == nil || e.scene.images[100] == nil else { continue }
            if e.scene.images[100] == nil {
                let img = try XCTUnwrap(SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)))
                var mx = 0
                for y in stride(from: 0, to: 600, by: 20) { for x in stride(from: 0, to: 800, by: 20) { let p = img.rgba(at: x, y); mx = max(mx, p.0, p.1, p.2) } }
                XCTAssertLessThanOrEqual(mx, 3, "layar harus hitam penuh sesudah fade ke hitam (frame \(frames))")
            }
        }
        XCTAssertTrue(sawCover)
    }
}
