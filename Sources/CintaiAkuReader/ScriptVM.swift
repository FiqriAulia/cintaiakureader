import Foundation

// Mesin virtual script NeXAS (kelas `CDecode`/`CScript` di Majikoi.exe) — hasil fase 4b (Ghidra).
// Semua nama di sini adalah nama deskriptif buatan kita, bukan nama asli engine.
// Alamat rujukan: `CDecode_Step` 0x0051fa10 (satu instruksi), `CDecode_JumpLocalLabel_op1_op2` 0x0051f040,
// `CScript_CallFunction` 0x0043d620 (dispatcher fungsi), `CDecode_LoadScript` 0x005205d0 (pemuat berkas).
// Lihat docs/script-format.md §11.

/// Satu instruksi VM: opcode + operand.
///
/// Tata letak berkas: `u32 jumlahInstruksi`, lalu instruksi k berada pada byte `4 + 8k` (opcode) dan `8 + 8k` (operand).
/// Dokumen lama membaca berkas sebagai "slot" 8 byte mulai byte 0 (`value`,`tag`); itu bergeser 4 byte:
/// opcode instruksi k = `tag` slot k, operand instruksi k = `value` slot k+1 (instruksi terakhir: operand = kata 0 di `S`).
public struct VMInstruction: Equatable {
    public let opcode: UInt32
    public let operand: UInt32
    public var signedOperand: Int32 { Int32(bitPattern: operand) }
    /// Opcode 7 (CALL): nomor fungsi = kata bawah operand.
    public var function: Int { Int(operand & 0xFFFF) }
    /// Opcode 7 (CALL): jumlah argumen yang diambil dari tumpukan = kata atas operand (maks. 32 di engine).
    public var argc: Int { Int(operand >> 16) }
}

/// Tabel opcode (terverifikasi dari `switch` di `CDecode_Step`, kecuali yang ditandai "NOP").
public enum VMOpcode: UInt32, CaseIterable {
    case load = 0               // A = operand
    case jump = 1               // lompat ke label lokal (op 3); hanya bila engine "enabled"
    case jumpIfZero = 2         // lompat ke label lokal bila A == 0
    case label = 3              // penanda label lokal (NOP saat dieksekusi)
    case pushReg = 4            // dorong register[operand] (0 = A, 1 = B) ke tumpukan int
    case pushArg = 5            // dorong pasangan (flag = operand, nilai = A) ke tumpukan argumen
    case popReg = 6             // register[operand] = pop tumpukan int
    case call = 7               // panggil fungsi (operand = argc<<16 | func); hasil -> A
    case loadVar = 8            // register[operand] = vars[register[operand]]
    case add = 9                // A = A + B
    case sub = 10               // A = B - A
    case mul = 11               // A = B * A
    case div = 12               // A = B / A
    case mod = 13               // A = B % A
    case storeVar = 14          // vars[operand] = A
    case logicalOr = 15         // A = (A != 0 || B != 0)
    case logicalAnd = 16        // A = (A != 0 && B != 0)
    case bitOr = 17             // A = A | B
    case bitAnd = 18            // A = A & B
    case bitXor = 19            // A = A ^ B
    case bitNot = 20            // A = ~A
    case le = 21                // A = (A <= B)
    case ge = 22                // A = (A >= B)
    case lt = 23                // A = (A <  B)
    case gt = 24                // A = (A >  B)
    case eq = 25                // A = (A == B)
    case ne = 26                // A = (A != B)
    case entry = 27             // awal entri (operand = id entri); NOP saat dieksekusi
    case end = 28               // akhir entri: hentikan eksekusi
    case statement = 29         // penanda pernyataan n: tandai pernyataan sebelumnya sudah dibaca, statement = n
    case labelGlobalA = 30      // label global (sasaran op 31)
    case gotoGlobalA = 31       // lompat ke op 30 dengan operand sama (cari dari awal)
    case labelForwardA = 32     // label maju (sasaran op 33)
    case jumpForwardIfZeroA = 33 // bila A == 0 lompat maju ke op 32 dengan operand sama
    case varInc = 34            // vars[operand] += 1
    case varDec = 35            // vars[operand] -= 1
    case labelGlobalB = 36      // label global (sasaran op 37)
    case gotoGlobalB = 37       // lompat ke op 36 (cari dari awal)
    case labelForwardB = 38     // label maju (sasaran op 39 dan 59)
    case jumpForwardIfZeroB = 39 // bila A == 0 lompat maju ke op 38
    case unused40 = 40          // NOP: tidak ada di `switch` (37× di 6 script)
    case labelGlobalC = 41      // label global (sasaran op 42)
    case gotoGlobalC = 42       // lompat ke op 41 (cari dari awal)
    case logicalNot = 43        // A = (A == 0)
    case setLine = 44           // simpan operand di CDecode+0x210 (arti belum diketahui)
    case shiftRight = 45        // A = B >> (A & 31) (aritmetik)
    case shiftLeft = 46         // A = B << (A & 31)
    case varAdd = 47            // vars[operand] += A
    case varSub = 48
    case varMul = 49
    case varDiv = 50
    case varMod = 51
    case varOr = 52
    case varAnd = 53
    case varXor = 54
    case varShr = 55
    case varShl = 56
    case labelForwardC = 57     // label maju (sasaran op 58)
    case jumpForwardC = 58      // lompat maju ke op 57
    case jumpForwardB = 59      // lompat maju ke op 38 (tanpa syarat)
    // --- Majikoi S (NeXAS 2012): interpreter `FUN_004e5920`; opcode 0–59 sama, 61–66 tambahan (docs/script-format.md "Majikoi S — interpreter VM")
    case stringOp61 = 61        // S: `reg[operand] = f(string dari tumpukan)` (FUN_004e4910); di sini identitas (nilai string tidak dimodelkan) [?]
    case returnS = 62           // S: akhir entri/fungsi skrip (`FUN_004e5830`)
    case jumpAbs = 63           // S: pc = operand (lalu +1: lanjut di operand + 1)
    case jumpAbsIfZero = 64     // S: bila A == 0
    case jumpAbsIfNonZero = 65  // S: bila A != 0
    case stringToInt = 66       // S: `reg[operand] = toInt(string)` (FUN_00434dc0); di sini identitas [?]

