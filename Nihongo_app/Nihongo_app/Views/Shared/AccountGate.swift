import SwiftUI

// MARK: - Hesap kapısı (plan madde 3)
//
// Hesapsız kullanıcı uygulamada gezinebilir; ilerleme yazan ya da sunucu kullanan her
// işlem için giriş zorunludur. Giriş ekranı, kapının bulunduğu yerde yerel bir `sheet`
// ile açılır: zaten açık bir sayfanın (ör. hikaye okuyucu) içinden de çalışsın diye
// uygulama kökünde tek bir sayfa kullanılmaz.
//
// Giriş tamamlanınca uygulama hesabın veritabanıyla baştan kurulur (`NihongoApp`),
// kullanıcı aynı sekmede kaldığı listeye döner.

/// Hesap isteyen bir ekranı sarar. Hesap yoksa ekran yerine giriş çağrısı gösterir
/// ve giriş ekranını kendiliğinden açar.
///
/// `NavigationLink` hedeflerinde kullanılır:
/// ```swift
/// NavigationLink { AccountRequiredView { FlashcardSessionView(...) } } label: { ... }
/// ```
struct AccountRequiredView<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @State private var isSignInPresented = false
    @State private var hasPrompted = false

    var body: some View {
        if AuthService.shared.hasAccount {
            content()
        } else {
            AccountRequiredPrompt { isSignInPresented = true }
                .sheet(isPresented: $isSignInPresented) { SignInView() }
                .onAppear {
                    // Geri dönüp tekrar gelindiğinde sayfa her seferinde zorla açılmasın.
                    guard !hasPrompted else { return }
                    hasPrompted = true
                    isSignInPresented = true
                }
        }
    }
}

/// Hesap varsa işlemi yapar, yoksa giriş ekranını açar.
/// Sayfa açan ya da ilerleme yazan butonlarda kullanılır; `buttonStyle` dışarıdan verilebilir.
struct AccountGatedButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var isSignInPresented = false

    var body: some View {
        Button {
            if AuthService.shared.hasAccount {
                action()
            } else {
                isSignInPresented = true
            }
        } label: {
            label()
        }
        .sheet(isPresented: $isSignInPresented) { SignInView() }
    }
}

/// Hesap isteyen ekranın yerine gösterilen açıklama.
struct AccountRequiredPrompt: View {
    let onSignIn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)

            Text(L10n.accountRequiredTitle)
                .font(Theme.display(28))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(L10n.accountRequiredMessage)
                .font(.body)
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            Button(L10n.accountRequiredButton, action: onSignIn)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(Theme.paper)
    }
}

#Preview("Giriş çağrısı") {
    AccountRequiredPrompt {}
}
