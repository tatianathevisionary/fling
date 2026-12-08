import AppKit
import Combine
import SwiftUI

/// Russian / English.
///
/// The code stays English: every user-visible literal (Text, Button, Menu,
/// TextField, .help, menu items) goes through `tr()`, which swaps it for the
/// Russian phrase when the app runs in Russian. Strings with nothing in the
/// table pass through unchanged. Data (tab titles, hosts, device names) is
/// never passed to `tr()`: a page titled "Pause" must stay "Pause".
///
/// Language: follows macOS by default; the "Language" row in the panel and the
/// right-click menu switches it (stored in UserDefaults) and the panel redraws
/// through `LanguageRoot`, without a relaunch.
/// Read and switched from the UI only, on the main thread.
final class Lang: ObservableObject {
    static let shared = Lang()
    private static let key = "lang"   // "ru" | "en"; absent = follow the system

    @Published private(set) var current: String

    private init() {
        if let saved = UserDefaults.standard.string(forKey: Self.key), ["ru", "en"].contains(saved) {
            current = saved
        } else {
            current = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("ru") ? "ru" : "en"
        }
    }

    static var isRussian: Bool { shared.current == "ru" }

    /// Row title: current → other.
    static var switchTitle: String {
        isRussian ? "🇷🇺  Язык: Русский → English" : "🇬🇧  Language: English → Русский"
    }

    static func toggle() {
        let next = isRussian ? "en" : "ru"
        UserDefaults.standard.set(next, forKey: key)
        shared.current = next
    }
}

/// Rebuilds its content when the language changes, so every `tr()` runs again.
struct LanguageRoot<Content: View>: View {
    @ObservedObject private var lang = Lang.shared
    let content: Content

    var body: some View { content.id(lang.current) }
}

func tr<S: StringProtocol>(_ s: S) -> String {
    let text = String(s)
    guard Lang.isRussian, !text.isEmpty else { return text }
    if let ru = RU.exact[text] { return ru }
    for (rx, template) in RU.patterns {
        let range = NSRange(text.startIndex..., in: text)
        if rx.firstMatch(in: text, range: range) != nil {
            let replaced = rx.stringByReplacingMatches(in: text, range: range, withTemplate: template)
            // Only the onboarding text joins browser names into a list; other
            // patterns capture names (TVs, apps, scenes) that must stay as they are.
            return rx === RU.onboarding ? RU.fixList(replaced) : replaced
        }
    }
    return text
}