    public var name: String {
        switch self {
        case .load: return "LOAD"; case .jump: return "JMP"; case .jumpIfZero: return "JZ"; case .label: return "LABEL"
        case .pushReg: return "PUSHREG"; case .pushArg: return "PUSHARG"; case .popReg: return "POPREG"; case .call: return "CALL"
        case .loadVar: return "LOADVAR"; case .add: return "ADD"; case .sub: return "SUB"; case .mul: return "MUL"
        case .div: return "DIV"; case .mod: return "MOD"; case .storeVar: return "STOREVAR"; case .logicalOr: return "LOR"
        case .logicalAnd: return "LAND"; case .bitOr: return "OR"; case .bitAnd: return "AND"; case .bitXor: return "XOR"
        case .bitNot: return "NOT"; case .le: return "LE"; case .ge: return "GE"; case .lt: return "LT"; case .gt: return "GT"
        case .eq: return "EQ"; case .ne: return "NE"; case .entry: return "ENTRY"; case .end: return "END"
        case .statement: return "STMT"; case .labelGlobalA: return "LABEL30"; case .gotoGlobalA: return "GOTO31"
        case .labelForwardA: return "LABEL32"; case .jumpForwardIfZeroA: return "JZFWD33"; case .varInc: return "VAR++"
        case .varDec: return "VAR--"; case .labelGlobalB: return "LABEL36"; case .gotoGlobalB: return "GOTO37"
        case .labelForwardB: return "LABEL38"; case .jumpForwardIfZeroB: return "JZFWD39"; case .unused40: return "OP40"
        case .labelGlobalC: return "LABEL41"; case .gotoGlobalC: return "GOTO42"; case .logicalNot: return "LNOT"
        case .setLine: return "SETLINE"; case .shiftRight: return "SHR"; case .shiftLeft: return "SHL"
        case .varAdd: return "VAR+="; case .varSub: return "VAR-="; case .varMul: return "VAR*="; case .varDiv: return "VAR/="
        case .varMod: return "VAR%="; case .varOr: return "VAR|="; case .varAnd: return "VAR&="; case .varXor: return "VAR^="
        case .varShr: return "VAR>>="; case .varShl: return "VAR<<="
        case .labelForwardC: return "LABEL57"; case .jumpForwardC: return "JMPFWD58"; case .jumpForwardB: return "JMPFWD59"
        case .stringOp61: return "STROP61"; case .returnS: return "RET"; case .jumpAbs: return "JMPA"; case .jumpAbsIfZero: return "JZA"; case .jumpAbsIfNonZero: return "JNZA"; case .stringToInt: return "STR2INT"
        }
    }

