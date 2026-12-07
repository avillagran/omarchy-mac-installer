import SwiftUI

/// TerminalTextEffects (`omacom/ttfx`) presets rendered natively over the
/// official 81×19 Omarchy pixel wordmark.
enum TTFXEffect: String, CaseIterable, Identifiable, Sendable {
  case decrypt
  case beams
  case laseretch
  case waves
  case matrix
  case sweep

  var id: String { rawValue }
}

/// The omarchy.org pixel wordmark, drawn from its exact 81×19 cell grid with
/// live auto-cycling TTFX animations and the site's 19-row vertical luminance
/// gradient (`crest -> hover -> lit -> mid -> dim`). Respects Reduce Motion.
struct OmarchyWordmark: View {
  let palette: OmarchyPalette
  var replayLabel: String = "replay"

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var activeEffect: TTFXEffect = .decrypt
  @State private var startedAt: Date = .now

  /// 81 × 19 cells, matching omarchy.org's `wordmark-bitmap`.
  static let grid: [String] = [
    ".................###.............................................................",
    "..#####......###########......#######....#######....#######....#...#......#...#..",
    ".#######....#############....########...########...########...##...##....##...##.",
    "###...###..###...###...###..###...###..###...###..###...###..###...###..###...###",
    "###...###..###...###...###..###...###..###...###..###...###..###...###..###...###",
    "###...###..###...###...###..###...###..###...###..###...##...###...###..###...###",
    "###...###..###...###...###..###...###..###...###..###...#....###...###..###...###",
    "###...###..###...###...###..###...###..###...###..###........###...###..###...###",
    "###...###..###...###...###.##########.#########...###.......###########.#########",
    "###...###..###...###...###.##########.########....###......###########..#########",
    "###...###..###...###...###..###...###..###........###........###...###........###",
    "###...###..###...###...###..###...###.##########..###...#....###...###...##...###",
    "###...###..###...###...###..###...###.##########..###...##...###...###..###...###",
    "###...###..###...###...###..###...###..###...###..###...###..###...###..###...###",
    "###...###..###...###...###..###...###..###...###..###...###..###...###..###...###",
    ".#######....##...###...##...###...##...###...###..########...###...##....#######.",
    "..#####......#...###...#....###...#....###...###..#######....###...#......#####..",
    ".......................................###...##..................................",
    ".......................................###...#...................................",
  ]

  /// Pre-parsed bitmap for fast O(1) lookup inside the 60fps Canvas loop.
  private static let bitmap: [[Bool]] = grid.map { row in
    row.map { $0 == "#" }
  }

  /// Exact 19-row vertical luminance bands from omarchy.org HeroPixelField:
  /// indices into `palette.fieldRamp` (`[bg, dim, mid, lit, hover, crest]`).
  private static let rowRamp: [Int] = [
    5, 5, 5, 5, 5,
    4, 4,
    3, 3, 3, 3,
    2, 2, 2,
    1, 1, 1, 1, 1,
  ]

  private static let cycleInterval: TimeInterval = 4.6
  private static let scrambleGlyphs: [String] = [
    "0", "1", "<", ">", "/", "\\", "[", "]", "{", "}", "#", "$", "%", "&", "*", "+", "=", "?", "@",
  ]

  static let columns = grid[0].count
  static let rows = grid.count

