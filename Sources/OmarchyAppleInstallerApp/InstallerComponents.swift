import OmarchyInstallerUXCore
import SwiftUI

// MARK: - Building blocks

struct Panel<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      content
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: OmarchyTheme.cardRadius)
        .fill(OmarchyTheme.card)
    )
    .overlay(
      RoundedRectangle(cornerRadius: OmarchyTheme.cardRadius)
        .strokeBorder(OmarchyTheme.borderSubtle, lineWidth: 1)
    )
  }
}

struct FactGrid: View {
  let rows: [PlanFactRow]
  var labelWidth: CGFloat = 118

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(rows) { row in
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          Text(row.label)
            .font(OmarchyTheme.body)
            .foregroundStyle(OmarchyTheme.secondaryText)
            .frame(width: labelWidth, alignment: .leading)
          Text(row.value)
            .font(row.isMonospaced ? OmarchyTheme.technical : OmarchyTheme.body)
            .foregroundStyle(OmarchyTheme.text)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
        }
      }
    }
  }
}

struct OmarchyStatusLED: View {
  let color: Color
  var pulsing: Bool = false

  @State private var dimmed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Circle()
      .fill(color)
      .frame(width: 7, height: 7)
      .shadow(color: color.opacity(0.75), radius: 4)
      .opacity(pulsing && dimmed && !reduceMotion ? 0.3 : 1)
      .onAppear {
        if pulsing && !reduceMotion {
          withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
            dimmed = true
          }
        }
      }
      .onChange(of: pulsing) { _, active in
        if active && !reduceMotion {
          dimmed = false
          withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
            dimmed = true
          }
        } else {
          dimmed = false
        }
      }
  }
}

struct OmarchyKeycap: View {
  let label: String
  var palette: OmarchyPalette? = nil

  var body: some View {
    let surface = palette?.card ?? OmarchyTheme.card
    let border = palette?.borderStrong ?? OmarchyTheme.separator
    let text = palette?.secondaryText ?? OmarchyTheme.secondaryText
    Text(label)
      .font(OmarchyTheme.mono(10, .medium))
      .foregroundStyle(text)
      .padding(.horizontal, 5.5)
      .frame(minWidth: 20, minHeight: 19)
      .background(RoundedRectangle(cornerRadius: 4.5).fill(surface))
      .overlay(
        RoundedRectangle(cornerRadius: 4.5)
          .strokeBorder(border, lineWidth: 1)
      )
  }
}

struct OmarchyInfoNote: View {
  let glyph: String
  let text: String
  var caution: Bool = false
  let palette: OmarchyPalette

  var body: some View {
    let tint = caution ? palette.caution : palette.accent
    HStack(alignment: .top, spacing: 10) {
      Text(glyph)
        .font(OmarchyTheme.mono(11, .bold))
        .foregroundStyle(tint)
        .frame(width: 19, height: 19)
        .background(RoundedRectangle(cornerRadius: 5).fill(tint.opacity(0.16)))
      Text(text)
        .font(OmarchyTheme.detail)
        .foregroundStyle(palette.secondaryText)
        .lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .background(
      RoundedRectangle(cornerRadius: 8)
        .fill(caution ? tint.opacity(0.08) : palette.card)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 8)
        .strokeBorder(caution ? tint.opacity(0.4) : palette.border, lineWidth: 1)
    )
  }
}

