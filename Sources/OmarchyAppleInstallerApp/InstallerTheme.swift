import AppKit
import Observation
import SwiftUI

/// The six curated Omarchy desktop themes available via the title-bar swatches.
/// Tokyo Night (omarchy.org's default, with signature lime-green brand accent)
/// is the default palette.
enum OmarchyPalette: String, CaseIterable, Identifiable, Sendable {
  case tokyoNight
  case catppuccin
  case matteBlack
  case osakaJade
  case gruvbox
  case rosePineLight

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .tokyoNight: "Tokyo Night"
    case .catppuccin: "Catppuccin"
    case .matteBlack: "Matte Black"
    case .osakaJade: "Osaka Jade"
    case .gruvbox: "Gruvbox"
    case .rosePineLight: "Rosé Pine Light"
    }
  }

  var isLight: Bool {
    self == .rosePineLight
  }

  var colorScheme: ColorScheme {
    isLight ? .light : .dark
  }

  // MARK: Hex tokens

  var bgHex: Int {
    switch self {
    case .tokyoNight: 0x1A_1B26
    case .catppuccin: 0x1E_1E2E
    case .matteBlack: 0x12_1212
    case .osakaJade: 0x11_1C18
    case .gruvbox: 0x28_2828
    case .rosePineLight: 0xFA_F4ED
    }
  }

  var deepHex: Int {
    switch self {
    case .tokyoNight: 0x13_141C
    case .catppuccin: 0x18_1825
    case .matteBlack: 0x0D_0D0D
    case .osakaJade: 0x0B_1411
    case .gruvbox: 0x1D_2021
    case .rosePineLight: 0xF2_E9E1
    }
  }

  var surfaceHex: Int {
    switch self {
    case .tokyoNight: 0x1F_2230
    case .catppuccin: 0x28_2839
    case .matteBlack: 0x18_1818
    case .osakaJade: 0x16_241F
    case .gruvbox: 0x32_302F
    case .rosePineLight: 0xFF_FAF3
    }
  }

  var surface2Hex: Int {
    switch self {
    case .tokyoNight: 0x24_283B
    case .catppuccin: 0x31_3244
    case .matteBlack: 0x22_2222
    case .osakaJade: 0x1D_3029
    case .gruvbox: 0x3C_3836
    case .rosePineLight: 0xEB_E0D6
    }
  }

  var borderHex: Int {
    switch self {
    case .tokyoNight: 0x24_283B
    case .catppuccin: 0x31_3244
    case .matteBlack: 0x26_2626
    case .osakaJade: 0x1D_3029
    case .gruvbox: 0x3C_3836
    case .rosePineLight: 0xE6_DCD2
    }
  }

  var borderStrongHex: Int {
    switch self {
    case .tokyoNight: 0x41_4868
    case .catppuccin: 0x58_5B70
    case .matteBlack: 0x33_3333
    case .osakaJade: 0x3A_5A4C
    case .gruvbox: 0x66_5C54
    case .rosePineLight: 0xCE_CACD
    }
  }

  var textHex: Int {
    switch self {
    case .tokyoNight: 0xC0_CAF5
    case .catppuccin: 0xCD_D6F4
    case .matteBlack: 0xEA_EAEA
    case .osakaJade: 0xC1_C497
    case .gruvbox: 0xD4_BE98
    case .rosePineLight: 0x57_5279
    }
  }

  var secondaryTextHex: Int {
    switch self {
    case .tokyoNight: 0xA9_B1D6
    case .catppuccin: 0xBA_C2DE
    case .matteBlack: 0xBE_BEBE
    case .osakaJade: 0xA7_AB82
    case .gruvbox: 0xBD_AE93
    case .rosePineLight: 0x6E_6A86
    }
  }

  var mutedTextHex: Int {
    switch self {
    case .tokyoNight: 0x8B_93B8
    case .catppuccin: 0x93_99B2
    case .matteBlack: 0x8A_8A8D
    case .osakaJade: 0x7F_8A6C
    case .gruvbox: 0xA8_9984
    case .rosePineLight: 0x79_7593
    }
  }

  var brandHex: Int {
    switch self {
    case .tokyoNight: 0x9E_CE6A
    case .catppuccin: 0x89_B4FA
    case .matteBlack: 0xE6_8E0D
    case .osakaJade: 0x71_CEAC
    case .gruvbox: 0xD8_A657
    case .rosePineLight: 0x28_6983
    }
  }

  var brandInkHex: Int {
    switch self {
    case .tokyoNight: 0x0C_0E10
    case .catppuccin: 0x11_111B
    case .matteBlack: 0x0D_0D0D
    case .osakaJade: 0x0B_1411
    case .gruvbox: 0x1D_2021
    case .rosePineLight: 0xFA_F4ED
    }
  }

  var dangerHex: Int { isLight ? 0xB4_637A : 0xF7_768E }
  var cautionHex: Int { isLight ? 0xEA_9D34 : 0xE0_AF68 }

  /// Six-step luminance ramp matching omarchy.org's HeroPixelField:
  /// `[field-bg, dim, mid, lit, hover, crest]`.
  var fieldRampHex: [Int] {
    switch self {
    case .tokyoNight:
      [0x0E_0E14, 0x39_482E, 0x67_8549, 0x9E_CE6A, 0xBB_DD97, 0xDA_ECC6]
    case .catppuccin:
      [0x10_1019, 0x34_415C, 0x5B_76A4, 0x89_B4FA, 0xAC_CAFC, 0xD2_E2FD]
    case .matteBlack:
      [0x09_0909, 0x4B_310A, 0x92_5B0B, 0xE6_8E0D, 0xEE_B056, 0xF6_D4A3]
    case .osakaJade:
      [0x08_0F0D, 0x22_4A3D, 0x45_8972, 0x71_CEAC, 0x9E_DFC7, 0xCE_F1E4]
    case .gruvbox:
      [0x16_1616, 0x4D_3E25, 0x8E_6E3C, 0xD8_A657, 0xE5_C086, 0xF3_DFBF]
    case .rosePineLight:
      [0xED_E5DC, 0xC4_C6C4, 0x73_98A5, 0x28_6983, 0x1D_4E62, 0x12_3442]
    }
  }

  // MARK: Resolved SwiftUI Colors

  var window: Color { Color(hex: bgHex) }
  var deep: Color { Color(hex: deepHex) }
  var card: Color { Color(hex: surfaceHex) }
  var surface2: Color { Color(hex: surface2Hex) }
  var border: Color { Color(hex: borderHex) }
  var borderStrong: Color { Color(hex: borderStrongHex) }
  var text: Color { Color(hex: textHex) }
  var secondaryText: Color { Color(hex: secondaryTextHex) }
  var mutedText: Color { Color(hex: mutedTextHex) }
  var accent: Color { Color(hex: brandHex) }
  var accentSoft: Color { Color(hex: brandHex).opacity(isLight ? 0.16 : 0.13) }
  var accentText: Color { Color(hex: brandInkHex) }
  var danger: Color { Color(hex: dangerHex) }
  var caution: Color { Color(hex: cautionHex) }
  var fieldRamp: [Color] { fieldRampHex.map { Color(hex: $0) } }
  var fieldBackground: Color { Color(hex: fieldRampHex[0]) }
}

