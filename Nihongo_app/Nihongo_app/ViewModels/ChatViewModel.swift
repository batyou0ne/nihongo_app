import Foundation
import Observation

@Observable
final class ChatViewModel {
    var messages: [ChatMessage] = []
    var isTyping = false
    var lastFailedText: String? = nil
    
    init() {
        // İlk mesajı (karşılama) otomatik ekleyelim
        messages.append(ChatMessage(text: "こんにちは！今日はどんな練習をしましょうか？ (Merhaba! Bugün ne tür bir pratik yapalım?)", isUser: false))
    }
    
    func sendMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        let userMsg = ChatMessage(text: trimmed, isUser: true)
        messages.append(userMsg)
        
        executeAIMessage(userText: trimmed)
    }
    
    func retryLastMessage() {
        guard let text = lastFailedText else { return }
        if let last = messages.last, last.isError {
            messages.removeLast()
        }
        executeAIMessage(userText: text)
    }
    
    private func executeAIMessage(userText: String) {
        lastFailedText = nil
        isTyping = true
        
        Task { @MainActor in
            do {
                let reply = try await AIService.shared.sendMessage(userText)
                self.isTyping = false
                // Kota sunucuda düşülür; yerel sayaç sunucunun bildirdiği kalan hakla eşitlenir.
                FeatureGate.shared.syncAIQuota(remaining: reply.remaining, limit: reply.limit)
                self.messages.append(ChatMessage(text: reply.text, isUser: false))
            } catch {
                self.isTyping = false
                if case AIError.quotaExceeded = error {
                    FeatureGate.shared.syncAIQuota(remaining: 0)
                } else {
                    // Hak dolduğunda tekrar denemenin anlamı yok; diğer hatalarda "tekrar dene" sunulur.
                    self.lastFailedText = userText
                }
                self.messages.append(ChatMessage(text: error.localizedDescription, isUser: false, isError: true))
            }
        }
    }
    
    func clearMessages() {
        AIService.shared.resetConversation()
        messages = [
            ChatMessage(text: "こんにちは！今日はどんな練習をしましょうか？ (Merhaba! Bugün ne tür bir pratik yapalım?)", isUser: false)
        ]
        lastFailedText = nil
    }
}