/// Omarchy-style segmented block progress track (`36` crisp blocks by default)
/// used for both the persistent bottom background download dock and the
/// installation progress panel.
struct OmarchyBlockProgressTrack: View {
  let fraction: Double?
  var blockCount: Int = 36
  let palette: OmarchyPalette
  var blockHeight: CGFloat = 10
  var spacing: CGFloat = 3
  var cornerRadius: CGFloat = 2
  var framed: Bool = false
  var isVerifying: Bool = false
  var isPaused: Bool = false
  var scanIndex: Int? = nil

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Group {
      if fraction == nil && !isVerifying && !isPaused && !reduceMotion {
        TimelineView(.periodic(from: .now, by: 0.12)) { context in
          let step = Int(context.date.timeIntervalSinceReferenceDate / 0.12) % max(1, blockCount)
          trackRow(indeterminateHead: step)
        }
      } else {
        trackRow(indeterminateHead: nil)
      }
    }
    .padding(framed ? 3 : 0)
    .background(
      RoundedRectangle(cornerRadius: 5).fill(framed ? palette.card : Color.clear)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 5)
        .strokeBorder(framed ? palette.border : Color.clear, lineWidth: framed ? 1 : 0)
    )
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityRepresentation {
      if let fraction {
        ProgressView("Progress", value: min(1, max(0, fraction)))
      } else {
        ProgressView("In progress")
      }
    }
  }

  private func trackRow(indeterminateHead: Int?) -> some View {
    HStack(spacing: spacing) {
      ForEach(0..<blockCount, id: \.self) { index in
        blockView(at: index, indeterminateHead: indeterminateHead)
      }
    }
  }

  @ViewBuilder
  private func blockView(at index: Int, indeterminateHead: Int?) -> some View {
    let clamped = fraction.map { min(1, max(0, $0)) }
    let filled = clamped.map { Int(($0 * Double(blockCount)).rounded()) } ?? 0
    let isIndeterminateWindow: Bool = {
      guard let head = indeterminateHead else { return false }
      let distance = (index - head + blockCount) % blockCount
      return distance < 6
    }()
    let isLit = isVerifying || index < filled || isIndeterminateWindow

    let activeHead: Int? = {
      if isVerifying {
        return scanIndex
      }
      if !isPaused, let clamped, clamped < 1, filled > 0 {
        return filled - 1
      }
      if let head = indeterminateHead {
        return (head + 5) % blockCount
      }
      return nil
    }()

    let trailDistance: Int? = {
      guard isLit, let head = activeHead else { return nil }
      if indeterminateHead != nil {
        let wrapped = (head - index + blockCount) % blockCount
        return (0...3).contains(wrapped) ? wrapped : nil
      }
      let linear = head - index
      return (0...3).contains(linear) ? linear : nil
    }()

    let isLight = palette.colorScheme == .light
    let isCompact = blockHeight <= 8
    let headColor = Color(hex: palette.fieldRampHex[5])
    let trail1Color = Color(hex: palette.fieldRampHex[4])
    let glowAccent = palette.accent

    let fillColor: Color = {
      guard isLit else { return palette.surface2 }
      switch trailDistance {
      case 0: return headColor
      case 1: return trail1Color
      default: return palette.accent
      }
    }()

    let opacity: Double = {
      if isPaused && isLit { return 0.5 }
      if isVerifying {
        switch trailDistance {
        case 0: return 1.0
        case 1: return 0.88
        case 2: return 0.74
        case 3: return 0.58
        default: return 0.42
        }
      }
      return 1
    }()

    let primaryShadowColor: Color = {
      switch trailDistance {
      case 0: return headColor.opacity(isLight ? 0.45 : 0.88)
      case 1: return trail1Color.opacity(isLight ? 0.3 : 0.65)
      default: return .clear
      }
    }()
    let primaryShadowRadius: CGFloat = {
      switch trailDistance {
      case 0: return isCompact ? 3.5 : 4.5
      case 1: return isCompact ? 2.2 : 3.0
      default: return 0
      }
    }()

    let bloomColor: Color = {
      switch trailDistance {
      case 0: return glowAccent.opacity(isLight ? 0.42 : 0.88)
      case 1: return glowAccent.opacity(isLight ? 0.30 : 0.62)
      case 2: return glowAccent.opacity(isLight ? 0.18 : 0.38)
      case 3: return glowAccent.opacity(isLight ? 0.09 : 0.18)
      default: return .clear
      }
    }()
    let bloomRadius: CGFloat = {
      switch trailDistance {
      case 0: return isCompact ? 9.5 : 12.5
      case 1: return isCompact ? 6.5 : 8.5
      case 2: return isCompact ? 4.2 : 5.5
      case 3: return isCompact ? 2.2 : 3.0
      default: return 0
      }
    }()

    let blockZIndex: Double = {
      guard let distance = trailDistance else { return 0 }
      return Double(4 - distance)
    }()

    RoundedRectangle(cornerRadius: cornerRadius)
      .fill(fillColor)
      .frame(height: blockHeight)
      .shadow(color: primaryShadowColor, radius: primaryShadowRadius)
      .shadow(color: bloomColor, radius: bloomRadius)
      .opacity(opacity)
      .zIndex(blockZIndex)
  }
}