    /// Opcode lompat -> (opcode label sasaran). `jump`/`jumpIfZero` memakai aturan label lokal (lihat `ScriptInterpreter.landing`).
    public var isJump: Bool { VMOpcode.jumpLabel[self] != nil }
    /// Opcode yang tidak melakukan apa pun saat dieksekusi (penanda).
    public var isMarker: Bool {
        switch self {
        case .label, .entry, .labelGlobalA, .labelForwardA, .labelGlobalB, .labelForwardB, .unused40, .labelGlobalC, .labelForwardC: return true
        default: return false
        }
    }

    static let jumpLabel: [VMOpcode: VMOpcode] = [
        .jump: .label, .jumpIfZero: .label, .gotoGlobalA: .labelGlobalA, .jumpForwardIfZeroA: .labelForwardA,
        .gotoGlobalB: .labelGlobalB, .jumpForwardIfZeroB: .labelForwardB, .gotoGlobalC: .labelGlobalC,
        .jumpForwardC: .labelForwardC, .jumpForwardB: .labelForwardB,
    ]
}

extension ScriptFile {
    /// Instruksi ke-`k` (0 ..< slotCount). Opcode = `tag` slot k; operand = `value` slot k+1 (terakhir: 0, kata di `S`).
    public func instruction(_ k: Int) -> VMInstruction {
        VMInstruction(opcode: slot(k).tag, operand: k + 1 < slotCount ? slot(k + 1).value : 0)
    }

    /// Seluruh program (termasuk 1.370 instruksi `LOAD` awal yang tidak berefek).
    public func instructions() -> [VMInstruction] { (0..<slotCount).map(instruction) }

    /// Jumlah penanda pernyataan (opcode 29) = operand terbesar + 1 (operand padat 0..N-1, terurut, unik; 27/27 script).
    public func statementCount() -> Int {
        var m = -1
        for k in 0..<slotCount where slot(k).tag == 29 { m = max(m, Int(instruction(k).operand)) }
        return m + 1
    }
}

extension ScriptEntry {
    /// Indeks variabel yang diikat ke argumen 1..n panggilan (berhenti di -1). Terverifikasi: awalan berurutan, < jumlah nama.
    public var parameterVariables: [Int] { Array(words[0..<8].prefix { $0 >= 0 }.map(Int.init)) }
    /// Nilai bawaan tiap parameter, dipakai bila argumen = 99999.
    public var parameterDefaults: [Int32] { Array(words[8..<(8 + parameterVariables.count)]) }
}

/// Hasil panggilan fungsi ke host.
public struct ScriptHostResult {
    public var value: Int32
    /// Bila true, `run` berhenti dan mengembalikan `.yielded` (meniru `g_ScriptWaitState != 2` di engine).
    public var yield: Bool
    /// Nilai kembali tidak diketahui (fungsi yang belum dipahami). Hanya berarti bila `trackUnknown` aktif: nilainya "tercemar"
    /// dan eksekusi berhenti (`.unknownValueBranch`) bila sebuah percabangan bersyarat bergantung padanya.
    public var unknown: Bool
    /// Bila tidak nil, `run` berhenti dengan `.hostAbort(pesan)`.
    public var abort: String?
    public init(value: Int32 = 0, yield: Bool = false, unknown: Bool = false, abort: String? = nil) {
        self.value = value; self.yield = yield; self.unknown = unknown; self.abort = abort
    }
}

public protocol ScriptHost: AnyObject {
    /// `args` = nilai argumen (untuk flag 1: indeks string pool), `flags` sejajar dengan `args` (operand opcode 5 saat didorong).
    func call(function: Int, args: [Int32], flags: [Int32], interpreter: ScriptInterpreter) -> ScriptHostResult
    /// Majikoi S: nilai string dinamis (hasil `0x1a8`–`0x1aa`, handle ≥ 0x20000000) untuk opcode 66 (`STR2INT`); nil = tidak diketahui host.
    func stringValue(_ handle: Int32, interpreter: ScriptInterpreter) -> String?
}

public extension ScriptHost {
    func stringValue(_ handle: Int32, interpreter: ScriptInterpreter) -> String? { nil }
}

/// Interpreter murni (tanpa efek ke layar/suara). Menjalankan instruksi persis seperti `CDecode_Step`,
/// kecuali pembagian dengan nol (engine: crash) yang di sini menghasilkan 0.
public final class ScriptInterpreter {
    public enum StopReason: Equatable {
        case end                      // opcode 28 atau pc melewati akhir program saat sudah ada pernyataan
        case yielded                  // host meminta berhenti sesudah CALL
        case stepLimit
        case unresolvedJump(pc: Int)
        case stackUnderflow(pc: Int)
        case pcOutOfRange(pc: Int)
        case unknownValueBranch(pc: Int)   // hanya bila `trackUnknown`: percabangan bergantung pada nilai tak diketahui
        case hostAbort(String)
    }

