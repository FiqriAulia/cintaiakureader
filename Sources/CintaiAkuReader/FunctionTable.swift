import Foundation

public struct ArgProfile {
    public var n = 0
    public var strings = 0
    public var kinds: [StringKind: Int] = [:]
    public var ints: [UInt32: Int] = [:]
}

public struct FunctionStats {
    public let function: Int
    public var calls = 0
    public var scripts: [String: Int] = [:]
    public var argc: [Int: Int] = [:]
    public var args: [ArgProfile] = []
}

/// Statistik panggilan lintas script (fase 2c). Murni deskriptif; nama kandidat ada di `ScriptFunctions`.
public enum FunctionTable {
    public static func build(_ scripts: [(name: String, file: ScriptFile)]) -> [Int: FunctionStats] {
        var out: [Int: FunctionStats] = [:]
        for (name, f) in scripts {
            let n = f.rawStrings.count
            for c in f.calls() {
                var st = out[c.function] ?? FunctionStats(function: c.function)
                st.calls += 1; st.scripts[name, default: 0] += 1; st.argc[c.argc, default: 0] += 1
                if st.args.count < c.args.count { st.args += Array(repeating: ArgProfile(), count: c.args.count - st.args.count) }
                for (p, a) in c.args.enumerated() {
                    st.args[p].n += 1
                    if a.isString, Int(a.value) < n {
                        st.args[p].strings += 1
                        st.args[p].kinds[ScriptTextReader.classify(f.string(Int(a.value))), default: 0] += 1
                    } else { st.args[p].ints[a.value, default: 0] += 1 }
                }
                out[c.function] = st
            }
        }
        return out
    }

    /// Ringkasan satu argumen: string (jenis) / konstanta / himpunan kecil / rentang.
    public static func summary(_ p: ArgProfile) -> String {
        var parts: [String] = []
        if p.strings > 0 {
            let k = p.kinds.sorted { $0.value > $1.value }.prefix(2)
                .map { "\($0.key.rawValue) \(100 * $0.value / p.strings)%" }.joined(separator: ",")
            parts.append("S\(p.strings == p.n ? "" : " \(100 * p.strings / p.n)%")[\(k)]")
        }
        let ni = p.n - p.strings
        if ni > 0 {
            func fmt(_ v: UInt32) -> String {
                if v == 0x1869F { return "_" }
                return v >= 0xFFFF_0000 ? String(Int32(bitPattern: v)) : String(v)
            }
            if p.ints.count == 1 { parts.append("=\(fmt(p.ints.keys.first!))") }
            else if p.ints.count <= 4 {
                parts.append("{" + p.ints.sorted { $0.value > $1.value }.map { "\(fmt($0.key))×\($0.value)" }.joined(separator: " ") + "}")
            } else {
                let top = p.ints.sorted { $0.value > $1.value }.prefix(2).map { fmt($0.key) }.joined(separator: ",")
                parts.append("int(\(p.ints.count)d; top \(top))")
            }
        }
        return parts.joined(separator: " + ")
    }

    /// Pasangan panggilan berurutan (a lalu b) beserta peluang bersyarat.
    public static func bigrams(_ scripts: [(name: String, file: ScriptFile)], minCount: Int = 200)
        -> [(a: Int, b: Int, count: Int, pGivenA: Double, pGivenB: Double)] {
        var pair: [Int: Int] = [:], first: [Int: Int] = [:], second: [Int: Int] = [:]
        for (_, f) in scripts {
            let cs = f.calls()
            for (x, y) in zip(cs, cs.dropFirst()) {
                pair[x.function << 16 | y.function, default: 0] += 1
                first[x.function, default: 0] += 1; second[y.function, default: 0] += 1
            }
        }
        return pair.filter { $0.value >= minCount }.map { k, v in
            let a = k >> 16, b = k & 0xFFFF
            return (a, b, v, Double(v) / Double(first[a]!), Double(v) / Double(second[b]!))
        }.sorted { $0.count > $1.count }
    }
}
