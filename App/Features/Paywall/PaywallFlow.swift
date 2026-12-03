import SwiftUI
import StoreKit
import MiloCore

/// Mandatory paywall. Trying to dismiss shows the one-time downsell once; there's no path into the app
/// without an entitlement (DEBUG builds have `-MiloSkipPaywall` / a Debug toggle).
struct PaywallFlow: View {
    enum Context { case gate }
    var context: Context = .gate

    @Environment(EntitlementManager.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.openURL) private var openURL

    @State private var selectedID = Brand.ProductID.annual
    @State private var showDownsell = false
    @State private var trialEligible = true

    private var annual: Product? { store.product(Brand.ProductID.annual) }
    private var monthly: Product? { store.product(Brand.ProductID.monthly) }
    private var selected: Product? { store.product(selectedID) }
    private var isTrial: Bool { selectedID == Brand.ProductID.annual && trialEligible && annual?.subscription?.introductoryOffer?.paymentMode == .freeTrial }

    var body: some View {
        ZStack {
            OrbGlowBackground()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Button("Restore") { Task { await store.restore() } }
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                        .frame(minHeight: 44)
                    Spacer()
                    if !settings.downsellShown {
                        Button {
                            settings.downsellShown = true
                            showDownsell = true
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.inkTertiary)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Close"))
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.l) {
                        HStack(spacing: Space.s) {
                            MiloView(mood: .happy, size: 86)
                            Text("Your plan is ready.\nLet's begin, \(settings.displayName).")
                                .font(MiloType.displayL)
                                .foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        timeline
                    }
                    .padding(.top, Space.s)
                }
                .scrollIndicators(.hidden)
                VStack(spacing: Space.s) {
                    planCard(id: Brand.ProductID.annual, title: "Annual",
                             subtitle: trialEligible ? Text("7 days free") : Text("Best value"),
                             price: annual.map { Text(verbatim: EntitlementManager.priceLine($0)) } ?? Text(verbatim: "€29.99/year"),
                             secondary: annual.flatMap { EntitlementManager.monthlyEquivalent($0) }.map { Text("≈ \($0)/month") },
                             badge: "Most popular")
                    planCard(id: Brand.ProductID.monthly, title: "Monthly", subtitle: Text("No trial"),
                             price: monthly.map { Text(verbatim: EntitlementManager.priceLine($0)) } ?? Text(verbatim: "€4.99/month"),
                             secondary: nil, badge: nil)
                    if isTrial {
                        Label("No payment due now", systemImage: "checkmark")
                            .font(MiloType.caption)
                            .foregroundStyle(Palette.inkSecondary)
                            .padding(.top, Space.xxs)
                    }
                    Button { purchase() } label: {
                        if store.purchaseInFlight {
                            ProgressView().tint(.white)
                        } else {
                            Text(isTrial ? "Start my free week" : "Continue")
                        }
                    }
                    .buttonStyle(GlowButtonStyle())
                    .disabled(selected == nil || store.purchaseInFlight)
                    legal
                    if let error = store.errorMessage {
                        Text(error).font(MiloType.caption).foregroundStyle(Palette.danger).multilineTextAlignment(.center)
                    }
                }
                .padding(.bottom, Space.xs)
            }
            .padding(.horizontal, Space.margin)
        }
        .sheet(isPresented: $showDownsell) { DownsellSheet() }
        .task {
            if store.products.isEmpty { await store.loadProducts() }
            if let annual { trialEligible = await annual.subscription?.isEligibleForIntroOffer ?? true }
        }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 0) {
            timelineRow(icon: "checkmark", title: "Today", detail: "Full access: goals, focus hours, app blocking and your weekly review.", last: false)
            timelineRow(icon: "bell", title: "Day 5", detail: "I'll remind you before your trial ends.", last: false)
            timelineRow(icon: "sparkles", title: "Day 7", detail: "Billing starts. Cancel anytime before.", last: true)
        }
    }

    private func timelineRow(icon: String, title: LocalizedStringKey, detail: LocalizedStringKey, last: Bool) -> some View {
        HStack(alignment: .top, spacing: Space.m) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ColorKey.mint.text)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(ColorKey.mint.background))
                if !last { Rectangle().fill(Palette.primaryB.opacity(0.35)).frame(width: 2, height: 26) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(MiloType.headline).foregroundStyle(Palette.ink)
                Text(detail).font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.top, 3)
        }
    }

    private func planCard(id: String, title: LocalizedStringKey, subtitle: Text, price: Text, secondary: Text?, badge: LocalizedStringKey?) -> some View {
        let isSelected = selectedID == id
        return Button {
            withAnimation(Motion.chip) { selectedID = id }
            Haptics.selection()
        } label: {
            HStack(spacing: Space.s) {
                Circle()
                    .strokeBorder(isSelected ? Palette.primaryB : Palette.inkTertiary, lineWidth: isSelected ? 7 : 1.6)
                    .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(MiloType.headline).foregroundStyle(Palette.ink)
                    subtitle.font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    price.font(MiloType.headline).foregroundStyle(Palette.ink)
                    if let secondary { secondary.font(MiloType.caption).foregroundStyle(Palette.inkSecondary) }
                }
            }
            .padding(.horizontal, Space.m)
            .frame(minHeight: 68)
            .glassBackground(radius: Radius.row)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                    .strokeBorder(isSelected ? Palette.primaryB : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.onInk)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(Palette.on))
                        .offset(x: -14, y: -11)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var legal: some View {
        VStack(spacing: 4) {
            Group {
                if isTrial, let annual {
                    Text("7-day free trial, then \(EntitlementManager.priceLine(annual)). Auto-renews until cancelled in Settings › Apple Account › Subscriptions.")
                } else if let selected {
                    Text("\(EntitlementManager.priceLine(selected)). Auto-renews until cancelled in Settings › Apple Account › Subscriptions.")
                }
            }
            .multilineTextAlignment(.center)
            HStack(spacing: Space.m) {
                Button("Terms") { openURL(Brand.termsURL) }
                Button("Privacy") { openURL(Brand.privacyURL) }
            }
        }
        .font(.system(size: 11, weight: .regular))
        .foregroundStyle(Palette.inkSecondary)
        .frame(maxWidth: .infinity)
    }

    private func purchase() {
        guard let selected else { return }
        Task { await store.purchase(selected) }
    }
}