struct StatusBadge: View {
  enum Kind { case ok, blocked, caution }

  let text: String
  let kind: Kind

  var body: some View {
    let color: Color =
      switch kind {
      case .ok: OmarchyTheme.accent
      case .blocked: OmarchyTheme.danger
      case .caution: OmarchyTheme.caution
      }
    HStack(spacing: 5) {
      Circle()
        .fill(color)
        .frame(width: 6, height: 6)
      Text(text)
        .font(OmarchyTheme.badge)
        .textCase(.lowercase)
        .foregroundStyle(color)
    }
    .padding(.horizontal, 9)
    .padding(.vertical, 3)
    .background(Capsule().fill(color.opacity(0.14)))
  }
}

struct DiskBar: View {
  let macOSBytes: UInt64
  let omarchyBytes: UInt64
  var unallocatedBytes: UInt64 = 0
  /// Fixed bytes already used/reserved by macOS on disk. Rendered at its exact
  /// physical proportion of total disk capacity so it stays constant while
  /// dragging the partition divider.
  var macOSUsedBytes: UInt64?
  var macOSSpaceCaution: String?
  var showSegmentLabels: Bool = false
  var onAdjustOmarchyFraction: ((Double) -> Void)?
  var onCommitOmarchyFraction: ((Double) -> Void)?
  var isFrozen = false

  var body: some View {
    GeometryReader { geometry in
      let total = max(1, Double(macOSBytes + omarchyBytes + unallocatedBytes))
      let width = geometry.size.width
      let omarchyWidth = width * Double(omarchyBytes) / total
      let macWidth = max(0, width - omarchyWidth)
      let macCapacityBytes = macOSBytes + unallocatedBytes
      let clampedUsedBytes = min(macOSUsedBytes ?? macCapacityBytes, macCapacityBytes)
      let usedWidth = min(macWidth, width * Double(clampedUsedBytes) / total)
      let freeWidth = max(0, macWidth - usedWidth)
      ZStack(alignment: .leading) {
        HStack(spacing: 0) {
          ZStack {
            if macOSSpaceCaution != nil {
              HStack(spacing: 0) {
                OmarchyTheme.surface2
                  .frame(width: usedWidth)
                OmarchyTheme.caution
                  .frame(width: freeWidth)
              }
            } else {
              HStack(spacing: 0) {
                OmarchyTheme.surface2
                  .frame(width: usedWidth)
                ZStack {
                  OmarchyTheme.deep
                  HatchedOverlay(stroke: OmarchyTheme.separator.opacity(0.6))
                }
                .overlay(alignment: .leading) {
                  if usedWidth > 2 && freeWidth > 2 {
                    Rectangle()
                      .fill(OmarchyTheme.separator.opacity(0.55))
                      .frame(width: 1)
                  }
                }
                .frame(width: freeWidth)
              }
            }
            if showSegmentLabels {
              Text(PlainLanguage.bytes(macCapacityBytes))
                .accessibilityLabel(
                  (unallocatedBytes > 0 ? "macOS and free space " : "macOS ")
                    + PlainLanguage.bytes(macCapacityBytes)
                )
                .font(OmarchyTheme.mono(10.5, .medium))
                .foregroundStyle(
                  macOSSpaceCaution == nil ? OmarchyTheme.text : OmarchyTheme.accentText
                )
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                  Capsule()
                    .fill(
                      (macOSSpaceCaution == nil ? OmarchyTheme.deep : OmarchyTheme.caution)
                        .opacity(0.78))
                )
                .lineLimit(1)
            }
          }
          .frame(width: macWidth)

          ZStack {
            OmarchyTheme.accent
            if showSegmentLabels {
              Text("Omarchy · \(PlainLanguage.bytes(omarchyBytes))")
                .accessibilityLabel("Omarchy " + PlainLanguage.bytes(omarchyBytes))
                .font(OmarchyTheme.mono(10.5, .bold))
                .foregroundStyle(OmarchyTheme.accentText)
                .lineLimit(1)
                .padding(.horizontal, 6)
            }
          }
          .frame(width: max(0, omarchyWidth))
        }
        .frame(height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(
          RoundedRectangle(cornerRadius: 7)
            .strokeBorder(OmarchyTheme.borderSubtle, lineWidth: 1)
        )

        if onAdjustOmarchyFraction != nil {
          RoundedRectangle(cornerRadius: 3)
            .fill(OmarchyTheme.handle)
            .frame(width: 6, height: 34)
            .overlay(
              RoundedRectangle(cornerRadius: 3)
                .strokeBorder(OmarchyTheme.window, lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.4), radius: 2)
            .offset(x: min(max(4, width - omarchyWidth - 3), width - 10))
        }
      }
      .frame(height: 36)
      .contentShape(Rectangle())
      .pointerStyle(onAdjustOmarchyFraction != nil && !isFrozen ? .columnResize : .default)
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { value in
            guard !isFrozen else { return }
            let x = min(max(0, value.location.x), width)
            onAdjustOmarchyFraction?(1 - Double(x / max(1, width)))
          }
          .onEnded { value in
            guard !isFrozen else { return }
            let x = min(max(0, value.location.x), width)
            onCommitOmarchyFraction?(1 - Double(x / max(1, width)))
          },
        including: onAdjustOmarchyFraction == nil ? .none : .all
      )
    }
    .frame(height: 36)
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("Disk space")
    .accessibilityValue(
      "macOS \(PlainLanguage.bytes(macOSBytes)), Omarchy \(PlainLanguage.bytes(omarchyBytes)), unallocated \(PlainLanguage.bytes(unallocatedBytes))"
        + (macOSSpaceCaution.map { ". " + $0 } ?? "")
    )
    .accessibilityAdjustableAction { direction in
      guard !isFrozen else { return }
      let total = max(1, Double(macOSBytes + omarchyBytes + unallocatedBytes))
      let change: Double
      switch direction {
      case .increment: change = 1_000_000_000
      case .decrement: change = -1_000_000_000
      @unknown default: return
      }
      onCommitOmarchyFraction?(min(1, max(0, (Double(omarchyBytes) + change) / total)))
    }
  }
}

