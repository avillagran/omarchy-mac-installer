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

/// The omarchy.org 81×19 pixel wordmark drawn with solid, seamless blocks
/// (no grid gaps) on a transparent canvas, using the site's 19-row 5-band
/// vertical luminance gradient and calm auto-cycling TTFX reveals.
///
/// The animation continues seamlessly across all steps (hero on Check and
/// compact below the titlebar on subsequent steps). Respects Reduce Motion.
struct OmarchyWordmark: View {
  let palette: OmarchyPalette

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

  /// Pre-parsed bitmap for fast O(1) lookup inside the Canvas loop.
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

  private static let cycleInterval: TimeInterval = 6.5
  private static let revealDuration: TimeInterval = 1.9
  private static let dissolveDuration: TimeInterval = 0.65

  static let columns = grid[0].count
  static let rows = grid.count

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
      let elapsed = reduceMotion ? 3.2 : max(0, timeline.date.timeIntervalSince(startedAt))
      Canvas { context, size in
        drawFrame(in: &context, size: size, elapsed: elapsed)
      }
      .aspectRatio(CGFloat(Self.columns) / CGFloat(Self.rows), contentMode: .fit)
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
    .accessibilityHint("Click to replay the wordmark animation")
  }

  private func advanceEffect(at now: Date = .now) {
    let all = TTFXEffect.allCases
    if let index = all.firstIndex(of: activeEffect) {
      activeEffect = all[(index + 1) % all.count]
    }
    startedAt = now
  }

  // MARK: Solid gridless Canvas renderer

  private func drawFrame(in context: inout GraphicsContext, size: CGSize, elapsed t: Double) {
    let ramp = palette.fieldRamp
    let cell = min(size.width / Double(Self.columns), size.height / Double(Self.rows))
    guard cell > 0 else { return }
    let offsetX = (size.width - Double(Self.columns) * cell) / 2
    let offsetY = (size.height - Double(Self.rows) * cell) / 2
    // Sub-pixel overlap joins adjacent cells cleanly with zero grid lines.
    let blockSize = cell + 0.55

    let outTime = reduceMotion ? -1.0 : t - (Self.cycleInterval - Self.dissolveDuration)
    let isHold = t >= Self.revealDuration && outTime < 0
    var sheenBand = -99.0
    if isHold && !reduceMotion {
      let band = (t - Self.revealDuration).truncatingRemainder(dividingBy: 3.4) * 58.0 - 10.0
      if band <= Double(Self.columns + Self.rows) {
        sheenBand = band
      }
    }

    for y in 0..<Self.rows {
      let base = Self.rowRamp[y]
      let py = offsetY + Double(y) * cell
      for x in 0..<Self.columns where Self.bitmap[y][x] {
        var level = base

        if !reduceMotion {
          if t < Self.revealDuration {
            let delta = t - revealDelay(for: activeEffect, x: x, y: y)
            if delta < 0 {
              level = 0
            } else if delta < 0.06 {
              level = min(5, base + 2)
            } else if delta < 0.2 {
              level = min(5, base + 1)
            } else {
              level = base
            }
          } else if outTime >= 0 {
            let delta = outTime - hash(x: x, y: y, seed: 9) * (Self.dissolveDuration - 0.25)
            if delta < 0 {
              level = base
            } else if delta < 0.1 {
              level = max(1, base - 1)
            } else if delta < 0.2 {
              level = 1
            } else {
              level = 0
            }
          } else if sheenBand != -99.0, abs(Double(x) + Double(y) * 0.8 - sheenBand) < 1.8 {
            level = min(5, base + 1)
          }
        }

        guard level > 0 else { continue }
        let px = offsetX + Double(x) * cell
        let rect = CGRect(x: px, y: py, width: blockSize, height: blockSize)
        context.fill(Path(rect), with: .color(ramp[min(5, max(1, level))]))
      }
    }
  }

  private func revealDelay(for effect: TTFXEffect, x: Int, y: Int) -> Double {
    let nx = Double(x) / Double(Self.columns)
    let ny = Double(y) / Double(Self.rows)
    switch effect {
    case .decrypt:
      return nx * 0.45 + hash(x: x, y: y, seed: 1) * 0.95
    case .beams:
      let dirX = y.isMultiple(of: 2) ? nx : (1.0 - nx)
      return dirX * 0.72 + hash(x: 3, y: y, seed: 2) * 0.48
    case .laseretch:
      return nx * 1.12 + ny * 0.14 + hash(x: x, y: y, seed: 3) * 0.12
    case .waves:
      return (nx + ny * 0.35) * 0.78 + sin(Double(x) * 0.28 + Double(y) * 0.25) * 0.12
    case .matrix:
      return ny * 0.78 + hash(x: x, y: 7, seed: 4) * 0.58
    case .sweep:
      let centerDist = abs(nx - 0.5) * 2.0
      return centerDist * 0.92 + ny * 0.22
    }
  }

  private func hash(x: Int, y: Int, seed: Double) -> Double {
    let raw = sin(Double(x) * 127.1 + Double(y) * 311.7 + seed * 74.7) * 43758.5453
    return raw - floor(raw)
  }
}
