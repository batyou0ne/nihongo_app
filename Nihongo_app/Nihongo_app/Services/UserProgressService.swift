import Foundation
import SwiftData
import os

/// Kullanıcının tek `UserProgress` kaydını (seri, XP) yönetir.
///
/// Kayıt veritabanı kurulunca `prepare(context:)` ile bir kez oluşturulur. Ekranlar kayıt
/// oluşturmaz; yazma gereken yerde `record(in:)` ile bu servisten alır. Eski sürümlerde ana
/// ekran kaydı render sırasında oluşturduğu için birden fazla kayıt birikebiliyordu
/// (plan madde 6); `prepare` bunları eşitlemedeki kuralla (`ProgressMerge`) tek kayda indirir.
@MainActor
final class UserProgressService {
    static let shared = UserProgressService()

    private let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "UserProgress")

    private init() {}

    /// Veritabanı açıldığında bir kez çağrılır: kayıt yoksa oluşturur, çiftse birleştirir ve kaydeder.
    func prepare(context: ModelContext) {
        guard record(in: context) != nil else { return }
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                logger.error("İlerleme kaydı kaydedilemedi: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Tek kaydı döndürür. Yoksa oluşturur, birden fazlaysa birleştirir. Kaydetmeyi çağırana bırakır.
    /// Veritabanı okunamazsa `nil` döner; bu durumda kör yazma yapılmaz.
    @discardableResult
    func record(in context: ModelContext) -> UserProgress? {
        let records: [UserProgress]
        do {
            records = try context.fetch(FetchDescriptor<UserProgress>(sortBy: [SortDescriptor(\.createdAt)]))
        } catch {
            logger.error("İlerleme kaydı okunamadı: \(String(describing: error), privacy: .public)")
            return nil
        }

        guard let keeper = records.first else {
            let created = UserProgress()
            context.insert(created)
            return created
        }
        guard records.count > 1 else { return keeper }

        let summaries = records.map { $0.syncRecord(updatedAt: $0.naturalUpdatedAt) }
        let merged = summaries.dropFirst().reduce(summaries[0]) { ProgressMerge.merge($0, $1) }
        keeper.apply(merged)
        for duplicate in records.dropFirst() {
            context.delete(duplicate)
        }
        logger.notice("Çift ilerleme kaydı birleştirildi: \(records.count, privacy: .public) → 1")
        return keeper
    }
}
