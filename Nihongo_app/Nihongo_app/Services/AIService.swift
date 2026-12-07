import Foundation
import FirebaseFunctions
import os

/// AI sohbetinde kullanıcıya gösterilecek hatalar.
enum AIError: LocalizedError, Equatable {
    /// Günlük mesaj hakkı doldu (sunucu kararı).
    case quotaExceeded
    /// AI geçici olarak yanıt veremiyor veya bağlantı yok.
    case unavailable
    /// Oturum ya da App Check doğrulaması başarısız.
    case notAuthorized
    /// İstek sunucu tarafından reddedildi (ör. çok uzun mesaj).
    case invalidRequest(String)
    case unexpected

    var errorDescription: String? {
        switch self {
        case .quotaExceeded: return L10n.aiErrorQuotaExceeded
        case .unavailable: return L10n.aiErrorUnavailable
        case .notAuthorized: return L10n.aiErrorNotAuthorized
        case .invalidRequest(let message): return message
        case .unexpected: return L10n.aiErrorUnexpected
        }
    }
}

/// Sunucudan dönen başarılı yanıt.
struct AIReply {
    let text: String
    /// Bugün kalan mesaj hakkı (sunucunun sayacına göre).
    let remaining: Int
    let limit: Int
}

/// AI sohbet partneri. Gemini'ye doğrudan değil, Firebase Cloud Functions'taki
/// `chat` fonksiyonu üzerinden konuşur (bkz. `functions/src/index.ts`):
/// API anahtarı, sistem talimatı ve günlük kota sunucudadır.
@MainActor
final class AIService {
    static let shared = AIService()

    /// Sunucudaki fonksiyonla aynı bölge olmalı (`functions/src/index.ts` → `REGION`).
    private static let region = "europe-west1"
    /// Sunucunun kabul ettiği en fazla tur sayısı (`LIMITS.maxTurns`).
    private static let maxTurns = 20

    private struct Turn {
        let role: String // "user" | "model"
        let text: String
    }

    private var history: [Turn] = []
    private let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "AI")

    private lazy var chatFunction: HTTPSCallable = {
        // Sunucu `consumeAppCheckToken: true` kullandığı için tek kullanımlık jeton istenir.
        let options = HTTPSCallableOptions(requireLimitedUseAppCheckTokens: true)
        return Functions.functions(region: Self.region).httpsCallable("chat", options: options)
    }()

    private init() {}

    func sendMessage(_ userText: String) async throws -> AIReply {
        history.append(Turn(role: "user", text: userText))

        // Sunucu en fazla `maxTurns` tur kabul ediyor; en eskileri at.
        // Gemini ilk turun kullanıcıya ait olmasını beklediği için baştaki model turu da atılır.
        var payload = Array(history.suffix(Self.maxTurns))
        if payload.first?.role == "model" { payload.removeFirst() }

        do {
            let result = try await chatFunction.call([
                "history": payload.map { ["role": $0.role, "text": $0.text] }
            ])
            guard let data = result.data as? [String: Any],
                  let text = data["reply"] as? String else {
                throw AIError.unexpected
            }
            let reply = AIReply(
                text: text,
                remaining: data["remaining"] as? Int ?? 0,
                limit: data["limit"] as? Int ?? 0
            )
            history.append(Turn(role: "model", text: text))
            return reply
        } catch {
            // Yanıt alınamadıysa kullanıcı mesajını geçmişten çıkar; tekrar denendiğinde yeniden eklenir.
            history.removeLast()
            throw Self.mapError(error, logger: logger)
        }
    }

    func resetConversation() {
        history.removeAll()
    }

    private static func mapError(_ error: Error, logger: Logger) -> AIError {
        if let aiError = error as? AIError { return aiError }

        let nsError = error as NSError
        guard nsError.domain == FunctionsErrorDomain,
              let code = FunctionsErrorCode(rawValue: nsError.code) else {
            logger.error("AI isteği başarısız: \(nsError.domain, privacy: .public) \(nsError.code)")
            return .unavailable
        }

        logger.error("AI fonksiyonu hata döndü: \(String(describing: code), privacy: .public)")
        switch code {
        case .resourceExhausted:
            return .quotaExceeded
        case .unavailable, .deadlineExceeded:
            return .unavailable
        case .unauthenticated, .permissionDenied:
            return .notAuthorized
        case .invalidArgument:
            return .invalidRequest(nsError.localizedDescription)
        default:
            return .unexpected
        }
    }
}
