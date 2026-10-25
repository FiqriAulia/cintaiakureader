import XCTest
@testable import CintaiAkuReader

/// Menguji klaim fase 2c (docs/script-format.md §8) terhadap 27 script dan aset nyata.
final class ScriptCallsTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static let lib: CintaiAkuReaderLibrary = try! CintaiAkuReaderLibrary.openFolder(CintaiAkuReaderTests.gameDir)
    static let calls: [String: [ScriptCall]] = ScriptFileTests.scripts.mapValues { $0.calls() }

    private func script(_ n: String) throws -> ScriptFile { try XCTUnwrap(ScriptFileTests.scripts[n]) }

    func testCallExtractionTotalsAndArity() {
        var total = 0
        for (name, cs) in Self.calls {
            for c in cs { XCTAssertEqual(c.args.count, c.argc, "\(name) slot \(c.slot)") }
            total += cs.count
        }
        XCTAssertEqual(total, 224_099)
    }

    func testFunctionsHaveFixedArgc() {
        var argc: [Int: Int] = [:]
        for cs in Self.calls.values { for c in cs {
            if let a = argc[c.function] { XCTAssertEqual(a, c.argc, "func 0x\(String(c.function, radix: 16))") } else { argc[c.function] = c.argc }
        } }
        XCTAssertEqual(argc.count, 145)
    }

    /// 0x159: (speakerId, spriteId, name$, text$) — nama tepat satu indeks sebelum teks, di semua panggilan.
    func testMessageCallStructure() throws {
        var n = 0
        for (name, f) in ScriptFileTests.scripts {
            var lastText = -1
            for c in Self.calls[name]! where c.function == 0x159 {
                n += 1
                XCTAssertEqual(c.argc, 4)
                XCTAssertTrue(c.args[2].isString && c.args[3].isString, name)
                XCTAssertEqual(c.args[2].value + 1, c.args[3].value, name)
                let kindName = ScriptTextReader.classify(f.string(Int(c.args[2].value)))
                XCTAssertTrue(kindName == .plain || kindName == .empty, "\(name): \(kindName)")
                // urutan teks di kode == urutan pool (naik ketat)
                XCTAssertGreaterThan(Int(c.args[3].value), lastText, name)
                lastText = Int(c.args[3].value)
            }
        }
        XCTAssertEqual(n, 93_400)
    }

    /// Pembaca teks (heuristik isi) dan struktur kode (argumen 0x159) menghasilkan pasangan nama/teks yang sama.
    func testTextReaderAgreesWithMessageCalls() {
        var checked = 0
        for (name, f) in ScriptFileTests.scripts {
            var lines: [Int: DialogueLine] = [:]
            for case .line(let l) in ScriptTextReader.read(f) { lines[l.poolIndex] = l }
            for c in Self.calls[name]! where c.function == 0x159 {
                guard let l = lines[Int(c.args[3].value)] else { XCTFail("\(name): teks \(c.args[3].value) tak ada di pembaca"); continue }
                XCTAssertEqual(l.speakerIndex, Int(c.args[2].value), name)
                XCTAssertEqual(l.speaker ?? "", f.string(Int(c.args[2].value)), name)
                checked += 1
            }
        }
        XCTAssertEqual(checked, 93_400)
    }

    /// 0x159 berada di dalam pasangan 0x157 ... 0x158 pada >= 99,9% kasus.
    func testMessagesAreBracketedByWindowCalls() {
        var open = false, inside = 0, total = 0
        for cs in Self.calls.values {
            open = false
            for c in cs {
                if c.function == 0x157 { open = true } else if c.function == 0x158 { open = false }
                else if c.function == 0x159 { total += 1; if open { inside += 1 } }
            }
        }
        XCTAssertGreaterThan(Double(inside) / Double(total), 0.999)
    }

    /// Tag suara = nama file di Voice*.pac (>= 99,9%).
    func testVoiceTokensAreRealFiles() {
        var ok = 0, total = 0
        for (name, f) in ScriptFileTests.scripts {
            for c in Self.calls[name]! where c.function == 0x159 {
                if let v = ScriptTextReader.splitVoice(f.string(Int(c.args[3].value))).voice {
                    total += 1; if Self.lib.locate(v + ".ogg") != nil { ok += 1 }
                }
            }
        }
        XCTAssertEqual(total, 59_827)
        XCTAssertGreaterThan(Double(ok) / Double(total), 0.999)
    }

    /// 0x16a: argumen 0 = script, argumen 1 = id entri script tujuan (377/377 yang scriptnya ada).
    func testGotoScriptTargetsExist() {
        let byName = Dictionary(uniqueKeysWithValues: ScriptFileTests.scripts.map { ($0.key.lowercased(), $0.value) })
        var found = 0, entryOK = 0, total = 0
        for (name, f) in ScriptFileTests.scripts {
            for c in Self.calls[name]! where c.function == 0x16a {
                total += 1
                guard let t = byName[f.string(Int(c.args[0].value)).lowercased()] else { continue }
                found += 1
                if t.entries.contains(where: { UInt32(bitPattern: $0.id) == c.args[1].value }) { entryOK += 1 }
            }
        }
        XCTAssertEqual(total, 378); XCTAssertEqual(found, 377); XCTAssertEqual(entryOK, found)
    }

    /// 0x16d: selalu Effect.bin dan id entri ada di tabel entri effect.bin (1425/1425).
    func testCallEffectUsesEffectBinEntries() throws {
        let effect = try script("effect.bin")
        let ids = Set(effect.entries.map { UInt32(bitPattern: $0.id) })
        var n = 0
        for (name, f) in ScriptFileTests.scripts {
            for c in Self.calls[name]! where c.function == 0x16d {
                n += 1
                XCTAssertEqual(f.string(Int(c.args[0].value)).lowercased(), "effect.bin")
                XCTAssertTrue(ids.contains(c.args[1].value))
            }
        }
        XCTAssertEqual(n, 1425)
    }

    /// Id entri adalah id dari tabel entri; pada effect.bin operand opcode 27 berbeda dari id tabel.
    func testEntryIdComesFromTable() throws {
        let effect = try script("effect.bin")
        let first = effect.entrySlots[0]
        XCTAssertEqual(effect.entryId(atSlot: first), effect.entries[0].id)
        XCTAssertNotEqual(effect.slot(effect.entrySlots[1]).value, UInt32(bitPattern: effect.entries[1].id))
        let t = try script(CintaiAkuReaderTests.sampleName)
        XCTAssertEqual(t.entrySlots.count, 16)
        XCTAssertEqual(t.entryId(atSlot: t.entrySlots[1]), 101)
    }

    func testBGMIndexWithinBgmArchive() {
        var maxIdx: UInt32 = 0
        for cs in Self.calls.values { for c in cs where c.function == 0x180 { maxIdx = max(maxIdx, c.args[0].value) } }
        let bgmCount = Self.lib.list().filter { $0.lowercased().hasPrefix("bgm") && $0.lowercased().hasSuffix(".ogg") }.count
        XCTAssertEqual(bgmCount, 58)
        XCTAssertLessThan(Int(maxIdx), bgmCount)
    }

    func testDumperShowsCandidateNames() throws {
        let f = try script(CintaiAkuReaderTests.sampleName)
        let text = ScriptDumper.dump(f, options: .init(from: 1370, count: 2500))
        XCTAssertTrue(text.contains("message?[terverifikasi]"))
        XCTAssertTrue(text.contains("callEntry?[terverifikasi]") || text.contains("func_"))
    }
}
