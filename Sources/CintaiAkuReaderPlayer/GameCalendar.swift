import Foundation

/// Hitungan hari-dalam-pekan `FUN_004542e0` (dipanggil `0x1a(bulan, hari)`): `(basis + hari − 1 + jumlah hari bulan-bulan sebelumnya) % 7`,
/// basis = `system.dat` kolom 63 (`DAT_0064a934`, di data ini 3), tabel bulan kabisat bila kolom 64 (`DAT_0064a938`) ≠ 0 (di data ini 0) [V kode].
/// Arti angka 0…6 (hari apa) tidak dipastikan; urutan nama hari di exe: Sunday…Saturday.
public enum GameCalendar {
    static let common = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    static let leap = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

    public static func weekday(month: Int, day: Int, baseWeekday: Int, leapYear: Bool) -> Int {
        let t = leapYear ? leap : common
        let before = t.prefix(max(0, min(12, month - 1))).reduce(0, +)
        return (((baseWeekday + day - 1 + before) % 7) + 7) % 7
    }

    /// `[bulan, hari, hari-dalam-pekan]`.
    public static func date(month: Int, day: Int, baseWeekday: Int, leapYear: Bool) -> [Int] {
        [month, day, weekday(month: month, day: day, baseWeekday: baseWeekday, leapYear: leapYear)]
    }
}
