import Foundation
import Observation
import OmarchyInstallerUXCore
import SwiftUI

/// Live real-time language selection supporting Latin, CJK, Hangul, Cyrillic,
/// and Arabic RTL — matching omarchy.org's global language switcher.
enum InstallerLanguage: String, CaseIterable, Identifiable, Sendable {
  case en
  case es
  case de
  case fr
  case pt
  case da
  case ja
  case ko
  case zh
  case ru
  case ar

  var id: String { rawValue }

  var shortCode: String { rawValue.uppercased() }

  var nativeName: String {
    switch self {
    case .en: "English"
    case .es: "Español"
    case .de: "Deutsch"
    case .fr: "Français"
    case .pt: "Português"
    case .da: "Dansk"
    case .ja: "日本語"
    case .ko: "한국어"
    case .zh: "简体中文"
    case .ru: "Русский"
    case .ar: "العربية"
    }
  }

  var isRTL: Bool { self == .ar }

  var layoutDirection: LayoutDirection {
    isRTL ? .rightToLeft : .leftToRight
  }

  /// Resolves the best matching supported language from macOS preferred
  /// languages (`Locale.preferredLanguages`), falling back to English.
  static func detectSystemLanguage(
    preferredLanguages: [String] = Locale.preferredLanguages
  ) -> InstallerLanguage {
    for identifier in preferredLanguages {
      let locale = Locale(identifier: identifier)
      let primaryCode =
        locale.language.languageCode?.identifier.lowercased()
        ?? identifier.lowercased()
        .split(whereSeparator: { $0 == "-" || $0 == "_" })
        .first
        .map(String.init)
        ?? identifier.lowercased()
      if let match = InstallerLanguage(rawValue: primaryCode) {
        return match
      }
    }
    return .en
  }
}

@MainActor @Observable
final class InstallerLocalizationStore {
  private static let defaultsKey = "omarchy.installer.language"

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private var isUpdatingInternally = false

  private(set) var isFollowingSystem: Bool

  var language: InstallerLanguage {
    didSet {
      guard !isUpdatingInternally else { return }
      isFollowingSystem = false
      defaults.set(language.rawValue, forKey: Self.defaultsKey)
    }
  }

  init(
    defaults: UserDefaults = .standard,
    preferredLanguages: [String] = Locale.preferredLanguages
  ) {
    self.defaults = defaults
    let saved = defaults.string(forKey: Self.defaultsKey)
    if let override = saved.flatMap(InstallerLanguage.init(rawValue:)) {
      self.isFollowingSystem = false
      self.language = override
    } else {
      self.isFollowingSystem = true
      self.language = InstallerLanguage.detectSystemLanguage(
        preferredLanguages: preferredLanguages)
    }
  }

  func select(_ newLanguage: InstallerLanguage) {
    language = newLanguage
  }

  func useSystemLanguage(preferredLanguages: [String] = Locale.preferredLanguages) {
    defaults.removeObject(forKey: Self.defaultsKey)
    isUpdatingInternally = true
    isFollowingSystem = true
    language = InstallerLanguage.detectSystemLanguage(preferredLanguages: preferredLanguages)
    isUpdatingInternally = false
  }

  func refreshFromSystemIfAutomatic(preferredLanguages: [String] = Locale.preferredLanguages) {
    guard isFollowingSystem else { return }
    let detected = InstallerLanguage.detectSystemLanguage(preferredLanguages: preferredLanguages)
    guard detected != language else { return }
    isUpdatingInternally = true
    language = detected
    isUpdatingInternally = false
  }

  var strings: InstallerStrings {
    InstallerStrings(language: language)
  }
}

struct InstallerStrings: Sendable {
  let language: InstallerLanguage

  private func pick(
    en: String, es: String, de: String, fr: String, pt: String,
    da: String, ja: String, ko: String, zh: String, ru: String, ar: String
  ) -> String {
    switch language {
    case .en: en
    case .es: es
    case .de: de
    case .fr: fr
    case .pt: pt
    case .da: da
    case .ja: ja
    case .ko: ko
    case .zh: zh
    case .ru: ru
    case .ar: ar
    }
  }

  var windowTitle: String {
    pick(
      en: PlainLanguage.windowTitle, es: "Instalador de Omarchy", de: "Omarchy-Installer",
      fr: "Installateur Omarchy", pt: "Instalador Omarchy", da: "Omarchy-installer",
      ja: "Omarchy インストーラー", ko: "Omarchy 설치 프로그램", zh: "Omarchy 安装器",
      ru: "Установщик Omarchy", ar: "مثبّت Omarchy")
  }