/// "Not ready for a year?" — monthly or the one-time annual offer (40% off the first year). Shown once.
struct DownsellSheet: View {
    @Environment(EntitlementManager.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID = Brand.ProductID.annualOffer

    private var offer: Product? { store.product(Brand.ProductID.annualOffer) }
    private var monthly: Product? { store.product(Brand.ProductID.monthly) }

    var body: some View {
        VStack(spacing: Space.m) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.inkTertiary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
            }
            MiloView(mood: .curious, size: 84).padding(.top, -Space.l)
            Text("Not ready for a year?").font(MiloType.displayL).foregroundStyle(Palette.ink)
            Text("A one-time offer, just this once.").font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
            option(id: Brand.ProductID.annualOffer, title: "Annual · first year",
                   detail: offerDetail, badge: "40% off")
            option(id: Brand.ProductID.monthly, title: "Monthly",
                   detail: monthly.map { Text(verbatim: EntitlementManager.priceLine($0)) } ?? Text(verbatim: "€4.99/month"), badge: nil)
            Button {
                guard let product = store.product(selectedID) else { return }
                Task {
                    if await store.purchase(product) { dismiss() }
                }
            } label: {
                if store.purchaseInFlight { ProgressView().tint(.white) } else { Text("Claim offer") }
            }
            .buttonStyle(GlowButtonStyle())
            legalLine
                .font(.system(size: 11))
                .foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Space.margin)
        .padding(.bottom, Space.m)
        .miloSheet([.large])
    }

    private var legalLine: Text {
        selectedID == Brand.ProductID.annualOffer ? offerLegal : monthlyLegal
    }

    private var offerDetail: Text {
        if let offer, let intro = offer.subscription?.introductoryOffer {
            return Text("\(intro.displayPrice) the first year, then \(EntitlementManager.priceLine(offer))")
        }
        return Text(verbatim: "€17.99 the first year, then €29.99/year")
    }

    private var offerLegal: Text {
        if let offer, let intro = offer.subscription?.introductoryOffer {
            return Text("\(intro.displayPrice) for the first year, then \(EntitlementManager.priceLine(offer)). Auto-renews until cancelled.")
        }
        return Text("Auto-renews until cancelled.")
    }

    private var monthlyLegal: Text {
        if let monthly { return Text("\(EntitlementManager.priceLine(monthly)). Auto-renews until cancelled.") }
        return Text("Auto-renews until cancelled.")
    }

    private func option(id: String, title: LocalizedStringKey, detail: Text, badge: LocalizedStringKey?) -> some View {
        let isSelected = selectedID == id
        return Button { withAnimation(Motion.chip) { selectedID = id } } label: {
            HStack(spacing: Space.s) {
                Circle()
                    .strokeBorder(isSelected ? Palette.primaryB : Palette.inkTertiary, lineWidth: isSelected ? 7 : 1.6)
                    .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(MiloType.headline).foregroundStyle(Palette.ink)
                    detail.font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                }
                Spacer()
            }
            .padding(.horizontal, Space.m)
            .frame(minHeight: 68)
            .glassBackground(radius: Radius.row)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.row, style: .continuous).strokeBorder(isSelected ? Palette.primaryB : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.onInk)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(ColorKey.peach.background))
                        .offset(x: -14, y: -11)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