private enum RU {
    static let exact: [String: String] = [
        "Allow ⌘⇧C in other apps…": "Разрешить ⌘⇧C в других приложениях…",
        "Space": "Пробел",
        // panel
        "Fling needs permission": "Fling нужно разрешение",
        "Grant access": "Дать доступ",
        "Open Settings": "Открыть Настройки",
        "Fling needs catt": "Fling нужен catt",
        "The Cast engine isn't installed. Install it once and Fling will find it.":
            "Движок трансляции не установлен. Установите его один раз — Fling его найдёт.",
        "Copy install command": "Скопировать команду установки",
        "No page open": "Нет открытой страницы",
        "Not a video page": "Это не страница с видео",
        "Not a web page": "Это не веб-страница",
        "castable": "можно транслировать",
        "Casting…": "Отправляю…",
        "Cast this tab": "Отправить эту вкладку",
        "Cast this tab instead": "Отправить эту вкладку вместо",
        "Cast clipboard URL": "Отправить ссылку из буфера",
        "Open at Login": "Запускать при входе",
        "Check for Updates Automatically": "Проверять обновления автоматически",
        "What's New": "Что нового",
        "Updating Fling…": "Fling обновляется…",
        "Fling couldn't download the update. Check the connection and try again.":
            "Fling не смог скачать обновление. Проверьте подключение и попробуйте ещё раз.",
        "✓ Open at Login": "✓ Запускать при входе",
        "Quit Fling": "Выйти из Fling",
        "Playing": "Воспроизводится",
        "Pause": "Пауза",
        "Play": "Играть",
        "Stop casting": "Остановить трансляцию",
        "Chromecast plays media streams, not web pages. Try a video page.":
            "Chromecast показывает видео и звук, а не веб-страницы. Откройте страницу с видео.",
        "Open a tab in Chrome or Safari, then try again.":
            "Откройте вкладку в Chrome или Safari и попробуйте снова.",
        "Source": "Источник",
        "Device": "Устройство",
        "Enter the code on the TV screen": "Введите код с экрана телевизора",
        "Pair": "Связать",
        "Cancel": "Отмена",
        "No device found": "ТВ не найден",
        "Online": "В сети",
        "Offline": "Не в сети",
        "Offline — Fling can't reach this TV": "Не в сети — Fling не достаёт до этого ТВ",
        "Checking…": "Проверяю связь…",
        "Switch": "Сменить",
        // remote
        "Contacting TV…": "Связываюсь с ТВ…",
        "Keyboard captured — keys go to the TV. Esc releases it. Click to turn capture off":
            "Клавиатура управляет ТВ. Esc — вернуть клавиатуру. Нажмите, чтобы отключить захват",
        "Keyboard captured — ← → seek, Space pauses. Esc releases it. Click to turn capture off":
            "Клавиатура управляет трансляцией: ← → перемотка, пробел — пауза. Esc — вернуть клавиатуру. Нажмите, чтобы отключить захват",
        "Keyboard capture is off — click to control the TV from the Mac keyboard":
            "Захват клавиатуры выключен — нажмите, чтобы управлять ТВ с клавиатуры Mac",
        "off": "выкл",
        "Pair once with the TV to unlock apps, the d-pad, and typing.":
            "Один раз свяжите Fling с ТВ — откроются приложения, стрелки и ввод текста.",
        "Turn TV On": "Включить ТВ",
        "Pair with TV": "Связать с ТВ",
        "ON THE TV": "НА ТВ",
        "TV is off": "ТВ выключен",
        "Turn TV off": "Выключить ТВ",
        "Turn TV on": "Включить ТВ",
        "Toggle TV power": "Вкл/выкл ТВ",
        "Back": "Назад",
        "Home": "Домой",
        "or scroll anywhere to move around the TV": "или крутите колёсико / тачпад в любом месте панели",
        "WASD move · E ⏎ OK · Q ⌫ back · ± vol": "WASD ход · E ⏎ OK · Q ⌫ назад · ± громк.",
        "↑↓←→ move · ⏎ OK · ⌫ back · ± vol": "↑↓←→ ход · ⏎ OK · ⌫ назад · ± громк.",
        "space pause · ⇧A D seek · ⌘V paste · esc exit": "пробел пауза · ⇧A D перемотка · ⌘V вставить · esc выйти",
        "space pause · ⇧← → seek · ⌘V paste · esc exit": "пробел пауза · ⇧← → перемотка · ⌘V вставить · esc выйти",
        "Move with the arrow keys": "Управлять стрелками",
        "Move with W A S D (E = OK, Q = Back)": "Управлять W A S D (E = OK, Q = Назад)",
        "Arrow keys": "Стрелки",
        "arrow keys, or scroll anywhere, to move around the TV":
            "стрелки на клавиатуре или колёсико / тачпад — движение по ТВ",
        "Vol −": "Громк −",
        "Vol +": "Громк +",
        "Mute": "Без звука",
        "Hide keyboard": "Скрыть клавиатуру",
        "Show keyboard": "Показать клавиатуру",
        "Keyboard — type on the TV": "Клавиатура — печать на ТВ",
        "Type on TV": "Печать на ТВ",
        "Lands in whatever text field is focused on the TV": "Текст попадёт в поле, выбранное на ТВ",
        "Voice search": "Голосовой поиск",
        "Stop voice search": "Остановить голосовой поиск",
        "Listening — click the mic again when done.": "Слушаю — нажмите микрофон ещё раз, когда закончите.",
        "Keyboard — type on the TV (right-click for options)": "Клавиатура — печать на ТВ (правый клик — настройки)",
        "Live — letters appear as you type": "Сразу — буквы появляются на ТВ по мере ввода",
        "✓ Live — letters appear as you type": "✓ Сразу — буквы появляются на ТВ по мере ввода",
        "Send on Return": "Отправлять по Enter",
        "✓ Send on Return": "✓ Отправлять по Enter",
        "Paste clipboard on the TV": "Вставить из буфера на ТВ",
        "Paste clipboard on the TV  (⌘V)": "Вставить из буфера на ТВ  (⌘V)",
        "Type — shows on the TV live": "Печатайте — сразу на ТВ",
        "Type, Return sends": "Напишите и нажмите Enter",
        "Live typing is on — click to send on Return instead": "Печать сразу включена — нажмите, чтобы отправлять по Enter",
        "Live typing is off — click to turn on": "Печать сразу выключена — нажмите, чтобы включить",
        "TV volume": "Громкость телевизора",
        "TV sound: click to mute / unmute": "Звук ТВ: щёлкните, чтобы выключить / включить",
        // remote pages
        "Arrows": "Стрелки", "Touchpad": "Тачпад", "Numbers": "Цифры", "Media": "Медиа",
        "Remote: arrows, touchpad, number keys or media keys": "Пульт: стрелки, тачпад, цифры или медиаклавиши",
        "Drag on the pad for arrows\nClick for OK, right-click for Back":
            "Ведите по панели — стрелки\nЩелчок — OK, правая кнопка — Назад",
        "Touchpad: drag for arrows, click for OK, right-click for Back, middle-click for Home":
            "Тачпад: ведите — стрелки, щелчок — OK, правая кнопка — Назад, средняя — Домой",
        "Channel +": "Канал +", "Channel −": "Канал −", "CH": "CH",
        "Input": "Источник", "Input source (HDMI, antenna…)": "Источник сигнала (HDMI, антенна…)",
        "Guide": "Телегид", "TV guide": "Телепрограмма",
        "Info": "Инфо", "Programme info": "Сведения о передаче",
        "Settings": "Настройки", "TV settings": "Настройки ТВ",
        "Previous track": "Предыдущий трек", "Next track": "Следующий трек",
        "Rewind": "Перемотка назад", "Fast-forward": "Перемотка вперёд",
        "Play / Pause": "Пауза / Играть", "Stop": "Стоп",
        "Subtitles": "Субтитры", "Audio track": "Звуковая дорожка",
        "Red button": "Красная кнопка", "Green button": "Зелёная кнопка",
        "Yellow button": "Жёлтая кнопка", "Blue button": "Синяя кнопка",
        "Colour buttons — for TV channels and teletext": "Цветные кнопки — для телеканалов и телетекста",
        // favourite apps
        "Click to open on the TV, right-click to edit": "Щелчок — открыть на ТВ, правая кнопка — изменить",
        "Move left": "Сдвинуть влево", "Move right": "Сдвинуть вправо",
        "Rename…": "Переименовать…", "Remove": "Убрать",
        "Add an app": "Добавить приложение",
        "Open on the TV: ": "Открытое на ТВ: ",
        "Enter a package…": "Указать пакет…",
        "Restore the default set": "Вернуть стандартный набор",
        "No more room — remove an app first.": "Мест больше нет — уберите какое-нибудь приложение.",
        "App package, e.g. org.videolan.vlc": "Пакет приложения, например org.videolan.vlc",
        "Button label": "Название на кнопке",
        "Add": "Добавить", "Save": "Сохранить",
        "That doesn't look like an Android package name.": "Это не похоже на имя пакета Android.",
        "Apps open once Fling is paired with the TV.": "Открыть приложение можно, когда Fling связан с ТВ.",
        // more menu, power, sleep timer
        "More: scenes, sleep timer, power": "Ещё: сцены, таймер сна, включение",
        "Turn on the TV": "Включить ТВ", "Turn off the TV": "Выключить ТВ",
        "Sleep timer": "Таймер сна", "Cancel the timer": "Отменить таймер",
        "The TV turns off in ": "ТВ выключится через ",
        "Sleep timer cancelled: another TV was selected.": "Таймер сна отменён: выбран другой ТВ.",
        "Can't turn the TV off: Fling isn't paired with it.": "Не могу выключить ТВ: Fling не связан с ним.",
        // scenes
        "Scenes": "Сцены", "No scenes yet": "Сцен пока нет", "New scene…": "Новая сцена…", "Edit": "Изменить",
        "Stop the scene: ": "Остановить сцену: ",
        "Movie night": "Вечер кино", "Fling — scene": "Fling — сцена", "Scene": "Сцена",
        "A scene runs its steps in order: for example, it turns on the TV, opens an app and sets the volume. Run it from the “⋯” menu in the panel or from the menu-bar icon's right-click menu.":
            "Сцена выполняет шаги по порядку: например, включает ТВ, открывает приложение и ставит громкость. Запустить её можно из меню «⋯» на панели или из меню значка в строке меню (правый щелчок).",
        "Name": "Название", "Switch to this TV first: ": "Сначала переключиться на ТВ: ",
        "Add a step": "Добавить шаг", "Up": "Выше", "Down": "Ниже", "Delete step": "Удалить шаг",
        "Delete scene": "Удалить сцену", "Run": "Запустить",
        "Delete the scene “": "Удалить сцену «", "”?": "»?",
        "Open an app": "Открыть приложение", "Remote button": "Кнопка пульта", "Wait": "Подождать",
        "Open: ": "Открыть: ", "TV volume: ": "Громкость ТВ: ", "Button: ": "Кнопка: ",
        "Wait: ": "Подождать: ", "Sleep timer: ": "Таймер сна: ",
        "Give the scene a name.": "Дайте сцене название.", "Add at least one step.": "Добавьте хотя бы один шаг.",
    
        "No app link known for this app — many TVs won't open it from here. Right-click to edit":
            "Ссылка для открытия этого приложения неизвестна — многие ТВ не откроют его отсюда. Правая кнопка — изменить",
        "Many TVs open only apps with their own app link (YouTube, Netflix…), not by package.":
            "Многие ТВ открывают только приложения со своей ссылкой (YouTube, Netflix…), а по имени пакета — нет.",
        // errors (FlingKit)
        "Clipboard is empty": "Буфер обмена пуст",
        "There's no link on the clipboard.": "В буфере обмена нет ссылки.",
        "No device selected": "Устройство не выбрано",
        "catt is not installed": "catt не установлен",
        "That code doesn't match — read it off the TV again.": "Код не совпадает — посмотрите на экран ТВ ещё раз.",
        "The TV rejected the pairing code. Start over.": "ТВ отклонил код. Начните заново.",
        "This TV session declined voice — use typed search instead.":
            "ТВ не принял голос — наберите запрос текстом.",
        "The TV didn't open voice search.": "ТВ не открыл голосовой поиск.",
        "The TV did not respond. Make sure it is awake, then try again.":
            "ТВ не отвечает. Убедитесь, что он включён, и попробуйте снова.",
        "catt did not finish in time and was stopped. Try again.":
            "catt не успел ответить и был остановлен. Попробуйте снова.",
        // TV connection (FlingKit TVConnectionText)
        "No TV found yet — check that the TV is on and on the same Wi-Fi as this Mac.":
            "Телевизор пока не найден — проверьте, что он включён и в той же сети Wi-Fi, что и этот Mac.",
        "This TV no longer trusts this Mac. That happens after a TV reset or update, or when another device pairs with it as Fling. Click “Pair with TV” and type the code from the TV screen.":
            "Телевизор больше не доверяет этому Mac. Так бывает после сброса или обновления ТВ, а также когда с ним связывается другое устройство под именем Fling. Нажмите «Связать с ТВ» и введите код с экрана телевизора.",
        "The remote isn't paired with the TV. Click “Pair with TV” and type the code from the TV screen.":
            "Пульт не связан с телевизором. Нажмите «Связать с ТВ» и введите код с экрана ТВ.",
        "The remote isn't answering: the TV is off or on another network. Try again when the TV is on.":
            "Пульт не отвечает: телевизор выключен или в другой сети. Попробуйте ещё раз, когда ТВ включится.",
        "The connection to the TV remote dropped. Press again to reconnect.":
            "Связь с пультом ТВ прервалась. Нажмите ещё раз — Fling подключится заново.",
        "The TV didn't answer in time. Try again.": "Телевизор не ответил вовремя. Попробуйте ещё раз.",
        "Reconnecting to the TV…": "Подключаюсь к ТВ заново…",
        "macOS didn't let Fling use its remote key. Press a remote button again and choose “Always Allow” when macOS asks for your password.":
            "macOS не разрешила Fling использовать ключ пульта. Нажмите кнопку пульта ещё раз и выберите «Разрешать всегда», когда macOS попросит пароль.",
        "Fling couldn't prepare this Mac's remote key. Try “Pair with TV” again.":
            "Fling не смог подготовить ключ пульта на этом Mac. Нажмите «Связать с ТВ» ещё раз.",
        "The TV remote didn't work this time. Try again.": "Пульт ТВ сейчас не сработал. Попробуйте ещё раз.",
    ]