  var installPlanHeader: String {
    pick(
      en: "INSTALL PLAN", es: "PLAN DE INSTALACIÓN", de: "INSTALLATIONSPLAN",
      fr: "PLAN D'INSTALLATION", pt: "PLANO DE INSTALAÇÃO", da: "INSTALLATIONSPLAN",
      ja: "インストール計画", ko: "설치 계획", zh: "安装计划",
      ru: "ПЛАН УСТАНОВКИ", ar: "خطة التثبيت")
  }

  // MARK: 5-step sidebar labels

  var stepCheck: String {
    pick(
      en: "Check", es: "Verificar", de: "Prüfen", fr: "Vérifier", pt: "Verificar",
      da: "Tjek", ja: "確認", ko: "검사", zh: "检查", ru: "Проверка", ar: "فحص")
  }
  var stepDiskSplit: String {
    pick(
      en: "Disk Split", es: "Partición", de: "Aufteilung", fr: "Partition", pt: "Partição",
      da: "Diskdeling", ja: "ディスク分割", ko: "디스크 분할", zh: "磁盘分区",
      ru: "Разметка", ar: "تقسيم القرص")
  }
  var stepAuthorize: String {
    pick(
      en: "Authorize", es: "Autorizar", de: "Autorisieren", fr: "Autoriser", pt: "Autorizar",
      da: "Godkend", ja: "認証", ko: "인증", zh: "授权", ru: "Авторизация", ar: "تفويض")
  }
  var stepInstalling: String {
    pick(
      en: "Installing", es: "Instalando", de: "Installation", fr: "Installation", pt: "Instalando",
      da: "Installerer", ja: "インストール中", ko: "설치 중", zh: "正在安装",
      ru: "Установка", ar: "جارٍ التثبيت")
  }
  var stepRecovery: String {
    pick(
      en: "Recovery", es: "Recuperación", de: "Wiederherstellung", fr: "Récupération",
      pt: "Recuperação", da: "Gendannelse", ja: "リカバリ", ko: "복구 모드",
      zh: "恢复模式", ru: "Восстановление", ar: "الاسترداد")
  }

  var stepSubCheck: String {
    pick(
      en: "system scan", es: "análisis", de: "Systemprüfung", fr: "analyse",
      pt: "análise", da: "systemtjek", ja: "システム確認", ko: "시스템 스캔",
      zh: "系统检测", ru: "проверка", ar: "فحص النظام")
  }
  var stepSubDiskSplit: String {
    pick(
      en: "resize APFS", es: "redimensionar APFS", de: "APFS verkleinern",
      fr: "redimensionner", pt: "redimensionar", da: "tilpas APFS",
      ja: "APFS 縮小", ko: "APFS 조절", zh: "调整 APFS", ru: "сжатие APFS", ar: "تحجيم APFS")
  }
  var stepSubAuthorize: String {
    pick(
      en: "machine owner", es: "propietario", de: "Eigentümer", fr: "propriétaire",
      pt: "titular", da: "Mac-ejer", ja: "所有者認証", ko: "기기 소유자",
      zh: "机主凭据", ru: "владелец Mac", ar: "مالك الجهاز")
  }
  var stepSubInstalling: String {
    pick(
      en: "3 checkpoints", es: "3 puntos", de: "3 Prüfpunkte", fr: "3 étapes",
      pt: "3 etapas", da: "3 punkter", ja: "3段階検証", ko: "3개 체크포인트",
      zh: "3 个校验点", ru: "3 этапа", ar: "3 نقاط تحقق")
  }
  var stepSubRecovery: String {
    pick(
      en: "finish boot", es: "finalizar arranque", de: "Start abschließen",
      fr: "finaliser boot", pt: "concluir boot", da: "afslut opstart",
      ja: "起動設定", ko: "부팅 완료", zh: "完成引导", ru: "завершение", ar: "إكمال الإقلاع")
  }

