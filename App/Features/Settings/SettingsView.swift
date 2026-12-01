import SwiftUI
import SwiftData
import StoreKit
import MiloCore

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(EntitlementManager.self) private var entitlements
    @Environment(ScreenTime.self) private var screenTime
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Query(sort: \BlockSchedule.sortIndex) private var blocks: [BlockSchedule]

    @State private var showManage = false
    @State private var showAppLists = false
    @State private var confirmReplay = false
    @State private var showDebug = false
    @State private var morning = Date()

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SheetHeader(title: "Settings", onClose: { dismiss() })
                subscription

                OptionGroup(header: "Appearance") {
                    OptionRow(title: "Theme", systemImage: "circle.lefthalf.filled", color: .lavender) {
                        Menu {
                            Picker("Theme", selection: $settings.appearance) {
                                ForEach(AppSettings.Appearance.allCases) { Text($0.title).tag($0) }
                            }
                        } label: { ValueCapsule(text: Text(settings.appearance.title)) }
                    }
                    OptionRow(title: "Haptics", systemImage: "hand.tap", color: .peach) {
                        Toggle("Haptics", isOn: $settings.hapticsEnabled).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    OptionRow(title: "Week starts on", systemImage: "calendar", color: .sky) {
                        Menu {
                            Picker("Week starts on", selection: $settings.weekStart) {
                                Text("Region default").tag(WeekStart.system)
                                Text("Monday").tag(WeekStart.monday)
                                Text("Sunday").tag(WeekStart.sunday)
                                Text("Saturday").tag(WeekStart.saturday)
                            }
                        } label: { ValueCapsule(text: weekStartLabel) }
                    }
                }

                OptionGroup(header: "Focus defaults") {
                    OptionRow(title: "Duration", systemImage: "clock", color: .mint) {
                        Stepper(value: $settings.focusMinutes, in: 5...180, step: 5) {
                            ValueCapsule(text: Text(verbatim: DurationText.short(minutes: settings.focusMinutes)))
                        }
                        .fixedSize()
                    }
                    OptionRow(title: "Hard Mode by default", systemImage: "lock", color: .peach) {
                        Toggle("Hard Mode", isOn: $settings.focusHardMode).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    OptionRow(title: "Sound", systemImage: "waveform", color: .butter) {
                        Menu {
                            Picker("Sound", selection: $settings.focusSound) {
                                ForEach(FocusSound.available) { Text($0.title).tag($0) }
                            }
                        } label: { ValueCapsule(text: Text(settings.focusSound.title)) }
                    }
                }

                OptionGroup(header: "Apps") {
                    Button { showAppLists = true } label: {
                        OptionRow(title: "Distracting apps", systemImage: "apps.iphone", color: .lime) {
                            ValueCapsule(text: Text(verbatim: "\(SelectionVault.count(screenTime.distracting))"))
                        }
                    }
                    .buttonStyle(.plain)
                    Button { showAppLists = true } label: {
                        OptionRow(title: "Always allowed", systemImage: "checkmark.shield", color: .mint) {
                            ValueCapsule(text: Text(verbatim: "\(SelectionVault.count(screenTime.alwaysAllowed))"))
                        }
                    }
                    .buttonStyle(.plain)
                }

                OptionGroup(header: "Notifications") {
                    OptionRow(title: "Session end", systemImage: "bell", color: .lavender) {
                        Toggle("Session end", isOn: $settings.notifySessionEnd).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    OptionRow(title: "Block reminders", systemImage: "shield", color: .sky) {
                        Toggle("Block reminders", isOn: $settings.notifyBlocks).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    OptionRow(title: "Plan your day", systemImage: "sunrise", color: .peach, subtitle: "A gentle morning nudge") {
                        Toggle("Plan your day", isOn: $settings.notifyMorning).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    if settings.notifyMorning {
                        OptionRow(title: "Morning time", systemImage: "clock", color: .butter) {
                            DatePicker("Morning time", selection: $morning, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .tint(Palette.primaryB)
                        }
                    }
                    OptionRow(title: "Weekly review", systemImage: "sparkles", color: .lilac) {
                        Toggle("Weekly review", isOn: $settings.notifyWeekly).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                }

                OptionGroup(header: "Screen Time") {
                    OptionRow(title: "Permission", systemImage: "hourglass", color: .mint) {
                        if screenTime.isAuthorized {
                            ValueCapsule(text: Text(screenTime.service.isMock ? "Simulated" : "Connected"))
                        } else {
                            Button("Connect") { Task { _ = await screenTime.requestAuthorization() } }
                                .font(MiloType.chip)
                                .foregroundStyle(Palette.primaryA)
                        }
                    }
                    OptionRow(title: "Emergency unlock", systemImage: "lifepreserver", color: .rose, subtitle: "One per week, for Hard Mode") {
                        ValueCapsule(text: emergencyLabel)
                    }
                }
                if screenTime.wasRevoked { ReconnectCard() }

                OptionGroup(header: "About") {
                    Button { confirmReplay = true } label: {
                        OptionRow(title: "Replay onboarding", systemImage: "arrow.counterclockwise", color: .lavender) { EmptyView() }
                    }
                    .buttonStyle(.plain)
                    Button { openURL(Brand.termsURL) } label: {
                        OptionRow(title: "Terms", systemImage: "doc.text", color: .sky) { chevron }
                    }
                    .buttonStyle(.plain)
                    Button { openURL(Brand.privacyURL) } label: {
                        OptionRow(title: "Privacy", systemImage: "hand.raised", color: .mint) { chevron }
                    }
                    .buttonStyle(.plain)
                    OptionRow(title: "Version", systemImage: "info.circle", color: .butter) {
                        ValueCapsule(text: Text(verbatim: version))
                    }
                    #if DEBUG
                    Button { showDebug = true } label: {
                        OptionRow(title: "Debug menu", systemImage: "ladybug", color: .rose) { chevron }
                    }
                    .buttonStyle(.plain)
                    #endif
                }

                VStack(spacing: Space.xs) {
                    MiloView(mood: .wave, size: 64)
                    Text(verbatim: "\(Brand.appName) · \(String(localized: "Your productivity buddy"))")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, Space.s)
            }
            .padding(Space.margin)
        }
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .manageSubscriptionsSheet(isPresented: $showManage)
        .sheet(isPresented: $showAppLists) { BlocksListView() }
        #if DEBUG
        .sheet(isPresented: $showDebug) { DebugMenu() }
        #endif
        .confirmationDialog("Replay onboarding?", isPresented: $confirmReplay, titleVisibility: .visible) {
            Button("Replay") {
                dismiss()
                settings.onboardingComplete = false
            }
        } message: {
            Text("Your tasks and settings stay as they are.")
        }
        .onAppear {
            let t = settings.morningTime
            morning = Calendar.current.date(bySettingHour: t.hour, minute: t.minute, second: 0, of: Date()) ?? Date()
        }
        .onChange(of: morning) { _, d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            settings.morningMinutes = (c.hour ?? 8) * 60 + (c.minute ?? 30)
        }
        .onDisappear {
            NotificationService.shared.rescheduleRecurring(blocks: blocks)
            if settings.notifyMorning || settings.notifyWeekly || settings.notifyBlocks {
                Task { _ = await NotificationService.shared.requestAuthorization() }
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.inkTertiary)
    }

    private var subscription: some View {
        HStack(spacing: Space.s) {
            MiloView(mood: .happy, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(planTitle).font(MiloType.headline).foregroundStyle(Palette.ink)
                if let exp = entitlements.expirationDate {
                    Text(entitlements.isInTrial ? "Trial ends \(Text(exp, format: .dateTime.day().month()))" : "Renews \(Text(exp, format: .dateTime.day().month().year()))")
                        .font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                } else if !entitlements.isPro {
                    Text("Not subscribed").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                }
            }
            Spacer()
            VStack(spacing: 6) {
                Button("Manage") { showManage = true }
                    .font(MiloType.chip)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(Palette.chipFill))
                Button("Restore") { Task { await entitlements.restore() } }
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
        }
        .padding(Space.m)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            .fill(LinearGradient(colors: [ColorKey.mint.background, ColorKey.lavender.background], startPoint: .topLeading, endPoint: .bottomTrailing)))
    }

    private var planTitle: LocalizedStringKey {
        let id = entitlements.activeProductID ?? ""
        if id == Brand.ProductID.annual || id == Brand.ProductID.annualOffer { return "Milo Pro · Annual" }
        if id == Brand.ProductID.monthly { return "Milo Pro · Monthly" }
        return entitlements.debugBypass ? "Milo Pro · Debug" : "Milo Pro"
    }

    private var weekStartLabel: Text {
        switch settings.weekStart {
        case .system: return Text("Region default")
        case .monday: return Text("Monday")
        case .sunday: return Text("Sunday")
        case .saturday: return Text("Saturday")
        }
    }

    private var emergencyLabel: Text {
        let state = AppGroup.store.loadState()
        return state.canUseEmergencyUnlock(now: Date(), calendar: settings.calendar) ? Text("Available") : Text("Used this week")
    }

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(v) (\(b))"
    }
}
