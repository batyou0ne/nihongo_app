import SwiftUI
import FirebaseAuth

/// Hesap ekranı: kullanıcının kişisel bilgilerini ve çıkış seçeneğini gösterir.
/// Giriş yapılmışken profil butonuna basıldığında SignInView yerine bu açılır.
/// (Hesap silme, account-management aşamasında eklenecek.)
struct AccountView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isSignOutConfirmationPresented = false
    @State private var isSigningOut = false

    @State private var isDailyReminderEnabled: Bool = UserDefaults.standard.bool(forKey: "isDailyReminderEnabled")
    @State private var reminderTime: Date = {
        let savedTime = UserDefaults.standard.double(forKey: "reminderTimeInterval")
        if savedTime > 0 {
            return Date(timeIntervalSince1970: savedTime)
        } else {
            var components = DateComponents()
            components.hour = 20
            components.minute = 0
            return Calendar.current.date(from: components) ?? Date()
        }
    }()

    private var profile: UserProfile? {
        UserProfileService.shared.profile
    }

    /// Firestore profili varsa ad-soyad, yoksa (Google/Apple girişi gibi) Auth'taki isim/email.
    private var displayName: String {
        profile?.fullName ?? AuthService.shared.accountDescription
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.top, 24)
            .padding(.bottom, 28)

            Image(systemName: "person.crop.circle.fill.badge.checkmark")
                .font(.system(size: 44))
                .foregroundStyle(Theme.accent)
                .padding(.bottom, 12)

            Text(L10n.accountTitle)
                .themeFont(.pageTitle)
                .foregroundStyle(Theme.ink)
                .padding(.bottom, 24)

            VStack(alignment: .leading, spacing: 10) {
                Text(displayName)
                    .themeFont(.sectionTitle)
                    .foregroundStyle(Theme.ink)

                if let email = AuthService.shared.currentUser?.email {
                    Text(email)
                        .font(.system(size: 16))
                        .foregroundStyle(Theme.secondaryInk)
                }

                if let age = profile?.age {
                    Text(L10n.ageLabel(age))
                        .font(.system(size: 16))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            .padding(.bottom, 24)

            Text(L10n.accountSyncInfo)
                .font(.footnote)
                .foregroundStyle(Theme.secondaryInk)
                .padding(.bottom, 12)

            SyncStatusRow(status: ProgressSyncService.shared.status) {
                ProgressSyncService.shared.requestSync()
            }
            .padding(.bottom, 24)

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.languageSettingsTitle)
                    .themeFont(.sectionTitle)
                    .foregroundStyle(Theme.ink)

                Text(L10n.languageSettingsSubtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryInk)

                Picker("", selection: Bindable(LanguageManager.shared).current) {
                    ForEach(LanguageManager.AppLanguage.allCases) { lang in
                        Text("\(lang.flag) \(lang.displayName)").tag(lang)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.top, 8)
            }
            .padding(.bottom, 24)
            
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.notificationsTitle)
                    .themeFont(.sectionTitle)
                    .foregroundStyle(Theme.ink)
                
                Toggle(L10n.dailyReminderToggle, isOn: $isDailyReminderEnabled)
                    .tint(Theme.accent)
                    .onChange(of: isDailyReminderEnabled) { _, newValue in
                        UserDefaults.standard.set(newValue, forKey: "isDailyReminderEnabled")
                        if newValue {
                            let components = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
                            NotificationManager.shared.scheduleDailyReminder(hour: components.hour ?? 20, minute: components.minute ?? 0)
                        } else {
                            NotificationManager.shared.cancelDailyReminder()
                        }
                    }
                
                if isDailyReminderEnabled {
                    DatePicker(L10n.reminderTimeLabel, selection: $reminderTime, displayedComponents: .hourAndMinute)
                        .tint(Theme.accent)
                        .padding(.top, 4)
                        .onChange(of: reminderTime) { _, newValue in
                            UserDefaults.standard.set(newValue.timeIntervalSince1970, forKey: "reminderTimeInterval")
                            let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                            NotificationManager.shared.scheduleDailyReminder(hour: components.hour ?? 20, minute: components.minute ?? 0)
                        }
                }
            }
            .padding(.bottom, 32)

            Button(L10n.signOutButton) {
                isSignOutConfirmationPresented = true
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isSigningOut)
            .alert(L10n.signOutConfirmTitle, isPresented: $isSignOutConfirmationPresented) {
                Button(L10n.signOutButton, role: .destructive) {
                    isSigningOut = true
                    Task {
                        // Çıkıştan sonra bu hesaba yazılamaz; bekleyen ilerleme önce gönderilir.
                        await ProgressSyncService.shared.flushBeforeSignOut()
                        AuthService.shared.signOut()
                        UserProfileService.shared.clear()
                        dismiss()
                    }
                }
                Button(L10n.cancel, role: .cancel) {}
            } message: {
                Text(L10n.signOutConfirmMessage)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .background(Theme.paper)
        .task {
            await UserProfileService.shared.loadIfNeeded()
        }
    }
}

#Preview {
    AccountView()
}
