import Foundation

/// Satu argumen panggilan. Bentuk di kode (terverifikasi, lihat docs §8.1):
///   (value:5) lalu (flag:0) — atau (flag:7) bila argumen terakhir — lalu slot tambahan opsional.
/// Satu kasus langka di charselect.bin memakai (1:44) sebagai flag string (func 0x45, 1 panggilan).
/// `flag == 1` berarti `value` adalah indeks string pool; `flag == 0` bilangan bulat biasa.
public struct ScriptArg: Equatable {
    public let value: UInt32
    public let flag: UInt32?
    public let extra: [ScriptSlot]   // slot di antara argumen ini dan berikutnya selain flag (ekspresi?) [?]
    public var isString: Bool { flag == 1 }
    public var signed: Int32 { Int32(bitPattern: value) }
}

public struct ScriptCall {
    /// Indeks slot opcode 29 yang mengeksekusi panggilan.
    public let slot: Int
    public let function: Int
    public let argc: Int
    public let args: [ScriptArg]
}

extension ScriptFile {
    /// Semua panggilan: `[push argumen] (flag):7 (argc<<16 | func):29`.
    public func calls() -> [ScriptCall] {
        var out: [ScriptCall] = []
        let prefix = ScriptFile.commonPrefixSlots
        var i = prefix + 1
        while i < slotCount {
            let s = slot(i)
            if s.tag == 29, slot(i - 1).tag == 7 {
                let argc = Int(s.value >> 16)
                // mundur dari penanda 7 sampai terkumpul argc slot opcode 5
                var collected: [ScriptSlot] = [slot(i - 1)]
                var j = i - 2, n5 = 0
                while j > prefix, n5 < argc {
                    let t = slot(j)
                    collected.append(t)
                    if t.tag == 5 { n5 += 1 }
                    j -= 1
                }
                collected.reverse()
                var args: [ScriptArg] = []
                var cur: (value: UInt32, flag: UInt32?, extra: [ScriptSlot])? = nil
                func flush() { if let c = cur { args.append(ScriptArg(value: c.value, flag: c.flag, extra: c.extra)) } }
                for t in collected {
                    if t.tag == 5 { flush(); cur = (t.value, nil, []) }
                    else if cur != nil {
                        if cur!.flag == nil, t.tag == 0 || t.tag == 7 || (t.tag == 44 && t.value <= 1) { cur!.flag = t.value } else { cur!.extra.append(t) }
                    }
                }
                flush()
                out.append(ScriptCall(slot: i, function: Int(s.value & 0xFFFF), argc: argc, args: args))
            }
            i += 1
        }
        return out
    }
}