  func stepEyebrow(_ number: Int) -> String {
    switch language {
    case .en: "STEP \(number) OF 5"
    case .es: "PASO \(number) DE 5"
    case .de: "SCHRITT \(number) VON 5"
    case .fr: "ÉTAPE \(number) SUR 5"
    case .pt: "PASSO \(number) DE 5"
    case .da: "TRIN \(number) AF 5"
    case .ja: "ステップ \(number) / 5"
    case .ko: "단계 \(number) / 5"
    case .zh: "第 \(number) / 5 步"
    case .ru: "ШАГ \(number) ИЗ 5"
    case .ar: "الخطوة \(number) من 5"
    }
  }

  // MARK: Welcome / Check

  var readyHeadline: String {
    pick(
      en: "This Mac is ready for Omarchy",
      es: "Este Mac está listo para Omarchy",
      de: "Dieser Mac ist bereit für Omarchy",
      fr: "Ce Mac est prêt pour Omarchy",
      pt: "Este Mac está pronto para o Omarchy",
      da: "Denne Mac er klar til Omarchy",
      ja: "この Mac は Omarchy の準備ができています",
      ko: "이 Mac은 Omarchy를 설치할 준비가 되었습니다",
      zh: "这台 Mac 已准备好安装 Omarchy",
      ru: "Этот Mac готов к установке Omarchy",
      ar: "هذا الـ Mac جاهز لتثبيت Omarchy")
  }

  var readySubtitle: String {
    pick(
      en:
        "Omarchy installs next to macOS. Nothing is erased — you choose which system starts each time you power on.",
      es:
        "Omarchy se instala junto a macOS. No se borra nada: eliges qué sistema arranca cada vez que enciendes el Mac.",
      de:
        "Omarchy wird neben macOS installiert. Nichts wird gelöscht — du wählst bei jedem Start das gewünschte System.",
      fr:
        "Omarchy s'installe à côté de macOS. Rien n'est effacé : vous choisissez quel système démarrer à chaque allumage.",
      pt:
        "O Omarchy instala ao lado do macOS. Nada é apagado — você escolhe qual sistema iniciar ao ligar o Mac.",
      da:
        "Omarchy installeres side om side med macOS. Intet slettes — du vælger system hver gang du tænder.",
      ja: "Omarchy は macOS と共存してインストールされます。データは消去されず、起動のたびにOSを選べます。",
      ko: "Omarchy는 macOS 옆에 설치됩니다. 기존 데이터는 지워지지 않으며, 전원을 켤 때마다 OS를 선택할 수 있습니다.",
      zh: "Omarchy 将与 macOS 并存安装，不会抹掉任何数据——每次开机均可自由选择系统。",
      ru:
        "Omarchy устанавливается рядом с macOS. Ничего не удаляется — выбирайте систему при каждом включении.",
      ar: "يُثبَّت Omarchy بجانب macOS دون مسح أي بيانات — اختر النظام الذي تريد تشغيله في كل مرة.")
  }

  var safeNoteBody: String {
    pick(
      en:
        "You choose how much space Omarchy gets in step 2, and nothing changes on disk until you authorize in step 3.",
      es:
        "En el paso 2 eliges cuánto espacio asignarle y nada cambia en el disco hasta autorizar en el paso 3.",
      de:
        "In Schritt 2 legst du den Speicher fest — bis zur Freigabe in Schritt 3 bleibt die Festplatte unverändert.",
      fr:
        "Vous choisissez l'espace alloué à l'étape 2 et rien ne change sur le disque avant l'autorisation à l'étape 3.",
      pt: "Você escolhe o espaço no passo 2 e nada muda no disco até autorizar no passo 3.",
      da: "Du vælger pladsen i trin 2, og intet ændres på disken før din godkendelse i trin 3.",
      ja: "ステップ2で容量を選びます。ステップ3で認証するまでディスクは一切変更されません。",
      ko: "2단계에서 용량을 선택하며, 3단계에서 인증하기 전까지 디스크는 변경되지 않습니다.",
      zh: "第 2 步选择空间大小；在第 3 步授权前不会修改磁盘。",
      ru: "На шаге 2 выберите размер раздела — до авторизации на шаге 3 диск не изменяется.",
      ar: "تختار المساحة في الخطوة 2، ولن يتغير أي شيء في القرص حتى تمنح التفويض في الخطوة 3.")
  }

