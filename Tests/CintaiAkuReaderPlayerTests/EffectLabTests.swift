import XCTest
@testable import CintaiAkuReaderPlayer

/// Layar uji efek (`EffectLab`): tombol memanggil fungsi skrip nyata pada mesin terpisah; dibuka dari kotak "EFFECT LAB" di layar Konfigurasi.
@MainActor final class EffectLabTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    func testButtonsFitCanvasAndDoNotOverlap() {
        let bs = EffectLab.buttons
        for b in bs {
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 800, height: 600).contains(b.rect), "\(b.label) \(b.rect)")
            XCTAssertGreaterThanOrEqual(b.rect.height, 26, "cukup besar untuk jari: \(b.label)")
        }
        for i in 0..<bs.count { for j in (i + 1)..<bs.count { XCTAssertFalse(bs[i].rect.intersects(bs[j].rect), "\(bs[i].label) × \(bs[j].label)") } }
        XCTAssertFalse(EffectLabUI.entryRect.intersects(CGRect(x: 770, y: 0, width: 30, height: 35)), "tidak menutup panah gulir Config")
    }

    func testStartsWithBackgroundAndVisibleSprite() throws {
        let lab = EffectLab(assets: a)
        XCTAssertNotNil(lab.engine.scene.background)
        let sp = try XCTUnwrap(lab.sprite)
        XCTAssertEqual(sp.alpha, 1, accuracy: 1e-9)
        XCTAssertTrue(sp.spm?.contains("TAKU") ?? false)
        XCTAssertEqual(lab.readout.count, 3)
    }

    /// Roll lewat `0x12b` nyata: tween 50 tik = 30 frame, nilai akhir 30°, dan penggambaran memakai jalur rotasi (gambar berbeda).
    func testRollButtonRunsRealFunctionAndChangesRender() throws {
        let lab = EffectLab(assets: a)
        let before = lab.sprite?.roll ?? -1
        lab.perform(.roll(30))
        lab.engine.advance(frames: 15); XCTAssertEqual(lab.sprite?.roll ?? -1, 15, accuracy: 1.5, "setengah jalan")
        lab.engine.advance(frames: 20); XCTAssertEqual(lab.sprite?.roll ?? -1, 30, accuracy: 1e-9)
        XCTAssertEqual(before, 0)
        XCTAssertTrue(lab.readout[1].contains("roll 30"), lab.readout[1])
        lab.perform(.zero); XCTAssertEqual(lab.sprite?.roll, 0)
    }

    func testYawPitchAndSpin() throws {
        let lab = EffectLab(assets: a)
        lab.perform(.yaw(180)); lab.engine.advance(frames: 40); XCTAssertEqual(lab.sprite?.yaw ?? -1, 180, accuracy: 1e-9)
        lab.perform(.pitch(40)); lab.engine.advance(frames: 40); XCTAssertEqual(lab.sprite?.pitch ?? -1, 40, accuracy: 1e-9); XCTAssertEqual(lab.sprite?.yaw ?? -1, 180, accuracy: 1e-9)
        lab.perform(.spin); lab.engine.advance(frames: 30); XCTAssertEqual(lab.sprite?.yaw ?? -1, 360 + 180, accuracy: 190, "berputar selama 60 frame")
        lab.engine.advance(frames: 40); XCTAssertEqual(lab.sprite?.yaw ?? -1, 540, accuracy: 1e-9)
    }

    /// `0x13a` jenis 3 = alfa (memudar); jenis 6 dan lainnya: nilai alfa sprite tidak berubah dan keterangan menyebut belum punya tampilan.
    func testSpriteEffect13aAlphaFadesAndKind6DoesNotTouchAlpha() throws {
        let lab = EffectLab(assets: a)
        lab.perform(.kind(6, 0)); lab.engine.advance(frames: 20)
        XCTAssertEqual(lab.sprite?.alpha ?? -1, 1, accuracy: 1e-9)
        XCTAssertTrue(lab.last.contains("belum punya tampilan"), lab.last)
        lab.perform(.alpha(0)); lab.engine.advance(frames: 6); XCTAssertEqual(lab.sprite?.alpha ?? -1, 0.5, accuracy: 0.05)
        lab.engine.advance(frames: 10); XCTAssertEqual(lab.sprite?.alpha ?? -1, 0, accuracy: 1e-9)
        lab.perform(.alpha(100)); lab.engine.advance(frames: 20); XCTAssertEqual(lab.sprite?.alpha ?? -1, 1, accuracy: 1e-9)
    }

    func testSpriteChangeStartsCrossfadeAndLayerCycle() throws {
        let lab = EffectLab(assets: a)
        lab.perform(.nextSprite)
        XCTAssertNotNil(lab.sprite?.crossFrom, "ganti gambar = crossfade")
        lab.engine.advance(frames: 14); XCTAssertNil(lab.sprite?.crossFrom)
        lab.perform(.nextLayer)
        XCTAssertEqual(lab.layer, 53); XCTAssertNil(lab.engine.scene.sprites[57], "layer lama dikosongkan"); XCTAssertNotNil(lab.sprite)
    }

    func testJoltChainReturnsToZero() throws {
        let lab = EffectLab(assets: a)
        lab.perform(.jolt)
        var xs: [Int] = []
        for _ in 0..<40 { lab.engine.advance(frames: 1); xs.append(lab.sprite?.offsetX ?? 99) }
        XCTAssertEqual(xs.min(), -10); XCTAssertEqual(xs.max(), 10); XCTAssertEqual(xs.last, 0)
    }

    func testSwapAndHide() throws {
        let lab = EffectLab(assets: a)
        lab.perform(.swap); lab.engine.advance(frames: 40)
        XCTAssertEqual(lab.engine.scene.sprites.keys.filter { $0 < 1000 }.count, 2)
        lab.perform(.hide); lab.engine.advance(frames: 20)
        XCTAssertNil(lab.sprite)
        lab.perform(.show); lab.engine.advance(frames: 20); XCTAssertNotNil(lab.sprite)
    }

    func testSceneEffectButtonsRunAndReset() throws {
        let lab = EffectLab(assets: a)
        lab.perform(.zoom); lab.engine.advance(frames: 40); XCTAssertEqual(lab.engine.scene.view.scaleX, 2, accuracy: 1e-9)
        lab.perform(.pan); lab.engine.advance(frames: 40); XCTAssertEqual(lab.engine.scene.view.panX, -150, accuracy: 1e-9)
        lab.perform(.spinScene); lab.engine.advance(frames: 40); XCTAssertEqual(lab.engine.scene.view.pitch, 180, accuracy: 1e-9)
        lab.perform(.haze); lab.engine.advance(frames: 40); XCTAssertEqual(lab.engine.scene.view.wave.amplitudeX, 8, accuracy: 1e-9)
        lab.perform(.dizzy); lab.engine.advance(frames: 40); XCTAssertEqual(lab.engine.scene.view.wave.amplitudeY, 50, accuracy: 1e-9)
        lab.perform(.blurOff); lab.engine.advance(frames: 40)
        XCTAssertFalse(lab.engine.scene.view.isActive, "semua efek adegan kembali normal")
    }

    func testResetRestoresFreshState() throws {
        let lab = EffectLab(assets: a)
        lab.perform(.roll(30)); lab.perform(.alpha(0)); lab.engine.advance(frames: 40)
        lab.perform(.reset)
        XCTAssertEqual(lab.sprite?.roll ?? -1, 0); XCTAssertEqual(lab.sprite?.alpha ?? -1, 1, accuracy: 1e-9)
    }

    func testHitTestFindsButtons() {
        let lab = EffectLab(assets: a)
        for b in EffectLab.buttons { XCTAssertEqual(lab.hit(CGPoint(x: b.rect.midX, y: b.rect.midY)), b.action, b.label) }
        XCTAssertNil(lab.hit(CGPoint(x: 400, y: 200)))
    }

    private func model() -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-lab-\(UUID().uuidString)")
        return m
    }

    /// Dari layar Konfigurasi: ketuk kotak EFFECT LAB → lab terbuka dan menutupi layar; ESC/klik kanan/KEMBALI → kembali ke Konfigurasi. Permainan di belakangnya tidak berubah.
    func testOpenFromConfigChipAndCloseReturnsToConfig() throws {
        let m = model()
        m.boot()
        let calls = m.engine.stats.calls, status = m.engine.status
        m.openConfig()
        XCTAssertNotNil(m.config)
        let c = CGPoint(x: EffectLabUI.entryRect.midX, y: EffectLabUI.entryRect.midY)
        XCTAssertTrue(m.pointerDown(c, button: .left))
        XCTAssertNotNil(m.lab); XCTAssertNil(m.config); XCTAssertTrue(m.screenOpen)
        // ketuk tombol di lab
        let roll = try XCTUnwrap(EffectLab.buttons.first { $0.action == .roll(30) })
        XCTAssertTrue(m.pointerDown(CGPoint(x: roll.rect.midX, y: roll.rect.midY), button: .left))
        m.lab?.engine.advance(frames: 40); XCTAssertEqual(m.lab?.sprite?.roll ?? -1, 30, accuracy: 1e-9)
        XCTAssertNotNil(m.frame)
        m.escape()
        XCTAssertNil(m.lab); XCTAssertNotNil(m.config)
        XCTAssertEqual(m.engine.stats.calls, calls, "mesin permainan tidak disentuh"); XCTAssertEqual(m.engine.status, status)
        // KEMBALI dan klik kanan
        XCTAssertTrue(m.pointerDown(c, button: .left)); XCTAssertNotNil(m.lab)
        XCTAssertTrue(m.pointerDown(CGPoint(x: EffectLab.backRect.midX, y: EffectLab.backRect.midY), button: .left)); XCTAssertNil(m.lab)
        XCTAssertTrue(m.pointerDown(c, button: .left)); XCTAssertTrue(m.pointerDown(CGPoint(x: 300, y: 200), button: .right)); XCTAssertNil(m.lab)
    }

    func testTapOnStageTogglesButtonPanel() throws {
        let m = model(); m.boot(); m.openConfig(); m.openLab()
        let lab = try XCTUnwrap(m.lab)
        XCTAssertFalse(lab.panelHidden)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 400, y: 200), button: .left)); XCTAssertTrue(lab.panelHidden)
        let roll = try XCTUnwrap(EffectLab.buttons.first { $0.action == .roll(30) })
        XCTAssertNil(lab.hit(CGPoint(x: roll.rect.midX, y: roll.rect.midY)), "tombol tak bisa diketuk saat panel tersembunyi")
        XCTAssertEqual(lab.hit(CGPoint(x: EffectLab.backRect.midX, y: EffectLab.backRect.midY)), .back)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 400, y: 200), button: .left)); XCTAssertFalse(lab.panelHidden)
        XCTAssertNotNil(lab.hit(CGPoint(x: roll.rect.midX, y: roll.rect.midY)))
    }

    func testLabFrameDiffersAsRotationAdvances() throws {
        let m = model(); m.boot(); m.openConfig(); m.openLab()
        let lab = try XCTUnwrap(m.lab)
        m.refresh(); let f0 = try XCTUnwrap(m.frame)
        lab.perform(.roll(30)); lab.engine.advance(frames: 40); m.refresh(); let f1 = try XCTUnwrap(m.frame)
        func bytes(_ i: CGImage) -> Data { i.dataProvider?.data as Data? ?? Data() }
        XCTAssertNotEqual(bytes(f0), bytes(f1))
    }
}
