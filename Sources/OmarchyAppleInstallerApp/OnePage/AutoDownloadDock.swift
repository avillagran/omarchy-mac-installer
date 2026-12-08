import OmarchyAppleInstallerTrustCore
import OmarchyInstallerUXCore
import SwiftUI

/// Persistent full-width bottom dock displaying Omarchy's 36-block segmented
/// background download bar and interactive `Auto-download` toggle.
///
/// In live runs it reflects `session.prefetchState`. In `--simulate` mode it
/// animates an in-memory download → SHA-256 verification → verified cycle so
/// reviewers can inspect the background prefetch experience immediately at launch.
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
  @State private var simulatedProgress: Double = 0.22
  @State private var simulatedPhase: SimulatedPhase = .downloading
  @State private var verifyTicks = 0
  @State private var speedMBs: Double = 86.4

  private enum SimulatedPhase {
    case downloading
    case verifying
    case verified
    case paused
  }

  private let blockCount = 36
  private let totalPayloadGB = 3.64

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(alignment: .center, spacing: 10) {
        HStack(spacing: 8) {
          OmarchyStatusLED(
            color: statusLEDColor,
            pulsing: isActivelyWorking
          )
          VStack(alignment: .leading, spacing: 1) {
            Text(statusTitle)
              .font(.system(size: 11.5, weight: .semibold))
              .foregroundStyle(palette.text)
              .lineLimit(1)
            Text(statusSubtitle)
              .font(.system(size: 10.5))
              .foregroundStyle(palette.mutedText)
              .lineLimit(isFailed ? 2 : 1)
              .textSelection(.enabled)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        HStack(spacing: 10) {
          Text(metricsText)
            .font(OmarchyTheme.mono(10.5))
            .monospacedDigit()
            .foregroundStyle(palette.mutedText)
            .lineLimit(1)

          if case .failed = prefetchState, !isSimulation, let onRetry {
            Button(PlainLanguage.prefetchRetry, action: onRetry)
              .buttonStyle(.plain)
              .font(OmarchyTheme.mono(10.5, .semibold))
              .foregroundStyle(palette.accentText)
              .padding(.horizontal, 9)
              .padding(.vertical, 4)
              .background(RoundedRectangle(cornerRadius: 5).fill(palette.accent))
          }

          if isSimulation {
            Button {
              toggleAutoDownload()
            } label: {
              HStack(spacing: 6) {
                ZStack(alignment: autoDownloadEnabled ? .trailing : .leading) {
                  Capsule()
                    .fill(autoDownloadEnabled ? palette.accent : palette.borderStrong)
                    .frame(width: 28, height: 16)
                  Circle()
                    .fill(autoDownloadEnabled ? palette.accentText : Color.white)
                    .frame(width: 12, height: 12)
                    .padding(2)
                }
                .animation(.easeInOut(duration: 0.15), value: autoDownloadEnabled)

                Text(strings.autoDownloadLabel)
                  .font(.system(size: 11, weight: .medium))
                  .foregroundStyle(palette.text)
                  .lineLimit(1)
              }
              .padding(.leading, 6)
              .padding(.trailing, 8)
              .padding(.vertical, 3.5)
              .background(RoundedRectangle(cornerRadius: 6).fill(palette.card))
              .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(strings.autoDownloadLabel)
            .accessibilityValue(autoDownloadEnabled ? "On" : "Off")

            Button {
              replaySimulation()
            } label: {
              Text("↻")
                .font(OmarchyTheme.mono(12, .medium))
                .foregroundStyle(palette.mutedText)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(palette.card))
                .overlay(
                  RoundedRectangle(cornerRadius: 6).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Replay background download")
          } else {
            Text(strings.autoDownloadLabel)
              .font(OmarchyTheme.mono(10, .medium))
              .foregroundStyle(palette.secondaryText)
              .padding(.horizontal, 8)
              .padding(.vertical, 3.5)
              .background(RoundedRectangle(cornerRadius: 6).fill(palette.card))
              .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(palette.border, lineWidth: 1))
          }
        }
      }

      HStack(spacing: 10) {
        if isVerifying && !reduceMotion {
          TimelineView(.periodic(from: .now, by: 0.22)) { context in
            let scan =
              (Int(context.date.timeIntervalSinceReferenceDate / 0.22) * 5) % max(1, blockCount)
            OmarchyBlockProgressTrack(
              fraction: resolvedFraction,
              blockCount: blockCount,
              palette: palette,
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
            isVerifying: isVerifying,
            isPaused: isPaused,
            scanIndex: nil
          )
        }

        Text(percentageLabel)
          .font(OmarchyTheme.mono(10.5, .semibold))
          .monospacedDigit()
          .foregroundStyle(
            isFailed
              ? palette.danger
              : isVerifying
                ? palette.caution
                : (isPaused || isStandby || isCancelled) ? palette.mutedText : palette.accent
          )
          .frame(minWidth: 34, alignment: .trailing)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 11)
    .background(palette.deep)
    .overlay(alignment: .top) {
      Rectangle()
        .fill(palette.border)
        .frame(height: 1)
    }
    .task(id: isSimulation) {
      guard isSimulation else { return }
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(260))
        if Task.isCancelled { break }
        guard hostSupported else { continue }
        if simulatedPhase == .downloading && autoDownloadEnabled {
          speedMBs = 78 + (sin(Date.now.timeIntervalSinceReferenceDate * 1.1) + 1) * 9
          simulatedProgress = min(1, simulatedProgress + 0.014)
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

  private func toggleAutoDownload() {
    autoDownloadEnabled.toggle()
    guard isSimulation else { return }
    if autoDownloadEnabled {
      if simulatedPhase == .paused {
        simulatedPhase = simulatedProgress >= 1 ? .verified : .downloading
      }
    } else if simulatedPhase == .downloading || simulatedPhase == .verifying {
      simulatedPhase = .paused
    }
  }

  private func replaySimulation() {
    autoDownloadEnabled = true
    simulatedProgress = 0.08
    simulatedPhase = .downloading
    verifyTicks = 0
    onSimulationVerifiedChange?(false)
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

  private var isActivelyWorking: Bool {
    if isSimulation {
      return hostSupported && (simulatedPhase == .downloading || simulatedPhase == .verifying)
    }
    guard hostSupported else { return false }
    switch prefetchState {
    case .downloading, .verifying: return true
    default: return false
    }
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

  private var statusLEDColor: Color {
    if isFailed { return palette.danger }
    if isVerifying { return palette.caution }
    if isPaused || isStandby || isCancelled { return palette.mutedText }
    return palette.accent
  }

  private var statusTitle: String {
    if isFailed { return PlainLanguage.prefetchFailed }
    if isStandby { return strings.downloadStandbyTitle }
    if isCancelled || isPaused { return strings.downloadPausedTitle }
    if isVerifying { return strings.verifyingSHATitle }
    if isVerified { return strings.payloadVerifiedTitle }
    return strings.downloadingBackgroundTitle
  }

  private var statusSubtitle: String {
    if case .failed(let reason) = prefetchState, !isSimulation {
      return reason
    }
    if isStandby { return strings.downloadStandbySub }
    if isCancelled { return strings.downloadCancelledSub }
    if isPaused { return strings.downloadPausedSub }
    if isVerifying { return strings.verifyingSHASub }
    if isVerified { return strings.payloadVerifiedSub }
    return strings.downloadingBackgroundSub
  }

  private var metricsText: String {
    if isSimulation {
      let done = String(format: "%.2f", simulatedProgress * totalPayloadGB)
      let total = String(format: "%.2f", totalPayloadGB)
      switch simulatedPhase {
      case .verified: return "\(total) GB · SHA-256 OK"
      case .verifying: return "\(total) GB · SHA-256…"
      case .paused: return "\(done) / \(total) GB · 0 MB/s"
      case .downloading: return "\(done) / \(total) GB · \(Int(speedMBs)) MB/s"
      }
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

  private var percentageLabel: String {
    if isVerified { return "✓" }
    return "\(Int((resolvedFraction * 100).rounded()))%"
  }
}