  var machineLabel: String {
    pick(
      en: "MACHINE", es: "EQUIPO", de: "GERÄT", fr: "MACHINE", pt: "MÁQUINA",
      da: "MASKINE", ja: "マシン", ko: "기기", zh: "设备", ru: "КОМПЬЮТЕР", ar: "الجهاز")
  }
  var storageLabel: String {
    pick(
      en: "STORAGE", es: "ALMACENAMIENTO", de: "SPEICHER", fr: "STOCKAGE", pt: "ARMAZENAMENTO",
      da: "LAGER", ja: "ストレージ", ko: "저장 공간", zh: "存储空间", ru: "НАКОПИТЕЛЬ", ar: "التخزين")
  }
  var supportLabel: String {
    pick(
      en: "SUPPORT", es: "SOPORTE", de: "STATUS", fr: "SUPPORT", pt: "SUPORTE",
      da: "STATUS", ja: "サポート", ko: "지원", zh: "支持状态", ru: "СТАТУС", ar: "الدعم")
  }
  var channelLabel: String {
    pick(
      en: "CHANNEL", es: "CANAL", de: "KANAL", fr: "CANAL", pt: "CANAL",
      da: "KANAL", ja: "チャンネル", ko: "채널", zh: "通道", ru: "КАНАЛ", ar: "القناة")
  }
  var supportedValue: String {
    pick(
      en: "Supported", es: "Compatible", de: "Unterstützt", fr: "Compatible", pt: "Compatível",
      da: "Understøttet", ja: "対応済み", ko: "지원됨", zh: "已支持", ru: "Поддерживается", ar: "مدعوم")
  }
  var blockedValue: String {
    pick(
      en: "Blocked", es: "Bloqueado", de: "Blockiert", fr: "Bloqué", pt: "Bloqueado",
      da: "Blokeret", ja: "対象外", ko: "차단됨", zh: "不支持", ru: "Заблокировано", ar: "محظور")
  }

  // MARK: Disk Split

  var splitHeadline: String {
    pick(
      en: "Split the disk", es: "Dividir el disco", de: "Speicher aufteilen",
      fr: "Partager le disque", pt: "Dividir o disco", da: "Opdel disken",
      ja: "ディスクを分割", ko: "디스크 분할", zh: "划分磁盘空间",
      ru: "Разделить диск", ar: "تقسيم القرص")
  }
  var splitSubtitle: String {
    pick(
      en:
        "Drag the divider or enter a size. macOS keeps all its files; only free space moves to Omarchy.",
      es:
        "Arrastra el divisor o escribe un tamaño. macOS conserva todos sus archivos; solo el espacio libre pasa a Omarchy.",
      de:
        "Ziehe den Trenner oder gib eine Größe ein. macOS behält alle Daten; nur freier Speicher geht an Omarchy.",
      fr:
        "Glissez le séparateur ou saisissez une taille. macOS garde tous ses fichiers ; seul l'espace libre est alloué.",
      pt:
        "Arraste o divisor ou digite um tamanho. O macOS mantém todos os arquivos; apenas espaço livre vai para o Omarchy.",
      da:
        "Træk skillelinjen eller indtast en størrelse. macOS beholder alle filer; kun ledig plads går til Omarchy.",
      ja: "スライダーをドラッグするか数値を入力します。macOS のデータは維持され、空き容量のみが割り当てられます。",
      ko: "구분선을 드래그하거나 크기를 입력하세요. macOS 파일은 유지되며 여유 공간만 할당됩니다.",
      zh: "拖动分隔滑块或输入容量。macOS 文件完整保留，仅分配可用空间给 Omarchy。",
      ru:
        "Перетащите разделитель или введите размер. Файлы macOS сохранятся — выделяется только свободное место.",
      ar:
        "اسحب الفاصل أو أدخل الحجم. يحتفظ macOS بجميع ملفاته وتُخصَّص المساحة الفارغة فقط لـ Omarchy.")
  }
  var spaceForOmarchy: String {
    pick(
      en: "Omarchy gets", es: "Omarchy recibe", de: "Für Omarchy", fr: "Pour Omarchy",
      pt: "Para Omarchy", da: "Omarchy får", ja: "Omarchy 割当", ko: "Omarchy 할당",
      zh: "Omarchy 空间", ru: "Для Omarchy", ar: "مساحة Omarchy")
  }
  var macOSKeeps: String {
    pick(
      en: "macOS keeps", es: "macOS conserva", de: "macOS behält", fr: "macOS garde",
      pt: "macOS mantém", da: "macOS beholder", ja: "macOS 維持", ko: "macOS 유지",
      zh: "macOS 保留", ru: "Для macOS", ar: "يحتفظ macOS بـ")
  }