private struct HatchedOverlay: View {
  let stroke: Color

  var body: some View {
    Canvas { context, size in
      var path = Path()
      let step: CGFloat = 7
      var x: CGFloat = -size.height
      while x < size.width + size.height {
        path.move(to: CGPoint(x: x, y: size.height))
        path.addLine(to: CGPoint(x: x + size.height, y: 0))
        x += step
      }
      context.stroke(path, with: .color(stroke), lineWidth: 1)
    }
  }
}

struct ProgressTrack: View {
  let fraction: Double?
  var height: CGFloat = 8

  @State private var sweep = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        RoundedRectangle(cornerRadius: 4).fill(OmarchyTheme.track)
        if let fraction {
          RoundedRectangle(cornerRadius: 4)
            .fill(OmarchyTheme.accent)
            .frame(width: geometry.size.width * min(1, max(0, fraction)))
            .animation(reduceMotion ? nil : .linear(duration: 0.18), value: fraction)
        } else {
          RoundedRectangle(cornerRadius: 4)
            .fill(OmarchyTheme.accent.opacity(0.8))
            .frame(width: geometry.size.width * 0.32)
            .offset(x: sweep ? geometry.size.width * 0.68 : 0)
            .animation(
              reduceMotion ? nil : .easeInOut(duration: 1.1).repeatForever(autoreverses: true),
              value: sweep
            )
            .onAppear { sweep = !reduceMotion }
            .onChange(of: reduceMotion) { _, reduced in sweep = !reduced }
        }
      }
    }
    .frame(height: height)
    .accessibilityRepresentation {
      if let fraction {
        ProgressView("Progress", value: min(1, max(0, fraction)))
      } else {
        ProgressView("In progress")
      }
    }
  }
}