    /// Salinan status eksekusi untuk frame panggilan lokal (`0x16e`/`0x16f`); `vars` sengaja tidak termasuk (seperti engine).
    public struct State {
        public let pc: Int, a: Int32, b: Int32, statement: Int32, unknownA: Bool, unknownB: Bool
        fileprivate let intStack: [(value: Int32, unknown: Bool)]
        fileprivate let pairStack: [(flag: Int32, value: Int32, unknown: Bool)]
    }

    public let script: ScriptFile
    /// Kode yang sedang berjalan: kode skrip, atau badan fungsi pengguna (`0x8000+`) selama bingkai fungsi aktif.
    public private(set) var code: [VMInstruction]
    /// Kode skrip utama (tidak berubah oleh pemanggilan fungsi pengguna).
    public let mainCode: [VMInstruction]
    /// Ganti bendera "sudah dibaca" (pemulihan simpanan; panjang harus sama dengan jumlah pernyataan, kalau tidak diabaikan).
    public func setReadFlags(_ f: [Bool]) { if f.count == readFlags.count { readFlags = f } }
    public private(set) var pc = 0
    public var a: Int32 = 0
    public var b: Int32 = 0
    public var vars: [Int32]
    /// Pernyataan terakhir yang dimulai (opcode 29), -1 bila belum ada. Di engine: `CDecode+0x20c`.
    public private(set) var statement: Int32 = -1
    /// Bendera "sudah dibaca" per pernyataan (di engine: `CDecode+0x5c`, disimpan di Save\Script.dat).
    public private(set) var readFlags: [Bool]
    /// Nilai terakhir opcode 44 (`CDecode+0x210`).
    public private(set) var line: Int32 = 0
    /// Meniru `CScript+0x218`: CALL tidak diteruskan ke host dan menghasilkan 0 (dipakai engine saat memulihkan posisi).
    public var suppressCalls = false
    public private(set) var stepsExecuted = 0

    /// Pelacakan nilai tak diketahui (default mati: perilaku lama tidak berubah).
    public var trackUnknown = false
    public internal(set) var unknownA = false
    public private(set) var unknownB = false
    public private(set) var varsUnknown: [Bool]
    /// Untuk host: tiap argumen CALL yang sedang dipanggil bergantung pada nilai tak diketahui? (sejajar dengan `args`)
    public private(set) var lastCallArgsUnknown: [Bool] = []

    /// Majikoi S: string dinamis (hasil `ADD` mode string, fungsi string); handle = `dynamicStringBase + indeks`. Handle < jumlah pool = string literal.
    public static let dynamicStringBase: Int32 = 0x2000_0000
    public private(set) var dynamicStrings: [String] = []
    /// Variabel string S (indeks operand ≥ 0x80000000), mis. `0x80000000` = penyangga nama berkas yang dirakit skrip.
    public var stringVars: [UInt32: String] = [:]
    public func newString(_ s: String) -> Int32 { dynamicStrings.append(s); return Self.dynamicStringBase + Int32(dynamicStrings.count - 1) }
    /// String untuk handle `h` (pool atau dinamis); nil bila handle tidak valid.
    public func string(handle h: Int32) -> String? {
        if h < 0 { return stringVars[UInt32(bitPattern: h)] ?? "" }   // variabel string S (operand ≥ 0x80000000: `STOREVAR 0x80000000`, `VAR+=`; `LOAD 0x80000000` + `PUSHARG flag=1`) [D]
        if h >= Self.dynamicStringBase { let i = Int(h - Self.dynamicStringBase); return i < dynamicStrings.count ? dynamicStrings[i] : nil }
        if let f = currentFunction { return h >= 0 && Int(h) < f.strings.count ? f.strings[Int(h)] : nil }      // fungsi pengguna: pool string sendiri
        return h >= 0 && Int(h) < script.rawStrings.count ? script.string(Int(h)) : nil
    }

    private var intStack: [(value: Int32, unknown: Bool)] = []
    private var pairStack: [(flag: Int32, value: Int32, unknown: Bool)] = []

    /// Bingkai fungsi pengguna Majikoi S (`FUN_004e5710`): menyimpan keadaan pemanggil.
    private struct Frame {
        let code: [VMInstruction], function: ScriptFunction?, locals: [Int32]
        let pc: Int, a: Int32, b: Int32, intDepth: Int, pairDepth: Int
    }
    private var frames: [Frame] = []
    private var locals: [Int32] = []
    private var currentFunction: ScriptFunction?
    /// True selama badan fungsi pengguna sedang berjalan.
    public var inUserFunction: Bool { !frames.isEmpty }
    private lazy var functionTable: [Int: ScriptFunction] = Dictionary(script.userFunctions.map { ($0.index, $0) }, uniquingKeysWith: { a, _ in a })
    private var lastResult = ScriptHostResult()