  var body: some View {
    VStack(spacing: 0) {
      TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
        let elapsed = reduceMotion ? 3.5 : max(0, timeline.date.timeIntervalSince(startedAt))
        Canvas { context, size in
          drawFrame(in: &context, size: size, elapsed: elapsed)
        }
        .frame(height: 112)
        .frame(maxWidth: .infinity)
        .background(palette.fieldBackground)
        .contentShape(Rectangle())
        .onTapGesture {
          advanceEffect()
        }
        .onChange(of: timeline.date) { _, now in
          guard !reduceMotion else { return }
          if now.timeIntervalSince(startedAt) >= Self.cycleInterval {
            advanceEffect(at: now)
          }
        }
      }
      .environment(\.layoutDirection, .leftToRight)
      .accessibilityLabel("Omarchy")
      .accessibilityHint("Click to switch to the next terminal text effect")

      HStack(spacing: 5) {
        Text("TTFX")
          .font(OmarchyTheme.mono(9.5, .medium))
          .tracking(1.0)
          .foregroundStyle(palette.mutedText)
          .padding(.trailing, 3)

        ForEach(TTFXEffect.allCases) { effect in
          let selected = effect == activeEffect
          Button(effect.rawValue) {
            selectEffect(effect)
          }
          .buttonStyle(.plain)
          .font(OmarchyTheme.mono(10, selected ? .semibold : .regular))
          .foregroundStyle(selected ? palette.accent : palette.mutedText)
          .padding(.horizontal, 7)
          .padding(.vertical, 2.5)
          .background(
            Capsule().fill(selected ? palette.accentSoft : Color.clear)
          )
          .overlay(
            Capsule().strokeBorder(selected ? palette.accent : palette.borderStrong, lineWidth: 1)
          )
        }

        Spacer(minLength: 4)

        Button {
          startedAt = .now
        } label: {
          HStack(spacing: 4) {
            Text("↻")
            Text(replayLabel)
          }
          .font(OmarchyTheme.mono(10, .medium))
          .foregroundStyle(palette.secondaryText)
          .padding(.horizontal, 8)
          .padding(.vertical, 2.5)
          .overlay(Capsule().strokeBorder(palette.borderStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 7)
      .background(palette.fieldBackground)
      .environment(\.layoutDirection, .leftToRight)
    }
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(palette.border)
        .frame(height: 1)
    }
  }

  private func selectEffect(_ effect: TTFXEffect) {
    activeEffect = effect
    startedAt = .now
  }

  private func advanceEffect(at now: Date = .now) {
    let all = TTFXEffect.allCases
    if let index = all.firstIndex(of: activeEffect) {
      activeEffect = all[(index + 1) % all.count]
    }
    startedAt = now
  }

  // MARK: Canvas renderer

  private func drawFrame(in context: inout GraphicsContext, size: CGSize, elapsed t: Double) {
    let ramp = palette.fieldRamp
    let padX = 3
    let padY = 2
    let cell = max(
      2.0,
      min(size.width / Double(Self.columns + padX * 2), size.height / Double(Self.rows + padY * 2)))
    let totalCols = max(Self.columns, Int(size.width / cell))
    let totalRows = Self.rows + padY * 2
    let originCol = (totalCols - Self.columns) / 2
    let offsetX = (size.width - Double(totalCols) * cell) / 2
    let offsetY = (size.height - Double(totalRows) * cell) / 2
    let gap = cell > 4 ? 0.85 : 0.45
    let dot = max(1.0, (cell * 0.22).rounded())
    let dotOffset = (cell - dot) / 2
    let shimmerBand = ((t - 2.6).truncatingRemainder(dividingBy: 3.0)) * 58.0 - 22.0

    for gridRow in 0..<totalRows {
      let y = gridRow - padY
      for gridCol in 0..<totalCols {
        let x = gridCol - originCol
        let isWordmarkCell =
          y >= 0 && y < Self.rows && x >= 0 && x < Self.columns && Self.bitmap[y][x]

        var level = 0
        var glyphIndex = -1

        if t > 2.6 {
          if isWordmarkCell {
            let dist = abs(Double(x) + Double(y) * 0.9 - shimmerBand)
            level = dist < 1.6 ? 5 : (dist < 4.2 ? 4 : 3)
          } else if hash(x: x, y: y, seed: floor(t * 1.3)) > 0.994 {
            level = 1
          }
        } else {
          let evaluated = evaluateEffect(activeEffect, t: t, x: x, y: y, isOn: isWordmarkCell)
          level = evaluated.level
          glyphIndex = evaluated.glyph
        }

        let px = offsetX + Double(gridCol) * cell
        let py = offsetY + Double(gridRow) * cell

        if level == 0 {
          if (gridCol + gridRow).isMultiple(of: 2) {
            let dotRect = CGRect(x: px + dotOffset, y: py + dotOffset, width: dot, height: dot)
            context.fill(Path(dotRect), with: .color(ramp[1].opacity(0.42)))
          }
          continue
        }

        let colorIndex: Int
        if isWordmarkCell && glyphIndex < 0 {
          let base = Self.rowRamp[y]
          if level >= 5 {
            colorIndex = 5
          } else if level == 4 {
            colorIndex = min(5, base + 1)
          } else if level == 3 {
            colorIndex = base
          } else {
            colorIndex = max(1, min(base, level))
          }
        } else {
          colorIndex = min(5, max(1, level))
        }

        if glyphIndex >= 0 && cell >= 4.5 {
          let glyph = Self.scrambleGlyphs[glyphIndex % Self.scrambleGlyphs.count]
          let text = Text(glyph)
            .font(.system(size: cell + 0.5, weight: .bold, design: .monospaced))
            .foregroundColor(ramp[colorIndex])
          context.draw(text, at: CGPoint(x: px + cell / 2, y: py + cell / 2), anchor: .center)
        } else {
          let rect = CGRect(
            x: px + gap,
            y: py + gap,
            width: max(1, cell - gap * 2),
            height: max(1, cell - gap * 2)
          )
          context.fill(Path(rect), with: .color(ramp[colorIndex]))
        }
      }
    }
  }

  private func evaluateEffect(
    _ effect: TTFXEffect, t: Double, x: Int, y: Int, isOn: Bool
  ) -> (level: Int, glyph: Int) {
    switch effect {
    case .decrypt:
      guard isOn, t >= Double(x) / Double(Self.columns) * 0.42 else { return (0, -1) }
      let resolveAt = 0.65 + hash(x: x, y: y, seed: 0) * 1.45
      if t < resolveAt {
        let lvl = hash(x: x, y: y, seed: floor(t * 9)) > 0.6 ? 2 : 1
        let g = Int(hash(x: x, y: y, seed: floor(t * 14)) * Double(Self.scrambleGlyphs.count))
        return (lvl, g)
      }
      return (flash(t - resolveAt), -1)

    case .beams:
      let dirX = y.isMultiple(of: 2) ? Double(x) : Double(Self.columns - 1 - x)
      let k = (t - hash(x: 3, y: y, seed: 0) * 0.75) * 85.0 - dirX
      guard k >= 0 else { return (0, -1) }
      if isOn {
        return (k < 2 ? 5 : (k < 7 ? 4 : 3), -1)
      }
      return (k < 1.5 ? 4 : (k < 9 ? 1 : 0), -1)

    case .laseretch:
      let head = (t / 1.85) * Double(Self.columns)
      let k = head - Double(x) - hash(x: x, y: y, seed: 0) * 2.0
      if isOn {
        return (k < 0 ? 0 : (k < 1.2 ? 5 : (k < 5 ? 4 : 3)), -1)
      }
      if abs(Double(x) - head) < 0.7 { return (2, -1) }
      if k > 0 && k < 4 && hash(x: x, y: y, seed: floor(t * 24)) > 0.9 { return (4, -1) }
      return (0, -1)

    case .waves:
      if Double(x) > t * 62.0 - Double(y) * 0.6 { return (0, -1) }
      if t > 2.35 { return (isOn ? 3 : 0, -1) }
      let s = sin(Double(x) * 0.33 - t * 8.0 + Double(y) * 0.3)
      if isOn {
        return (s > 0.65 ? 5 : (s > 0.2 ? 4 : (s < -0.7 ? 2 : 3)), -1)
      }
      return (s > 0.9 ? 1 : 0, -1)

    case .matrix:
      let k = (t - hash(x: x, y: 9, seed: 0) * 1.05) * 26.0 - Double(y + 3)
      guard k >= 0 else { return (0, -1) }
      let g = Int(hash(x: x, y: y, seed: floor(t * 14)) * Double(Self.scrambleGlyphs.count))
      if isOn {
        return k < 1 ? (5, g) : (k < 4 ? (4, g) : (3, -1))
      }
      return k < 1 ? (4, g) : (k < 7 ? (k < 3 ? 2 : 1, g) : (0, -1))

    case .sweep:
      let denom = Double(Self.columns) + Double(Self.rows) * 1.6
      let d = t - (Double(x) + Double(y) * 1.6) / denom * 1.65
      if isOn { return (flash(d), -1) }
      return (abs(d) < 0.03 ? 1 : 0, -1)
    }
  }

  private func flash(_ delta: Double) -> Int {
    if delta < 0 { return 0 }
    if delta < 0.07 { return 5 }
    if delta < 0.22 { return 4 }
    return 3
  }

  private func hash(x: Int, y: Int, seed: Double) -> Double {
    let raw = sin(Double(x) * 127.1 + Double(y) * 311.7 + seed * 74.7) * 43758.5453
    return raw - floor(raw)
  }
}