struct RecoveryStepRow: View {
  let step: RecoveryStep

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      Text("\(step.number)")
        .font(OmarchyTheme.mono(11, .semibold))
        .foregroundStyle(OmarchyTheme.accent)
        .frame(width: 24, height: 24)
        .background(RoundedRectangle(cornerRadius: 6).fill(OmarchyTheme.accentSoft))
      VStack(alignment: .leading, spacing: 3) {
        Text(step.title)
          .font(OmarchyTheme.heading)
          .foregroundStyle(OmarchyTheme.text)
        if let detail = step.detail {
          Text(detail)
            .omarchyHelpText()
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .background(
      RoundedRectangle(cornerRadius: OmarchyTheme.cardRadius)
        .fill(OmarchyTheme.card)
    )
    .overlay(
      RoundedRectangle(cornerRadius: OmarchyTheme.cardRadius)
        .strokeBorder(OmarchyTheme.borderSubtle, lineWidth: 1)
    )
  }
}

/// Raw error text, kept verbatim so nothing is lost behind plain language.
struct TechnicalDetailText: View {
  let text: String

  var body: some View {
    Text(text)
      .font(OmarchyTheme.technical)
      .foregroundStyle(OmarchyTheme.secondaryText)
      .textSelection(.enabled)
      .fixedSize(horizontal: false, vertical: true)
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        RoundedRectangle(cornerRadius: 7).fill(OmarchyTheme.deep)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 7).strokeBorder(OmarchyTheme.borderSubtle, lineWidth: 1)
      )
  }
}

struct OmarchyButtonStyle: ButtonStyle {
  enum Kind { case primary, secondary, danger }

  let kind: Kind
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    OmarchyButtonBody(configuration: configuration, kind: kind, isEnabled: isEnabled)
  }
}

private struct OmarchyButtonBody: View {
  let configuration: ButtonStyleConfiguration
  let kind: OmarchyButtonStyle.Kind
  let isEnabled: Bool
  @State private var isHovered = false

  var body: some View {
    let colors = self.colors
    configuration.label
      .font(OmarchyTheme.button)
      .lineLimit(1)
      .fixedSize()
      .foregroundStyle(colors.foreground)
      .padding(.horizontal, 16)
      .frame(height: OmarchyTheme.buttonHeight)
      .background(
        RoundedRectangle(cornerRadius: OmarchyTheme.buttonRadius)
          .fill(colors.background)
      )
      .overlay(
        RoundedRectangle(cornerRadius: OmarchyTheme.buttonRadius)
          .strokeBorder(colors.border, lineWidth: 1)
      )
      .opacity(isEnabled ? 1 : 0.4)
      .contentShape(Rectangle())
      .onHover { isHovered = $0 }
  }

  private var colors: (foreground: Color, background: Color, border: Color) {
    let pressed = isEnabled && configuration.isPressed
    let hovered = isEnabled && isHovered
    switch kind {
    case .primary:
      let fill =
        pressed
        ? OmarchyTheme.buttonPressed : hovered ? OmarchyTheme.buttonHover : OmarchyTheme.accent
      return (OmarchyTheme.accentText, fill, fill)
    case .secondary:
      return (
        hovered ? OmarchyTheme.buttonHoverText : OmarchyTheme.text,
        pressed ? OmarchyTheme.buttonPressedSurface : OmarchyTheme.surface2,
        hovered ? OmarchyTheme.mutedText : OmarchyTheme.separator
      )
    case .danger:
      let filled = pressed || hovered
      return (
        filled ? OmarchyTheme.window : OmarchyTheme.danger,
        filled ? OmarchyTheme.danger.opacity(pressed ? 0.8 : 1) : OmarchyTheme.danger.opacity(0.1),
        filled ? OmarchyTheme.danger : OmarchyTheme.danger.opacity(0.45)
      )
    }
  }
}

extension View {
  func omarchyPrimaryButton() -> some View {
    buttonStyle(OmarchyButtonStyle(kind: .primary))
  }

  func omarchySecondaryButton() -> some View {
    buttonStyle(OmarchyButtonStyle(kind: .secondary))
  }

  func omarchyDangerButton() -> some View {
    buttonStyle(OmarchyButtonStyle(kind: .danger))
  }
}