    /// `code` boleh diberikan bila sudah dihitung (`script.instructions()`), supaya pembuatan banyak interpreter murah.
    public init(script: ScriptFile, code: [VMInstruction]? = nil) {
        self.script = script
        let main = code ?? script.instructions()
        self.code = main; self.mainCode = main
        self.vars = [Int32](repeating: 0, count: script.names.count)
        self.varsUnknown = [Bool](repeating: false, count: script.names.count)
        self.readFlags = [Bool](repeating: false, count: script.statementCount())
    }

    /// Meniru `CDecode_FindEntry`: pc = indeks opcode 27 pertama dengan operand = `id`, lalu ikat argumen ke variabel parameter.
    @discardableResult
    public func enter(entryId id: Int32, args: [Int32] = []) -> Bool {
        resetFrames()
        guard let i = code.firstIndex(where: { $0.opcode == 27 && $0.operand == UInt32(bitPattern: id) }) else { return false }
        pc = i
        bind(entryId: id, args: args)
        return true
    }

    /// Meniru `CDecode_BindEntryArgs`: 99999 (atau argumen yang tidak diberikan) -> nilai bawaan entri.
    public func bind(entryId id: Int32, args: [Int32]) {
        guard let e = script.entries.first(where: { $0.id == id }) else { return }
        let defaults = e.parameterDefaults
        for (i, v) in e.parameterVariables.enumerated() where i < 8 && v < vars.count {
            let given = i < args.count ? args[i] : 99999
            vars[v] = given == 99999 ? defaults[i] : given
        }
    }

    /// Meniru `CDecode_SeekStatement`: pc = indeks opcode 29 dengan operand `n`.
    @discardableResult
    public func seek(statement n: Int32) -> Bool {
        resetFrames()
        guard let i = code.firstIndex(where: { $0.opcode == 29 && $0.operand == UInt32(bitPattern: n) }) else { return false }
        pc = i; statement = n
        return true
    }

    func resolveUnknownA() { unknownA = false }

    private func resetFrames() { frames.removeAll(); locals = []; currentFunction = nil; code = mainCode }

    /// Selama fungsi pengguna berjalan, simpanan memakai keadaan SEBELUM pemanggilan (pc = instruksi CALL): memuatnya menjalankan fungsi dari awal.
    public func snapshot() -> State {
        if let f = frames.first {
            return State(pc: f.pc, a: f.a, b: f.b, statement: statement, unknownA: false, unknownB: false,
                         intStack: Array(intStack.prefix(f.intDepth)), pairStack: Array(pairStack.prefix(f.pairDepth)))
        }
        return State(pc: pc, a: a, b: b, statement: statement, unknownA: unknownA, unknownB: unknownB, intStack: intStack, pairStack: pairStack)
    }

    public func restore(_ s: State) {
        resetFrames()
        pc = s.pc; a = s.a; b = s.b; statement = s.statement; unknownA = s.unknownA; unknownB = s.unknownB
        intStack = s.intStack; pairStack = s.pairStack
    }

    public func run(host: ScriptHost, maxSteps: Int = 50_000_000) -> StopReason {
        var n = 0
        while n < maxSteps {
            n += 1
            switch step(host: host) {
            case .next: continue
            case .called: if lastResult.yield { return .yielded }
            case .stop(let r): return r
            }
        }
        return .stepLimit
    }

    enum StepOutcome { case next, called, stop(StopReason) }

