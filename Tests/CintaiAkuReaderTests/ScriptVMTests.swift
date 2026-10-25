import XCTest
@testable import CintaiAkuReader

/// Fase 4b: model mesin virtual script (docs/script-format.md §11) diuji terhadap 27 script nyata.
/// Tanpa mengutip cerita; hanya jumlah, id, dan struktur.
final class ScriptVMTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static let scripts = ScriptFileTests.scripts
    static let code: [String: [VMInstruction]] = scripts.mapValues { $0.instructions() }

    private func actR() throws -> (String, ScriptFile) {
        let n = try XCTUnwrap(Self.scripts.keys.first { $0.lowercased().hasPrefix("act_r_") })
        return (n, Self.scripts[n]!)
    }

    // MARK: kontainer dan tabel opcode

    /// Instruksi k = (tag slot k, value slot k+1); 1370 instruksi pertama semuanya LOAD; instruksi terakhir = (END, 0).
    func testInstructionViewMatchesSlotsAndEndsWithEnd() {
        var total = 0
        for (name, f) in Self.scripts {
            let c = Self.code[name]!
            XCTAssertEqual(c.count, f.slotCount, name)
            XCTAssertEqual(c.last, VMInstruction(opcode: 28, operand: 0), name)
            XCTAssertEqual(c[0].opcode, 0)
            let firstNonLoad = c.firstIndex { $0.opcode != 0 }!
            XCTAssertGreaterThanOrEqual(firstNonLoad, 1370, name)
            for k in stride(from: 0, to: c.count, by: 997) {
                XCTAssertEqual(c[k].opcode, f.slot(k).tag); if k + 1 < c.count { XCTAssertEqual(c[k].operand, f.slot(k + 1).value) }
            }
            total += c.count
        }
        XCTAssertEqual(total, 3_314_178, "jumlah instruksi di 27 script")
    }

    /// Histogram opcode seluruh script; semua opcode yang muncul ada di tabel `VMOpcode`.
    func testOpcodeHistogramAndAllOpcodesKnown() {
        var h: [UInt32: Int] = [:]
        for c in Self.code.values { for i in c { h[i.opcode, default: 0] += 1 } }
        let expected: [UInt32: Int] = [
            0: 1_207_404, 1: 1_490, 2: 1_390, 3: 3_595, 4: 10_928, 5: 1_156_568, 6: 10_928, 7: 224_863, 8: 2_056, 9: 389,
            10: 44, 11: 139, 12: 19, 13: 5, 14: 396, 15: 220, 16: 15, 17: 8_638, 21: 22, 22: 8, 23: 3, 24: 70, 25: 1_343,
            26: 13, 27: 1_097, 28: 1_098, 29: 452_515, 30: 7, 31: 7, 32: 7, 33: 13, 34: 44, 36: 37, 37: 37, 38: 37, 39: 37,
            40: 37, 41: 1, 42: 1, 43: 3_749, 44: 224_863, 57: 37, 58: 6, 59: 2,
        ]
        XCTAssertEqual(h, expected)
        for op in h.keys { XCTAssertNotNil(VMOpcode(rawValue: op), "opcode \(op)") }
        // Pasangan yang selalu sama jumlahnya (dugaan lama §2.2) kini punya arti: CALL == SETLINE, PUSHREG == POPREG.
        XCTAssertEqual(h[7], h[44]); XCTAssertEqual(h[4], h[6])
        // Pasangan label/lompatan global yang bersesuaian pada konstruksi 36..40/57 (37 kali) .
        for op: UInt32 in [36, 37, 38, 39, 40, 57] { XCTAssertEqual(h[op], 37) }
    }

    func testEntryMarkersMatchEntryTable() {
        var n = 0
        for (name, f) in Self.scripts {
            let ids = Self.code[name]!.filter { $0.opcode == 27 }.map { Int32(bitPattern: $0.operand) }
            XCTAssertEqual(ids, f.entries.map(\.id), name); n += ids.count
        }
        XCTAssertEqual(n, 1097)
    }

    /// Penghitung pernyataan (opcode 29): operand padat 0..N-1, terurut, unik, di semua script.
    func testStatementMarkersAreDenseAndSorted() {
        for (name, f) in Self.scripts {
            let s = Self.code[name]!.filter { $0.opcode == 29 }.map { Int($0.operand) }
            XCTAssertEqual(s, Array(0..<s.count), name)
            XCTAssertEqual(f.statementCount(), s.count, name)
        }
    }

    // MARK: panggilan, tumpukan, variabel

    /// Disiplin tumpukan argumen: tidak pernah kurang, kosong di setiap ENTRY/END; 224.863 CALL, 158 fungsi berbeda dengan argc tetap.
    /// Ekstraktor lama (`calls()`) hanya melihat CALL yang langsung diikuti opcode 29: 224.099. Sisanya (764) hasilnya dipakai
    /// (mis. `0xc` rand, getter flag-table `0x161/163/165/167/169`) dan memuat 13 fungsi yang tidak terlihat sebelumnya.
    func testPairStackDisciplineAndCallCounts() {
        var calls = 0, argc0 = 0, hidden = 0
        var argcOf: [Int: Int] = [:]
        var hiddenFuncs = Set<Int>(), visibleFuncs = Set<Int>()
        for (name, c) in Self.code {
            var depth = 0
            for (pc, i) in c.enumerated() {
                switch i.opcode {
                case 5: depth += 1
                case 7:
                    calls += 1; if i.argc == 0 { argc0 += 1 }
                    if pc + 1 < c.count, c[pc + 1].opcode == 29 { visibleFuncs.insert(i.function) } else { hidden += 1; hiddenFuncs.insert(i.function) }
                    XCTAssertGreaterThanOrEqual(depth, i.argc, "\(name) \(pc)")
                    depth = max(0, depth - i.argc)
                    if let a = argcOf[i.function] { XCTAssertEqual(a, i.argc, "func 0x\(String(i.function, radix: 16))") } else { argcOf[i.function] = i.argc }
                case 27, 28: XCTAssertEqual(depth, 0, "\(name) \(pc)"); depth = 0
                default: break
                }
            }
        }
        XCTAssertEqual(calls, 224_863)
        XCTAssertEqual(ScriptFileTests.scripts.values.reduce(0) { $0 + $1.calls().count }, 224_099)
        XCTAssertEqual(hidden, 764); XCTAssertEqual(argc0, 747)
        XCTAssertEqual(argcOf.count, 158); XCTAssertEqual(visibleFuncs.count, 145)
        XCTAssertEqual(hiddenFuncs.subtracting(visibleFuncs), [0xc, 0x34, 0x86, 0x87, 0x8e, 0xa9, 0xab, 0x15f, 0x161, 0x163, 0x165, 0x167, 0x169])
    }

    /// Indeks variabel (STOREVAR, VAR++, VAR--, ...) selalu < jumlah nama; juga LOAD konstan -> LOADVAR.
    func testVariableIndicesWithinNames() {
        var stores = 0, loads = 0
        let storeOps: Set<UInt32> = [14, 34, 35] ∪ Set(47...56)
        for (name, c) in Self.code {
            let nn = UInt32(Self.scripts[name]!.names.count)
            for (k, i) in c.enumerated() {
                if storeOps.contains(i.opcode) { stores += 1; XCTAssertLessThan(i.operand, nn, name) }
                if i.opcode == 8, k > 0, c[k - 1].opcode == 0 {
                    loads += 1; XCTAssertLessThan(c[k - 1].operand, nn, name)
                }
            }
        }
        XCTAssertEqual(stores, 440); XCTAssertEqual(loads, 1102)
    }

    // MARK: lompatan

    /// 2.983 lompatan (op 1, 2, 31, 33, 37, 39, 42, 58, 59): semuanya menemukan label dengan aturan engine; 2.913 maju, 70 mundur.
    func testAllJumpsResolveWithEngineRules() {
        var jumps = 0, unresolved = 0, fwd = 0, back = 0
        for c in Self.code.values {
            for (pc, i) in c.enumerated() {
                guard let op = VMOpcode(rawValue: i.opcode), op.isJump else { continue }
                jumps += 1
                if let l = ScriptInterpreter.landing(code: c, pc: pc, opcode: op, operand: i.operand) {
                    if l > pc { fwd += 1 } else { back += 1 }
                } else { unresolved += 1 }
            }
        }
        XCTAssertEqual([jumps, unresolved, fwd, back], [2_983, 0, 2_913, 70])
    }

    // MARK: tabel entri = parameter

    /// 34 entri (3 script) punya parameter: indeks variabel berurutan berakhir -1, < jumlah nama, maks 6; nilai bawaan 0 (64×) dan 100 (1×).
    func testEntryRecordsAreParameterLists() {
        var withParams = 0, maxP = 0
        var defaults: [Int32: Int] = [:]
        for f in Self.scripts.values {
            for e in f.entries {
                let w = e.words[0..<8]
                let k = w.prefix { $0 >= 0 }.count
                XCTAssertTrue(w.dropFirst(k).allSatisfy { $0 < 0 })
                XCTAssertTrue(e.parameterVariables.allSatisfy { $0 < f.names.count })
                if k > 0 { withParams += 1; maxP = max(maxP, k); for d in e.parameterDefaults { defaults[d, default: 0] += 1 } }
            }
        }
        XCTAssertEqual(withParams, 34); XCTAssertEqual(maxP, 6)
        XCTAssertEqual(defaults, [0: 64, 100: 1])   // satu-satunya nilai bawaan bukan nol: system.bin entri 10 (100)
    }

    /// Argumen literal (LOAD langsung sebelum PUSHARG) tidak melebihi jumlah parameter entri tujuan; entri tujuan `0x16c` tanpa parameter.
    /// Satu-satunya id entri literal yang tidak ada di tabel: `0x16c(10)` di act_b (kesalahan di script; juga tercatat di docs §8.2).
    func testCallArgumentsFitTargetEntryParameters() {
        let effect = Self.scripts.first { $0.key.lowercased() == "effect.bin" }!.value
        var checked: [Int: Int] = [:]; var missing: [String] = []
        for (name, c) in Self.code {
            let f = Self.scripts[name]!
            var stack: [(v: Int32, literal: Bool)] = []; var a: Int32 = 0
            for (k, i) in c.enumerated() {
                switch i.opcode {
                case 0: a = i.signedOperand
                case 5: stack.append((a, c[k - 1].opcode == 0))
                case 7:
                    let argc = i.argc
                    let v = Array(stack.suffix(argc)); stack.removeLast(argc)
                    func fit(_ target: ScriptFile, idArg: Int, given: ArraySlice<(v: Int32, literal: Bool)>) {
                        guard v[idArg].literal else { return }
                        guard let e = target.entries.first(where: { $0.id == v[idArg].v }) else { missing.append("0x\(String(i.function, radix: 16)) \(name.prefix(5)) \(v[idArg].v)"); return }
                        XCTAssertLessThanOrEqual(given.filter { !$0.literal || $0.v != 99999 }.count, e.parameterVariables.count, "\(name) entri \(e.id)")
                        checked[i.function, default: 0] += 1
                        if i.function == 0x16c { XCTAssertEqual(e.parameterVariables.count, 0) }
                    }
                    if i.function == 0x16c || i.function == 0x16e { fit(f, idArg: 0, given: v.dropFirst()[...]) }
                    if i.function == 0x16d { fit(effect, idArg: 1, given: v.dropFirst(2)[...]) }
                case 27, 28: stack = []
                default: break
                }
            }
        }
        print("literal-target calls checked:", checked.map { (String($0.key, radix: 16), $0.value) }.sorted { $0.0 < $1.0 }, "missing:", missing)
        XCTAssertEqual(missing, ["0x16c act_b 10"])
        XCTAssertEqual(checked[0x16c], 990)   // 992 panggilan: 990 + 1 id hilang + 1 ekspresi (callEntry(rand) di act_r)
        XCTAssertEqual(checked[0x16e], 62); XCTAssertEqual(checked[0x16d], 1425)
    }

    /// `callEffect` kembali lewat `0x16f`: setiap entri `effect.bin` (31) berakhir dengan `0x16f` sebagai CALL terakhir; 56 pemakaian di 3 script.
    func testEffectEntriesEndWithReturnCall() {
        var returns = 0
        for c in Self.code.values { returns += c.filter { $0.opcode == 7 && $0.function == 0x16f }.count }
        XCTAssertEqual(returns, 56)
        let c = Self.code.first { $0.key.lowercased() == "effect.bin" }!.value
        let ends = c.indices.filter { c[$0].opcode == 28 }
        XCTAssertEqual(ends.count, 31)
        for e in ends {
            let lastCall = c[..<e].last { $0.opcode == 7 }!
            XCTAssertEqual(lastCall.function, 0x16f)
        }
    }

    // MARK: eksekusi

    final class RecordingHost: ScriptHost {
        var calls: [(function: Int, args: [Int32], flags: [Int32])] = []
        var rand: [Int32] = []
        var yieldOn: Set<Int> = []
        func call(function: Int, args: [Int32], flags: [Int32], interpreter: ScriptInterpreter) -> ScriptHostResult {
            calls.append((function, args, flags))
            if function == 0xc { return ScriptHostResult(value: rand.isEmpty ? 0 : rand.removeFirst()) }
            return ScriptHostResult(value: 0, yield: yieldOn.contains(function))
        }
    }

    /// Entri 0 `act_r` dijalankan dengan fungsi 0xc palsu. Bila `0xc(n)` mengembalikan [0, n): 3/25 jalur khusus (id 1060),
    /// selain itu id = 10 × nilai (minimum 10) -> tepat 106 id segmen {10, 20, ..., 1060}, setiap segmen terjangkau.
    func testActREntryZeroReachesEverySegmentOnlyIfRandomRangeIsHalfOpen() throws {
        let (_, f) = try actR()
        let segments = Set(f.entries.map(\.id).filter { $0 != 0 })
        XCTAssertEqual(segments, Set(stride(from: 10, through: 1060, by: 10).map(Int32.init)))
        XCTAssertEqual(f.names, ["rand"])
        let code = Self.code[try actR().0]!
        var reached = Set<Int32>(); var viaSpecial = 0, total = 0
        for r1 in 0..<25 { for r2 in 0..<106 {
            let host = RecordingHost(); host.rand = [Int32(r1), Int32(r2)]; host.yieldOn = [0x16c]
            let vm = ScriptInterpreter(script: f, code: code)
            XCTAssertTrue(vm.enter(entryId: 0))
            XCTAssertEqual(vm.run(host: host), .yielded)
            let fn = host.calls.map(\.function)
            XCTAssertEqual(fn.first, 0x14)
            XCTAssertEqual(host.calls[1].args, [25])
            let last = host.calls.last!
            XCTAssertEqual(last.function, 0x16c)
            XCTAssertEqual(last.args.count, 9); XCTAssertTrue(last.args.dropFirst().allSatisfy { $0 == 99999 })
            if r1 >= 22 { XCTAssertEqual(fn, [0x14, 0xc, 0x16c]); XCTAssertEqual(last.args[0], 1060); viaSpecial += 1 }
            else { XCTAssertEqual(fn, [0x14, 0xc, 0xc, 0x16c]); XCTAssertEqual(host.calls[2].args, [106]); XCTAssertEqual(last.args[0], Int32(max(10, r2 * 10))) }
            reached.insert(last.args[0]); total += 1
        } }
        XCTAssertEqual(reached, segments)
        XCTAssertEqual(viaSpecial * 25, total * 3)
    }

    /// Entri tanpa lompatan lokal dijalankan sampai END dengan host yang tidak berhenti: urutan CALL (func, argc) sama dengan urutan
    /// opcode 7 di kode, dan nilai argumen literal sama dengan hasil `ScriptFile.calls()` (ekstraksi statis lama, kode terpisah).
    func testStraightLineEntriesExecuteLikeStaticCalls() {
        var entries = 0, callsCompared = 0, argsCompared = 0
        for (name, f) in Self.scripts {
            let c = Self.code[name]!
            let old = f.calls()
            var oldBySlot: [Int: ScriptCall] = [:]; for o in old { oldBySlot[o.slot] = o }
            for s in f.entrySlots {
                let end = c[s...].firstIndex { $0.opcode == 28 }!
                let body = c[s...end]
                if body.contains(where: { VMOpcode(rawValue: $0.opcode)?.isJump == true || $0.opcode == 8 }) { continue }
                let host = RecordingHost()
                let vm = ScriptInterpreter(script: f, code: c)
                XCTAssertTrue(vm.enter(entryId: Int32(bitPattern: c[s].operand)), name)
                XCTAssertEqual(vm.run(host: host), .end, name)
                let want = body.filter { $0.opcode == 7 }
                XCTAssertEqual(host.calls.map(\.function), want.map(\.function), name)
                XCTAssertEqual(host.calls.map(\.args.count), want.map(\.argc), name)
                entries += 1
                // ScriptFile.calls() menandai CALL lewat slot opcode 29 tepat sesudahnya: slot = indeks CALL + 1.
                // Argumen literal = PUSHARG yang langsung didahului LOAD. (Ekstraktor lama mengambil operand instruksi tepat
                // sebelum PUSHARG sebagai "nilai": benar untuk LOAD, 0 untuk ekspresi; nilai flag selalu benar.)
                var literal: [Bool] = [], callLiterals: [[Bool]] = []
                for k in s...end {
                    if c[k].opcode == 5 { literal.append(c[k - 1].opcode == 0) }
                    if c[k].opcode == 7 { callLiterals.append(Array(literal.suffix(c[k].argc))); literal.removeLast(c[k].argc) }
                }
                let callIdx = (s...end).filter { c[$0].opcode == 7 }
                for (j, idx) in callIdx.enumerated() {
                    guard let o = oldBySlot[idx + 1] else { continue }
                    XCTAssertEqual(o.function, host.calls[j].function); XCTAssertEqual(o.args.count, host.calls[j].args.count)
                    callsCompared += 1
                    for (n, arg) in o.args.enumerated() {
                        XCTAssertEqual(host.calls[j].flags[n], Int32(bitPattern: arg.flag ?? 0), "\(name) CALL \(idx) flag \(n)")
                        if callLiterals[j][n] {
                            argsCompared += 1
                            XCTAssertEqual(host.calls[j].args[n], arg.signed, "\(name) CALL \(idx) arg \(n)")
                        }
                    }
                }
            }
        }
        print("straight-line entries:", entries, "calls compared with static parser:", callsCompared, "literal args compared:", argsCompared)
        XCTAssertGreaterThan(entries, 100)
        XCTAssertGreaterThan(callsCompared, 10_000)
    }

    /// Kolom system.dat berpasangan (nama script, id entri awal): 65/66, 67/68, 69/70; semua script ada dan entri ada.
    func testSystemDatScriptSlotsPairNameWithEntry() throws {
        let lib = ScriptCallsTests.lib
        let r = try DatTable(data: try lib.read("system.dat")).rows[0]
        for (n, e) in [(65, 66), (67, 68), (69, 70)] {
            let loc = try XCTUnwrap(lib.locate(r[n].stringValue!), r[n].stringValue!)
            let f = try XCTUnwrap(Self.scripts[loc.entry.name])
            XCTAssertTrue(f.entries.contains { Int($0.id) == r[e].intValue! }, "\(n)/\(e)")
        }
        XCTAssertEqual(r[69].stringValue!.lowercased().hasPrefix("act_r_"), true)
    }
}

infix operator ∪: AdditionPrecedence
func ∪ <T: Hashable>(a: Set<T>, b: Set<T>) -> Set<T> { a.union(b) }
