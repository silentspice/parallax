//
//  UnlockOfferView.swift
//  Parallax
//
//  The unlock offer card (SSS-329), the same on iPad, Mac and Apple TV: what
//  the purchase includes, Buy with StoreKit's price, Restore Purchases and
//  Not Now. It is an overlay on the screen that opened it (the mission
//  list, a locked mission's briefing, the results), not a system sheet, so
//  it also works inside the Mac's sheets and Play menu card.
//
//  Its states and wording are in UnlockFlow.swift (UnlockOfferModel,
//  UnlockCopy). Also here: the list's header, and Restore in Settings.
//
//  Input: on Apple TV focus lands on Buy and Menu or B closes the card; on
//  the Mac Return buys and Escape closes; touch works on iPad. While the
//  card is up the pause menu stays shut (GameStateManager.unlockOfferIsOpen).
//

import SwiftUI

struct UnlockOfferCard: View {
    @StateObject private var model: UnlockOfferModel
    @EnvironmentObject private var gameStateManager: GameStateManager
    @FocusState private var focus: Field?

    /// Not Now, Escape, Menu: close and stay on the screen underneath.
    let onClose: () -> Void
    /// The unlock is owned: close and open the briefing.
    let onUnlocked: () -> Void

    private enum Field: Hashable { case buy, restore, notNow }

    init(source: UnlockOfferSource, onClose: @escaping () -> Void, onUnlocked: @escaping () -> Void) {
        _model = StateObject(wrappedValue: UnlockOfferModel(source: source))
        self.onClose = onClose
        self.onUnlocked = onUnlocked
    }

    /// With a model of the caller's own (tests, previews).
    init(model: UnlockOfferModel, onClose: @escaping () -> Void, onUnlocked: @escaping () -> Void) {
        _model = StateObject(wrappedValue: model)
        self.onClose = onClose
        self.onUnlocked = onUnlocked
    }

    #if os(tvOS)
    private let cardWidth: CGFloat = 1000
    private let spacing: CGFloat = 24
    #else
    private let cardWidth: CGFloat = 440
    private let spacing: CGFloat = 14
    #endif