    /// Satu instruksi (`CDecode_Step`).
    func step(host: ScriptHost) -> StepOutcome {
        guard pc >= 0, pc < code.count else { return .stop(.pcOutOfRange(pc: pc)) }
        stepsExecuted += 1
        let ins = code[pc]
        let x = ins.operand, sx = Int32(bitPattern: ins.operand)
        var outcome = StepOutcome.next
        guard let op = VMOpcode(rawValue: ins.opcode) else {
            return advance(outcome)   // opcode di luar tabel: engine mengabaikannya
        }
        switch op {   // propagasi "nilai tak diketahui" melalui operasi dua operand
        case .add, .sub, .mul, .div, .mod, .logicalOr, .logicalAnd, .bitOr, .bitAnd, .bitXor, .le, .ge, .lt, .gt, .eq, .ne,
             .shiftRight, .shiftLeft:
            unknownA = unknownA || unknownB
        default: break
        }
        switch op {
        case .load: a = sx; unknownA = false
        case .jump, .jumpIfZero, .gotoGlobalA, .jumpForwardIfZeroA, .gotoGlobalB, .jumpForwardIfZeroB, .gotoGlobalC,
             .jumpForwardC, .jumpForwardB:
            let conditional = (op == .jumpIfZero || op == .jumpForwardIfZeroA || op == .jumpForwardIfZeroB)
            if conditional, trackUnknown, unknownA { return .stop(.unknownValueBranch(pc: pc)) }
            if !conditional || a == 0 {
                guard let land = Self.landing(code: code, pc: pc, opcode: op, operand: x) else {
                    return .stop(.unresolvedJump(pc: pc))
                }
                pc = land - 1   // sesudah `advance` (pc += 1) eksekusi lanjut di `land`
            }
        case .label, .entry, .labelGlobalA, .labelForwardA, .labelGlobalB, .labelForwardB, .unused40, .labelGlobalC, .labelForwardC: break
        case .pushReg: intStack.append(x == 0 ? (a, unknownA) : (b, unknownB))
        case .pushArg: pairStack.append((flag: sx, value: a, unknown: unknownA))
        case .popReg:
            guard let v = intStack.popLast() else { return .stop(.stackUnderflow(pc: pc)) }
            if x == 0 { a = v.value; unknownA = v.unknown } else { b = v.value; unknownB = v.unknown }
        case .call:
            let argc = ins.argc
            guard argc <= 32, pairStack.count >= argc else { return .stop(.stackUnderflow(pc: pc)) }
            let popped = pairStack.suffix(argc)
            pairStack.removeLast(argc)
            if suppressCalls {
                a = 0; unknownA = false; lastResult = ScriptHostResult()
            } else if ins.function & 0x8000 != 0, frames.count < 32, let fn = functionTable[ins.function ^ 0x8000] {
                // fungsi pengguna: argumen berurutan → variabel lokal 0…n−1, eksekusi mulai di instruksi 0 fungsi [V FUN_004e5920 case 7]
                frames.append(Frame(code: code, function: currentFunction, locals: locals, pc: pc, a: a, b: b, intDepth: intStack.count, pairDepth: pairStack.count))
                var l = [Int32](repeating: 0, count: max(fn.names.count, popped.count))
                for (i, p) in popped.enumerated() where i < l.count { l[i] = p.value }
                locals = l; code = fn.code; currentFunction = fn
                pc = -1; lastResult = ScriptHostResult()
            } else {
                lastCallArgsUnknown = popped.map(\.unknown)
                lastResult = host.call(function: ins.function, args: popped.map(\.value), flags: popped.map(\.flag), interpreter: self)
                a = lastResult.value; unknownA = lastResult.unknown
                if let m = lastResult.abort { return .stop(.hostAbort(m)) }
            }
            outcome = .called
        case .loadVar:
            let r = x == 0 ? a : b
            let local = !frames.isEmpty
            let inRange = r >= 0 && Int(r) < (local ? locals.count : vars.count)
            let v = inRange ? (local ? locals[Int(r)] : vars[Int(r)]) : 0
            let u = (x == 0 ? unknownA : unknownB) || (inRange && !local && varsUnknown[Int(r)])
            if x == 0 { a = v; unknownA = u } else { b = v; unknownB = u }
        case .add:
            // operand ≠ 0 = penjumlahan STRING (`FUN_004e5920` case 9: gabungkan string B lalu A) [V]; Majikoi 1 tidak memakainya
            if x != 0 { a = newString((string(handle: b) ?? "") + (string(handle: a) ?? "")) } else { a = a &+ b }
        case .sub: a = b &- a
        case .mul: a = b &* a
        case .div: a = a == 0 ? 0 : (b == .min && a == -1 ? .min : b / a)
        case .mod: a = a == 0 ? 0 : (a == -1 ? 0 : b % a)
        case .storeVar where x >= 0x8000_0000: stringVars[x] = string(handle: a) ?? ""
        case .storeVar:
            if !frames.isEmpty { if Int(x) < locals.count { locals[Int(x)] = a } }
            else if Int(x) < vars.count { vars[Int(x)] = a; varsUnknown[Int(x)] = unknownA }
        case .logicalOr: a = (a != 0 || b != 0) ? 1 : 0
        case .logicalAnd: a = (a != 0 && b != 0) ? 1 : 0
        case .bitOr: a = a | b
        case .bitAnd: a = a & b
        case .bitXor: a = a ^ b
        case .bitNot: a = ~a
        case .le: a = a <= b ? 1 : 0
        case .ge: a = a >= b ? 1 : 0
        case .lt: a = a < b ? 1 : 0
        case .gt: a = a > b ? 1 : 0
        case .eq: a = x != 0 ? (string(handle: a) == string(handle: b) ? 1 : 0) : (a == b ? 1 : 0)      // operand ≠ 0: banding string [V case 0x19]
        case .ne: a = x != 0 ? (string(handle: a) != string(handle: b) ? 1 : 0) : (a != b ? 1 : 0)
        case .end: return .stop(.end)
        case .jumpAbs, .jumpAbsIfZero, .jumpAbsIfNonZero:
            let conditional = op != .jumpAbs
            if conditional, trackUnknown, unknownA { return .stop(.unknownValueBranch(pc: pc)) }
            let take = op == .jumpAbs || (op == .jumpAbsIfZero ? a == 0 : a != 0)
            if take {
                guard x < UInt32(code.count) else { return .stop(.unresolvedJump(pc: pc)) }
                pc = Int(x)    // `advance` menambah 1: eksekusi lanjut di operand + 1 [V FUN_004e5920 case 0x3f..0x41]
            }
        case .returnS:
            if frames.isEmpty { return .stop(.end) }
            popFrame()          // kembali ke pemanggil; `advance` lanjut sesudah instruksi CALL, A = nilai kembali fungsi
        case .stringToInt:
            // `reg[operand] = atoi(string)` (FUN_00434dc0): string = nilai register (handle string dinamis dari `0x1aa` dsb.)
            let h = x == 0 ? a : b
            let v = (string(handle: h) ?? host.stringValue(h, interpreter: self)).flatMap { Int32($0.trimmingCharacters(in: .whitespaces)) } ?? 0
            if x == 0 { a = v; unknownA = false } else { b = v; unknownB = false }
        case .stringOp61:
            // bilangan → string desimal (`BirthDay_` + angka + `.png`): operand 0 = A, selain itu B [D dari pola `LOAD n; LOADVAR; POPREG 1; STROP61 0; ADD 1`]
            if x == 0 { a = newString(String(a)) } else { b = newString(String(b)) }
            if trackUnknown { if x == 0 { unknownA = true } else { unknownB = true } }
        case .statement:
            if statement >= 0, Int(statement) < readFlags.count { readFlags[Int(statement)] = true }
            statement = sx
        case .varInc: if !frames.isEmpty { if Int(x) < locals.count { locals[Int(x)] = locals[Int(x)] &+ 1 } } else if Int(x) < vars.count { vars[Int(x)] = vars[Int(x)] &+ 1 }
        case .varDec: if !frames.isEmpty { if Int(x) < locals.count { locals[Int(x)] = locals[Int(x)] &- 1 } } else if Int(x) < vars.count { vars[Int(x)] = vars[Int(x)] &- 1 }
        case .logicalNot: a = a == 0 ? 1 : 0
        case .setLine: line = sx
        case .shiftRight: a = b >> (a & 31)
        case .shiftLeft: a = b << (a & 31)
        case .varAdd where x >= 0x8000_0000: stringVars[x, default: ""] += string(handle: a) ?? ""
        case .varAdd, .varSub, .varMul, .varDiv, .varMod, .varOr, .varAnd, .varXor, .varShr, .varShl:
            let local = !frames.isEmpty
            guard Int(x) < (local ? locals.count : vars.count) else { break }
            if !local { varsUnknown[Int(x)] = varsUnknown[Int(x)] || unknownA }
            let v = local ? locals[Int(x)] : vars[Int(x)]
            let nv: Int32
            switch op {
            case .varAdd: nv = v &+ a
            case .varSub: nv = v &- a
            case .varMul: nv = a &* v
            case .varDiv: nv = a == 0 ? 0 : v / a
            case .varMod: nv = a == 0 ? 0 : v % a
            case .varOr: nv = v | a
            case .varAnd: nv = v & a
            case .varXor: nv = v ^ a
            case .varShr: nv = v >> (a & 31)
            default: nv = v << (a & 31)
            }
            if local { locals[Int(x)] = nv } else { vars[Int(x)] = nv }
        }
        return advance(outcome)
    }

