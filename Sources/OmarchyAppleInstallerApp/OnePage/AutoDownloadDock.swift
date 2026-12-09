import OmarchyAppleInstallerTrustCore
import OmarchyInstallerUXCore
import SwiftUI

/// Single-row quiet bottom download strip (`36pt` tall) matching Kalfü · Still.
/// Displays 36 crisp segmented blocks while downloading or verifying SHA-256,
/// then smoothly collapses into the sidebar's verified card once verified.
struct AutoDownloadDock: View {
  let palette: OmarchyPalette
  let strings: InstallerStrings
  let prefetchState: PayloadPrefetchState
  let isSimulation: Bool
  let hostSupported: Bool
  var onRetry: (() -> Void)?
  var onSimulationVerifiedChange: ((Bool) -> Void)?

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var autoDownloadEnabled = true
  @State private var simulatedProgress: Double = 0.08
  @State private var simulatedPhase: SimulatedPhase = .downloading
  @State private var verifyTicks = 0

  private enum SimulatedPhase {
    case downloading
    case verifying
    case verified
    case paused
  }

  private let blockCount = 36
  private let totalPayloadGB = 3.64

  var body: some View {
    HStack(spacing: 12) {
      Text(statusTitle)
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(isFailed ? palette.danger : palette.secondaryText)
        .lineLimit(1)
        .help(statusHelp)

      if !metricsText.isEmpty {
        Text(metricsText)
          .font(OmarchyTheme.mono(10.5))
          .monospacedDigit()
          .foregroundStyle(palette.mutedText)
          .lineLimit(1)
      }

      if isVerifying && !reduceMotion {
        TimelineView(.periodic(from: .now, by: 0.22)) { context in
          let scan =
            (Int(context.date.timeIntervalSinceReferenceDate / 0.22) * 5) % max(1, blockCount)
          OmarchyBlockProgressTrack(
            fraction: resolvedFraction,
            blockCount: blockCount,
            palette: palette,
            blockHeight: 6,
            spacing: 2,
            cornerRadius: 1.5,
            framed: false,
            isVerifying: true,
            isPaused: isPaused,
            scanIndex: scan
          )
        }
      } else {
        OmarchyBlockProgressTrack(
          fraction: resolvedFraction,
          blockCount: blockCount,
          palette: palette,
          blockHeight: 6,
          spacing: 2,
          cornerRadius: 1.5,
          framed: false,
          isVerifying: isVerifying,
          isPaused: isPaused,
          scanIndex: nil
        )
      }

      if case .failed = prefetchState, !isSimulation, let onRetry {
        Button(PlainLanguage.prefetchRetry, action: onRetry)
          .buttonStyle(.plain)
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(palette.accentText)
          .padding(.horizontal, 9)
          .padding(.vertical, 3.5)
          .background(RoundedRectangle(cornerRadius: 5).fill(palette.accent))
      }

      if isSimulation {
        Button(isPaused ? "Resume" : "Pause") {
          togglePause()
        }
        .buttonStyle(.plain)
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(palette.secondaryText)
        .disabled(isVerifying || isVerified || !hostSupported)
        .opacity(isVerifying || isVerified || !hostSupported ? 0.36 : 1)

        Button {
          toggleAutoDownload()
        } label: {
          HStack(spacing: 6) {
            ZStack(alignment: autoDownloadEnabled ? .trailing : .leading) {
              Capsule()
                .fill(autoDownloadEnabled ? palette.accent : palette.surface2)
                .frame(width: 24, height: 14)
              Circle()
                .fill(autoDownloadEnabled ? palette.accentText : palette.mutedText)
                .frame(width: 10, height: 10)
                .padding(2)
            }
            .animation(.easeInOut(duration: 0.15), value: autoDownloadEnabled)

            Text(strings.autoDownloadLabel)
              .font(.system(size: 11.5))
              .foregroundStyle(palette.mutedText)
              .lineLimit(1)
          }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(strings.autoDownloadLabel)
        .accessibilityValue(autoDownloadEnabled ? "On" : "Off")
      }
    }
    .padding(.horizontal, 20)
    .frame(height: 36)
    .background(palette.window)
    .task(id: isSimulation) {
      guard isSimulation else { return }
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(220))
        if Task.isCancelled { break }
        guard hostSupported else { continue }
        if simulatedPhase == .downloading && autoDownloadEnabled {
          simulatedProgress = min(1, simulatedProgress + 0.022)
          if simulatedProgress >= 1 {
            simulatedPhase = .verifying
            verifyTicks = 0
          }
        } else if simulatedPhase == .verifying {
          verifyTicks += 1
          if verifyTicks >= 8 {
            simulatedPhase = .verified
            onSimulationVerifiedChange?(true)
          }
        }
      }
    }
  }

  // MARK: Actions

  private func togglePause() {
    guard isSimulation else { return }
    if simulatedPhase == .downloading {
      simulatedPhase = .paused
    } else if simulatedPhase == .paused {
      autoDownloadEnabled = true
      simulatedPhase = .downloading
    }
  }

  private func toggleAutoDownload() {
    autoDownloadEnabled.toggle()
    guard isSimulation else { return }
    if autoDownloadEnabled {
      if simulatedPhase == .paused {
        simulatedPhase = simulatedProgress >= 1 ? .verified : .downloading
      }
    } else if simulatedPhase == .downloading {
      simulatedPhase = .paused
    }
  }

  // MARK: Derived display state

  private var isFailed: Bool {
    guard !isSimulation else { return false }
    if case .failed = prefetchState { return true }
    return false
  }

  private var isStandby: Bool {
    if isSimulation { return false }
    if case .idle = prefetchState { return true }
    return false
  }

  private var isCancelled: Bool {
    if isSimulation { return false }
    if case .cancelled = prefetchState { return true }
    return false
  }

  private var isVerifying: Bool {
    if isSimulation { return simulatedPhase == .verifying }
    if case .verifying = prefetchState { return true }
    return false
  }

  private var isPaused: Bool {
    if isSimulation { return simulatedPhase == .paused || !hostSupported }
    if !hostSupported { return true }
    if case .paused = prefetchState { return true }
    return false
  }

  private var isVerified: Bool {
    if isSimulation { return simulatedPhase == .verified }
    if case .verified = prefetchState { return true }
    return false
  }

  private var resolvedFraction: Double {
    if isSimulation {
      return hostSupported ? simulatedProgress : 0
    }
    switch prefetchState {
    case .downloading(let completed, let total), .paused(let completed, let total):
      return total > 0 ? min(1, max(0, Double(completed) / Double(total))) : 0
    case .verifying, .verified:
      return 1
    case .idle, .failed, .cancelled:
      return 0
    }
  }

  private var statusTitle: String {
    if isFailed { return PlainLanguage.prefetchFailed }
    if isStandby { return strings.downloadStandbyTitle }
    if isCancelled || isPaused { return strings.downloadPausedTitle }
    if isVerifying { return strings.verifyingSHATitle }
    return PlainLanguage.downloadingPackagesTitle
  }

  private var statusHelp: String {
    if case .failed(let reason) = prefetchState, !isSimulation {
      return reason
    }
    if isStandby { return strings.downloadStandbySub }
    if isVerifying { return strings.verifyingSHASub }
    return strings.downloadingBackgroundSub
  }

  private var metricsText: String {
    if isSimulation {
      if simulatedPhase == .verifying {
        return "\(min(100, verifyTicks * 12))%"
      }
      let done = String(format: "%.2f", simulatedProgress * totalPayloadGB)
      let total = String(format: "%.2f", totalPayloadGB)
      return "\(done) / \(total) GB"
    }
    switch prefetchState {
    case .downloading(let completed, let total), .paused(let completed, let total):
      if total > 0 {
        return "\(PlainLanguage.bytes(completed)) / \(PlainLanguage.bytes(total))"
      }
      return ""
    case .verifying:
      return "SHA-256…"
    case .verified:
      return "SHA-256 OK"
    case .idle, .failed, .cancelled:
      return ""
    }
  }
}
