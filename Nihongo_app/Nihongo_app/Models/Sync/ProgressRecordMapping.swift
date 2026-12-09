import Foundation

// MARK: - SwiftData modeli ↔ senkronizasyon kaydı dönüşümleri (plan madde 4)
//
// Her model için:
// - `syncRecord(updatedAt:)`: buluta gönderilecek kayıt.
// - `apply(_:)`: buluttan gelen (birleştirilmiş) kaydı modele yazar.
// - `init(record:)`: cihazda karşılığı olmayan kayıttan yeni model.
// - `naturalUpdatedAt`: değişiklik geçmişi bilinmediğinde (ilk eşitleme) kaydın
//   ne zaman değiştiğine dair en iyi tahmin.

nonisolated extension LearningItemProgress {
    func syncRecord(updatedAt: Date) -> ItemProgressRecord {
        ItemProgressRecord(
            itemID: itemID,
            kind: itemKind.rawValue,
            easeFactor: easeFactor,
            intervalDays: intervalDays,
            repetitionCount: repetitionCount,
            dueDate: SyncDate.safe(dueDate),
            lastReviewedDate: SyncDate.safe(lastReviewedDate),
            isLearned: isLearned,
            needsReview: needsReview,
            updatedAt: SyncDate.safe(updatedAt)
        )
    }

    var naturalUpdatedAt: Date { lastReviewedDate ?? SyncDate.unknown }

    /// Tanınmayan öğe türünde (ileride eklenmiş bir tür) `nil` döner.
    convenience init?(record: ItemProgressRecord) {
        guard let kind = LearnableItemKind(rawValue: record.kind) else { return nil }
        self.init(itemID: record.itemID, itemKind: kind)
        apply(record)
    }

    func apply(_ record: ItemProgressRecord) {
        if let kind = LearnableItemKind(rawValue: record.kind) { itemKind = kind }
        easeFactor = record.easeFactor
        intervalDays = record.intervalDays
        repetitionCount = record.repetitionCount
        dueDate = record.dueDate
        lastReviewedDate = record.lastReviewedDate
        isLearned = record.isLearned
        needsReview = record.needsReview
    }
}

nonisolated extension LearningSessionState {
    func syncRecord(updatedAt: Date) -> SessionStateRecord {
        SessionStateRecord(
            moduleType: moduleType,
            remainingItemIDs: remainingItemIDs,
            wrongItemIDs: wrongItemIDs,
            isCompleted: isCompleted,
            currentCardID: currentCardID,
            totalAnswerCount: totalAnswerCount,
            wrongAnswerCounts: wrongAnswerCounts,
            lastOpenedAt: SyncDate.safe(lastOpenedAt),
            updatedAt: SyncDate.safe(updatedAt)
        )
    }

    var naturalUpdatedAt: Date { lastOpenedAt }

    convenience init(record: SessionStateRecord) {
        self.init(moduleType: record.moduleType, remainingItemIDs: [])
        apply(record)
    }

    func apply(_ record: SessionStateRecord) {
        remainingItemIDs = record.remainingItemIDs
        wrongItemIDs = record.wrongItemIDs
        isCompleted = record.isCompleted
        currentCardID = record.currentCardID
        totalAnswerCount = record.totalAnswerCount
        wrongAnswerCounts = record.wrongAnswerCounts
        lastOpenedAt = record.lastOpenedAt
    }
}

nonisolated extension DailyActivity {
    func syncRecord(updatedAt: Date) -> DailyActivityRecord {
        DailyActivityRecord(
            dateString: dateString,
            xpEarned: xpEarned,
            itemsReviewed: itemsReviewed,
            timeSpentSeconds: timeSpentSeconds,
            updatedAt: SyncDate.safe(updatedAt)
        )
    }

    /// Günün sonu: aynı güne ait kayıtlar arasında sıralama yalnızca birleştirmede
    /// kullanılır ve günlük kayıt alan alan birleştiği için kesin olması gerekmez.
    var naturalUpdatedAt: Date { SyncDate.unknown }

    convenience init(record: DailyActivityRecord) {
        self.init()
        dateString = record.dateString
        apply(record)
    }

    func apply(_ record: DailyActivityRecord) {
        xpEarned = record.xpEarned
        itemsReviewed = record.itemsReviewed
        timeSpentSeconds = record.timeSpentSeconds
    }
}

nonisolated extension UserProgress {
    func syncRecord(updatedAt: Date) -> UserSummaryRecord {
        UserSummaryRecord(
            currentStreak: currentStreak,
            longestStreak: longestStreak,
            lastStudyDate: SyncDate.safe(lastStudyDate),
            totalItemsLearned: totalItemsLearned,
            totalXP: totalXP,
            createdAt: SyncDate.safe(createdAt),
            updatedAt: SyncDate.safe(updatedAt)
        )
    }

    var naturalUpdatedAt: Date { lastStudyDate ?? createdAt }

    convenience init(record: UserSummaryRecord) {
        self.init()
        apply(record)
    }

    func apply(_ record: UserSummaryRecord) {
        currentStreak = record.currentStreak
        longestStreak = record.longestStreak
        lastStudyDate = record.lastStudyDate
        totalItemsLearned = record.totalItemsLearned
        totalXP = record.totalXP
        createdAt = record.createdAt
    }
}

nonisolated extension UserLevelProgress {
    func syncRecord(updatedAt: Date) -> LevelProgressRecord {
        LevelProgressRecord(
            level: levelRaw,
            isUnlocked: isUnlocked,
            isCompleted: isCompleted,
            hasPassedGatewayExam: hasPassedGatewayExam,
            gatewayExamScore: gatewayExamScore,
            gatewayExamDate: SyncDate.safe(gatewayExamDate),
            isSkippedViaPlacement: isSkippedViaPlacement,
            completedParts: completedPartsDictionary,
            lastUpdated: SyncDate.safe(lastUpdated),
            updatedAt: SyncDate.safe(updatedAt)
        )
    }

    var naturalUpdatedAt: Date { lastUpdated }

    convenience init(record: LevelProgressRecord) {
        self.init(level: record.level)
        apply(record)
    }

    func apply(_ record: LevelProgressRecord) {
        isUnlocked = record.isUnlocked
        isCompleted = record.isCompleted
        hasPassedGatewayExam = record.hasPassedGatewayExam
        gatewayExamScore = record.gatewayExamScore
        gatewayExamDate = record.gatewayExamDate
        isSkippedViaPlacement = record.isSkippedViaPlacement
        lastUpdated = record.lastUpdated
        if let data = try? JSONEncoder().encode(record.completedParts),
           let json = String(data: data, encoding: .utf8) {
            completedPartsJSON = json
        }
    }

    private var completedPartsDictionary: [String: [Int]] {
        guard let data = completedPartsJSON.data(using: .utf8),
              let dict = try? JSONDecoder().decode([String: [Int]].self, from: data) else { return [:] }
        return dict
    }
}
