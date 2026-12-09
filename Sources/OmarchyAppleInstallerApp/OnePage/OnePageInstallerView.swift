import AppKit
import OmarchyAppleInstallerTrustCore
import OmarchyInstallerUXCore
import SwiftUI

/// Modernized Omarchy installer view (`Antü Clean · Still`):
/// full-height tinted sidebar rail with numbered step badges and left-edge
/// accent indicator, centered calm stage, solid gridless auto-cycling TTFX
/// wordmark that glides smoothly beneath the header on steps 2+, unified
/// single-row macOS titlebar with 6 theme dots and auto-detected 11-language
/// selector, and thin 36-block background download strip that collapses into a
/// tinted verified card in the sidebar footer.
///
/// The trust chain and session state machine remain untouched; only the
/// presentation is modernized.
struct OnePageInstallerView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(OmarchyThemeStore.self) private var themeStore
  @Environment(InstallerLocalizationStore.self) private var localization

  @State private var session: InstallerSession
  @State private var showsRecoveryRetryConfirmation = false
  @State private var host: HostDisplay?
  @State private var preparingShutdown = false
  @State private var shutdownFailure: String?
  @State private var simulationDownloadVerified = false
  @State private var simulationDownloadRun = 0

  let channel: ReleaseChannel?
  let onChannelAvailability: (Bool) -> Void
  let onSessionAvailable: (InstallerSession) -> Void

  init(
    environment: any InstallerEnvironment,
    channel: ReleaseChannel?,
    onChannelAvailability: @escaping (Bool) -> Void = { _ in },
    onSessionAvailable: @escaping (InstallerSession) -> Void = { _ in }
  ) {
    _session = State(
      initialValue: InstallerSession(
        environment: environment,
        allowsEncryption: InstallerBuildProfile.current.allowsEncryption
      ))
    self.channel = channel
    self.onChannelAvailability = onChannelAvailability
    self.onSessionAvailable = onSessionAvailable
  }

  /// Preserved for InstallerWindowPlacement calculations.
  static let minimumContentHeight: CGFloat = 400
  static let maximumContentHeight: CGFloat = 600

  private var palette: OmarchyPalette { themeStore.selected }
  private var strings: InstallerStrings { localization.strings }

  private var isImageVerified: Bool {
    if session.isSimulation {
      return simulationDownloadVerified && (session.modelSupported ?? true)
    }
    if case .verified = session.prefetchState {
      return true
    }
    return false
  }

  /// Whether the wordmark sits compactly below the titlebar (`true` for steps 2+
  /// and informational error/blocked views) or full hero size on the Check screen.
  private var isCompactWordmark: Bool {
    switch session.phase {
    case .inspecting, .welcome:
      return false
    default:
      return true
    }
  }

  private var isCredentialSheetOpen: Bool {
    session.credentialSheet.context != nil
  }

  var body: some View {
    HStack(spacing: 0) {
      sidebarRail
      rightWorkspace
    }
    .frame(minWidth: 780, idealWidth: 920, minHeight: 560, idealHeight: 600)
    .ignoresSafeArea(.container, edges: .top)
    .foregroundStyle(palette.text)
    .background(palette.window)
    .preferredColorScheme(palette.colorScheme)
    .environment(\.layoutDirection, localization.language.layoutDirection)
    .onChange(of: session.canChangeChannel, initial: true) { _, available in
      onChannelAvailability(available)
    }
    .task {
      onSessionAvailable(session)
      await recheck()
    }
    .onChange(of: channel) { _, _ in
      Task { await recheck() }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        session.refreshHelperStatus()
        localization.refreshFromSystemIfAutomatic()
      }
    }
    .onChange(of: session.phase, initial: true) { _, phase in
      remember(phase)
      if case .planPrepared = phase {
        session.continueToPlanReview()
      }
    }
    .sheet(isPresented: credentialSheetBinding) {
      if let context = session.credentialSheet.context {
        CredentialSheet(
          context: context,
          isSimulation: session.isSimulation,
          approvedSize: approvedSize,
          onCancel: { session.dismissCredentials() },
          onSubmit: { authorization in
            Task { await session.submit(authorization) }
          },
          onCheckHelper: { await session.checkWhetherHelperIsSwitchedOff() }
        )
        .preferredColorScheme(palette.colorScheme)
        .environment(\.layoutDirection, localization.language.layoutDirection)
      }
    }
    .sheet(isPresented: $showsRecoveryRetryConfirmation) {
      ConfirmationSheet(
        title: PlainLanguage.recoveryRetryConfirmationTitle,
        message: PlainLanguage.recoveryRetryConfirmationBody,
        action: PlainLanguage.recoveryRetryConfirmationAction,
        onConfirm: {
          showsRecoveryRetryConfirmation = false
          session.presentRecoveryRetryCredentials()
        },
        onCancel: { showsRecoveryRetryConfirmation = false }
      )
      .preferredColorScheme(palette.colorScheme)
    }
  }

  // MARK: Full-Height Sidebar Rail (200pt, numbered badges + left-edge accent bar)

  private struct RailStep: Identifiable {
    let id: Int
    let title: String
  }

  private var railSteps: [RailStep] {
    [
      RailStep(id: 0, title: strings.stepCheck),
      RailStep(id: 1, title: strings.stepDiskSplit),
      RailStep(id: 2, title: strings.stepAuthorize),
      RailStep(id: 3, title: strings.stepInstalling),
      RailStep(id: 4, title: strings.stepRecovery),
    ]
  }

  private var activeStepIndex: Int {
    switch session.phase {
    case .inspecting, .welcome, .unsupported, .existingInstallRefused, .preparingPlan,
      .planPrepared:
      return 0
    case .planReview:
      return 1
    case .awaitingInstall:
      return 2
    case .installing:
      return 3
    case .awaitingRecovery, .done:
      return 4
    case .failed:
      return session.hasExecutionStarted ? 3 : 0
    }
  }

  private var sidebarRail: some View {
    ZStack(alignment: .top) {
      WindowTitleBarDragArea()
        .frame(height: 44)

      VStack(alignment: .leading, spacing: 0) {
        // Reserve leading room behind native macOS traffic lights.
        Color.clear.frame(height: 54)

        VStack(alignment: .leading, spacing: 3) {
          ForEach(railSteps) { step in
            let isCurrent = step.id == activeStepIndex
            let isDone = step.id < activeStepIndex
            HStack(spacing: 10) {
              ZStack {
                RoundedRectangle(cornerRadius: 6)
                  .fill(
                    isCurrent
                      ? palette.accent
                      : isDone ? palette.accentSoft : Color.clear
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: 6)
                      .strokeBorder(
                        isCurrent
                          ? palette.accent
                          : isDone ? Color.clear : palette.borderStrong,
                        lineWidth: 1
                      )
                  )
                if isDone {
                  Image(systemName: "checkmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(palette.accent)
                } else {
                  Text("\(step.id + 1)")
                    .font(OmarchyTheme.mono(10.5, .semibold))
                    .foregroundStyle(isCurrent ? palette.accentText : palette.mutedText)
                }
              }
              .frame(width: 20, height: 20)

              Text(step.title)
                .font(.system(size: 13, weight: isCurrent ? .semibold : .medium))
                .foregroundStyle(
                  isCurrent ? palette.text : isDone ? palette.secondaryText : palette.mutedText
                )
                .lineLimit(1)

              Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
              RoundedRectangle(cornerRadius: 8)
                .fill(isCurrent ? palette.surface2 : Color.clear)
            )
            .overlay(alignment: .leading) {
              if isCurrent {
                RoundedRectangle(cornerRadius: 2)
                  .fill(palette.accent)
                  .frame(width: 2.5)
                  .padding(.vertical, 7)
                  .offset(x: -10)
                  .shadow(color: palette.accent.opacity(0.85), radius: 5)
              }
            }
          }
        }
        .padding(.horizontal, 10)

        Spacer(minLength: 16)

        // Quiet version footer + growing tinted verified card
        VStack(alignment: .leading, spacing: 0) {
          Text(sidebarVersionLine)
            .font(OmarchyTheme.mono(10.5))
            .foregroundStyle(palette.mutedText)
            .lineLimit(1)
            .padding(.horizontal, 10)

          if isImageVerified {
            HStack(spacing: 8) {
              ZStack {
                Circle()
                  .fill(palette.accent.opacity(0.2))
                  .frame(width: 15, height: 15)
                Image(systemName: "checkmark")
                  .font(.system(size: 8.5, weight: .bold))
                  .foregroundStyle(palette.accent)
              }
              Text(strings.omarchyImageVerifiedLabel)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accent)
                .lineLimit(1)
              Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
              RoundedRectangle(cornerRadius: 8)
                .fill(palette.card)
                .overlay(
                  RoundedRectangle(cornerRadius: 8)
                    .fill(palette.accent.opacity(0.09))
                )
            )
            .overlay(
              RoundedRectangle(cornerRadius: 8)
                .strokeBorder(palette.accent.opacity(0.32), lineWidth: 1)
            )
            .padding(.top, 9)
            .contentShape(Rectangle())
            .onTapGesture {
              guard session.isSimulation else { return }
              withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                simulationDownloadVerified = false
                simulationDownloadRun += 1
              }
            }
            .help(
              session.isSimulation
                ? "SHA-256 verified · Click to replay download"
                : "SHA-256 verified"
            )
            .transition(
              .move(edge: .bottom)
                .combined(with: .scale(scale: 0.92, anchor: .bottom))
                .combined(with: .opacity)
            )
          }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
        .animation(.spring(response: 0.46, dampingFraction: 0.84), value: isImageVerified)
      }
    }
    .frame(width: 200)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(palette.deep)
    .overlay(alignment: .trailing) {
      Rectangle()
        .fill(palette.border)
        .frame(width: 1)
    }
  }

  private var sidebarVersionLine: String {
    let ch = channel.map { PlainLanguage.badge(for: $0).lowercased() } ?? "local"
    if let version = InstallerVersion.current() {
      return "\(version) · \(ch)"
    }
    return session.isSimulation ? "sim · \(ch)" : "dev · \(ch)"
  }

  // MARK: Right Workspace (Unified Titlebar + Gliding Wordmark + Centered Stage + Thin Dock)

  private var rightWorkspace: some View {
    VStack(spacing: 0) {
      // Unified single-row titlebar (centered over right stage + 6 theme dots + globe menu)
      rightTitleBar

      // Centered calm stage with continuous solid TTFX wordmark gliding up below header on steps 2+
      ScrollView {
        VStack(spacing: 0) {
          Color.clear
            .frame(height: isCompactWordmark ? 10 : 56)

          OmarchyWordmark(palette: palette)
            .frame(width: 380)
            .scaleEffect(isCompactWordmark ? 0.58 : 1.0, anchor: .top)
            .frame(height: isCompactWordmark ? 54 : 90, alignment: .top)
            .padding(.bottom, isCompactWordmark ? 18 : 26)

          stageBody
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity)
        .animation(
          reduceMotion ? nil : .easeInOut(duration: 0.42),
          value: isCompactWordmark
        )
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .blur(radius: isCredentialSheetOpen ? 4 : 0)
      .opacity(isCredentialSheetOpen ? 0.6 : 1)
      .animation(.easeInOut(duration: 0.2), value: isCredentialSheetOpen)

      if !isImageVerified {
        AutoDownloadDock(
          palette: palette,
          strings: strings,
          prefetchState: session.prefetchState,
          isSimulation: session.isSimulation,
          hostSupported: session.modelSupported ?? true,
          onRetry: session.canRetryPrefetch ? { session.retryPrefetch() } : nil,
          onSimulationVerifiedChange: { verified in
            withAnimation(.spring(response: 0.46, dampingFraction: 0.84)) {
              simulationDownloadVerified = verified
            }
          }
        )
        .id(simulationDownloadRun)
        .transition(
          .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .scale(scale: 0.24, anchor: .bottomLeading)
              .combined(with: .move(edge: .bottom))
              .combined(with: .opacity)
          )
        )
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(palette.window)
  }

  private var rightTitleBar: some View {
    ZStack {
      WindowTitleBarDragArea()

      Text(strings.windowTitle)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(palette.mutedText)
        .lineLimit(1)
        .allowsHitTesting(false)

      HStack(spacing: 8) {
        Spacer(minLength: 8)

        // 6 split-tone theme dots
        HStack(spacing: 8) {
          ForEach(OmarchyPalette.allCases) { option in
            let active = option == palette
            Button {
              themeStore.select(option)
            } label: {
              ZStack {
                Circle()
                  .fill(
                    LinearGradient(
                      stops: [
                        .init(color: option.window, location: 0.5),
                        .init(color: option.accent, location: 0.5),
                      ],
                      startPoint: .topLeading,
                      endPoint: .bottomTrailing
                    )
                  )
                  .frame(width: 11, height: 11)
                  .overlay(
                    Circle()
                      .strokeBorder(palette.borderStrong, lineWidth: 0.75)
                  )
                if active {
                  Circle()
                    .strokeBorder(palette.mutedText, lineWidth: 1.25)
                    .frame(width: 16, height: 16)
                }
              }
              .frame(width: 16, height: 16)
              .opacity(active ? 1 : 0.62)
            }
            .buttonStyle(.plain)
            .help(option.displayName)
            .accessibilityLabel("\(option.displayName) theme")
          }
        }

        // Quiet globe language selector (defaults to macOS system language)
        Menu {
          Button {
            localization.useSystemLanguage()
          } label: {
            let mark = localization.isFollowingSystem ? "✓ " : ""
            let detected = InstallerLanguage.detectSystemLanguage()
            Text("\(mark)\(strings.systemLanguageAutoLabel) · \(detected.shortCode)")
          }
          Divider()
          ForEach(InstallerLanguage.allCases) { lang in
            Button {
              localization.select(lang)
            } label: {
              let suffix = lang.isRTL ? " (RTL)" : ""
              let mark =
                !localization.isFollowingSystem && lang == localization.language ? "✓ " : ""
              Text("\(mark)\(lang.shortCode) · \(lang.nativeName)\(suffix)")
            }
          }
        } label: {
          HStack(spacing: 4) {
            Image(systemName: "globe")
              .font(.system(size: 10))
            Text(localization.language.shortCode)
              .font(OmarchyTheme.mono(10, .medium))
          }
          .foregroundStyle(palette.mutedText)
          .padding(.horizontal, 6)
          .padding(.vertical, 3)
          .background(RoundedRectangle(cornerRadius: 5).fill(palette.surface2.opacity(0.65)))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Switch language")
      }
      .padding(.horizontal, 16)
    }
    .frame(height: 40)
    .environment(\.layoutDirection, .leftToRight)
  }

  // MARK: Centered Stage Body

  @ViewBuilder
  private var stageBody: some View {
    switch session.phase {
    case .inspecting:
      VStack(spacing: 16) {
        Text(PlainLanguage.inspectingHeadline)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(palette.text)
        OmarchyBlockProgressTrack(
          fraction: nil, blockCount: 36, palette: palette, blockHeight: 10, spacing: 3)
        Text(PlainLanguage.inspectingSubheadline)
          .font(.system(size: 13))
          .foregroundStyle(palette.secondaryText)
      }
      .multilineTextAlignment(.center)

    case .welcome:
      welcomeStage

    case .unsupported(let failure):
      messageStage(
        headline: failure.headline,
        detail: failure.plainDetail,
        remedy: failure.remedy,
        technical: failure.technicalDetail,
        isError: false
      ) {
        Button(strings.checkAgainAction) { Task { await recheck() } }
          .omarchySecondaryButton()
          .disabled(session.isBusy)
      }

    case .existingInstallRefused:
      if let handoff = pendingRecoveryHandoff {
        recoveryStage(handoff, showCancel: session.recoveryAccountDeferred)
      } else {
        existingInstallRefusedStage
      }

    case .preparingPlan(let update), .planPrepared(_, let update):
      let displayStage: AssetProgressUpdate.Stage =
        update.stage == .downloading ? .inspectingEngine : update.stage
      VStack(spacing: 16) {
        Text(PlainLanguage.preparingStageTitle(displayStage))
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(palette.text)
        OmarchyBlockProgressTrack(
          fraction: nil, blockCount: 36, palette: palette, blockHeight: 10, spacing: 3)
      }
      .multilineTextAlignment(.center)

    case .planReview(let plan, let acknowledged):
      VStack(spacing: 22) {
        Text(strings.splitHeadline)
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(palette.text)

        StillDiskSplitSection(
          plan: plan,
          editable: plan.isResizable,
          isBusy: session.isBusy,
          palette: palette,
          onSizeChosen: { bytes in
            session.setAcknowledged(false)
            Task { await session.replan(omarchyBytes: bytes) }
          },
          onEditingChange: { session.setSizeEditing($0) }
        )
        .id(session.planRevision)

        VStack(spacing: 14) {
          if session.allowsEncryption {
            Text(PlainLanguage.encryptionNote)
              .font(.system(size: 12.5))
              .foregroundStyle(palette.secondaryText)
              .multilineTextAlignment(.center)
              .fixedSize(horizontal: false, vertical: true)
          } else {
            Text("Private M3 test: Linux will be installed without disk encryption.")
              .font(.system(size: 12.5, weight: .medium))
              .foregroundStyle(palette.caution)
              .multilineTextAlignment(.center)
              .fixedSize(horizontal: false, vertical: true)
          }

          if let notice = session.allocationNotice {
            Text(notice)
              .font(.system(size: 12))
              .foregroundStyle(palette.caution)
              .multilineTextAlignment(.center)
              .fixedSize(horizontal: false, vertical: true)
          }

          acknowledgement(acknowledged, resizesMacOS: plan.fixedMacOSBytes == nil)

          if acknowledged, let hold = session.planInstallHold {
            Text(hold)
              .font(.system(size: 12))
              .foregroundStyle(palette.mutedText)
              .multilineTextAlignment(.center)
          }
        }

        Button(strings.installAction) {
          session.approve()
          if session.canStartInstallation {
            session.presentInstallCredentials()
          }
        }
        .omarchyPrimaryButton()
        .disabled(session.planInstallHold != nil)
        .keyboardShortcut(.defaultAction)
      }

    case .awaitingInstall(let plan, let helper, _):
      VStack(spacing: 22) {
        Text(strings.splitHeadline)
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(palette.text)

        StillDiskSplitSection(
          plan: plan, editable: false, isBusy: false, palette: palette, onSizeChosen: { _ in })

        if session.allowsEncryption {
          Text(PlainLanguage.encryptionNote)
            .font(.system(size: 12.5))
            .foregroundStyle(palette.secondaryText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        } else {
          Text("Private M3 test: Linux will be installed without disk encryption.")
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(palette.caution)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }

        if !helper.isReady {
          Text(PlainLanguage.helperNotInstalled)
            .font(.system(size: 12))
            .foregroundStyle(palette.caution)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }

        HStack(spacing: 10) {
          Button("Change size") { session.editPlan() }
            .omarchySecondaryButton()
            .disabled(!session.canEditPlan)
          Button(strings.installAction) { session.presentInstallCredentials() }
            .omarchyPrimaryButton()
            .disabled(!session.canStartInstallation)
            .keyboardShortcut(.defaultAction)
        }
      }

    case .installing(let progress):
      StillInstallSection(progress: progress, palette: palette)

    case .awaitingRecovery(let handoff):
      recoveryStage(handoff, showCancel: false)

    case .done(let completion):
      VStack(spacing: 18) {
        HStack(spacing: 8) {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 18))
            .foregroundStyle(palette.accent)
          Text(completion.headline)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(palette.text)
        }
        Text(completion.subheadline)
          .font(.system(size: 13.5))
          .foregroundStyle(palette.secondaryText)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        FactGrid(rows: completion.verified, labelWidth: 118)
          .padding(14)
          .background(RoundedRectangle(cornerRadius: 8).fill(palette.card))
        Button(strings.closeAction) { NSApplication.shared.terminate(nil) }
          .omarchySecondaryButton()
          .padding(.top, 4)
      }

    case .failed(let failure):
      messageStage(
        headline: failure.headline,
        detail: failure.plainDetail,
        remedy: failure.remedy,
        technical: failure.technicalDetail,
        isError: true
      ) {
        HStack(spacing: 10) {
          if session.canInspect {
            Button(strings.checkAgainAction) { Task { await recheck() } }
              .omarchySecondaryButton()
          }
          if failure.retryRecoveryAvailable {
            Button(PlainLanguage.retry) { showsRecoveryRetryConfirmation = true }
              .omarchyPrimaryButton()
              .disabled(!session.canRetryRecoveryAuthorization)
              .keyboardShortcut(.defaultAction)
          } else if failure.replanAvailable {
            Button(PlainLanguage.replanAction) {
              Task { await session.replanAfterEngineRefusal() }
            }
            .omarchyPrimaryButton()
            .disabled(session.isBusy)
            .keyboardShortcut(.defaultAction)
          } else if let url = failure.actionURL, let title = failure.actionTitle {
            Button(title) {
              if !session.isSimulation { NSWorkspace.shared.open(url) }
            }
            .disabled(session.isSimulation)
            .omarchyPrimaryButton()
            .keyboardShortcut(.defaultAction)
          }
        }
      }
    }
  }

  // MARK: Check Screen (Calm single-line summary + sentence + Continue)

  private var welcomeStage: some View {
    VStack(spacing: 0) {
      hostSummaryLine
        .padding(.top, 8)

      Text(strings.readySubtitle)
        .font(.system(size: 14.5))
        .foregroundStyle(palette.text)
        .multilineTextAlignment(.center)
        .lineSpacing(3)
        .frame(maxWidth: 360)
        .padding(.top, 14)

      Button(strings.continueAction) { Task { await session.continueToPlan() } }
        .omarchyPrimaryButton()
        .disabled(session.isBusy)
        .keyboardShortcut(.defaultAction)
        .padding(.top, 26)
    }
  }

  private var hostSummaryLine: some View {
    let parts = (host?.chipAndSpace ?? "APPLE SILICON").components(separatedBy: " · ")
    let chip = (parts.first ?? "Apple Silicon").uppercased()
    let space = parts.count > 1 ? parts[1].uppercased() : nil
    let supported = session.modelSupported ?? true
    let chLabel = channel.map { PlainLanguage.badge(for: $0).uppercased() }

    return HStack(spacing: 8) {
      Text(chip)
        .foregroundStyle(palette.secondaryText)
      if let space {
        Text("·").foregroundStyle(palette.mutedText)
        Text(space).foregroundStyle(palette.secondaryText)
      }
      Text("·").foregroundStyle(palette.mutedText)
      Text((supported ? strings.supportedValue : strings.blockedValue).uppercased())
        .fontWeight(.semibold)
        .foregroundStyle(supported ? palette.accent : palette.danger)
      if let chLabel {
        Text("·").foregroundStyle(palette.mutedText)
        Text(chLabel).foregroundStyle(palette.secondaryText)
      }
    }
    .font(OmarchyTheme.mono(10.5, .medium))
    .tracking(0.8)
    .lineLimit(1)
  }

  // MARK: Sub-stages

  private func recheck() async {
    await session.inspect()
    await session.refreshChannelAvailability()
  }

  private func messageStage<Actions: View>(
    headline: String,
    detail: String,
    remedy: String?,
    technical: String?,
    isError: Bool,
    @ViewBuilder actions: () -> Actions
  ) -> some View {
    VStack(spacing: 14) {
      Text(headline)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(isError ? palette.danger : palette.text)
        .multilineTextAlignment(.center)

      Text(detail)
        .font(.system(size: 13.5))
        .foregroundStyle(palette.secondaryText)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

      if let remedy {
        Text(remedy)
          .font(.system(size: 12.5))
          .foregroundStyle(palette.mutedText)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }

      if let technical {
        DisclosureGroup("Technical details") {
          VStack(alignment: .leading, spacing: 8) {
            TechnicalDetailText(text: technical)
            Button("Copy error details") {
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(technical, forType: .string)
            }
            .omarchySecondaryButton()
          }
          .padding(.top, 6)
        }
        .font(.system(size: 12))
        .foregroundStyle(palette.mutedText)
        .padding(.top, 2)
      }

      if session.hasExecutionStarted {
        Text(
          "This installation can’t be started again yet. Review the installation record below, and keep this Mac plugged in."
        )
        .font(.system(size: 12.5))
        .foregroundStyle(palette.caution)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

        if session.canOpenRemoval && !session.canRetryRecoveryAuthorization {
          Text(
            "To start over, choose Installation → Remove Omarchy… to remove what this installation left on the disk, then install again. Retrying without removing it won’t work."
          )
          .font(.system(size: 12))
          .foregroundStyle(palette.secondaryText)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        }

        DisclosureGroup("Last verified steps") {
          VStack(alignment: .leading, spacing: 6) {
            if session.journal.feed.isEmpty {
              Text("No completed disk step was confirmed. Disk changes may still have started.")
                .omarchyHelpText()
            }
            Button("Copy installation record") {
              let record =
                ([headline, detail, technical ?? ""] + session.journal.feed.map(\.text))
                .joined(separator: "\n")
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(record, forType: .string)
            }
            .omarchySecondaryButton()
            ForEach(session.journal.feed) { line in
              Text(line.text).font(OmarchyTheme.technical).textSelection(.enabled)
            }
          }
          .padding(.top, 6)
        }
        .font(.system(size: 12))
        .foregroundStyle(palette.mutedText)
      }

      actions()
        .padding(.top, 8)
    }
  }

  private var existingInstallRefusedStage: some View {
    VStack(spacing: 14) {
      Text(PlainLanguage.existingInstallHeadline)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(palette.text)
        .multilineTextAlignment(.center)

      Text(
        "If you’d like to remove Omarchy and return its space to macOS, select Installation → Remove Omarchy from the menu bar."
      )
      .font(.system(size: 13.5))
      .foregroundStyle(palette.secondaryText)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)

      if session.recoveryAccountDeferred {
        Label(
          session.recoveryAccountStarted
            ? PlainLanguage.recoveryAccountStartedNote : PlainLanguage.recoveryAccountDeferredNote,
          systemImage: "info.circle"
        )
        .omarchyHelpText()
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      }

      Button(strings.closeAction) { NSApplication.shared.terminate(nil) }
        .omarchyPrimaryButton()
        .keyboardShortcut(.defaultAction)
        .padding(.top, 8)
    }
  }

  private func acknowledgement(_ acknowledged: Bool, resizesMacOS: Bool) -> some View {
    let text = PlainLanguage.planAcknowledgement(resizesMacOS: resizesMacOS)
    return Button {
      session.setAcknowledged(!acknowledged)
    } label: {
      HStack(alignment: .top, spacing: 9) {
        ZStack {
          RoundedRectangle(cornerRadius: 4)
            .fill(acknowledged ? palette.accent : palette.surface2)
            .overlay(
              RoundedRectangle(cornerRadius: 4)
                .strokeBorder(acknowledged ? palette.accent : palette.borderStrong, lineWidth: 1)
            )
          if acknowledged {
            Image(systemName: "checkmark")
              .font(.system(size: 9.5, weight: .bold))
              .foregroundStyle(palette.accentText)
          }
        }
        .frame(width: 15, height: 15)
        .padding(.top, 1.5)

        Text(text)
          .font(.system(size: 13))
          .foregroundStyle(palette.text)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(session.isBusy || session.isEditingSize)
    .accessibilityLabel(text)
    .accessibilityAddTraits(acknowledged ? [.isButton, .isSelected] : .isButton)
  }

  private func recoveryStage(_ handoff: HandoffDisplay, showCancel: Bool) -> some View {
    let isStandardRecovery = handoff.headline == PlainLanguage.recoveryHeadline
    return VStack(spacing: 18) {
      Text(isStandardRecovery ? strings.recoveryHeadline : handoff.headline)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(palette.text)

      if let warning = handoff.warning {
        Text(warning)
          .font(.system(size: 12.5))
          .foregroundStyle(palette.caution)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }

      VStack(alignment: .leading, spacing: 11) {
        ForEach(handoff.steps) { step in
          HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(step.number)")
              .font(OmarchyTheme.mono(12, .semibold))
              .foregroundStyle(palette.accent)
              .frame(width: 14, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
              Text(step.title)
                .font(.system(size: 13.5))
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
              if let detail = step.detail {
                Text(detail)
                  .font(.system(size: 12))
                  .foregroundStyle(palette.secondaryText)
                  .fixedSize(horizontal: false, vertical: true)
              }
            }
          }
        }
      }
      .frame(maxWidth: 420, alignment: .leading)

      if let message = shutdownFailure ?? session.shutdownMessage {
        Text(message)
          .font(.system(size: 12))
          .foregroundStyle(palette.caution)
          .multilineTextAlignment(.center)
      }

      HStack(spacing: 10) {
        if showCancel {
          Button(PlainLanguage.cancel) {
            shutdownFailure = nil
            session.cancelRecoveryAccountSetup()
          }
          .omarchySecondaryButton()
          .disabled(preparingShutdown)
          .keyboardShortcut(.cancelAction)
        }
        Button(strings.shutDownAction) { shutDown() }
          .omarchyPrimaryButton()
          .disabled(preparingShutdown)
      }
      .padding(.top, 6)
    }
  }

  private var pendingRecoveryHandoff: HandoffDisplay? {
    guard let target = session.recoveryAccount?.target else { return nil }
    let guide = session.powerButtonGuide
    if session.recoveryAccountDeferred {
      guard session.showsRecoveryAccountSetup else { return nil }
      let resuming = session.recoveryAccountStarted
      return HandoffDisplay(
        headline: resuming
          ? PlainLanguage.recoveryAccountFinishHeadline
          : PlainLanguage.recoveryAccountSetupHeadline,
        steps: PlainLanguage.recoveryAccountSteps(
          volumeName: target.volumeName, holdInstruction: guide.holdInstruction,
          resuming: resuming),
        warning: nil)
    }
    return HandoffDisplay(
      headline: "Finish the installation in Recovery",
      steps: [
        RecoveryStep(number: 1, title: "Shut down completely."),
        RecoveryStep(number: 2, title: guide.holdInstruction),
        RecoveryStep(
          number: 3,
          title:
            "Choose “\(target.volumeName)”, click Continue, then sign in with your macOS account."),
      ],
      warning: "Don’t restart normally yet: unfinished setup can cause a boot loop.")
  }

  private func shutDown() {
    shutdownFailure = nil
    guard !session.isSimulation else {
      session.shutDown()
      return
    }
    preparingShutdown = true
    Task { @MainActor in
      defer { preparingShutdown = false }
      do {
        if !(try await session.prepareRecoveryHandoffAndShutdown()) {
          shutdownFailure =
            "Your Mac couldn’t shut down. Save your work, then choose Apple menu → Shut Down. Keep the setup steps handy."
        }
      } catch {
        shutdownFailure = error.localizedDescription
      }
    }
  }

  // MARK: Plumbing

  private var approvedSize: String? {
    guard case .awaitingInstall(let plan, _, _) = session.phase else { return nil }
    return PlainLanguage.bytes(plan.omarchyBytes)
  }

  private var credentialSheetBinding: Binding<Bool> {
    Binding(
      get: { session.credentialSheet.context != nil },
      set: { presented in
        if !presented {
          session.dismissCredentials()
        }
      }
    )
  }

  private func remember(_ phase: InstallerSessionPhase) {
    switch phase {
    case .welcome(let seen):
      host = seen
    case .existingInstallRefused(let seen):
      host = seen
    case .unsupported(let failure):
      host = failure.device
    case .inspecting:
      host = nil
    default:
      break
    }
  }
}

// MARK: - Bare-Canvas Disk Split (Kalfü · Still)

private struct StillDiskSplitSection: View {
  let plan: PlanDisplay
  let editable: Bool
  let isBusy: Bool
  let palette: OmarchyPalette
  let onSizeChosen: (UInt64) -> Void
  var onEditingChange: (Bool) -> Void = { _ in }

  @State private var exploredOmarchyGB: Double?
  @State private var sizeInput = DiskSizeInput()
  @FocusState private var sizeFocused: Bool

  var body: some View {
    VStack(spacing: 10) {
      DiskBar(
        macOSBytes: plan.macOSBytes(for: displayedOmarchyBytes),
        omarchyBytes: displayedOmarchyBytes,
        unallocatedBytes: plan.unallocatedBytes(for: displayedOmarchyBytes),
        macOSUsedBytes: macOSUsedBytes,
        macOSSpaceCaution: plan.macOSSpaceCaution(for: displayedOmarchyBytes),
        showSegmentLabels: false,
        onAdjustOmarchyFraction: editable ? { adjust($0) } : nil,
        onCommitOmarchyFraction: editable ? { commit($0) } : nil,
        isFrozen: isBusy || sizeInput.isEditing
      )
      .transaction { $0.animation = nil }

      // Single clean legend row directly under the bar
      HStack(alignment: .center, spacing: 8) {
        HStack(spacing: 5) {
          Text("macOS")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(palette.text)
          Text("\(PlainLanguage.bytes(macOSUsedBytes)) used")
            .font(.system(size: 12))
            .foregroundStyle(palette.secondaryText)
        }

        Spacer(minLength: 8)

        if remainingFreeBytes > 0 {
          Text("\(PlainLanguage.bytes(remainingFreeBytes)) free")
            .font(.system(size: 12))
            .foregroundStyle(palette.mutedText)
        }

        Spacer(minLength: 8)

        HStack(spacing: 5) {
          Text("Omarchy")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(palette.text)

          if editable {
            TextField(
              "Size",
              text: Binding(
                get: {
                  sizeInput.isEditing
                    ? sizeInput.text : sizeInput.display(displayedOmarchyBytes)
                },
                set: { value in
                  beginSizeEdit()
                  sizeInput.text = value
                }
              )
            )
            .textFieldStyle(.plain)
            .font(OmarchyTheme.mono(12, .semibold))
            .foregroundStyle(palette.text)
            .multilineTextAlignment(.center)
            .frame(width: 46, height: 22)
            .background(RoundedRectangle(cornerRadius: 5).fill(palette.surface2))
            .overlay(
              RoundedRectangle(cornerRadius: 5)
                .strokeBorder(sizeFocused ? palette.accent : Color.clear, lineWidth: 1)
            )
            .focused($sizeFocused)
            .onTapGesture {
              beginSizeEdit()
              sizeFocused = true
            }
            .accessibilityLabel("Omarchy size in gigabytes")
            .onSubmit(applySize)
            .onExitCommand(perform: cancelSize)
            .disabled(isBusy)

            Text("GB")
              .font(.system(size: 12))
              .foregroundStyle(palette.secondaryText)

            if sizeInput.isEditing {
              Button(action: applySize) {
                Image(systemName: "checkmark")
                  .font(.system(size: 10, weight: .bold))
                  .frame(width: 22, height: 22)
              }
              .buttonStyle(.plain)
              .foregroundStyle(palette.accent)
              .disabled(sizeInput.requestedBytes == nil)

              Button(action: cancelSize) {
                Image(systemName: "xmark")
                  .font(.system(size: 10, weight: .bold))
                  .frame(width: 22, height: 22)
              }
              .buttonStyle(.plain)
              .foregroundStyle(palette.danger)
            }
          } else {
            Text(PlainLanguage.bytes(displayedOmarchyBytes))
              .font(OmarchyTheme.mono(12, .semibold))
              .foregroundStyle(palette.accent)
          }
        }
      }

      if let message = sizeInput.validationMessage {
        Text(message)
          .font(.system(size: 11.5))
          .foregroundStyle(palette.danger)
      }

      if plan.fixedMacOSBytes != nil {
        Text(
          "\(PlainLanguage.bytes(plan.unallocatedBytes(for: displayedOmarchyBytes))) remains unallocated. macOS keeps its current size."
        )
        .font(.system(size: 11.5))
        .foregroundStyle(palette.mutedText)
        .multilineTextAlignment(.center)
      }

      if isBusy {
        HStack(spacing: 8) {
          ProgressView()
            .controlSize(.small)
          Text(PlainLanguage.replanning)
            .font(.system(size: 12))
            .foregroundStyle(palette.secondaryText)
        }
      }

      ForEach(plan.spaceCautions(for: displayedOmarchyBytes), id: \.self) { caution in
        Text(caution)
          .font(.system(size: 12))
          .foregroundStyle(palette.caution)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .onChange(of: plan.omarchyBytes) { _, _ in
      exploredOmarchyGB = nil
    }
  }

  private var macOSUsedBytes: UInt64 {
    if let fixed = plan.fixedMacOSBytes {
      return fixed
    }
    if let free = plan.macOSFreeBeforeAllocationBytes {
      return plan.diskTotalBytes - min(plan.diskTotalBytes, free)
    }
    return plan.diskTotalBytes - min(plan.diskTotalBytes, plan.maximumBytes)
  }

  private var remainingFreeBytes: UInt64 {
    let macTotal =
      plan.macOSBytes(for: displayedOmarchyBytes)
      + plan.unallocatedBytes(for: displayedOmarchyBytes)
    return macTotal > macOSUsedBytes ? macTotal - macOSUsedBytes : 0
  }

  private var displayedOmarchyBytes: UInt64 {
    guard let exploredOmarchyGB else {
      return plan.omarchyBytes
    }
    return UInt64(exploredOmarchyGB * 1_000_000_000)
  }

  private func beginSizeEdit() {
    guard !isBusy && editable else { return }
    sizeInput.begin(
      bytes: plan.omarchyBytes, minimum: plan.minimumBytes, maximum: plan.maximumBytes)
    onEditingChange(true)
  }

  private func applySize() {
    guard !isBusy, let chosen = sizeInput.apply() else { return }
    sizeFocused = false
    onEditingChange(false)
    if chosen != plan.omarchyBytes { onSizeChosen(chosen) }
  }

  private func cancelSize() {
    sizeInput.cancel()
    sizeFocused = false
    onEditingChange(false)
  }

  private func adjust(_ fraction: Double) {
    let requested = Double(plan.diskTotalBytes) * min(1, max(0, fraction))
    let chosen = min(Double(plan.maximumBytes), max(Double(plan.minimumBytes), requested))
    exploredOmarchyGB = chosen / 1_000_000_000
  }

  private func commit(_ fraction: Double) {
    adjust(fraction)
    let rounded = (Double(displayedOmarchyBytes) / 1_000_000_000).rounded() * 1_000_000_000
    let chosen = min(plan.maximumBytes, max(plan.minimumBytes, UInt64(rounded)))
    if chosen != plan.omarchyBytes {
      onSizeChosen(chosen)
    } else {
      exploredOmarchyGB = nil
    }
  }
}

// MARK: - Bare-Canvas Installing Section (Kalfü · Still)

private struct StillInstallSection: View {
  let progress: InstallProgressDisplay
  let palette: OmarchyPalette
  @State private var estimate = InstallationProgressEstimate(
    expectedSeconds: InstallationTimingHistory.expectedSeconds)

  var body: some View {
    VStack(spacing: 16) {
      Text(progress.phaseTitle)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(palette.text)
        .lineLimit(1)
        .truncationMode(.tail)

      TimelineView(.periodic(from: progress.startedAt, by: 1)) { context in
        let elapsed = max(0, context.date.timeIntervalSince(progress.startedAt))
        VStack(spacing: 12) {
          OmarchyBlockProgressTrack(
            fraction: estimate.fraction,
            blockCount: 36,
            palette: palette,
            blockHeight: 12,
            spacing: 3,
            cornerRadius: 2.5,
            framed: false
          )

          Group {
            if let minutes = estimate.remainingMinutes(elapsed: elapsed) {
              Text("About \(minutes) min remaining")
            } else {
              Text("Taking longer than estimated")
            }
          }
          .font(.system(size: 12.5))
          .monospacedDigit()
          .foregroundStyle(palette.secondaryText)
        }
        .onChange(of: context.date, initial: true) { _, date in
          estimate.update(
            elapsed: date.timeIntervalSince(progress.startedAt),
            completedStages: progress.stageFractions.filter { $0 >= 1 }.count)
        }
      }

      Text(PlainLanguage.installWarning)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(palette.text)
        .padding(.top, 6)

      DisclosureGroup("View activity") {
        ScrollView {
          VStack(alignment: .leading, spacing: 4) {
            ForEach(progress.feed) { line in
              Text(line.text)
                .font(OmarchyTheme.technical)
                .foregroundStyle(palette.secondaryText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .padding(10)
        }
        .frame(maxHeight: 112)
        .background(RoundedRectangle(cornerRadius: 8).fill(palette.surface2.opacity(0.65)))
        .padding(.top, 6)
      }
      .font(.system(size: 12))
      .foregroundStyle(palette.mutedText)
      .frame(maxWidth: 430)

      if progress.degraded {
        Text(PlainLanguage.installDegraded)
          .font(.system(size: 12))
          .foregroundStyle(palette.caution)
          .multilineTextAlignment(.center)
      }
    }
  }
}