    static let patterns: [(NSRegularExpression, String)] = [
        (#"^Back (\d+)s$"#, "Назад $1 с"),
        (#"^Forward (\d+)s$"#, "Вперёд $1 с"),
        (#"^Volume — (\d+)%$"#, "Громкость — $1%"),
        (#"^Now: (.+)$"#, "Сейчас: $1"),
        (#"^Resume on TV at (.+)$"#, "Возобновить на ТВ с $1"),
        (#"^catt failed \(exit (-?\d+)\)$"#, "Ошибка catt (код $1)"),
        (#"^“(.+)” is offline — switch to “(.+)”$"#, "«$1» не в сети — переключиться на «$2»"),
        (#"^Turn on (.+) ▸ Develop ▸ Allow JavaScript from Apple Events to resume videos where you left off\.$"#,
         "Включите в $1 ▸ Разработка ▸ «Разрешить JavaScript из событий Apple», чтобы видео продолжалось с того же места."),
        (#"^macOS asks separately for each app\. Fling needs (.+) so it can read the address of your frontmost tab\.$"#,
         "macOS спрашивает отдельно для каждого приложения. Fling нужен доступ к $1, чтобы читать адрес открытой вкладки."),
        (#"^(\d+) min$"#, "$1 мин"),
        (#"^Update to Fling (.+)$"#, "Обновить Fling до $1"),
        (#"^Fling (.+) is available$"#, "Доступна версия Fling $1"),
        (#"^(\d+) s$"#, "$1 с"),
        (#"^Scene “(.+)”: the TV doesn't report its volume — step skipped\.$"#,
         "Сцена «$1»: ТВ не сообщает громкость — шаг пропущен."),
        (#"^Scene “(.+)” didn't run: TV “(.+)” wasn't found\.$"#,
         "Сцена «$1» не запущена: ТВ «$2» не найден."),
        (#"^Scene “(.+)” stopped: another TV was selected\.$"#,
         "Сцена «$1» остановлена: выбран другой ТВ."),
        (#"^The TV didn't open (.+): Fling knows no app link for it, and most TVs won't open an app by its package name\. Open it from the TV's home screen\.$"#,
         "ТВ не открыл $1: ссылка для этого приложения неизвестна, а по имени пакета большинство ТВ приложения не открывают. Откройте его с главного экрана ТВ."),
        (#"^The TV didn't open (.+): this TV doesn't accept the app's link\. Open it from the TV's home screen\.$"#,
         "ТВ не открыл $1: этот ТВ не принимает ссылку приложения. Откройте его с главного экрана ТВ."),
    ].map { (try! NSRegularExpression(pattern: $0.0, options: [.dotMatchesLineSeparators]), $0.1) }

    static let onboarding = patterns.first { $0.0.pattern.hasPrefix("^macOS asks separately") }!.0

    /// Pieces the onboarding text builds its browser list from.
    static func fixList(_ s: String) -> String {
        s.replacingOccurrences(of: " and ", with: " и ")
         .replacingOccurrences(of: "your browser", with: "вашему браузеру")
    }
}