  // MARK: Installing & Recovery

  var installingHeadline: String {
    pick(
      en: "Installing Omarchy", es: "Instalando Omarchy", de: "Omarchy wird installiert",
      fr: "Installation d'Omarchy", pt: "Instalando o Omarchy", da: "Installerer Omarchy",
      ja: "Omarchy をインストール中", ko: "Omarchy 설치 중", zh: "正在安装 Omarchy",
      ru: "Установка Omarchy", ar: "جارٍ تثبيت Omarchy")
  }
  var recoveryHeadline: String {
    pick(
      en: "Finish the installation in Recovery",
      es: "Finaliza la instalación en Recuperación",
      de: "Installation in der Wiederherstellung abschließen",
      fr: "Terminer l'installation dans Récupération",
      pt: "Conclua a instalação na Recuperação",
      da: "Afslut installationen i Gendannelse",
      ja: "リカバリでインストールを完了",
      ko: "복구 모드에서 설치 완료",
      zh: "在恢复模式中完成安装",
      ru: "Завершите установку в Recovery",
      ar: "أكمِل التثبيت في وضع الاسترداد")
  }

  // MARK: Buttons

  var continueAction: String {
    pick(
      en: "Continue", es: "Continuar", de: "Fortfahren", fr: "Continuer", pt: "Continuar",
      da: "Fortsæt", ja: "続ける", ko: "계속", zh: "继续", ru: "Продолжить", ar: "متابعة")
  }
  var backAction: String {
    pick(
      en: "Back", es: "Atrás", de: "Zurück", fr: "Retour", pt: "Voltar",
      da: "Tilbage", ja: "戻る", ko: "뒤로", zh: "返回", ru: "Назад", ar: "رجوع")
  }
  var installAction: String {
    pick(
      en: "Install", es: "Instalar", de: "Installieren", fr: "Installer", pt: "Instalar",
      da: "Installer", ja: "インストール", ko: "설치", zh: "安装", ru: "Установить", ar: "تثبيت")
  }
  var shutDownAction: String {
    pick(
      en: "Shut down", es: "Apagar", de: "Ausschalten", fr: "Éteindre", pt: "Desligar",
      da: "Sluk", ja: "システム終了", ko: "시스템 종료", zh: "关机", ru: "Выключить", ar: "إيقاف التشغيل")
  }
  var checkAgainAction: String {
    pick(
      en: "Check again", es: "Comprobar de nuevo", de: "Erneut prüfen", fr: "Vérifier à nouveau",
      pt: "Verificar novamente", da: "Tjek igen", ja: "再チェック", ko: "다시 확인",
      zh: "重新检查", ru: "Проверить снова", ar: "فحص مجددًا")
  }
  var closeAction: String {
    pick(
      en: "Close", es: "Cerrar", de: "Schließen", fr: "Fermer", pt: "Fechar",
      da: "Luk", ja: "閉じる", ko: "닫기", zh: "关闭", ru: "Закрыть", ar: "إغلاق")
  }
  var replayLabel: String {
    pick(
      en: "replay", es: "repetir", de: "neu", fr: "rejouer", pt: "repetir",
      da: "igen", ja: "再生", ko: "재생", zh: "重播", ru: "повтор", ar: "إعادة")
  }

  // MARK: Docked 36-block Background Download Bar