@MainActor @Observable
final class OmarchyThemeStore {
  private static let defaultsKey = "omarchy.installer.palette"

  var selected: OmarchyPalette {
    didSet {
      UserDefaults.standard.set(selected.rawValue, forKey: Self.defaultsKey)
      OmarchyTheme.activePalette = selected
    }
  }

  init() {
    let saved = UserDefaults.standard.string(forKey: Self.defaultsKey)
    let initial = saved.flatMap(OmarchyPalette.init(rawValue:)) ?? .tokyoNight
    self.selected = initial
    OmarchyTheme.activePalette = initial
  }

  func select(_ palette: OmarchyPalette) {
    selected = palette
  }
}

/// Design tokens for the modernized Omarchy installer look: crisp sans +
/// monospace pairing on omarchy.org's live theme tokens.
enum OmarchyTheme {
  @MainActor static var activePalette: OmarchyPalette = .tokyoNight

  // MARK: Dynamic palette properties (kept compatible with existing sheets/tests)

  static var window: Color { currentPalette.window }
  static var deep: Color { currentPalette.deep }
  static var card: Color { currentPalette.card }
  static var surface2: Color { currentPalette.surface2 }
  static var text: Color { currentPalette.text }
  static var secondaryText: Color { currentPalette.secondaryText }
  static var mutedText: Color { currentPalette.mutedText }
  static var separator: Color { currentPalette.borderStrong }
  static var borderSubtle: Color { currentPalette.border }
  static var track: Color { currentPalette.surface2 }
  static var accent: Color { currentPalette.accent }
  static var accentSoft: Color { currentPalette.accentSoft }
  static var accentText: Color { currentPalette.accentText }
  static var success: Color { currentPalette.accent }
  static var danger: Color { currentPalette.danger }
  static var caution: Color { currentPalette.caution }
  static var handle: Color { currentPalette.text }

  static var buttonHover: Color {
    currentPalette.isLight
      ? currentPalette.accent.opacity(0.88) : Color(hex: currentPalette.fieldRampHex[4])
  }
  static var buttonPressed: Color {
    Color(hex: currentPalette.fieldRampHex[2])
  }
  static var buttonHoverText: Color { currentPalette.text }
  static var buttonPressedSurface: Color { currentPalette.borderStrong }

  private static var currentPalette: OmarchyPalette {
    MainActor.assumeIsolated { activePalette }
  }

  // MARK: Metrics

  static let cardRadius: CGFloat = 8
  static let buttonRadius: CGFloat = 7
  static let buttonHeight: CGFloat = 31
  static let buttonTracking: CGFloat = 0.25
  static let helpLineSpacing: CGFloat = 2.5

  // MARK: Type (Geist/SF Pro sans + JetBrains/SF Mono pairing)

  static let title = Font.system(size: 19, weight: .semibold)
  static let heading = Font.system(size: 13.5, weight: .semibold)
  static let eyebrow = mono(10.5, .medium)
  static let body = Font.system(size: 12.5, weight: .regular)
  static let detail = Font.system(size: 11, weight: .regular)
  static let control = Font.system(size: 12, weight: .medium)
  static let button = Font.system(size: 12.5, weight: .semibold)
  static let badge = mono(10.5, .medium)
  static let technical = mono(10.5)
  static let numeral = mono(14, .semibold)

  static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .monospaced)
  }
}

extension View {
  func omarchyHelpText() -> some View {
    font(OmarchyTheme.detail)
      .foregroundStyle(OmarchyTheme.secondaryText)
      .lineSpacing(OmarchyTheme.helpLineSpacing)
      .fixedSize(horizontal: false, vertical: true)
  }

  func omarchyTypography() -> some View {
    font(OmarchyTheme.body)
  }
}

extension Color {
  init(hex: Int, opacity: Double = 1) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255,
      opacity: opacity
    )
  }
}