    private func popFrame() {
        guard let f = frames.popLast() else { return }
        code = f.code; currentFunction = f.function; locals = f.locals; pc = f.pc
    }

    private func advance(_ o: StepOutcome) -> StepOutcome {
        pc += 1
        while !frames.isEmpty, pc >= code.count { popFrame(); pc += 1 }      // pc melewati akhir fungsi = kembali
        if frames.isEmpty, statement >= 0, pc >= code.count {
            if Int(statement) < readFlags.count { readFlags[Int(statement)] = true }
            return .stop(.end)
        }
        return o
    }

    /// Indeks tempat eksekusi dilanjutkan sesudah lompatan di `pc`, persis aturan pencarian engine; nil bila label tidak ada.
    ///  - op 1/2 (`CDecode_JumpLocalLabel_op1_op2`): cari mundur op 3 dengan operand = L (kena -> lanjut di label itu);
    ///    pencarian mundur BERHENTI di label dengan operand `L & 0xFFFF0000` (label dasar) lalu mencari maju:
    ///    op 3 dengan operand = L (lanjut di label), atau operand `L | 0xFFFF` (lanjut SESUDAH label).
    ///  - op 31/37/42: cari dari awal program; op 33/39/59/58: cari maju dari pc+1. Lanjut di label yang ditemukan.
    public static func landing(code: [VMInstruction], pc: Int, opcode op: VMOpcode, operand L: UInt32) -> Int? {
        guard let target = VMOpcode.jumpLabel[op] else { return nil }
        let n = code.count
        switch op {
        case .jump, .jumpIfZero:
            var i = pc - 1
            let base = L & 0xFFFF_0000
            while i >= 0 {
                if code[i].opcode == 3 {
                    if code[i].operand == L { return i }
                    if code[i].operand == base { break }
                }
                i -= 1
            }
            i = pc + 1
            while i < n {
                if code[i].opcode == 3 {
                    if code[i].operand == L { return i }
                    if code[i].operand == (L | 0xFFFF) { return i + 1 }
                }
                i += 1
            }
            return nil
        case .gotoGlobalA, .gotoGlobalB, .gotoGlobalC:
            return code.firstIndex { $0.opcode == target.rawValue && $0.operand == L }
        default:
            var i = pc + 1
            while i < n { if code[i].opcode == target.rawValue && code[i].operand == L { return i }; i += 1 }
            return nil
        }
    }
}