  var autoDownloadLabel: String {
    pick(
      en: "Auto-download", es: "Descarga automática", de: "Auto-Download",
      fr: "Téléchargement auto", pt: "Download automático", da: "Auto-hentning",
      ja: "自動ダウンロード", ko: "자동 다운로드", zh: "自动下载",
      ru: "Автозагрузка", ar: "تنزيل تلقائي")
  }
  var downloadingBackgroundTitle: String {
    pick(
      en: "Downloading Omarchy in background",
      es: "Descargando Omarchy en segundo plano",
      de: "Omarchy wird im Hintergrund geladen",
      fr: "Téléchargement d'Omarchy en arrière-plan",
      pt: "Baixando o Omarchy em segundo plano",
      da: "Henter Omarchy i baggrunden",
      ja: "バックグラウンドで Omarchy をダウンロード中",
      ko: "백그라운드에서 Omarchy 다운로드 중",
      zh: "正在后台下载 Omarchy",
      ru: "Фоновая загрузка Omarchy",
      ar: "جارٍ تنزيل Omarchy في الخلفية")
  }
  var downloadingBackgroundSub: String {
    pick(
      en: "You can configure your disk while Omarchy downloads.",
      es: "Puedes configurar el disco mientras se descarga Omarchy.",
      de: "Du kannst die Festplatte einrichten, während Omarchy lädt.",
      fr: "Vous pouvez configurer votre disque pendant le téléchargement.",
      pt: "Você pode configurar o disco enquanto o Omarchy baixa.",
      da: "Du kan indstille disken, mens Omarchy henter.",
      ja: "ダウンロード中もディスク設定を進められます。",
      ko: "다운로드하는 동안 디스크 분할을 설정할 수 있습니다.",
      zh: "下载期间您可以继续配置磁盘分区。",
      ru: "Вы можете настроить диск, пока Omarchy загружается.",
      ar: "يمكنك إعداد تقسيم القرص أثناء تنزيل Omarchy.")
  }
  var verifyingSHATitle: String {
    pick(
      en: "Verifying SHA-256 signature…",
      es: "Verificando firma SHA-256…",
      de: "SHA-256-Signatur wird geprüft…",
      fr: "Vérification de la signature SHA-256…",
      pt: "Verificando assinatura SHA-256…",
      da: "Verificerer SHA-256-signatur…",
      ja: "SHA-256 署名を検証中…",
      ko: "SHA-256 서명 검증 중…",
      zh: "正在校验 SHA-256 签名…",
      ru: "Проверка подписи SHA-256…",
      ar: "جارٍ التحقق من توقيع SHA-256…")
  }
  var verifyingSHASub: String {
    pick(
      en: "Checking the downloaded image against the signed catalog.",
      es: "Comprobando la imagen descargada contra el catálogo firmado.",
      de: "Das geladene Image wird mit dem signierten Katalog abgeglichen.",
      fr: "Contrôle de l'image téléchargée avec le catalogue signé.",
      pt: "Conferindo a imagem baixada com o catálogo assinado.",
      da: "Kontrollerer imaget mod det signerede katalog.",
      ja: "ダウンロードしたイメージを署名カタログと照合しています。",
      ko: "다운로드한 이미지를 서명된 카탈로그와 대조하는 중입니다.",
      zh: "正在对照已签名目录校验已下载的镜像。",
      ru: "Сверка загруженного образа с подписанным каталогом.",
      ar: "جارٍ مطابقة الصورة المنزّلة مع الكتالوج الموقّع.")
  }
  var payloadVerifiedTitle: String {
    pick(
      en: "Omarchy payload verified · Ready to install",
      es: "Imagen de Omarchy verificada · Lista para instalar",
      de: "Omarchy-Paket verifiziert · Bereit zur Installation",
      fr: "Image Omarchy vérifiée · Prête à installer",
      pt: "Pacote Omarchy verificado · Pronto para instalar",
      da: "Omarchy-pakke verificeret · Klar til installation",
      ja: "Omarchy ペイロード検証済み · インストール準備完了",
      ko: "Omarchy 페이로드 검증 완료 · 설치 준비됨",
      zh: "Omarchy 镜像校验通过 · 可以立即安装",
      ru: "Образ Omarchy проверен · Готов к установке",
      ar: "تم التحقق من حزمة Omarchy · جاهز للتثبيت")
  }
  var payloadVerifiedSub: String {
    pick(
      en: "Signed image cached locally — Install unlocks immediately.",
      es: "Imagen firmada en caché local — Instalar se desbloquea al instante.",
      de: "Signiertes Image lokal zwischengespeichert — Installation sofort frei.",
      fr: "Image signée en cache local — Installation débloquée immédiatement.",
      pt: "Imagem assinada em cache local — Instalar liberado na hora.",
      da: "Signeret image gemt lokalt — Installation låses op med det samme.",
      ja: "署名済みイメージをキャッシュ済み — すぐにインストール可能です。",
      ko: "서명된 이미지가 로컬에 캐시됨 — 즉시 설치할 수 있습니다.",
      zh: "已本地缓存签名镜像——可立即解锁安装。",
      ru: "Подписанный образ в локальном кэше — установка доступна сразу.",
      ar: "تم تخزين الصورة الموقّعة محليًا — التثبيت متاح فورًا.")
  }
  var downloadPausedTitle: String {
    pick(
      en: "Background download paused",
      es: "Descarga en segundo plano pausada",
      de: "Hintergrund-Download pausiert",
      fr: "Téléchargement en arrière-plan en pause",
      pt: "Download em segundo plano pausado",
      da: "Baggrundshentning sat på pause",
      ja: "バックグラウンドダウンロードを一時停止中",
      ko: "백그라운드 다운로드 일시 중지됨",
      zh: "后台下载已暂停",
      ru: "Фоновая загрузка приостановлена",
      ar: "تم إيقاف التنزيل في الخلفية مؤقتًا")
  }
  var downloadPausedSub: String {
    pick(
      en: "Turn on Auto-download to resume fetching in the background.",
      es: "Activa Descarga automática para reanudar en segundo plano.",
      de: "Aktiviere Auto-Download, um im Hintergrund fortzufahren.",
      fr: "Activez Téléchargement auto pour reprendre en arrière-plan.",
      pt: "Ative Download automático para retomar em segundo plano.",
      da: "Slå Auto-hentning til for at fortsætte i baggrunden.",
      ja: "自動ダウンロードをオンにするとバックグラウンド取得を再開します。",
      ko: "백그라운드 다운로드를 재개하려면 자동 다운로드를 켜세요.",
      zh: "开启自动下载以继续在后台获取镜像。",
      ru: "Включите автозагрузку, чтобы возобновить скачивание в фоне.",
      ar: "فعّل التنزيل التلقائي لاستئناف الجلب في الخلفية.")
  }
  var systemLanguageAutoLabel: String {
    pick(
      en: "Auto (macOS)", es: "Automático (macOS)", de: "Automatisch (macOS)",
      fr: "Automatique (macOS)", pt: "Automático (macOS)", da: "Automatisk (macOS)",
      ja: "自動 (macOS)", ko: "자동 (macOS)", zh: "自动 (macOS)",
      ru: "Авто (macOS)", ar: "تلقائي (macOS)")
  }
  var downloadStandbyTitle: String {
    pick(
      en: "Background download ready", es: "Descarga en segundo plano lista",
      de: "Hintergrund-Download bereit", fr: "Téléchargement en arrière-plan prêt",
      pt: "Download em segundo plano pronto", da: "Baggrundshentning klar",
      ja: "バックグラウンドダウンロード待機中", ko: "백그라운드 다운로드 준비됨",
      zh: "后台下载已就绪", ru: "Фоновая загрузка готова",
      ar: "التنزيل في الخلفية جاهز")
  }
  var downloadStandbySub: String {
    pick(
      en: "Starts automatically once your disk plan is prepared.",
      es: "Comienza automáticamente cuando se prepare el plan de disco.",
      de: "Startet automatisch, sobald der Festplattenplan bereit ist.",
      fr: "Démarre automatiquement dès que le plan de disque est prêt.",
      pt: "Começa automaticamente assim que o plano de disco for preparado.",
      da: "Starter automatisk, når diskplanen er klar.",
      ja: "ディスクプランの準備ができ次第、自動で開始されます。",
      ko: "디스크 계획이 준비되면 자동으로 시작됩니다.",
      zh: "磁盘方案准备就绪后自动开始下载。",
      ru: "Начнётся автоматически после подготовки плана диска.",
      ar: "يبدأ تلقائيًا فور تجهيز خطة القرص.")
  }
  var downloadCancelledSub: String {
    pick(
      en: "Download stopped before completion.",
      es: "La descarga se detuvo antes de completarse.",
      de: "Download vor Abschluss gestoppt.",
      fr: "Téléchargement arrêté avant la fin.",
      pt: "Download interrompido antes de concluir.",
      da: "Hentning stoppet før fuldførelse.",
      ja: "完了前にダウンロードが停止しました。",
      ko: "완료되기 전에 다운로드가 중지되었습니다.",
      zh: "下载在完成前已停止。",
      ru: "Загрузка остановлена до завершения.",
      ar: "توقف التنزيل قبل اكتماله.")
  }
  var omarchyImageVerifiedLabel: String {
    pick(
      en: "Omarchy image", es: "Imagen Omarchy", de: "Omarchy-Image",
      fr: "Image Omarchy", pt: "Imagem Omarchy", da: "Omarchy-image",
      ja: "Omarchy イメージ", ko: "Omarchy 이미지", zh: "Omarchy 镜像",
      ru: "Образ Omarchy", ar: "صورة Omarchy")
  }
}
