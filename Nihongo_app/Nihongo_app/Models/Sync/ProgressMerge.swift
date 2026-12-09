import Foundation

// MARK: - Birleştirme kuralları (plan madde 4)
//
// Aynı kayıt hem cihazda hem bulutta değişmişse ikisinden tek bir sonuç üretir.
// Kurallar yan etkisizdir, sıradan bağımsızdır (`merge(a, b) == merge(b, a)`) ve
// tekrar uygulanınca sonucu değiştirmez (`merge(x, x) == x`); böylece eşitleme
// yarıda kesilip yeniden çalışsa da aynı sonuca varılır.
//
// | Kayıt         | Kural                                                             |
// |---------------|-------------------------------------------------------------------|
// | Öğe ilerlemesi | En son değiştirilen kazanır (`updatedAt`).                        |
// | Oturum         | En son değiştirilen kazanır (`updatedAt`).                        |
// | Günlük etkinlik| Alan alan en büyüğü (aynı gün iki cihazda çalışıldıysa az sayar,   |
// |                | ama aynı değişiklik iki kez gelirse şişmez).                       |
// | Özet (seri/XP) | XP ve en uzun seri en büyüğü; güncel seri son çalışılan taraftan. |
// | Seviye         | Kazanımlar kaybolmaz: kilit/tamamlama "veya", skor en büyüğü,     |
// |                | tamamlanan bölümler birleşim.                                     |

enum ProgressMerge {

    // MARK: Son değişiklik kazanır

    nonisolated static func merge(_ a: ItemProgressRecord, _ b: ItemProgressRecord) -> ItemProgressRecord {
        if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt ? a : b }
        // Aynı anda değiştiyse (nadir): daha çok tekrar edilmiş olan, o da eşitse sabit bir sıra.
        if a.repetitionCount != b.repetitionCount { return a.repetitionCount > b.repetitionCount ? a : b }
        return tieBreak(a, b)
    }

    nonisolated static func merge(_ a: SessionStateRecord, _ b: SessionStateRecord) -> SessionStateRecord {
        if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt ? a : b }
        if a.totalAnswerCount != b.totalAnswerCount { return a.totalAnswerCount > b.totalAnswerCount ? a : b }
        return tieBreak(a, b)
    }

    // MARK: Alan alan birleştirme

    nonisolated static func merge(_ a: DailyActivityRecord, _ b: DailyActivityRecord) -> DailyActivityRecord {
        DailyActivityRecord(
            dateString: a.dateString,
            xpEarned: max(a.xpEarned, b.xpEarned),
            itemsReviewed: max(a.itemsReviewed, b.itemsReviewed),
            timeSpentSeconds: max(a.timeSpentSeconds, b.timeSpentSeconds),
            updatedAt: max(a.updatedAt, b.updatedAt),
            format: max(a.format, b.format)
        )
    }

    nonisolated static func merge(_ a: UserSummaryRecord, _ b: UserSummaryRecord) -> UserSummaryRecord {
        // Güncel seri, en son çalışılan taraftan gelir; aynı gün çalışıldıysa büyük olan.
        let streakSource: UserSummaryRecord
        switch (a.lastStudyDate, b.lastStudyDate) {
        case let (da?, db?) where !Calendar.current.isDate(da, inSameDayAs: db):
            streakSource = da > db ? a : b
        case (nil, _?):
            streakSource = b
        case (_?, nil):
            streakSource = a
        default:
            streakSource = a.currentStreak >= b.currentStreak ? a : b
        }
        let currentStreak = streakSource.currentStreak

        return UserSummaryRecord(
            currentStreak: currentStreak,
            longestStreak: max(a.longestStreak, b.longestStreak, currentStreak),
            lastStudyDate: maxDate(a.lastStudyDate, b.lastStudyDate),
            totalItemsLearned: max(a.totalItemsLearned, b.totalItemsLearned),
            totalXP: max(a.totalXP, b.totalXP),
            createdAt: min(a.createdAt, b.createdAt),
            updatedAt: max(a.updatedAt, b.updatedAt),
            format: max(a.format, b.format)
        )
    }

    nonisolated static func merge(_ a: LevelProgressRecord, _ b: LevelProgressRecord) -> LevelProgressRecord {
        // Sınav tarihi, skoru yüksek olan denemeye aittir.
        let examSource: LevelProgressRecord
        switch (a.gatewayExamScore, b.gatewayExamScore) {
        case let (sa?, sb?) where sa != sb: examSource = sa > sb ? a : b
        case (nil, _?): examSource = b
        case (_?, nil): examSource = a
        default: examSource = (a.gatewayExamDate ?? .distantFuture) <= (b.gatewayExamDate ?? .distantFuture) ? a : b
        }

        var parts = a.completedParts
        for (module, indices) in b.completedParts {
            parts[module] = Array(Set(parts[module, default: []]).union(indices)).sorted()
        }
        for (module, indices) in parts {
            parts[module] = Array(Set(indices)).sorted()
        }

        return LevelProgressRecord(
            level: a.level,
            isUnlocked: a.isUnlocked || b.isUnlocked,
            isCompleted: a.isCompleted || b.isCompleted,
            hasPassedGatewayExam: a.hasPassedGatewayExam || b.hasPassedGatewayExam,
            gatewayExamScore: examSource.gatewayExamScore,
            gatewayExamDate: examSource.gatewayExamDate,
            isSkippedViaPlacement: a.isSkippedViaPlacement || b.isSkippedViaPlacement,
            completedParts: parts,
            lastUpdated: max(a.lastUpdated, b.lastUpdated),
            updatedAt: max(a.updatedAt, b.updatedAt),
            format: max(a.format, b.format)
        )
    }

    // MARK: Yardımcılar

    nonisolated private static func maxDate(_ a: Date?, _ b: Date?) -> Date? {
        switch (a, b) {
        case let (a?, b?): return max(a, b)
        default: return a ?? b
        }
    }

    /// Her bakımdan eşit görünen iki kayıttan sıradan bağımsız olarak birini seçer.
    nonisolated private static func tieBreak<T: Encodable>(_ a: T, _ b: T) -> T {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let ka = (try? encoder.encode(a)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let kb = (try? encoder.encode(b)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        return ka >= kb ? a : b
    }
}