/// Teks satu instruksi untuk `cintaiakureader-cli disasm`.
public enum VMDisassembler {
    public static func format(_ i: VMInstruction, index: Int) -> String {
        let name = VMOpcode(rawValue: i.opcode)?.name ?? "OP\(i.opcode)"
        var s = String(format: "%6d  %-9@ 0x%x", index, name as NSString, i.operand)
        if i.opcode == 7 { s += String(format: "  func=0x%x argc=%d", i.function, i.argc) }
        if i.opcode == 5 && i.operand != 0 { s += "  flag=\(i.operand)" }
        return s
    }
}


/// Serialisasi `State` (fase 8, simpan/muat format sendiri). Tidak mengubah perilaku VM.
extension ScriptInterpreter.State: Codable {
    private enum K: String, CodingKey { case pc, a, b, statement, unknownA, unknownB, intV, intU, pairF, pairV, pairU }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let iv = try c.decode([Int32].self, forKey: .intV), iu = try c.decode([Bool].self, forKey: .intU)
        let pf = try c.decode([Int32].self, forKey: .pairF), pv = try c.decode([Int32].self, forKey: .pairV), pu = try c.decode([Bool].self, forKey: .pairU)
        self.init(pc: try c.decode(Int.self, forKey: .pc), a: try c.decode(Int32.self, forKey: .a), b: try c.decode(Int32.self, forKey: .b),
                  statement: try c.decode(Int32.self, forKey: .statement), unknownA: try c.decode(Bool.self, forKey: .unknownA), unknownB: try c.decode(Bool.self, forKey: .unknownB),
                  intStack: zip(iv, iu).map { (value: $0, unknown: $1) }, pairStack: (0..<pf.count).map { (flag: pf[$0], value: pv[$0], unknown: pu[$0]) })
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(pc, forKey: .pc); try c.encode(a, forKey: .a); try c.encode(b, forKey: .b); try c.encode(statement, forKey: .statement)
        try c.encode(unknownA, forKey: .unknownA); try c.encode(unknownB, forKey: .unknownB)
        try c.encode(intStack.map(\.value), forKey: .intV); try c.encode(intStack.map(\.unknown), forKey: .intU)
        try c.encode(pairStack.map(\.flag), forKey: .pairF); try c.encode(pairStack.map(\.value), forKey: .pairV); try c.encode(pairStack.map(\.unknown), forKey: .pairU)
    }
}