    var body: some View {
        ZStack {
            BrandColors.navyDeep.opacity(0.8)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            ScrollView {
                card
                    .frame(maxWidth: cardWidth)
                    .padding()
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
        }
        .environment(\.colorScheme, .dark)
        .task {
            await model.appear()
            #if DEBUG
            // Screenshots: -openScreen offerbuy presses Buy once.
            if UnlockDebugLaunch.pressesBuy {
                UnlockDebugLaunch.pressesBuy = false
                await model.primaryAction()
            }
            #endif
        }
        .onAppear {
            gameStateManager.unlockOfferIsOpen = true
            focus = .buy
        }
        .onDisappear { gameStateManager.unlockOfferIsOpen = false }
        .onChange(of: model.phase) { old, new in
            if new == .done {
                onUnlocked()
            } else if new == .ready, old != .ready {
                // Buy was disabled while it loaded or worked; focus goes back to it.
                focus = .buy
            } else if new == .pending {
                focus = .notNow
            }
        }
        #if os(tvOS)
        .focusSection()
        .defaultFocus($focus, .buy)
        .onExitCommand(perform: close)
        #endif
        .accessibilityAddTraits(.isModal)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: spacing) {
            if model.source == .endOfIntermediate {
                Text(UnlockCopy.endOfIntermediateLead)
                    .font(.subheadline)
                    .foregroundColor(BrandColors.cyan)
            }
            Text(UnlockCopy.offerTitle)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(BrandColors.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(UnlockCopy.offerSummary)
                .font(.body)
                .foregroundColor(BrandColors.white)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: spacing / 2) {
                ForEach(UnlockCopy.offerPoints, id: \.self) { point in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundColor(BrandColors.cyan)
                            .accessibilityHidden(true)
                        Text(point)
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            status

            buttons
                .padding(.top, 4)
        }
        .padding(.vertical, 10)
        .cockpitCard(verticalPadding: 16)
    }

    /// What it is doing, or why the last try failed.
    @ViewBuilder
    private var status: some View {
        if let progress = model.progressText {
            HStack(spacing: 10) {
                ProgressView()
                    #if os(macOS)
                    .controlSize(.small)
                    #endif
                Text(progress)
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
        } else if let message = model.message {
            Text(message)
                .font(.callout)
                .foregroundColor(model.phase == .pending ? BrandColors.cyan : BrandColors.gold)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var buttons: some View {
        VStack(spacing: spacing * 0.75) {
            if model.phase != .pending {
                Button {
                    Task { await model.primaryAction() }
                } label: {
                    wide(model.buyTitle).font(.headline)
                }
                .focused($focus, equals: .buy)
                .disabled(!model.primaryEnabled)
                #if !os(tvOS)
                .buttonStyle(.borderedProminent)
                .tint(BrandColors.cyan)
                .keyboardShortcut(.defaultAction)   // Return buys
                #endif
            }

            Button {
                Task { await model.restore() }
            } label: {
                wide(UnlockCopy.restore)
            }
            .focused($focus, equals: .restore)
            .disabled(!model.canRestore)
            #if !os(tvOS)
            .buttonStyle(.bordered)
            #endif

            Button(action: close) {
                wide(model.phase == .pending ? UnlockCopy.close : UnlockCopy.notNow)
            }
            .focused($focus, equals: .notNow)
            .disabled(!model.canDismiss)
            #if !os(tvOS)
            .buttonStyle(.bordered)
            .keyboardShortcut(.cancelAction)   // Escape closes
            #endif
        }
        #if !os(tvOS)
        .controlSize(.large)
        #endif
        .frame(maxWidth: .infinity)
    }

    private func wide(_ title: String) -> some View {
        #if os(tvOS)
        Text(title).frame(minWidth: 520)
        #else
        Text(title).frame(maxWidth: .infinity)
        #endif
    }

    private func close() {
        guard model.canDismiss else { return }
        onClose()
    }
}

// MARK: - Putting the card over a screen

private struct UnlockOfferPresenter: ViewModifier {
    @Binding var source: UnlockOfferSource?
    let onClosed: () -> Void
    @EnvironmentObject private var catalog: MissionCatalog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            // Behind the open card nothing takes focus, keys or clicks.
            .disabled(source != nil)
            .accessibilityHidden(source != nil)
            .overlay {
                if let open = source {
                    UnlockOfferCard(source: open, onClose: {
                        dismiss()
                        onClosed()
                    }, onUnlocked: {
                        dismiss()
                        catalog.openBriefingAfterUnlock()
                    })
                    .transition(.opacity)
                }
            }
    }

    private func dismiss() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { source = nil }
    }
}

extension View {
    /// Shows the unlock offer over this screen while `source` is set. After
    /// Not Now, `onClosed` puts focus back where it was (Apple TV). After a
    /// purchase or restore the briefing opens instead.
    func unlockOffer(_ source: Binding<UnlockOfferSource?>, onClosed: @escaping () -> Void = {}) -> some View {
        modifier(UnlockOfferPresenter(source: source, onClosed: onClosed))
    }
}

// MARK: - The mission list's header

/// Sits above the first paid mission until the unlock is bought: says the missions
/// below come with one purchase, and opens the offer. No price here, so
/// screenshots of the list never show one.
struct UnlockListHeader: View {
    let count: Int
    let unlock: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(UnlockCopy.listHeaderTitle)
                    .font(.headline)
                    .foregroundColor(BrandColors.white)
                    .accessibilityAddTraits(.isHeader)
                Text(UnlockCopy.listHeaderDetail(count: count))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button(UnlockCopy.rowPill, action: unlock)
                #if !os(tvOS)
                .buttonStyle(.borderedProminent)
                .tint(BrandColors.cyan)
                #endif
        }
        .padding(.horizontal, 4)
        .padding(.top, 12)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Settings

/// Restore Purchases, in Settings on iPad and Apple TV and Preferences on
/// the Mac. Family members and reinstalls may need it.
struct UnlockSettingView: View {
    @StateObject private var model = UnlockSettingModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(UnlockCopy.settingsTitle)
                .font(.headline)
            Text(model.statusText)
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button(UnlockCopy.restore) {
                    Task { await model.restore() }
                }
                .disabled(model.isRestoring)
                if model.isRestoring {
                    ProgressView()
                        #if os(macOS)
                        .controlSize(.small)
                        #endif
                }
            }
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
