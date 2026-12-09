import Foundation
import Security
import CryptoKit
import UIKit
import AuthenticationServices
import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import os

/// Firebase Auth işlemlerini yöneten servis.
///
/// Uygulamada anonim oturum yoktur (plan madde 3): hesap yokken kullanıcı yalnızca
/// gezinebilir, çalışmaya başlamak için giriş yapar (bkz. `AccountGate`).
@Observable
final class AuthService {
    static let shared = AuthService()

    /// O anki Firebase kullanıcısı; giriş yapılmamışsa `nil`.
    private(set) var currentUser: FirebaseAuth.User?

    /// Apple ile giriş akışı için üretilen nonce (replay saldırılarını önler).
    private var currentNonce: String?

    /// Firebase kayıtlı oturumu geri yükleyip ilk durumu bildirdi mi?
    /// `false` iken uygulama açılış ekranını gösterir.
    private(set) var isResolved = false

    /// Auth durumu değişikliklerini dinleyen handle (yaşam süresi boyunca tutulur).
    private var authStateListener: AuthStateDidChangeListenerHandle?

    private let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Auth")

    private init() {
        currentUser = Auth.auth().currentUser
        authStateListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard let self else { return }
            // Önceki sürümlerden kalan anonim oturum artık kullanılmıyor; kapatılır.
            if let user, user.isAnonymous {
                try? Auth.auth().signOut()
                return // signOut, dinleyiciyi `nil` kullanıcıyla tekrar çağırır.
            }
            self.currentUser = user
            self.isResolved = true
        }
    }

    /// Kullanıcı Apple kimliğiyle hesap bağlamış mı?
    var isLinkedToApple: Bool {
        currentUser?.providerData.contains { $0.providerID == "apple.com" } ?? false
    }

    /// Kullanıcı giriş yapmış mı (Apple, Google veya email — fark etmez)?
    var hasAccount: Bool {
        accountUID != nil
    }

    /// Giriş yapılmışsa hesabın kimliği; hesap yoksa `nil`.
    var accountUID: String? {
        guard let currentUser, !currentUser.isAnonymous else { return nil }
        return currentUser.uid
    }

    /// Hesap ekranında gösterilecek email/isim.
    var accountDescription: String {
        guard let user = currentUser else { return "" }
        return user.email
            ?? user.providerData.compactMap(\.email).first
            ?? user.displayName
            ?? "Bağlı hesap"
    }

    /// Bağlı giriş yöntemlerinin okunabilir adları (ör. ["Google", "Email/Şifre"]).
    var providerNames: [String] {
        (currentUser?.providerData ?? []).map { provider in
            switch provider.providerID {
            case "apple.com": return "Apple"
            case "google.com": return "Google"
            case "password": return "Email/Şifre"
            default: return provider.providerID
            }
        }
    }

    /// Oturumu kapatır; uygulama hesapsız gezinme moduna döner.
    func signOut() {
        do {
            try Auth.auth().signOut()
        } catch {
            logger.error("Çıkış yapılamadı: \(error.localizedDescription, privacy: .public)")
        }
        GIDSignIn.sharedInstance.signOut()
        currentUser = nil
    }

    // MARK: - Sign in with Apple

    /// `SignInWithAppleButton`'ın `onRequest` closure'ında çağrılır.
    func prepareAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = randomNonceString()
        currentNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(nonce)
    }

    /// `SignInWithAppleButton`'ın `onCompletion` sonucunu işler.
    ///
    /// Apple kimliğiyle giriş yapar; hesap yoksa Firebase onu oluşturur.
    /// - Returns: Kullanıcı akışı kendi iptal ettiyse `false`, giriş başarılıysa `true`.
    @discardableResult
    func handleAppleCompletion(_ result: Result<ASAuthorization, Error>) async throws -> Bool {
        switch result {
        case .failure(let error):
            // Kullanıcının kendi iptali hata sayılmaz.
            if let authError = error as? ASAuthorizationError, authError.code == .canceled {
                return false
            }
            throw error

        case .success(let authorization):
            // Nonce tek kullanımlık: sonuç ne olursa olsun bir sonraki istekte yenisi üretilir.
            defer { currentNonce = nil }
            guard
                let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let nonce = currentNonce,
                let tokenData = appleIDCredential.identityToken,
                let idToken = String(data: tokenData, encoding: .utf8)
            else {
                logger.error("Apple kimlik bilgisi eksik (token veya nonce yok)")
                throw AuthError.invalidCredential
            }

            let credential = OAuthProvider.appleCredential(
                withIDToken: idToken,
                rawNonce: nonce,
                fullName: appleIDCredential.fullName
            )
            try await signIn(with: credential)
            await saveAppleDisplayNameIfNeeded(appleIDCredential.fullName)
            return true
        }
    }

    /// Apple adı yalnızca ilk girişte verir; Firebase profilinde isim yoksa onu kaydeder.
    /// Kaydedilemezse giriş yine başarılı sayılır.
    private func saveAppleDisplayNameIfNeeded(_ fullName: PersonNameComponents?) async {
        guard
            let fullName,
            let user = Auth.auth().currentUser,
            (user.displayName ?? "").isEmpty
        else { return }
        let name = PersonNameComponentsFormatter().string(from: fullName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        let changeRequest = user.createProfileChangeRequest()
        changeRequest.displayName = name
        do {
            try await changeRequest.commitChanges()
            currentUser = Auth.auth().currentUser
        } catch {
            logger.error("Apple adı profile yazılamadı: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Google ile giriş

    /// Google giriş akışını başlatır ve Firebase'e giriş yapar.
    /// - Returns: Kullanıcı akışı kendi iptal ettiyse `false`, giriş başarılıysa `true`.
    @discardableResult
    func signInWithGoogle() async throws -> Bool {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthError.missingGoogleConfig
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        guard let rootViewController else {
            throw AuthError.missingGoogleConfig
        }

        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
        } catch let error as GIDSignInError where error.code == .canceled {
            return false // Kullanıcının kendi iptali hata sayılmaz.
        }

        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthError.invalidCredential
        }
        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
        try await signIn(with: credential)
        return true
    }

    /// Google giriş sayfasını sunmak için o anki kök view controller.
    private var rootViewController: UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .rootViewController
    }

    // MARK: - Ortak giriş

    private func signIn(with credential: AuthCredential) async throws {
        let result = try await Auth.auth().signIn(with: credential)
        currentUser = result.user
    }

    // MARK: - Email/şifre

    /// Email/şifre ile yeni hesap oluşturur ve giriş yapar.
    func signUp(email: String, password: String, displayName: String? = nil) async throws {
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        currentUser = result.user

        if let displayName, !displayName.isEmpty, let user = Auth.auth().currentUser {
            let changeRequest = user.createProfileChangeRequest()
            changeRequest.displayName = displayName
            try? await changeRequest.commitChanges()
        }
    }

    /// Var olan bir email/şifre hesabına giriş yapar.
    func signIn(email: String, password: String) async throws {
        let result = try await Auth.auth().signIn(withEmail: email, password: password)
        currentUser = result.user
    }

    /// Şifre sıfırlama maili gönderir.
    func sendPasswordReset(email: String) async throws {
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    /// Firebase Auth hatalarını kullanıcıya gösterilebilir Türkçe mesajlara çevirir.
    static func friendlyMessage(for error: Error) -> String {
        if let authError = error as? AuthError {
            return authError.errorDescription ?? "Bir hata oluştu."
        }
        // Apple yetkilendirme penceresinden gelen hatalar (iptal buraya hiç gelmez).
        if error is ASAuthorizationError {
            return L10n.appleSignInFailed
        }
        if AuthErrorCode(rawValue: (error as NSError).code) == .accountExistsWithDifferentCredential {
            return L10n.accountExistsWithDifferentProvider
        }
        let code = AuthErrorCode(rawValue: (error as NSError).code)
        switch code {
        case .invalidEmail:
            return "Geçersiz email adresi."
        case .emailAlreadyInUse, .credentialAlreadyInUse:
            return "Bu email zaten kayıtlı. Giriş yapmayı dene."
        case .weakPassword:
            return "Şifre en az 6 karakter olmalı."
        case .wrongPassword, .invalidCredential:
            return "Email veya şifre hatalı."
        case .userNotFound:
            return "Bu email ile bir hesap bulunamadı. Önce kayıt ol."
        case .networkError:
            return "İnternet bağlantını kontrol edip tekrar dene."
        case .tooManyRequests:
            return "Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene."
        case .operationNotAllowed:
            return "Bu giriş yöntemi Firebase Console'da etkin değil (Sign-in method sekmesinden açılmalı)."
        default:
            return error.localizedDescription
        }
    }

    enum AuthError: LocalizedError {
        case invalidCredential
        case missingGoogleConfig

        var errorDescription: String? {
            switch self {
            case .invalidCredential:
                return "Kimlik bilgileri doğrulanamadı. Lütfen tekrar deneyin."
            case .missingGoogleConfig:
                return "Google giriş yapılandırması bulunamadı."
            }
        }
    }

    // MARK: - Nonce yardımcıları

    /// Kriptografik olarak güvenli rastgele bir nonce üretir.
    private func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        var randomBytes = [UInt8](repeating: 0, count: length)
        let status = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        precondition(status == errSecSuccess, "Nonce üretilemedi: \(status)")
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        return String(randomBytes.map { charset[Int($0) % charset.count] })
    }

    /// Apple'a gönderilecek nonce'un SHA256 özeti (ham nonce Firebase'e gider).
    private func sha256(_ input: String) -> String {
        let hash = SHA256.hash(data: Data(input.utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}
