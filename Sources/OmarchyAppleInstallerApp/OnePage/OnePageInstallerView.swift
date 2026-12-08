import AppKit
import OmarchyAppleInstallerTrustCore
import OmarchyInstallerUXCore
import SwiftUI

/// Modernized Omarchy installer view (Antü · Sidecar layout with Küyen sidebar
/// rail, Küyen title-bar theme dots, auto-cycling TTFX wordmark with
/// omarchy.org's 5-band gradient, real-time 11-language selector, and
/// persistent 36-block Auto-download footer dock).
///
/// The trust chain and session state machine remain untouched; only the
/// presentation is modernized.
struct OnePageInstallerView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(OmarchyThemeStore.self) private var themeStore
  @Environment(InstallerLocalizationStore.self) private var localization

  @State private var session: InstallerSession
  @State private var showsRecoveryRetryConfirmation = false
  @State private var host: HostDisplay?
  @State private var chosenOmarchyBytes: UInt64?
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
  static let maximumContentHeight: CGFloat = 680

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

  var body: some View {
    VStack(spacing: 0) {
      windowTitleBar
      HStack(spacing: 0) {
        sidebarRail
        rightStage
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      if !isImageVerified {
        AutoDownloadDock(
          palette: palette,
          strings: strings,
          prefetchState: session.prefetchState,
          isSimulation: session.isSimulation,
          hostSupported: session.modelSupported ?? true,
          onRetry: session.canRetryPrefetch ? { session.retryPrefetch() } : nil,
          onSimulationVerifiedChange: { verified in
            withAnimation(.spring(response: 0.44, dampingFraction: 0.84)) {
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
    .frame(minWidth: 780, idealWidth: 880, minHeight: 650, idealHeight: 700)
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

  // MARK: Window Title Bar (Küyen Design 3 Theme Dots + Real-Time Language Picker)

  private var windowTitleBar: some View {
    HStack(spacing: 10) {
      // Reserve leading room for macOS native traffic lights on hiddenTitleBar.
      Color.clear
        .frame(width: 72, height: 1)

      Text(strings.windowTitle)
        .font(.system(size: 12.5, weight: .semibold))
        .foregroundStyle(palette.secondaryText)
        .lineLimit(1)
        .allowsHitTesting(false)

      Spacer(minLength: 8)

      // Küyen Design 3 circular theme dot swatches
      HStack(spacing: 7) {
        ForEach(OmarchyPalette.allCases) { option in
          let active = option == palette
          Button {
            themeStore.select(option)
          } label: {
            Circle()
              .fill(option.accent)
              .frame(width: 12, height: 12)
              .overlay(
                Circle()
                  .strokeBorder(palette.deep, lineWidth: active ? 2 : 0)
                  .padding(-1.5)
              )
              .overlay(
                Circle()
                  .strokeBorder(
                    active ? palette.text : palette.borderStrong.opacity(0.6),
                    lineWidth: active ? 1.5 : 0.75
                  )
                  .padding(active ? -3 : 0)
              )
          }
          .buttonStyle(.plain)
          .help(option.displayName)
          .accessibilityLabel("\(option.displayName) theme")
        }
      }
      .padding(.horizontal, 6)

      // Real-time 11-language selector (defaults to macOS system language)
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
            let mark = !localization.isFollowingSystem && lang == localization.language ? "✓ " : ""
            Text("\(mark)\(lang.shortCode) · \(lang.nativeName)\(suffix)")
          }
        }
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "globe")
            .font(.system(size: 10.5))
          Text(localization.language.shortCode)
            .font(OmarchyTheme.mono(10.5, .semibold))
        }
        .foregroundStyle(palette.secondaryText)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(RoundedRectangle(cornerRadius: 6).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(palette.borderStrong, lineWidth: 1))
      }
      .menuStyle(.borderlessButton)
      .fixedSize()
      .help("Switch language")

      if let channel {
        StatusBadge(text: PlainLanguage.badge(for: channel), kind: .caution)
          .allowsHitTesting(false)
      }
    }
    .padding(.horizontal, 12)
    .frame(height: 38)
    .background {
      ZStack {
        palette.deep
        WindowTitleBarDragArea()
      }
    }
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(palette.border)
        .frame(height: 1)
    }
    .environment(\.layoutDirection, .leftToRight)
  }

  // MARK: Küyen Design 1 Sidebar Rail (188pt)

  private struct RailStep: Identifiable {
    let id: Int
    let title: String
    let subtitle: String
  }

  private var railSteps: [RailStep] {
    let omarchySummary: String =
      if let bytes = chosenOmarchyBytes {
        "\(PlainLanguage.bytes(bytes)) Omarchy"
      } else {
        strings.stepSubDiskSplit
      }
    return [
      RailStep(id: 0, title: strings.stepCheck, subtitle: hostSubtitle),
      RailStep(id: 1, title: strings.stepDiskSplit, subtitle: omarchySummary),
      RailStep(id: 2, title: strings.stepAuthorize, subtitle: strings.stepSubAuthorize),
      RailStep(id: 3, title: strings.stepInstalling, subtitle: strings.stepSubInstalling),
      RailStep(id: 4, title: strings.stepRecovery, subtitle: strings.stepSubRecovery),
    ]
  }

  private var hostSubtitle: String {
    if let supported = session.modelSupported {
      return supported ? strings.supportedValue.lowercased() : strings.blockedValue.lowercased()
    }
    return strings.stepSubCheck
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
    VStack(alignment: .leading, spacing: 2) {
      Text(strings.installPlanHeader)
        .font(OmarchyTheme.mono(9.5, .medium))
        .tracking(1.3)
        .foregroundStyle(palette.mutedText)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)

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
                      : isDone ? palette.accent.opacity(0.45) : palette.border,
                    lineWidth: 1
                  )
              )
            Text(isDone ? "✓" : "\(step.id + 1)")
              .font(OmarchyTheme.mono(11, isCurrent ? .semibold : .medium))
              .foregroundStyle(
                isCurrent ? palette.accentText : isDone ? palette.accent : palette.mutedText
              )
          }
          .frame(width: 22, height: 22)

          VStack(alignment: .leading, spacing: 1) {
            Text(step.title)
              .font(.system(size: 12.5, weight: isCurrent ? .semibold : .medium))
              .foregroundStyle(isCurrent ? palette.text : palette.secondaryText)
              .lineLimit(1)
            Text(step.subtitle)
              .font(OmarchyTheme.mono(10))
              .foregroundStyle(palette.mutedText)
              .lineLimit(1)
              .truncationMode(.tail)
          }
          Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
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

      Spacer(minLength: 12)

      // Pinned hardware footer (Küyen Design 1 style)
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 7) {
          OmarchyStatusLED(
            color: (session.modelSupported ?? true) ? palette.accent : palette.danger,
            pulsing: session.modelSupported ?? true
          )
          Text(sidebarHostName)
            .font(OmarchyTheme.mono(10.5, .medium))
            .foregroundStyle(palette.secondaryText)
            .lineLimit(1)
        }
        Text(sidebarStorageLine)
          .font(OmarchyTheme.mono(10))
          .foregroundStyle(palette.mutedText)
          .lineLimit(1)
        Text(sidebarChannelLine)
          .font(OmarchyTheme.mono(10))
          .foregroundStyle(palette.mutedText)
          .lineLimit(1)
        if isImageVerified {
          HStack(spacing: 6) {
            ZStack {
              Circle()
                .fill(palette.accent.opacity(0.2))
                .frame(width: 15, height: 15)
              Image(systemName: "checkmark")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(palette.accent)
            }
            Text(strings.omarchyImageVerifiedLabel)
              .font(OmarchyTheme.mono(10, .semibold))
              .foregroundStyle(palette.accent)
              .lineLimit(1)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 8)
          .padding(.vertical, 6)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(
            RoundedRectangle(cornerRadius: 7)
              .fill(palette.card)
              .overlay(
                RoundedRectangle(cornerRadius: 7)
                  .fill(palette.accent.opacity(0.08))
              )
          )
          .overlay(
            RoundedRectangle(cornerRadius: 7)
              .strokeBorder(palette.accent.opacity(0.32), lineWidth: 1)
          )
          .padding(.top, 5)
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
      .animation(.spring(response: 0.44, dampingFraction: 0.84), value: isImageVerified)
      .padding(.top, 10)
      .padding(.horizontal, 8)
      .overlay(alignment: .top) {
        Rectangle()
          .fill(palette.borderStrong)
          .frame(height: 1)
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 14)
    .frame(width: 192)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(palette.deep)
    .overlay(alignment: .trailing) {
      Rectangle()
        .fill(palette.borderStrong)
        .frame(width: 1)
    }
  }

  private var sidebarHostName: String {
    guard let host else { return PlainLanguage.inspectingHeadline }
    let parts = host.chipAndSpace.components(separatedBy: " · ")
    return parts.first ?? host.chipAndSpace
  }

  private var sidebarStorageLine: String {
    guard let host else { return "Apple Silicon SSD" }
    let parts = host.chipAndSpace.components(separatedBy: " · ")
    return parts.count > 1 ? parts[1] : "Apple Silicon SSD"
  }

  private var sidebarChannelLine: String {
    let ch = channel.map { PlainLanguage.badge(for: $0).lowercased() } ?? "local"
    return "macOS · \(ch)"
  }

  // MARK: Right Stage (TTFX Wordmark Hero + Step Content + Fixed Action Bar)

  private var rightStage: some View {
    VStack(spacing: 0) {
      OmarchyWordmark(palette: palette, replayLabel: strings.replayLabel)

      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          stageHeader
          stageBody
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      actionFooterBar
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(palette.window)
  }

  @ViewBuilder
  private var stageHeader: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(strings.stepEyebrow(activeStepIndex + 1))
        .font(OmarchyTheme.eyebrow)
        .tracking(0.9)
        .foregroundStyle(palette.accent)

      switch session.phase {
      case .inspecting:
        Text(PlainLanguage.inspectingHeadline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
      case .welcome:
        Text(strings.readyHeadline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
        Text(strings.readySubtitle)
          .font(OmarchyTheme.body)
          .foregroundStyle(palette.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      case .preparingPlan(let update), .planPrepared(_, let update):
        let displayStage: AssetProgressUpdate.Stage =
          update.stage == .downloading ? .inspectingEngine : update.stage
        Text(PlainLanguage.preparingStageTitle(displayStage))
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
      case .planReview, .awaitingInstall:
        Text(strings.splitHeadline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
        Text(strings.splitSubtitle)
          .font(OmarchyTheme.body)
          .foregroundStyle(palette.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      case .installing:
        Text(strings.installingHeadline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
      case .awaitingRecovery(let handoff):
        let isStandardRecovery = handoff.headline == PlainLanguage.recoveryHeadline
        Text(isStandardRecovery ? strings.recoveryHeadline : handoff.headline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
      case .done(let completion):
        Text(completion.headline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
      case .unsupported(let failure):
        Text(failure.headline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
      case .existingInstallRefused:
        Text(pendingRecoveryHandoff?.headline ?? PlainLanguage.existingInstallHeadline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.text)
      case .failed(let failure):
        Text(failure.headline)
          .font(OmarchyTheme.title)
          .foregroundStyle(palette.danger)
      }
    }
  }

  // MARK: Stage Body

  @ViewBuilder
  private var stageBody: some View {
    switch session.phase {
    case .inspecting:
      statusPanel(title: PlainLanguage.inspectingSubheadline)

    case .unsupported(let failure):
      messagePanel(
        headline: failure.headline,
        detail: failure.plainDetail,
        remedy: failure.remedy,
        technical: failure.technicalDetail,
        isError: false
      )

    case .welcome:
      welcomeCards

    case .existingInstallRefused:
      if let handoff = pendingRecoveryHandoff {
        recoveryPanel(handoff)
      } else {
        existingInstallRefusedPanel()
      }

    case .preparingPlan(let update), .planPrepared(_, let update):
      PreparingBlockPanel(update: update, palette: palette)

    case .planReview(let plan, let acknowledged):
      DiskSplitPanel(
        plan: plan,
        editable: plan.isResizable,
        isBusy: session.isBusy,
        palette: palette,
        strings: strings,
        onSizeChosen: { bytes in
          chosenOmarchyBytes = bytes
          session.setAcknowledged(false)
          Task { await session.replan(omarchyBytes: bytes) }
        },
        onEditingChange: { session.setSizeEditing($0) }
      )
      .id(session.planRevision)
      if session.allowsEncryption {
        OmarchyInfoNote(glyph: "⚿", text: PlainLanguage.encryptionNote, palette: palette)
      } else {
        OmarchyInfoNote(
          glyph: "!", text: "Private M3 test: Linux will be installed without disk encryption.",
          caution: true, palette: palette)
      }
      if let notice = session.allocationNotice {
        OmarchyInfoNote(glyph: "!", text: notice, caution: true, palette: palette)
      }
      acknowledgement(acknowledged, resizesMacOS: plan.fixedMacOSBytes == nil)
      if acknowledged, let hold = session.planInstallHold {
        OmarchyInfoNote(glyph: "i", text: hold, palette: palette)
      }

    case .awaitingInstall(let plan, let helper, _):
      DiskSplitPanel(
        plan: plan, editable: false, isBusy: false, palette: palette, strings: strings,
        onSizeChosen: { _ in })
      if session.allowsEncryption {
        OmarchyInfoNote(glyph: "⚿", text: PlainLanguage.encryptionNote, palette: palette)
      } else {
        OmarchyInfoNote(
          glyph: "!", text: "Private M3 test: Linux will be installed without disk encryption.",
          caution: true, palette: palette)
      }
      if !helper.isReady {
        OmarchyInfoNote(
          glyph: "!", text: PlainLanguage.helperNotInstalled, caution: true, palette: palette)
      }

    case .installing(let progress):
      InstallPanel(progress: progress, palette: palette)

    case .awaitingRecovery(let handoff):
      recoveryPanel(handoff)

    case .done(let completion):
      donePanel(completion)

    case .failed(let failure):
      messagePanel(
        headline: failure.headline,
        detail: failure.plainDetail,
        remedy: failure.remedy,
        technical: failure.technicalDetail,
        isError: true
      )
    }
  }

  private var welcomeCards: some View {
    VStack(alignment: .leading, spacing: 12) {
      let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
      LazyVGrid(columns: columns, spacing: 8) {
        statCard(
          label: strings.machineLabel,
          value: sidebarHostName,
          sub: "Apple Silicon",
          showLED: false
        )
        statCard(
          label: strings.storageLabel,
          value: sidebarStorageLine,
          sub: "internal SSD",
          showLED: false
        )
        statCard(
          label: strings.supportLabel,
          value: (session.modelSupported ?? true) ? strings.supportedValue : strings.blockedValue,
          sub: "signed catalog",
          showLED: true
        )
        statCard(
          label: strings.channelLabel,
          value: channel.map { PlainLanguage.badge(for: $0) } ?? "Local",
          sub: "verified release",
          showLED: false
        )
      }

      OmarchyInfoNote(glyph: "i", text: strings.safeNoteBody, palette: palette)
    }
  }

  private func statCard(label: String, value: String, sub: String, showLED: Bool) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label)
        .font(OmarchyTheme.mono(9.5, .medium))
        .tracking(0.8)
        .foregroundStyle(palette.mutedText)
      HStack(spacing: 6) {
        if showLED {
          OmarchyStatusLED(
            color: (session.modelSupported ?? true) ? palette.accent : palette.danger)
        }
        Text(value)
          .font(.system(size: 13.5, weight: .semibold))
          .foregroundStyle(palette.text)
          .lineLimit(1)
      }
      Text(sub)
        .font(OmarchyTheme.mono(10))
        .foregroundStyle(palette.mutedText)
        .lineLimit(1)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 8).fill(palette.card))
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(palette.border, lineWidth: 1))
  }

  // MARK: Fixed Action Footer Bar

  private var actionFooterBar: some View {
    HStack(spacing: 10) {
      leadingActionButton

      Spacer(minLength: 8)

      HStack(spacing: 6) {
        if hasCancelShortcut {
          OmarchyKeycap(label: "ESC", palette: palette)
        }
        if hasDefaultShortcut {
          OmarchyKeycap(label: "⏎", palette: palette)
        }
      }
      .opacity(0.8)

      primaryActionButtons
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 10)
    .background(palette.deep)
    .overlay(alignment: .top) {
      Rectangle()
        .fill(palette.border)
        .frame(height: 1)
    }
  }

  private var hasCancelShortcut: Bool {
    if case .existingInstallRefused = session.phase,
      pendingRecoveryHandoff != nil && session.recoveryAccountDeferred
    {
      return true
    }
    return false
  }

  private var hasDefaultShortcut: Bool {
    switch session.phase {
    case .welcome, .planReview, .awaitingInstall:
      return true
    case .existingInstallRefused:
      return pendingRecoveryHandoff == nil
    case .failed(let failure):
      return failure.retryRecoveryAvailable || failure.replanAvailable
        || (failure.actionURL != nil && failure.actionTitle != nil)
    default:
      return false
    }
  }

  @ViewBuilder
  private var leadingActionButton: some View {
    switch session.phase {
    case .awaitingInstall:
      Button("Change size") { session.editPlan() }
        .omarchySecondaryButton()
        .disabled(!session.canEditPlan)
    case .existingInstallRefused
    where pendingRecoveryHandoff != nil && session.recoveryAccountDeferred:
      Button(PlainLanguage.cancel) {
        shutdownFailure = nil
        session.cancelRecoveryAccountSetup()
      }
      .omarchySecondaryButton()
      .disabled(preparingShutdown)
      .keyboardShortcut(.cancelAction)
    case .failed where session.canInspect:
      Button(strings.checkAgainAction) { Task { await recheck() } }
        .omarchySecondaryButton()
    default:
      EmptyView()
    }
  }

  @ViewBuilder
  private var primaryActionButtons: some View {
    switch session.phase {
    case .inspecting, .preparingPlan, .planPrepared:
      ProgressView()
        .controlSize(.small)

    case .unsupported:
      Button(strings.checkAgainAction) { Task { await recheck() } }
        .omarchySecondaryButton()
        .disabled(session.isBusy)

    case .welcome:
      Button(strings.continueAction) { Task { await session.continueToPlan() } }
        .omarchyPrimaryButton()
        .disabled(session.isBusy)
        .keyboardShortcut(.defaultAction)

    case .existingInstallRefused:
      if pendingRecoveryHandoff != nil {
        shutDownButton
      } else {
        Button(strings.closeAction) { NSApplication.shared.terminate(nil) }
          .omarchyPrimaryButton()
          .keyboardShortcut(.defaultAction)
      }

    case .planReview:
      Button(strings.installAction) {
        session.approve()
        if session.canStartInstallation {
          session.presentInstallCredentials()
        }
      }
      .omarchyPrimaryButton()
      .disabled(session.planInstallHold != nil)
      .keyboardShortcut(.defaultAction)

    case .awaitingInstall:
      Button(strings.installAction) { session.presentInstallCredentials() }
        .omarchyPrimaryButton()
        .disabled(!session.canStartInstallation)
        .keyboardShortcut(.defaultAction)

    case .installing:
      Text(PlainLanguage.installWarning)
        .font(OmarchyTheme.detail.weight(.medium))
        .foregroundStyle(palette.accent)

    case .awaitingRecovery:
      shutDownButton

    case .done:
      Button(strings.closeAction) { NSApplication.shared.terminate(nil) }
        .omarchySecondaryButton()

    case .failed(let failure):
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

  // MARK: Sub-panels

  private func recheck() async {
    await session.inspect()
    await session.refreshChannelAvailability()
  }

  private func statusPanel(title: String) -> some View {
    Panel {
      VStack(alignment: .leading, spacing: 12) {
        Text(title)
          .font(OmarchyTheme.heading)
          .foregroundStyle(palette.secondaryText)
        OmarchyBlockProgressTrack(fraction: nil, blockCount: 36, palette: palette)
      }
      .padding(.vertical, 4)
    }
  }

  private func messagePanel(
    headline: String, detail: String, remedy: String?, technical: String?, isError: Bool
  ) -> some View {
    Panel {
      VStack(alignment: .leading, spacing: 8) {
        Text(detail)
          .font(OmarchyTheme.body)
          .foregroundStyle(palette.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
        if let remedy {
          Text(remedy)
            .font(OmarchyTheme.body)
            .foregroundStyle(palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 2)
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
          .padding(.top, 4)
        }
        if session.hasExecutionStarted {
          Text(
            "This installation can’t be started again yet. Review the installation record below, and keep this Mac plugged in."
          )
          .font(OmarchyTheme.body)
          if session.canOpenRemoval && !session.canRetryRecoveryAuthorization {
            Text(
              "To start over, choose Installation → Remove Omarchy… to remove what this installation left on the disk, then install again. Retrying without removing it won’t work."
            )
            .font(OmarchyTheme.body)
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
        }
      }
      .padding(.vertical, 2)
    }
  }

  private func existingInstallRefusedPanel() -> some View {
    Panel {
      Text(
        "If you’d like to remove Omarchy and return its space to macOS, select Installation → Remove Omarchy from the menu bar."
      )
      .font(OmarchyTheme.body)
      .foregroundStyle(palette.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
      if session.recoveryAccountDeferred {
        Label(
          session.recoveryAccountStarted
            ? PlainLanguage.recoveryAccountStartedNote : PlainLanguage.recoveryAccountDeferredNote,
          systemImage: "info.circle"
        )
        .omarchyHelpText()
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 4)
      }
    }
  }

  private func acknowledgement(_ acknowledged: Bool, resizesMacOS: Bool) -> some View {
    let text = PlainLanguage.planAcknowledgement(resizesMacOS: resizesMacOS)
    return Button {
      session.setAcknowledged(!acknowledged)
    } label: {
      HStack(alignment: .top, spacing: 10) {
        ZStack {
          RoundedRectangle(cornerRadius: 4)
            .fill(acknowledged ? palette.accent : palette.fieldBackground)
            .overlay(
              RoundedRectangle(cornerRadius: 4)
                .strokeBorder(acknowledged ? palette.accent : palette.borderStrong, lineWidth: 1)
            )
          if acknowledged {
            Image(systemName: "checkmark")
              .font(.system(size: 10, weight: .bold))
              .foregroundStyle(palette.accentText)
          }
        }
        .frame(width: 17, height: 17)
        .padding(.top, 1)

        Text(text)
          .font(.system(size: 12.5, weight: .medium))
          .foregroundStyle(acknowledged ? palette.text : palette.secondaryText)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 4)
      .padding(.vertical, 4)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(session.isBusy || session.isEditingSize)
    .accessibilityLabel(text)
    .accessibilityAddTraits(acknowledged ? [.isButton, .isSelected] : .isButton)
  }

  private func recoveryPanel(_ handoff: HandoffDisplay) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      if let warning = handoff.warning {
        OmarchyInfoNote(glyph: "!", text: warning, caution: true, palette: palette)
      }
      ForEach(handoff.steps) { step in
        RecoveryStepRow(step: step)
      }
      if let message = shutdownFailure ?? session.shutdownMessage {
        OmarchyInfoNote(glyph: "!", text: message, caution: true, palette: palette)
      }
    }
  }

  private var shutDownButton: some View {
    Button("⏻  \(strings.shutDownAction)") { shutDown() }
      .omarchyPrimaryButton()
      .disabled(preparingShutdown)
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

  private func donePanel(_ completion: CompletionDisplay) -> some View {
    Panel {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 10) {
          Image(systemName: "checkmark.circle.fill")
            .font(OmarchyTheme.heading)
            .imageScale(.large)
            .foregroundStyle(palette.accent)
          Text(completion.headline)
            .font(OmarchyTheme.heading)
        }
        Text(completion.subheadline)
          .font(OmarchyTheme.body)
          .foregroundStyle(palette.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
        FactGrid(rows: completion.verified, labelWidth: 118)
          .padding(.top, 6)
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
      chosenOmarchyBytes = nil
    case .existingInstallRefused(let seen):
      host = seen
      chosenOmarchyBytes = nil
    case .unsupported(let failure):
      host = failure.device
      chosenOmarchyBytes = nil
    case .inspecting:
      host = nil
      chosenOmarchyBytes = nil
    case .planReview(let plan, _):
      chosenOmarchyBytes = plan.omarchyBytes
    case .awaitingInstall(let plan, _, _):
      chosenOmarchyBytes = plan.omarchyBytes
    default:
      break
    }
  }
}

// MARK: - Preparing block panel

private struct PreparingBlockPanel: View {
  let update: AssetProgressUpdate
  let palette: OmarchyPalette

  private var displayStage: AssetProgressUpdate.Stage {
    update.stage == .downloading ? .inspectingEngine : update.stage
  }

  var body: some View {
    Panel {
      VStack(alignment: .leading, spacing: 10) {
        Text(PlainLanguage.preparingStageTitle(displayStage))
          .font(OmarchyTheme.heading)
          .foregroundStyle(palette.text)
        OmarchyBlockProgressTrack(
          fraction: nil,
          blockCount: 36,
          palette: palette
        )
      }
      .padding(.vertical, 4)
    }
  }
}

// MARK: - The disk split

private struct DiskSplitPanel: View {
  let plan: PlanDisplay
  let editable: Bool
  let isBusy: Bool
  let palette: OmarchyPalette
  let strings: InstallerStrings
  let onSizeChosen: (UInt64) -> Void
  var onEditingChange: (Bool) -> Void = { _ in }

  @State private var exploredOmarchyGB: Double?
  @State private var sizeInput = DiskSizeInput()
  @FocusState private var sizeFocused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Panel {
        VStack(alignment: .leading, spacing: 12) {
          HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
              Text(strings.spaceForOmarchy.uppercased())
                .font(OmarchyTheme.mono(9.5, .medium))
                .tracking(0.8)
                .foregroundStyle(palette.mutedText)
              if editable {
                HStack(spacing: 6) {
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
                  .font(OmarchyTheme.mono(22, .semibold))
                  .foregroundStyle(palette.accent)
                  .frame(width: 64)
                  .focused($sizeFocused)
                  .onTapGesture {
                    beginSizeEdit()
                    sizeFocused = true
                  }
                  .accessibilityLabel("Omarchy size in gigabytes")
                  .onSubmit(applySize)
                  .onExitCommand(perform: cancelSize)
                  .overlay(alignment: .bottom) {
                    Rectangle()
                      .fill(sizeFocused ? palette.accent : palette.borderStrong)
                      .frame(height: 1)
                  }

                  Text("GB")
                    .font(OmarchyTheme.mono(12, .medium))
                    .foregroundStyle(palette.mutedText)

                  if sizeInput.isEditing {
                    Button(action: applySize) {
                      Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                    }
                    .buttonStyle(SizeEditButtonStyle(tint: palette.accent))
                    .accessibilityLabel("Apply size")
                    .disabled(sizeInput.requestedBytes == nil)

                    Button(action: cancelSize) {
                      Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                    }
                    .buttonStyle(SizeEditButtonStyle(tint: palette.danger))
                    .accessibilityLabel("Cancel size edit")
                  }
                }
                .disabled(isBusy)
              } else {
                Text(PlainLanguage.bytes(displayedOmarchyBytes))
                  .font(OmarchyTheme.mono(22, .semibold))
                  .foregroundStyle(palette.accent)
              }
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 2) {
              Text(strings.macOSKeeps.uppercased())
                .font(OmarchyTheme.mono(9.5, .medium))
                .tracking(0.8)
                .foregroundStyle(palette.mutedText)
              Text(PlainLanguage.bytes(plan.macOSBytes(for: displayedOmarchyBytes)))
                .font(OmarchyTheme.mono(15, .semibold))
                .foregroundStyle(palette.text)
            }
          }

          DiskBar(
            macOSBytes: plan.macOSBytes(for: displayedOmarchyBytes),
            omarchyBytes: displayedOmarchyBytes,
            unallocatedBytes: plan.unallocatedBytes(for: displayedOmarchyBytes),
            macOSUsedBytes: macOSUsedBytes,
            macOSSpaceCaution: plan.macOSSpaceCaution(for: displayedOmarchyBytes),
            onAdjustOmarchyFraction: editable ? { adjust($0) } : nil,
            onCommitOmarchyFraction: editable ? { commit($0) } : nil,
            isFrozen: isBusy || sizeInput.isEditing
          )
          .transaction { $0.animation = nil }

          if let message = sizeInput.validationMessage {
            Text(message).font(OmarchyTheme.detail).foregroundStyle(palette.danger)
          }

          if plan.fixedMacOSBytes != nil {
            Text(
              "\(PlainLanguage.bytes(plan.unallocatedBytes(for: displayedOmarchyBytes))) remains unallocated. macOS keeps its current size."
            )
            .omarchyHelpText()
          }

          if isBusy {
            HStack(spacing: 8) {
              ProgressView()
                .controlSize(.small)
              Text(PlainLanguage.replanning)
                .font(OmarchyTheme.detail)
                .foregroundStyle(palette.secondaryText)
            }
          }
        }
        .padding(.vertical, 2)
      }

      ForEach(plan.spaceCautions(for: displayedOmarchyBytes), id: \.self) { caution in
        OmarchyInfoNote(glyph: "!", text: caution, caution: true, palette: palette)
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

// MARK: - The install panel (36-block Omarchy progress + live journal)

private struct InstallPanel: View {
  let progress: InstallProgressDisplay
  let palette: OmarchyPalette
  @State private var estimate = InstallationProgressEstimate(
    expectedSeconds: InstallationTimingHistory.expectedSeconds)

  var body: some View {
    Panel {
      VStack(alignment: .leading, spacing: 12) {
        TimelineView(.periodic(from: progress.startedAt, by: 1)) { context in
          let elapsed = max(0, context.date.timeIntervalSince(progress.startedAt))
          let percent = Int((min(1, max(0, estimate.fraction)) * 100).rounded())
          VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
              Text("\(percent)")
                .font(OmarchyTheme.mono(30, .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.text)
              Text("%")
                .font(OmarchyTheme.mono(13, .medium))
                .foregroundStyle(palette.mutedText)
                .padding(.leading, -6)

              if let minutes = estimate.remainingMinutes(elapsed: elapsed) {
                Text("ETA ≈ \(minutes) min")
                  .font(OmarchyTheme.mono(11))
                  .foregroundStyle(palette.secondaryText)
              } else {
                Text("Taking longer than estimated")
                  .font(OmarchyTheme.mono(11))
                  .foregroundStyle(palette.secondaryText)
              }

              Spacer(minLength: 8)

              Text(progress.phaseTitle)
                .font(OmarchyTheme.mono(11))
                .foregroundStyle(palette.mutedText)
                .lineLimit(1)
                .truncationMode(.tail)
            }

            OmarchyBlockProgressTrack(
              fraction: estimate.fraction,
              blockCount: 36,
              palette: palette
            )
          }
          .onChange(of: context.date, initial: true) { _, date in
            estimate.update(
              elapsed: date.timeIntervalSince(progress.startedAt),
              completedStages: progress.stageFractions.filter { $0 >= 1 }.count)
          }
        }

        DisclosureGroup("Terminal journal (\(progress.feed.count) lines)") {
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
            .padding(8)
          }
          .frame(maxHeight: 110)
          .background(RoundedRectangle(cornerRadius: 6).fill(palette.fieldBackground))
          .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(palette.border, lineWidth: 1))
          .padding(.top, 4)
        }
        .font(OmarchyTheme.mono(11, .medium))
        .foregroundStyle(palette.mutedText)

        if progress.degraded {
          OmarchyInfoNote(
            glyph: "!", text: PlainLanguage.installDegraded, caution: true, palette: palette)
        }
      }
      .padding(.vertical, 4)
    }
  }
}

private struct SizeEditButtonStyle: ButtonStyle {
  let tint: Color
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    SizeEditButtonBody(configuration: configuration, tint: tint, isEnabled: isEnabled)
  }

  private struct SizeEditButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    let isEnabled: Bool
    @State private var isHovered = false

    var body: some View {
      configuration.label
        .foregroundStyle(isEnabled ? tint : OmarchyTheme.secondaryText.opacity(0.4))
        .background(
          RoundedRectangle(cornerRadius: 5)
            .fill(
              tint.opacity(
                isEnabled && configuration.isPressed ? 0.22 : isEnabled && isHovered ? 0.12 : 0))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 5)
            .strokeBorder(
              isEnabled && isHovered ? tint.opacity(0.45) : OmarchyTheme.separator.opacity(0.5),
              lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }
  }
}
