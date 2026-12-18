import Foundation
import Observation
import SwiftUI

/// The 10 most spoken languages (Ethnologue, total speakers) plus Turkish. Same pattern as CoPi.
enum Lang: String, CaseIterable, Identifiable {
    case en, zh = "zh-Hans", hi, es, ar, fr, bn, pt, ru, ind = "id", tr

    var id: String { rawValue }
    var locale: Locale { Locale(identifier: rawValue) }
    var isRTL: Bool { self == .ar }

    /// Each language names itself, as in the system language list.
    var nativeName: String {
        switch self {
        case .en: "English"
        case .zh: "简体中文"
        case .hi: "हिन्दी"
        case .es: "Español"
        case .ar: "العربية"
        case .fr: "Français"
        case .bn: "বাংলা"
        case .pt: "Português"
        case .ru: "Русский"
        case .ind: "Bahasa Indonesia"
        case .tr: "Türkçe"
        }
    }

    /// First of the user's preferred system languages that DataPath supports, else English.
    static var system: Lang {
        for pref in Locale.preferredLanguages {
            if let match = allCases.first(where: { pref == $0.rawValue || pref.hasPrefix($0.rawValue + "-") }) {
                return match
            }
        }
        return .en
    }
}

enum K: CaseIterable {
    case options, settings, settingsTitle, language, systemLanguage, about, quit, version, aboutBody
    case launchAtLogin, general
    case appearance, theme, matchSystem, themeLight, themeDark, accent
    case versionLabel, updates, updateAuto, updateCheck, updateChecking, upToDate, updateAvailable, updateInstall, updateInstalling, updateFailed, updateNote
    case blue, purple, pink, red, orange, yellow, green, graphite
    case activation, modeAuto, modeMarked, modeAlways, modeOff, modeHint
    case networks, currentNetwork, markNetwork, noWifi, markedNetworks, noMarked, removeNetwork
    case locationNeeded, allowLocation, allowShort, filterReboot
    case statusOn, statusOff, reasonHotspot, reasonNetwork, reasonManual, reasonNone, reasonOff
    case today, thisMonth, usingNow, noActivity, last30s
    case groupSystem, groupCLI, groupOther
    case filterNotInstalled, filterWaiting, filterDisabled, filterFailed, install, openSystemSettings
    case emptyTitle, emptyBody
    case allow, dailyLimit, noLimit, overLimit
    case defaultProfile, reasonScheduled
    case alertLimitWarnTitle, alertLimitWarnBody, alertLimitFullTitle, alertLimitFullBody
    case domains, searchPrompt, copy, domainsEmpty
    case name, advanced, profiles, profile, edit, done, add, delete, noneChoice, activeProfile, profileHint, networkProfiles, schedule, nActive, actionOn, actionOff, startTime, endTime, keepProfile, scheduleHint, dataLimits, appliesTo, scopeActive, period, day, week, month, amount, warnAt, usedOf, notifications, reports, liveMonitor, session, total, byNetwork, noData, since, previous, next, rateFormat, keepOnTop, blocked, idleNow, speedAccessibility, profileLine, blockAllBanner
    case noDaysWarning, allDayHint, portN
    case help, github, reportIssue, showHide, recordShortcut, typeShortcut, shortcutHint
    case onbWindow, onbWelcomeTitle, onbWelcomeBody, onbModesTitle, onbModesBody, onbFilterTitle, onbFilterBody, onbFilterOn
    case onbLocationTitle, onbLocationBody, onbLocationOn, onbNext, onbBack, onbDone
    case onbPermTitle, onbPermBody, permLocationSub, permNotifySub, permFilterSub, permAllowed
    case limitsOn, limitsOff, monitoring, limitsSection, filterRow, notNow, block
    case overview, thisWeek, topAppsWeek, windows, open, reportsDesc, monitorDesc, domainsDesc, display, menuBarShows, mbSpeed, mbToday, mbIcon, speedUnits, unitsBytes, unitsBits, dataSection, exportCSV, resetStats, resetTitle, resetBody, resetConfirm, cancel, exportFailed, todayAccessibility
    case alertQuotaWarnTitle, alertQuotaWarnBody, alertQuotaFullTitle, alertQuotaFullBody
}

enum Strings {
    // Values in Lang.allCases order: en, zh, hi, es, ar, fr, bn, pt, ru, id, tr
    static let table: [K: [String]] = [
        .overview: ["Overview", "概览", "सारांश", "Resumen", "نظرة عامة", "Aperçu", "সংক্ষিপ্ত বিবরণ", "Visão geral", "Обзор", "Ringkasan", "Genel Bakış"],
        .thisWeek: ["This Week", "本周", "इस सप्ताह", "Esta semana", "هذا الأسبوع", "Cette semaine", "এই সপ্তাহ", "Esta semana", "На этой неделе", "Minggu Ini", "Bu Hafta"],
        .topAppsWeek: ["Top Apps This Week", "本周用量最高的 App", "इस सप्ताह शीर्ष ऐप्स", "Apps principales de la semana", "أكثر التطبيقات استخدامًا هذا الأسبوع", "Apps les plus actives cette semaine", "এই সপ্তাহের শীর্ষ অ্যাপ", "Principais apps da semana", "Топ приложений за неделю", "App Teratas Minggu Ini", "Bu Haftanın En Çok Kullananları"],
        .windows: ["Windows", "窗口", "विंडो", "Ventanas", "النوافذ", "Fenêtres", "উইন্ডো", "Janelas", "Окна", "Jendela", "Pencereler"],
        .open: ["Open", "打开", "खोलें", "Abrir", "فتح", "Ouvrir", "খুলুন", "Abrir", "Открыть", "Buka", "Aç"],
        .reportsDesc: ["Usage by day, week and month, per app and network.", "按天、周、月以及按 App 和网络查看用量。", "दिन, सप्ताह और महीने के हिसाब से, ऐप और नेटवर्क के अनुसार उपयोग।", "Uso por día, semana y mes, por app y red.", "الاستخدام حسب اليوم والأسبوع والشهر، لكل تطبيق وشبكة.", "Utilisation par jour, semaine et mois, par app et réseau.", "দিন, সপ্তাহ ও মাস অনুযায়ী, অ্যাপ ও নেটওয়ার্কভেদে ব্যবহার।", "Uso por dia, semana e mês, por app e rede.", "Расход по дням, неделям и месяцам, по приложениям и сетям.", "Penggunaan per hari, minggu, dan bulan, per app dan jaringan.", "Gün, hafta ve ay bazında uygulama ve ağ kullanımı."],
        .monitorDesc: ["Live speed and what each app is using right now.", "实时速度，以及每个 App 当前的用量。", "लाइव गति और हर ऐप अभी क्या इस्तेमाल कर रहा है।", "Velocidad en vivo y qué usa cada app ahora mismo.", "السرعة الحية وما يستخدمه كل تطبيق الآن.", "Vitesse en direct et ce que chaque app utilise en ce moment.", "লাইভ গতি এবং প্রতিটি অ্যাপ এখন কী ব্যবহার করছে।", "Velocidade ao vivo e o que cada app usa agora.", "Скорость в реальном времени и текущий расход каждого приложения.", "Kecepatan langsung dan apa yang dipakai tiap app saat ini.", "Canlı hız ve her uygulamanın şu an ne kullandığı."],
        .domainsDesc: ["Which servers an app talks to.", "查看 App 正在连接哪些服务器。", "कोई ऐप किन सर्वरों से बात करता है।", "Con qué servidores habla una app.", "الخوادم التي يتصل بها التطبيق.", "Les serveurs avec lesquels une app communique.", "কোন অ্যাপ কোন সার্ভারের সঙ্গে যোগাযোগ করে।", "Com quais servidores um app se comunica.", "С какими серверами общается приложение.", "Server mana yang dihubungi sebuah app.", "Bir uygulamanın hangi sunucularla konuştuğu."],
        .display: ["Display", "显示", "प्रदर्शन", "Visualización", "العرض", "Affichage", "প্রদর্শন", "Exibição", "Отображение", "Tampilan data", "Gösterim"],
        .menuBarShows: ["Menu bar shows", "菜单栏显示", "मेन्यू बार में दिखाएँ", "La barra de menús muestra", "شريط القوائم يعرض", "La barre des menus affiche", "মেনু বারে দেখান", "A barra de menus mostra", "В строке меню", "Bilah menu menampilkan", "Menü çubuğu gösterir"],
        .mbSpeed: ["Speed", "速度", "गति", "Velocidad", "السرعة", "Vitesse", "গতি", "Velocidade", "Скорость", "Kecepatan", "Hız"],
        .mbToday: ["Today's total", "今日总量", "आज का कुल", "Total de hoy", "إجمالي اليوم", "Total du jour", "আজকের মোট", "Total de hoje", "Итого за сегодня", "Total hari ini", "Bugünün toplamı"],
        .mbIcon: ["Icon only", "仅图标", "केवल आइकन", "Solo icono", "الأيقونة فقط", "Icône seule", "শুধু আইকন", "Só o ícone", "Только значок", "Ikon saja", "Yalnız simge"],
        .speedUnits: ["Speed units", "速度单位", "गति इकाई", "Unidades de velocidad", "وحدات السرعة", "Unités de vitesse", "গতির একক", "Unidades de velocidade", "Единицы скорости", "Satuan kecepatan", "Hız birimi"],
        .unitsBytes: ["Bytes (MB/s)", "字节 (MB/s)", "बाइट (MB/s)", "Bytes (MB/s)", "بايت (MB/s)", "Octets (MB/s)", "বাইট (MB/s)", "Bytes (MB/s)", "Байты (MB/s)", "Byte (MB/s)", "Bayt (MB/s)"],
        .unitsBits: ["Bits (Mbps)", "比特 (Mbps)", "बिट (Mbps)", "Bits (Mbps)", "بت (Mbps)", "Bits (Mbps)", "বিট (Mbps)", "Bits (Mbps)", "Биты (Mbps)", "Bit (Mbps)", "Bit (Mbps)"],
        .dataSection: ["Data", "数据", "डेटा", "Datos", "البيانات", "Données", "ডেটা", "Dados", "Данные", "Data", "Veri"],
        .exportCSV: ["Export usage as CSV…", "将用量导出为 CSV…", "उपयोग CSV के रूप में निर्यात करें…", "Exportar uso como CSV…", "تصدير الاستخدام بصيغة CSV…", "Exporter l'utilisation en CSV…", "ব্যবহার CSV হিসেবে এক্সপোর্ট করুন…", "Exportar uso como CSV…", "Экспорт расхода в CSV…", "Ekspor penggunaan sebagai CSV…", "Kullanımı CSV olarak dışa aktar…"],
        .resetStats: ["Reset statistics…", "重置统计…", "आँकड़े रीसेट करें…", "Restablecer estadísticas…", "إعادة ضبط الإحصاءات…", "Réinitialiser les statistiques…", "পরিসংখ্যান রিসেট করুন…", "Redefinir estatísticas…", "Сбросить статистику…", "Atur ulang statistik…", "İstatistikleri sıfırla…"],
        .resetTitle: ["Reset all usage statistics?", "重置所有用量统计？", "सभी उपयोग आँकड़े रीसेट करें?", "¿Restablecer todas las estadísticas de uso?", "إعادة ضبط كل إحصاءات الاستخدام؟", "Réinitialiser toutes les statistiques d'utilisation ?", "সব ব্যবহারের পরিসংখ্যান রিসেট করবেন?", "Redefinir todas as estatísticas de uso?", "Сбросить всю статистику расхода?", "Atur ulang semua statistik penggunaan?", "Tüm kullanım istatistikleri sıfırlansın mı?"],
        .resetBody: ["The usage history of all apps and networks is deleted. Quotas and limits start counting from zero. This cannot be undone.", "所有 App 和网络的用量记录将被删除，配额和限制将从零开始计算。此操作无法撤销。", "सभी ऐप और नेटवर्क का उपयोग इतिहास हट जाएगा। कोटा और सीमाएँ शून्य से गिनना शुरू करेंगे। इसे पूर्ववत नहीं किया जा सकता।", "Se borra el historial de uso de todas las apps y redes. Las cuotas y los límites empiezan de cero. No se puede deshacer.", "سيُحذف سجل استخدام كل التطبيقات والشبكات. ستبدأ الحصص والحدود العدّ من الصفر. لا يمكن التراجع عن ذلك.", "L'historique d'utilisation de toutes les apps et de tous les réseaux est supprimé. Les quotas et limites repartent de zéro. Action irréversible.", "সব অ্যাপ ও নেটওয়ার্কের ব্যবহারের ইতিহাস মুছে যাবে। কোটা ও সীমা শূন্য থেকে গণনা শুরু করবে। এটি ফেরানো যাবে না।", "O histórico de uso de todos os apps e redes será apagado. Cotas e limites recomeçam do zero. Isso não pode ser desfeito.", "История расхода всех приложений и сетей будет удалена. Квоты и лимиты начнут отсчёт с нуля. Это нельзя отменить.", "Riwayat penggunaan semua app dan jaringan dihapus. Kuota dan batas mulai dihitung dari nol. Tindakan ini tidak dapat dibatalkan.", "Tüm uygulama ve ağların kullanım geçmişi silinir. Kotalar ve sınırlar sıfırdan saymaya başlar. Bu işlem geri alınamaz."],
        .resetConfirm: ["Reset", "重置", "रीसेट करें", "Restablecer", "إعادة الضبط", "Réinitialiser", "রিসেট", "Redefinir", "Сбросить", "Atur ulang", "Sıfırla"],
        .cancel: ["Cancel", "取消", "रद्द करें", "Cancelar", "إلغاء", "Annuler", "বাতিল", "Cancelar", "Отмена", "Batal", "İptal"],
        .exportFailed: ["The file could not be saved.", "无法保存文件。", "फ़ाइल सहेजी नहीं जा सकी।", "No se pudo guardar el archivo.", "تعذّر حفظ الملف.", "Le fichier n'a pas pu être enregistré.", "ফাইলটি সংরক্ষণ করা যায়নি।", "Não foi possível salvar o arquivo.", "Не удалось сохранить файл.", "Berkas tidak dapat disimpan.", "Dosya kaydedilemedi."],
        .todayAccessibility: ["Today: %@ downloaded, %@ uploaded", "今天：已下载 %@，已上传 %@", "आज: %@ डाउनलोड, %@ अपलोड", "Hoy: %@ descargados, %@ subidos", "اليوم: تنزيل %@، رفع %@", "Aujourd'hui : %@ reçus, %@ envoyés", "আজ: %@ ডাউনলোড, %@ আপলোড", "Hoje: %@ baixados, %@ enviados", "Сегодня: загружено %@, отправлено %@", "Hari ini: unduh %@, unggah %@", "Bugün: %@ indirildi, %@ yüklendi"],
        .block: ["Block","阻止","रोकें","Bloquear","حظر","Bloquer","ব্লক করুন","Bloquear","Заблокировать","Blokir","Engelle"],
        .limitsOn: ["Limits on", "限制已开启", "सीमाएँ चालू", "Límites activos", "الحدود مفعّلة", "Limites actives", "সীমা চালু", "Limites ativos", "Лимиты включены", "Batas aktif", "Sınırlar açık"],
        .limitsOff: ["Limits off", "限制已关闭", "सीमाएँ बंद", "Límites desactivados", "الحدود متوقفة", "Limites inactives", "সীমা বন্ধ", "Limites desativados", "Лимиты выключены", "Batas nonaktif", "Sınırlar kapalı"],
        .monitoring: ["Monitoring", "监控", "निगरानी", "Monitorización", "المراقبة", "Suivi", "পর্যবেক্ষণ", "Monitoramento", "Мониторинг", "Pemantauan", "İzleme"],
        .limitsSection: ["Limits", "限制", "सीमाएँ", "Límites", "الحدود", "Limites", "সীমা", "Limites", "Лимиты", "Batas", "Sınırlar"],
        .filterRow: ["Network Filter", "网络过滤器", "नेटवर्क फ़िल्टर", "Filtro de red", "مرشّح الشبكة", "Filtre réseau", "নেটওয়ার্ক ফিল্টার", "Filtro de rede", "Сетевой фильтр", "Filter jaringan", "Ağ filtresi"],
        .notNow: ["Not now", "暂不", "अभी नहीं", "Ahora no", "ليس الآن", "Pas maintenant", "এখন নয়", "Agora não", "Не сейчас", "Nanti saja", "Şimdi değil"],
        .options: ["Options", "选项", "विकल्प", "Opciones", "خيارات", "Options", "বিকল্প", "Opções", "Параметры", "Opsi", "Seçenekler"],
        .settings: ["Settings…", "设置…", "सेटिंग्स…", "Ajustes…", "الإعدادات…", "Réglages…", "সেটিংস…", "Ajustes…", "Настройки…", "Pengaturan…", "Ayarlar…"],
        .settingsTitle: ["Settings", "设置", "सेटिंग्स", "Ajustes", "الإعدادات", "Réglages", "সেটিংস", "Ajustes", "Настройки", "Pengaturan", "Ayarlar"],
        .language: ["Language", "语言", "भाषा", "Idioma", "اللغة", "Langue", "ভাষা", "Idioma", "Язык", "Bahasa", "Dil"],
        .systemLanguage: ["System Language", "系统语言", "सिस्टम भाषा", "Idioma del sistema", "لغة النظام", "Langue du système", "সিস্টেমের ভাষা", "Idioma do sistema", "Язык системы", "Bahasa Sistem", "Sistem Dili"],
        .about: ["About DataPath", "关于 DataPath", "DataPath के बारे में", "Acerca de DataPath", "حول DataPath", "À propos de DataPath", "DataPath সম্পর্কে", "Sobre o DataPath", "О программе DataPath", "Tentang DataPath", "DataPath Hakkında"],
        .quit: ["Quit DataPath", "退出 DataPath", "DataPath बंद करें", "Salir de DataPath", "إنهاء DataPath", "Quitter DataPath", "DataPath বন্ধ করুন", "Encerrar o DataPath", "Завершить DataPath", "Keluar dari DataPath", "DataPath'den Çık"],
        .launchAtLogin: ["Start DataPath at Login", "登录时启动 DataPath", "लॉगिन पर DataPath शुरू करें", "Abrir DataPath al iniciar sesión", "تشغيل DataPath عند تسجيل الدخول", "Lancer DataPath à la connexion", "লগইনের সময় DataPath চালু করুন", "Iniciar o DataPath ao iniciar sessão", "Запускать DataPath при входе", "Jalankan DataPath saat Masuk", "Girişte DataPath'i Başlat"],
        .appearance: ["Appearance", "外观", "दिखावट", "Apariencia", "المظهر", "Apparence", "চেহারা", "Aparência", "Оформление", "Tampilan", "Görünüm"],
        .theme: ["Theme", "主题", "थीम", "Tema", "السمة", "Thème", "থিম", "Tema", "Тема", "Tema", "Tema"],
        .matchSystem: ["Match System", "跟随系统", "सिस्टम के अनुसार", "Igual que el sistema", "مطابقة النظام", "Suivre le système", "সিস্টেম অনুযায়ী", "Igual ao sistema", "Как в системе", "Ikuti Sistem", "Sistemi Takip Et"],
        .themeLight: ["Light", "浅色", "हल्का", "Claro", "فاتح", "Clair", "হালকা", "Claro", "Светлая", "Terang", "Açık"],
        .themeDark: ["Dark", "深色", "गहरा", "Oscuro", "داكن", "Sombre", "গাঢ়", "Escuro", "Тёмная", "Gelap", "Koyu"],
        .accent: ["Accent Color", "强调色", "एक्सेंट रंग", "Color de énfasis", "لون التمييز", "Couleur d’accentuation", "অ্যাকসেন্ট রং", "Cor de destaque", "Цвет акцента", "Warna aksen", "Vurgu Rengi"],
        .blue: ["Blue", "蓝色", "नीला", "Azul", "أزرق", "Bleu", "নীল", "Azul", "Синий", "Biru", "Mavi"],
        .purple: ["Purple", "紫色", "बैंगनी", "Morado", "بنفسجي", "Violet", "বেগুনি", "Roxo", "Фиолетовый", "Ungu", "Mor"],
        .pink: ["Pink", "粉色", "गुलाबी", "Rosa", "وردي", "Rose", "গোলাপি", "Rosa", "Розовый", "Merah Muda", "Pembe"],
        .red: ["Red", "红色", "लाल", "Rojo", "أحمر", "Rouge", "লাল", "Vermelho", "Красный", "Merah", "Kırmızı"],
        .orange: ["Orange", "橙色", "नारंगी", "Naranja", "برتقالي", "Orange", "কমলা", "Laranja", "Оранжевый", "Oranye", "Turuncu"],
        .yellow: ["Yellow", "黄色", "पीला", "Amarillo", "أصفر", "Jaune", "হলুদ", "Amarelo", "Жёлтый", "Kuning", "Sarı"],
        .green: ["Green", "绿色", "हरा", "Verde", "أخضر", "Vert", "সবুজ", "Verde", "Зелёный", "Hijau", "Yeşil"],
        .graphite: ["Graphite", "石墨色", "ग्रेफ़ाइट", "Grafito", "رمادي غرافيت", "Graphite", "গ্রাফাইট", "Grafite", "Графитовый", "Grafit", "Grafit"],
        .version: ["Version %@", "版本 %@", "संस्करण %@", "Versión %@", "الإصدار %@", "Version %@", "সংস্করণ %@", "Versão %@", "Версия %@", "Versi %@", "Sürüm %@"],
        .aboutBody: ["Shows which apps use your data, live and over time, and can block apps or enforce limits on the networks you choose.", "显示哪些 App 在使用流量（实时和历史），并可在你选择的网络上阻止 App 或执行限制。", "दिखाता है कि कौन-से ऐप आपका डेटा इस्तेमाल करते हैं, लाइव और समय के साथ, और आपके चुने नेटवर्क पर ऐप्स रोक या सीमाएँ लागू कर सकता है।", "Muestra qué apps usan tus datos, en vivo y a lo largo del tiempo, y puede bloquear apps o aplicar límites en las redes que elijas.", "يعرض أي التطبيقات تستخدم بياناتك، مباشرةً وعبر الزمن، ويمكنه حظر التطبيقات أو فرض الحدود على الشبكات التي تختارها.", "Montre quelles apps utilisent vos données, en direct et dans le temps, et peut bloquer des apps ou appliquer des limites sur les réseaux de votre choix.", "কোন অ্যাপ আপনার ডেটা ব্যবহার করছে তা লাইভ ও সময়ের সাথে দেখায়, এবং আপনার বেছে নেওয়া নেটওয়ার্কে অ্যাপ ব্লক বা সীমা কার্যকর করতে পারে।", "Mostra quais apps usam seus dados, ao vivo e ao longo do tempo, e pode bloquear apps ou aplicar limites nas redes que você escolher.", "Показывает, какие приложения расходуют ваши данные, в реальном времени и по периодам, и может блокировать приложения или применять лимиты в выбранных сетях.", "Menampilkan app mana yang memakai data Anda, secara langsung dan dari waktu ke waktu, serta dapat memblokir app atau menegakkan batas di jaringan pilihan Anda.", "Hangi uygulamaların verini kullandığını canlı ve zaman içinde gösterir; seçtiğin ağlarda uygulamaları engelleyebilir veya sınır uygulayabilir."],
        .general: ["General", "通用", "सामान्य", "General", "عام", "Général", "সাধারণ", "Geral", "Основные", "Umum", "Genel"],
        .activation: ["Turn On", "启用时机", "कब चालू हो", "Cuándo activar", "وقت التفعيل", "Quand activer", "কখন চালু হবে", "Quando ativar", "Когда включать", "Kapan aktif", "Ne Zaman Etkin Olsun"],
        .modeAuto: ["Automatically on Hotspots", "在热点上自动启用", "हॉटस्पॉट पर अपने-आप", "Automático en puntos de acceso", "تلقائيًا على نقاط الاتصال", "Automatique sur les partages de connexion", "হটস্পটে স্বয়ংক্রিয়ভাবে", "Automático em pontos de acesso", "Автоматически в точках доступа", "Otomatis di Hotspot", "Hotspot'ta Otomatik"],
        .modeMarked: ["Only on Marked Networks", "仅在已标记的网络上", "केवल चिह्नित नेटवर्क पर", "Solo en redes marcadas", "على الشبكات المحددة فقط", "Uniquement sur les réseaux marqués", "শুধু চিহ্নিত নেটওয়ার্কে", "Somente em redes marcadas", "Только в отмеченных сетях", "Hanya di Jaringan yang Ditandai", "Yalnız İşaretli Ağlarda"],
        .modeAlways: ["Always", "始终", "हमेशा", "Siempre", "دائمًا", "Toujours", "সবসময়", "Sempre", "Всегда", "Selalu", "Her Zaman"],
        .modeOff: ["Off", "关闭", "बंद", "Desactivado", "إيقاف", "Désactivé", "বন্ধ", "Desativado", "Выключено", "Mati", "Kapalı"],
        .modeHint: ["Hotspots are networks macOS marks as expensive, such as an iPhone's Personal Hotspot. Marked networks are chosen in the Limits section.", "热点是 macOS 标记为“按流量计费”的网络，例如 iPhone 的个人热点。已标记的网络在“限制”部分选择。", "हॉटस्पॉट वे नेटवर्क हैं जिन्हें macOS महँगा मानता है, जैसे iPhone का पर्सनल हॉटस्पॉट। चिह्नित नेटवर्क “सीमाएँ” अनुभाग में चुने जाते हैं।", "Los puntos de acceso son redes que macOS marca como costosas, como el Punto de acceso personal del iPhone. Las redes marcadas se eligen en la sección Límites.", "نقاط الاتصال هي شبكات يعدّها macOS مكلفة، مثل نقطة الاتصال الشخصية في iPhone. تُختار الشبكات المحددة في قسم الحدود.", "Les partages de connexion sont des réseaux que macOS juge coûteux, comme le Point d'accès personnel de l'iPhone. Les réseaux marqués se choisissent dans la section Limites.", "হটস্পট হলো সেই নেটওয়ার্ক যা macOS ব্যয়বহুল হিসেবে চিহ্নিত করে, যেমন iPhone-এর পার্সোনাল হটস্পট। চিহ্নিত নেটওয়ার্ক “সীমা” অংশে বেছে নেওয়া হয়।", "Pontos de acesso são redes que o macOS marca como caras, como o Acesso Pessoal do iPhone. As redes marcadas são escolhidas na seção Limites.", "Точки доступа — сети, которые macOS считает платными, например «Режим модема» iPhone. Отмеченные сети выбираются в разделе «Лимиты».", "Hotspot adalah jaringan yang ditandai mahal oleh macOS, seperti Hotspot Pribadi iPhone. Jaringan yang ditandai dipilih di bagian Batas.", "Hotspot'lar macOS'un pahalı olarak işaretlediği ağlardır, örneğin iPhone'un Kişisel Erişim Noktası. İşaretli ağlar Sınırlar bölümünden seçilir."],
        .networks: ["Networks", "网络", "नेटवर्क", "Redes", "الشبكات", "Réseaux", "নেটওয়ার্ক", "Redes", "Сети", "Jaringan", "Ağlar"],
        .currentNetwork: ["Current Network", "当前网络", "वर्तमान नेटवर्क", "Red actual", "الشبكة الحالية", "Réseau actuel", "বর্তমান নেটওয়ার্ক", "Rede atual", "Текущая сеть", "Jaringan Saat Ini", "Mevcut Ağ"],
        .markNetwork: ["Mark This Network", "标记此网络", "यह नेटवर्क चिह्नित करें", "Marcar esta red", "تحديد هذه الشبكة", "Marquer ce réseau", "এই নেটওয়ার্ক চিহ্নিত করুন", "Marcar esta rede", "Отметить эту сеть", "Tandai Jaringan Ini", "Bu Ağı İşaretle"],
        .noWifi: ["Not connected to Wi-Fi", "未连接 Wi-Fi", "Wi-Fi से कनेक्ट नहीं है", "Sin conexión Wi-Fi", "غير متصل بشبكة Wi-Fi", "Non connecté au Wi-Fi", "Wi-Fi-এ সংযুক্ত নয়", "Sem conexão Wi-Fi", "Нет подключения к Wi-Fi", "Tidak terhubung ke Wi-Fi", "Wi-Fi'ye bağlı değil"],
        .markedNetworks: ["Marked Networks", "已标记的网络", "चिह्नित नेटवर्क", "Redes marcadas", "الشبكات المحددة", "Réseaux marqués", "চিহ্নিত নেটওয়ার্ক", "Redes marcadas", "Отмеченные сети", "Jaringan yang Ditandai", "İşaretli Ağlar"],
        .noMarked: ["None", "无", "कोई नहीं", "Ninguna", "لا شيء", "Aucun", "কিছু নেই", "Nenhuma", "Нет", "Tidak ada", "Yok"],
        .removeNetwork: ["Remove “%@”", "移除“%@”", "“%@” हटाएँ", "Quitar “%@”", "إزالة «%@»", "Retirer « %@ »", "“%@” সরান", "Remover “%@”", "Убрать «%@»", "Hapus “%@”", "“%@” ağını çıkar"],
        .locationNeeded: ["Wi-Fi names need Location access.", "读取 Wi-Fi 名称需要定位权限。", "Wi-Fi नाम पढ़ने के लिए स्थान की अनुमति चाहिए।", "Los nombres de Wi-Fi requieren ubicación.", "أسماء شبكات Wi-Fi تتطلب إذن الموقع.", "Les noms Wi-Fi nécessitent la localisation.", "Wi-Fi নাম পড়তে অবস্থানের অনুমতি লাগে।", "Nomes de Wi-Fi exigem localização.", "Для имён Wi-Fi нужен доступ к геопозиции.", "Nama Wi-Fi memerlukan akses lokasi.", "Wi-Fi adları için konum izni gerekir."],
        .allowShort: ["Allow", "允许", "अनुमति दें", "Permitir", "السماح", "Autoriser", "অনুমতি দিন", "Permitir", "Разрешить", "Izinkan", "İzin Ver"],
        .filterReboot: ["Restart your Mac to finish setup.", "请重新启动 Mac 以完成设置。", "सेटअप पूरा करने के लिए Mac को रीस्टार्ट करें।", "Reinicia el Mac para terminar la configuración.", "أعد تشغيل الـ Mac لإكمال الإعداد.", "Redémarrez le Mac pour terminer.", "সেটআপ শেষ করতে Mac রিস্টার্ট করুন।", "Reinicie o Mac para concluir a configuração.", "Перезагрузите Mac, чтобы завершить настройку.", "Mulai ulang Mac untuk menyelesaikan penyiapan.", "Kurulumu bitirmek için Mac'i yeniden başlat."],
        .allowLocation: ["Allow Location Access", "允许访问位置", "स्थान एक्सेस की अनुमति दें", "Permitir acceso a la ubicación", "السماح بالوصول إلى الموقع", "Autoriser la localisation", "অবস্থান অ্যাক্সেসের অনুমতি দিন", "Permitir acesso à localização", "Разрешить доступ к геопозиции", "Izinkan Akses Lokasi", "Konum Erişimine İzin Ver"],
        .statusOn: ["Active", "已启用", "सक्रिय", "Activo", "مفعّل", "Actif", "সক্রিয়", "Ativo", "Включено", "Aktif", "Etkin"],
        .statusOff: ["Not Active", "未启用", "सक्रिय नहीं", "Inactivo", "غير مفعّل", "Inactif", "সক্রিয় নয়", "Inativo", "Выключено", "Tidak Aktif", "Etkin Değil"],
        .reasonHotspot: ["Phone hotspot", "手机热点", "फ़ोन हॉटस्पॉट", "Punto de acceso del móvil", "نقطة اتصال الهاتف", "Partage de connexion", "ফোন হটস্পট", "Ponto de acesso do celular", "Точка доступа телефона", "Hotspot ponsel", "Telefon hotspot'u"],
        .reasonNetwork: ["Network “%@”", "网络“%@”", "नेटवर्क “%@”", "Red «%@»", "الشبكة «%@»", "Réseau « %@ »", "নেটওয়ার্ক “%@”", "Rede “%@”", "Сеть «%@»", "Jaringan “%@”", "“%@” ağı"],
        .reasonManual: ["Always on", "始终启用", "हमेशा चालू", "Siempre activo", "مفعّل دائمًا", "Toujours actif", "সবসময় চালু", "Sempre ativo", "Включено всегда", "Selalu aktif", "Her zaman açık"],
        .reasonNone: ["Not on a selected network", "未连接所选网络", "चुने नेटवर्क पर नहीं", "No estás en una red elegida", "لست على شبكة محددة", "Pas sur un réseau choisi", "বেছে নেওয়া নেটওয়ার্কে নেই", "Fora das redes escolhidas", "Не в выбранной сети", "Tidak di jaringan terpilih", "Seçili bir ağda değil"],
        .reasonOff: ["Turned off in Settings", "已在设置中关闭", "सेटिंग्स में बंद है", "Desactivado en Ajustes", "متوقف من الإعدادات", "Désactivé dans les Réglages", "সেটিংসে বন্ধ আছে", "Desativado nos Ajustes", "Выключено в настройках", "Dimatikan di Pengaturan", "Ayarlar'da kapalı"],
        .today: ["Today", "今天", "आज", "Hoy", "اليوم", "Aujourd'hui", "আজ", "Hoje", "Сегодня", "Hari Ini", "Bugün"],
        .thisMonth: ["This Month", "本月", "इस महीने", "Este mes", "هذا الشهر", "Ce mois-ci", "এই মাস", "Este mês", "В этом месяце", "Bulan Ini", "Bu Ay"],
        .last30s: ["Last 30 seconds", "最近 30 秒", "पिछले 30 सेकंड", "Últimos 30 segundos", "آخر 30 ثانية", "30 dernières secondes", "গত ৩০ সেকেন্ড", "Últimos 30 segundos", "Последние 30 секунд", "30 detik terakhir", "Son 30 saniye"],
        .usingNow: ["Using Now", "正在使用", "अभी उपयोग में", "En uso ahora", "قيد الاستخدام الآن", "En cours", "এখন ব্যবহার হচ্ছে", "Em uso agora", "Сейчас используют", "Sedang Dipakai", "Şu An Kullanan"],
        .groupSystem: ["macOS Services", "macOS 服务", "macOS सेवाएँ", "Servicios de macOS", "خدمات macOS", "Services macOS", "macOS সেবা", "Serviços do macOS", "Службы macOS", "Layanan macOS", "macOS Hizmetleri"],
        .groupCLI: ["Command-Line Tools", "命令行工具", "कमांड-लाइन टूल", "Herramientas de línea de comandos", "أدوات سطر الأوامر", "Outils en ligne de commande", "কমান্ড-লাইন টুল", "Ferramentas de linha de comando", "Утилиты командной строки", "Alat Baris Perintah", "Komut Satırı Araçları"],
        .groupOther: ["Other", "其他", "अन्य", "Otros", "أخرى", "Autres", "অন্যান্য", "Outros", "Прочее", "Lainnya", "Diğer"],
        .noActivity: ["No activity", "无活动", "कोई गतिविधि नहीं", "Sin actividad", "لا يوجد نشاط", "Aucune activité", "কোনো কার্যকলাপ নেই", "Sem atividade", "Нет активности", "Tidak ada aktivitas", "Etkinlik yok"],
        .filterNotInstalled: ["Install the filter to block apps.", "安装过滤器以阻止 App。", "ऐप्स रोकने के लिए फ़िल्टर इंस्टॉल करें।", "Instala el filtro para bloquear apps.", "ثبّت المرشّح لحظر التطبيقات.", "Installez le filtre pour bloquer des apps.", "অ্যাপ ব্লক করতে ফিল্টার ইনস্টল করুন।", "Instale o filtro para bloquear apps.", "Установите фильтр, чтобы блокировать приложения.", "Pasang filter untuk memblokir aplikasi.", "Uygulamaları engellemek için filtreyi kur."],
        .filterWaiting: ["Approve the filter in System Settings.", "请在“系统设置”中批准过滤器。", "सिस्टम सेटिंग्स में फ़िल्टर को मंज़ूरी दें।", "Aprueba el filtro en Ajustes del Sistema.", "وافق على المرشّح في إعدادات النظام.", "Approuvez le filtre dans Réglages Système.", "সিস্টেম সেটিংসে ফিল্টারের অনুমতি দিন।", "Aprove o filtro nos Ajustes do Sistema.", "Разрешите фильтр в Системных настройках.", "Setujui filter di Pengaturan Sistem.", "Filtreyi Sistem Ayarları'nda onayla."],
        .filterDisabled: ["Turn the filter on in System Settings.", "请在“系统设置”中开启过滤器。", "सिस्टम सेटिंग्स में फ़िल्टर चालू करें।", "Activa el filtro en Ajustes del Sistema.", "فعّل المرشّح في إعدادات النظام.", "Activez le filtre dans Réglages Système.", "সিস্টেম সেটিংসে ফিল্টার চালু করুন।", "Ative o filtro nos Ajustes do Sistema.", "Включите фильтр в Системных настройках.", "Aktifkan filter di Pengaturan Sistem.", "Filtreyi Sistem Ayarları'nda aç."],
        .filterFailed: ["The network filter failed: %@", "网络过滤器出错：%@", "नेटवर्क फ़िल्टर विफल: %@", "El filtro de red falló: %@", "فشل مرشّح الشبكة: %@", "Échec du filtre réseau : %@", "নেটওয়ার্ক ফিল্টার ব্যর্থ: %@", "O filtro de rede falhou: %@", "Ошибка сетевого фильтра: %@", "Filter jaringan gagal: %@", "Ağ filtresi başarısız: %@"],
        .install: ["Install", "安装", "इंस्टॉल करें", "Instalar", "تثبيت", "Installer", "ইনস্টল করুন", "Instalar", "Установить", "Pasang", "Kur"],
        .openSystemSettings: ["Open", "打开", "खोलें", "Abrir", "فتح", "Ouvrir", "খুলুন", "Abrir", "Открыть", "Buka", "Aç"],
        .emptyTitle: ["No App Traffic Yet", "暂无 App 流量", "अभी तक कोई ऐप ट्रैफ़िक नहीं", "Aún no hay tráfico de apps", "لا توجد حركة بيانات للتطبيقات بعد", "Aucun trafic d'app pour l'instant", "এখনো কোনো অ্যাপ ট্রাফিক নেই", "Ainda sem tráfego de apps", "Трафика приложений пока нет", "Belum Ada Lalu Lintas App", "Henüz Uygulama Trafiği Yok"],
        .emptyBody: ["Apps that use the network will show up here.", "使用网络的 App 会显示在这里。", "नेटवर्क इस्तेमाल करने वाले ऐप यहाँ दिखेंगे।", "Las apps que usen la red aparecerán aquí.", "ستظهر هنا التطبيقات التي تستخدم الشبكة.", "Les apps qui utilisent le réseau apparaîtront ici.", "যে অ্যাপগুলো নেটওয়ার্ক ব্যবহার করে সেগুলো এখানে দেখা যাবে।", "Os apps que usam a rede aparecerão aqui.", "Здесь появятся приложения, использующие сеть.", "App yang memakai jaringan akan muncul di sini.", "Ağı kullanan uygulamalar burada görünecek."],
        .allow: ["Allow Internet", "允许联网", "इंटरनेट की अनुमति दें", "Permitir internet", "السماح بالإنترنت", "Autoriser Internet", "ইন্টারনেটের অনুমতি দিন", "Permitir internet", "Разрешить интернет", "Izinkan Internet", "İnternete İzin Ver"],
        .dailyLimit: ["Daily Limit", "每日上限", "दैनिक सीमा", "Límite diario", "الحد اليومي", "Limite quotidienne", "দৈনিক সীমা", "Limite diário", "Дневной лимит", "Batas Harian", "Günlük Sınır"],
        .noLimit: ["No Limit", "无上限", "कोई सीमा नहीं", "Sin límite", "بلا حد", "Aucune limite", "সীমা নেই", "Sem limite", "Без лимита", "Tanpa Batas", "Sınır Yok"],
        .overLimit: ["Over the limit", "已超出上限", "सीमा पार", "Límite superado", "تجاوز الحد", "Limite dépassée", "সীমা ছাড়িয়েছে", "Limite excedido", "Лимит превышен", "Melebihi batas", "Sınır aşıldı"],
        .defaultProfile: ["Default", "默认", "डिफ़ॉल्ट", "Predeterminado", "الافتراضي", "Par défaut", "ডিফল্ট", "Padrão", "По умолчанию", "Default", "Varsayılan"],
        .reasonScheduled: ["Scheduled", "按计划启用", "समय-निर्धारित", "Programado", "وفق الجدول", "Planifié", "নির্ধারিত সময়ে", "Agendado", "По расписанию", "Terjadwal", "Zamanlanmış"],
        .alertLimitWarnTitle: ["Data limit almost reached", "即将达到流量上限", "डेटा सीमा लगभग पूरी", "Casi alcanzas el límite de datos", "اقتربت من حد البيانات", "Limite de données presque atteinte", "ডেটা সীমা প্রায় শেষ", "Limite de dados quase atingido", "Лимит данных почти исчерпан", "Batas data hampir tercapai", "Veri sınırına yaklaşıldı"],
        .alertLimitWarnBody: ["%@ of %@ used.", "已使用 %@ / %@。", "%@ / %@ उपयोग हुआ।", "Se usaron %@ de %@.", "تم استخدام %@ من %@.", "%@ utilisés sur %@.", "%@ / %@ ব্যবহৃত।", "%@ de %@ usados.", "Использовано %@ из %@.", "%@ dari %@ terpakai.", "%@ / %@ kullanıldı."],
        .alertLimitFullTitle: ["Data limit reached", "已达到流量上限", "डेटा सीमा पूरी हो गई", "Límite de datos alcanzado", "تم بلوغ حد البيانات", "Limite de données atteinte", "ডেটা সীমা শেষ", "Limite de dados atingido", "Лимит данных исчерпан", "Batas data tercapai", "Veri sınırına ulaşıldı"],
        .alertLimitFullBody: ["All traffic is blocked. %@ of %@ used.", "所有流量已被阻止。已使用 %@ / %@。", "सारा ट्रैफ़िक रोका गया। %@ / %@ उपयोग हुआ।", "Todo el tráfico está bloqueado. Se usaron %@ de %@.", "تم حظر كل الحركة. تم استخدام %@ من %@.", "Tout le trafic est bloqué. %@ utilisés sur %@.", "সব ট্রাফিক ব্লক করা হয়েছে। %@ / %@ ব্যবহৃত।", "Todo o tráfego está bloqueado. %@ de %@ usados.", "Весь трафик заблокирован. Использовано %@ из %@.", "Semua lalu lintas diblokir. %@ dari %@ terpakai.", "Tüm trafik engellendi. %@ / %@ kullanıldı."],
        .alertQuotaWarnTitle: ["%@ is close to its daily limit", "%@ 接近每日上限", "%@ अपनी दैनिक सीमा के करीब है", "%@ está cerca de su límite diario", "%@ يقترب من حده اليومي", "%@ approche de sa limite quotidienne", "%@ তার দৈনিক সীমার কাছাকাছি", "%@ está perto do limite diário", "%@ приближается к дневному лимиту", "%@ mendekati batas hariannya", "%@ günlük sınırına yaklaştı"],
        .alertQuotaWarnBody: ["%@ of %@ used today.", "今天已使用 %@ / %@。", "आज %@ / %@ उपयोग हुआ।", "Hoy se usaron %@ de %@.", "تم اليوم استخدام %@ من %@.", "%@ utilisés sur %@ aujourd'hui.", "আজ %@ / %@ ব্যবহৃত।", "Hoje: %@ de %@ usados.", "Сегодня использовано %@ из %@.", "Hari ini %@ dari %@ terpakai.", "Bugün %@ / %@ kullanıldı."],
        .alertQuotaFullTitle: ["%@ reached its daily limit", "%@ 已达到每日上限", "%@ अपनी दैनिक सीमा तक पहुँच गया", "%@ alcanzó su límite diario", "%@ بلغ حده اليومي", "%@ a atteint sa limite quotidienne", "%@ তার দৈনিক সীমায় পৌঁছেছে", "%@ atingiu o limite diário", "%@ достиг дневного лимита", "%@ mencapai batas hariannya", "%@ günlük sınırına ulaştı"],
        .alertQuotaFullBody: ["Blocked for the rest of the day. %@ of %@ used.", "今天剩余时间已被阻止。已使用 %@ / %@。", "आज के बाकी दिन के लिए रोका गया। %@ / %@ उपयोग हुआ।", "Bloqueada el resto del día. Se usaron %@ de %@.", "محظور لبقية اليوم. تم استخدام %@ من %@.", "Bloquée pour le reste de la journée. %@ utilisés sur %@.", "দিনের বাকি সময় ব্লক করা। %@ / %@ ব্যবহৃত।", "Bloqueado pelo resto do dia. %@ de %@ usados.", "Заблокировано до конца дня. Использовано %@ из %@.", "Diblokir sepanjang sisa hari. %@ dari %@ terpakai.", "Günün geri kalanında engellendi. %@ / %@ kullanıldı."],
        .name: ["Name", "名称", "नाम", "Nombre", "الاسم", "Nom", "নাম", "Nome", "Название", "Nama", "Ad"],
        .advanced: ["Advanced", "高级", "उन्नत", "Avanzado", "متقدم", "Avancé", "উন্নত", "Avançado", "Дополнительно", "Lanjutan", "Gelişmiş"],
        .profiles: ["Profiles", "配置文件", "प्रोफ़ाइल", "Perfiles", "الملفات الشخصية", "Profils", "প্রোফাইল", "Perfis", "Профили", "Profil", "Profiller"],
        .profile: ["Profile", "配置文件", "प्रोफ़ाइल", "Perfil", "الملف الشخصي", "Profil", "প্রোফাইল", "Perfil", "Профиль", "Profil", "Profil"],
        .edit: ["Edit", "编辑", "संपादित करें", "Editar", "تحرير", "Modifier", "সম্পাদনা", "Editar", "Изменить", "Ubah", "Düzenle"],
        .done: ["Done", "完成", "हो गया", "Listo", "تم", "OK", "সম্পন্ন", "Concluir", "Готово", "Selesai", "Bitti"],
        .add: ["Add", "添加", "जोड़ें", "Añadir", "إضافة", "Ajouter", "যোগ করুন", "Adicionar", "Добавить", "Tambah", "Ekle"],
        .delete: ["Delete", "删除", "हटाएँ", "Eliminar", "حذف", "Supprimer", "মুছুন", "Excluir", "Удалить", "Hapus", "Sil"],
        .noneChoice: ["None", "无", "कोई नहीं", "Ninguno", "لا شيء", "Aucun", "কিছু নেই", "Nenhum", "Нет", "Tidak ada", "Yok"],
        .noDaysWarning: ["No day selected, this entry will not run.", "未选择日期,此条目不会运行。", "कोई दिन नहीं चुना गया, यह प्रविष्टि नहीं चलेगी।", "Ningún día seleccionado, esta entrada no se ejecutará.", "لم يتم اختيار أي يوم، لن يعمل هذا الإدخال.", "Aucun jour sélectionné, cette entrée ne s’exécutera pas.", "কোনো দিন নির্বাচিত নেই, এই এন্ট্রি চলবে না।", "Nenhum dia selecionado, esta entrada não será executada.", "Не выбран ни один день, запись не сработает.", "Tidak ada hari dipilih, entri ini tidak akan berjalan.", "Gün seçilmedi, bu kayıt çalışmaz."],
        .allDayHint: ["Start equals end: runs all day.", "开始与结束相同:全天生效。", "प्रारंभ और समाप्ति समान हैं: पूरे दिन चलेगा।", "Inicio y fin iguales: todo el día.", "البداية والنهاية متطابقتان: يعمل طوال اليوم.", "Début et fin identiques : toute la journée.", "শুরু ও শেষ একই: সারাদিন চলবে।", "Início e fim iguais: o dia todo.", "Начало и конец совпадают: весь день.", "Mulai dan selesai sama: sepanjang hari.", "Başlangıç ve bitiş aynı: tüm gün."],
        .portN: ["Port %d", "端口 %d", "पोर्ट %d", "Puerto %d", "المنفذ %d", "Port %d", "পোর্ট %d", "Porta %d", "Порт %d", "Port %d", "Bağlantı noktası %d"],
        .activeProfile: ["Active Profile", "当前配置文件", "सक्रिय प्रोफ़ाइल", "Perfil activo", "الملف النشط", "Profil actif", "সক্রিয় প্রোফাইল", "Perfil ativo", "Активный профиль", "Profil aktif", "Etkin Profil"],
        .profileHint: ["App permissions and limits are edited in the panel’s app list, for the active profile.", "App 的联网权限和上限在面板的 App 列表中编辑，作用于当前配置文件。", "ऐप की अनुमति और सीमाएँ पैनल की ऐप सूची में, सक्रिय प्रोफ़ाइल के लिए बदली जाती हैं।", "Los permisos y límites de las apps se editan en la lista del panel, para el perfil activo.", "تُعدَّل أذونات التطبيقات وحدودها من قائمة التطبيقات في اللوحة، للملف النشط.", "Les autorisations et limites des apps se modifient dans la liste du panneau, pour le profil actif.", "অ্যাপের অনুমতি ও সীমা প্যানেলের অ্যাপ তালিকায়, সক্রিয় প্রোফাইলের জন্য বদলানো হয়।", "As permissões e limites dos apps são editados na lista do painel, para o perfil ativo.", "Разрешения и лимиты приложений меняются в списке на панели для активного профиля.", "Izin dan batas aplikasi diubah di daftar aplikasi pada panel, untuk profil aktif.", "Uygulama izinleri ve sınırları, etkin profil için panelin uygulama listesinden düzenlenir."],
        .networkProfiles: ["Profile per Network", "各网络的配置文件", "नेटवर्क के अनुसार प्रोफ़ाइल", "Perfil por red", "ملف لكل شبكة", "Profil par réseau", "নেটওয়ার্ক অনুযায়ী প্রোফাইল", "Perfil por rede", "Профиль для сети", "Profil per jaringan", "Ağa Göre Profil"],
        .schedule: ["Schedule", "计划", "समय-सारणी", "Programación", "الجدول", "Planification", "সময়সূচি", "Agendamento", "Расписание", "Jadwal", "Zamanlayıcı"],
        .nActive: ["%d active", "已启用 %d 项", "%d सक्रिय", "%d activos", "%d مفعّل", "%d actifs", "%d সক্রিয়", "%d ativos", "Включено: %d", "%d aktif", "%d etkin"],
        .actionOn: ["Turn DataPath on", "开启 DataPath", "DataPath चालू करें", "Activar DataPath", "تشغيل DataPath", "Activer DataPath", "DataPath চালু করুন", "Ativar o DataPath", "Включить DataPath", "Aktifkan DataPath", "DataPath’i aç"],
        .actionOff: ["Turn DataPath off", "关闭 DataPath", "DataPath बंद करें", "Desactivar DataPath", "إيقاف DataPath", "Désactiver DataPath", "DataPath বন্ধ করুন", "Desativar o DataPath", "Выключить DataPath", "Nonaktifkan DataPath", "DataPath’i kapat"],
        .startTime: ["From", "从", "से", "Desde", "من", "De", "থেকে", "De", "С", "Dari", "Başlangıç"],
        .endTime: ["To", "至", "तक", "Hasta", "إلى", "À", "পর্যন্ত", "Até", "До", "Sampai", "Bitiş"],
        .keepProfile: ["Don’t Change Profile", "不更改配置文件", "प्रोफ़ाइल न बदलें", "No cambiar el perfil", "عدم تغيير الملف", "Ne pas changer de profil", "প্রোফাইল বদলাবেন না", "Não alterar o perfil", "Не менять профиль", "Jangan ubah profil", "Profili Değiştirme"],
        .scheduleHint: ["The first matching entry applies. An end time before the start runs past midnight.", "同时匹配时以第一条为准。结束时间早于开始时间表示跨午夜。", "पहली मेल खाती प्रविष्टि लागू होती है। समाप्ति समय शुरू से पहले हो तो वह आधी रात के बाद तक चलता है।", "Se aplica la primera entrada que coincida. Si el fin es anterior al inicio, pasa de medianoche.", "يُطبَّق أول إدخال مطابق. إذا كان الانتهاء قبل البدء فيمتد بعد منتصف الليل.", "La première entrée correspondante s’applique. Une fin avant le début passe minuit.", "প্রথম মিলে যাওয়া এন্ট্রি প্রযোজ্য। শেষের সময় শুরুর আগে হলে তা মধ্যরাত পেরিয়ে চলে।", "Vale a primeira entrada correspondente. Um fim antes do início passa da meia-noite.", "Действует первая подходящая запись. Если конец раньше начала, интервал переходит за полночь.", "Entri pertama yang cocok berlaku. Jika akhir lebih awal dari mulai, berlanjut melewati tengah malam.", "Eşleşen ilk kayıt geçerli olur. Bitiş saati başlangıçtan önceyse gece yarısını aşar."],
        .dataLimits: ["Data Limits", "流量上限", "डेटा सीमाएँ", "Límites de datos", "حدود البيانات", "Limites de données", "ডেটা সীমা", "Limites de dados", "Лимиты данных", "Batas Data", "Veri Limitleri"],
        .appliesTo: ["Applies To", "适用于", "लागू होता है", "Se aplica a", "ينطبق على", "S’applique à", "প্রযোজ্য", "Aplica-se a", "Применяется к", "Berlaku untuk", "Kapsam"],
        .scopeActive: ["While DataPath is active", "DataPath 启用期间", "DataPath सक्रिय रहने पर", "Mientras DataPath está activo", "عندما يكون DataPath مفعّلًا", "Quand DataPath est actif", "DataPath সক্রিয় থাকলে", "Enquanto o DataPath está ativo", "Пока DataPath включён", "Saat DataPath aktif", "DataPath etkinken"],
        .period: ["Period", "周期", "अवधि", "Período", "الفترة", "Période", "সময়কাল", "Período", "Период", "Periode", "Dönem"],
        .day: ["Day", "日", "दिन", "Día", "يوم", "Jour", "দিন", "Dia", "День", "Hari", "Gün"],
        .week: ["Week", "周", "सप्ताह", "Semana", "أسبوع", "Semaine", "সপ্তাহ", "Semana", "Неделя", "Minggu", "Hafta"],
        .month: ["Month", "月", "महीना", "Mes", "شهر", "Mois", "মাস", "Mês", "Месяц", "Bulan", "Ay"],
        .amount: ["Limit", "上限", "सीमा", "Límite", "الحد", "Limite", "সীমা", "Limite", "Лимит", "Batas", "Limit"],
        .warnAt: ["Warn at %d%%", "达到 %d%% 时提醒", "%d%% पर चेतावनी", "Avisar al %d%%", "تنبيه عند %d%%", "Alerte à %d %%", "%d%%-এ সতর্কতা", "Avisar em %d%%", "Предупредить на %d%%", "Peringatan di %d%%", "%%%d’de uyar"],
        .usedOf: ["%@ of %@", "%@ / %@", "%@ / %@", "%@ de %@", "%@ من %@", "%@ sur %@", "%@ / %@", "%@ de %@", "%@ из %@", "%@ dari %@", "%@ / %@"],
        .versionLabel: ["Version", "版本", "संस्करण", "Versión", "الإصدار", "Version", "সংস্করণ", "Versão", "Версия", "Versi", "Sürüm"],
        .updates: ["Updates", "更新", "अपडेट", "Actualizaciones", "التحديثات", "Mises à jour", "আপডেট", "Atualizações", "Обновления", "Pembaruan", "Güncellemeler"],
        .updateAuto: ["Check for Updates Daily", "每天检查更新", "रोज़ अपडेट जाँचें", "Buscar actualizaciones a diario", "التحقق من التحديثات يوميًا", "Rechercher les mises à jour chaque jour", "প্রতিদিন আপডেট দেখুন", "Verificar atualizações diariamente", "Проверять обновления ежедневно", "Periksa pembaruan setiap hari", "Güncellemeleri Günlük Kontrol Et"],
        .updateCheck: ["Check Now", "立即检查", "अभी जाँचें", "Buscar ahora", "تحقق الآن", "Rechercher maintenant", "এখনই দেখুন", "Verificar agora", "Проверить сейчас", "Periksa Sekarang", "Şimdi Kontrol Et"],
        .updateChecking: ["Checking…", "正在检查…", "जाँच हो रही है…", "Buscando…", "جارٍ التحقق…", "Recherche…", "দেখা হচ্ছে…", "Verificando…", "Проверка…", "Memeriksa…", "Kontrol ediliyor…"],
        .upToDate: ["DataPath is up to date", "DataPath 已是最新版本", "DataPath अप टू डेट है", "DataPath está actualizado", "‏DataPath محدَّث", "DataPath est à jour", "DataPath আপ টু ডেট", "O DataPath está atualizado", "DataPath обновлён", "DataPath sudah versi terbaru", "DataPath güncel"],
        .updateAvailable: ["Version %@ is available", "有新版本 %@ 可用", "संस्करण %@ उपलब्ध है", "Versión %@ disponible", "الإصدار %@ متاح", "La version %@ est disponible", "সংস্করণ %@ পাওয়া যাচ্ছে", "A versão %@ está disponível", "Доступна версия %@", "Versi %@ tersedia", "%@ sürümü mevcut"],
        .updateInstall: ["Install and Restart", "安装并重新启动", "इंस्टॉल करें और फिर से शुरू करें", "Instalar y reiniciar", "تثبيت وإعادة التشغيل", "Installer et redémarrer", "ইনস্টল করে আবার চালু করুন", "Instalar e reiniciar", "Установить и перезапустить", "Instal dan Mulai Ulang", "Kur ve Yeniden Başlat"],
        .updateInstalling: ["Installing…", "正在安装…", "इंस्टॉल हो रहा है…", "Instalando…", "جارٍ التثبيت…", "Installation…", "ইনস্টল হচ্ছে…", "Instalando…", "Установка…", "Menginstal…", "Kuruluyor…"],
        .updateFailed: ["Couldn't check for updates", "无法检查更新", "अपडेट की जाँच नहीं हो सकी", "No se pudo buscar actualizaciones", "تعذّر التحقق من التحديثات", "Impossible de rechercher les mises à jour", "আপডেট দেখা যায়নি", "Não foi possível verificar atualizações", "Не удалось проверить обновления", "Tidak dapat memeriksa pembaruan", "Güncellemeler kontrol edilemedi"],
        .updateNote: ["Contacts github.com only when you check. Nothing else is sent.", "仅在检查时连接 github.com，不会发送其他任何内容。", "केवल जाँच करने पर github.com से संपर्क होता है। और कुछ नहीं भेजा जाता।", "Solo se conecta a github.com cuando buscas. No se envía nada más.", "يتصل بـ github.com فقط عند التحقق. لا يُرسل أي شيء آخر.", "Se connecte à github.com uniquement lors d'une recherche. Rien d'autre n'est envoyé.", "শুধু যাচাই করার সময় github.com-এ যোগাযোগ করে। অন্য কিছু পাঠানো হয় না।", "Conecta-se ao github.com apenas quando você verifica. Nada mais é enviado.", "Обращается к github.com только при проверке. Больше ничего не отправляется.", "Hanya menghubungi github.com saat Anda memeriksa. Tidak ada hal lain yang dikirim.", "Yalnızca kontrol ettiğinde github.com'a bağlanır. Başka hiçbir şey gönderilmez."],
        .notifications: ["Notifications", "通知", "सूचनाएँ", "Notificaciones", "الإشعارات", "Notifications", "বিজ্ঞপ্তি", "Notificações", "Уведомления", "Notifikasi", "Bildirimler"],
        .reports: ["Reports", "报告", "रिपोर्ट", "Informes", "التقارير", "Rapports", "প্রতিবেদন", "Relatórios", "Отчёты", "Laporan", "Raporlar"],
        .liveMonitor: ["Live Monitor", "实时监控", "लाइव मॉनिटर", "Monitor en vivo", "المراقب المباشر", "Moniteur en direct", "লাইভ মনিটর", "Monitor ao vivo", "Мониторинг", "Monitor Langsung", "Canlı İzleme"],
        .session: ["Session", "本次会话", "सत्र", "Sesión", "الجلسة", "Session", "সেশন", "Sessão", "Сеанс", "Sesi", "Oturum"],
        .total: ["Total", "总计", "कुल", "Total", "الإجمالي", "Total", "মোট", "Total", "Всего", "Total", "Toplam"],
        .byNetwork: ["By Network", "按网络", "नेटवर्क के अनुसार", "Por red", "حسب الشبكة", "Par réseau", "নেটওয়ার্ক অনুযায়ী", "Por rede", "По сетям", "Per jaringan", "Ağa Göre"],
        .noData: ["No data for this period.", "此时段没有数据。", "इस अवधि का कोई डेटा नहीं।", "Sin datos en este período.", "لا توجد بيانات لهذه الفترة.", "Aucune donnée pour cette période.", "এই সময়ের কোনো ডেটা নেই।", "Sem dados neste período.", "Нет данных за этот период.", "Tidak ada data untuk periode ini.", "Bu dönem için veri yok."],
        .since: ["Since %@", "自 %@ 起", "%@ से", "Desde %@", "منذ %@", "Depuis %@", "%@ থেকে", "Desde %@", "С %@", "Sejak %@", "%@ itibarıyla"],
        .previous: ["Previous", "上一个", "पिछला", "Anterior", "السابق", "Précédent", "আগের", "Anterior", "Назад", "Sebelumnya", "Önceki"],
        .next: ["Next", "下一个", "अगला", "Siguiente", "التالي", "Suivant", "পরের", "Seguinte", "Вперёд", "Berikutnya", "Sonraki"],
        .rateFormat: ["%@/s", "%@/秒", "%@/s", "%@/s", "%@/ث", "%@/s", "%@/s", "%@/s", "%@/с", "%@/dtk", "%@/sn"],
        .keepOnTop: ["Keep on Top", "保持在最前", "सबसे ऊपर रखें", "Mantener encima", "إبقاء في المقدمة", "Garder au premier plan", "সবার উপরে রাখুন", "Manter no topo", "Поверх всех окон", "Selalu di atas", "Üstte Tut"],
        .blocked: ["Blocked", "已阻止", "रोका गया", "Bloqueado", "محظور", "Bloqué", "অবরুদ্ধ", "Bloqueado", "Заблокировано", "Diblokir", "Engellendi"],
        .idleNow: ["No traffic right now", "当前没有流量", "अभी कोई ट्रैफ़िक नहीं", "Sin tráfico ahora", "لا توجد حركة الآن", "Aucun trafic pour l’instant", "এখন কোনো ট্রাফিক নেই", "Sem tráfego no momento", "Сейчас трафика нет", "Tidak ada lalu lintas", "Şu an trafik yok"],
        .speedAccessibility: ["Download %@, upload %@", "下载 %@，上传 %@", "डाउनलोड %@, अपलोड %@", "Descarga %@, subida %@", "تنزيل %@، رفع %@", "Téléchargement %@, envoi %@", "ডাউনলোড %@, আপলোড %@", "Download %@, upload %@", "Загрузка %@, отдача %@", "Unduh %@, unggah %@", "İndirme %@, yükleme %@"],
        .profileLine: ["Profile: %@", "配置文件：%@", "प्रोफ़ाइल: %@", "Perfil: %@", "الملف: %@", "Profil : %@", "প্রোফাইল: %@", "Perfil: %@", "Профиль: %@", "Profil: %@", "Profil: %@"],
        .blockAllBanner: ["Limit reached, all traffic is blocked", "已达上限，所有流量已被阻止", "सीमा पूरी, सारा ट्रैफ़िक रोका गया", "Límite alcanzado, todo el tráfico bloqueado", "بلغ الحد، حُظرت كل الحركة", "Limite atteinte, tout le trafic est bloqué", "সীমা পূর্ণ, সব ট্রাফিক অবরুদ্ধ", "Limite atingido, todo o tráfego bloqueado", "Лимит исчерпан, весь трафик заблокирован", "Batas tercapai, semua lalu lintas diblokir", "Limit doldu, tüm trafik engellendi"],
        .domains: ["Domains", "域名", "डोमेन", "Dominios", "النطاقات", "Domaines", "ডোমেইন", "Domínios", "Домены", "Domain", "Alan Adları"],
        .searchPrompt: ["Search", "搜索", "खोजें", "Buscar", "بحث", "Rechercher", "অনুসন্ধান", "Buscar", "Поиск", "Cari", "Ara"],
        .copy: ["Copy", "拷贝", "कॉपी करें", "Copiar", "نسخ", "Copier", "কপি করুন", "Copiar", "Копировать", "Salin", "Kopyala"],
        .domainsEmpty: ["Watching connections… only while this window is open. Connections shorter than 2 s may not appear.", "正在监视连接…仅在此窗口打开时。短于 2 秒的连接可能不会显示。", "कनेक्शन देखे जा रहे हैं… केवल यह विंडो खुली रहने पर। 2 सेकंड से छोटे कनेक्शन न दिखें।", "Observando conexiones… solo con esta ventana abierta. Las conexiones de menos de 2 s pueden no aparecer.", "جارٍ رصد الاتصالات… فقط أثناء فتح هذه النافذة. قد لا تظهر الاتصالات الأقصر من ثانيتين.", "Surveillance des connexions… uniquement fenêtre ouverte. Les connexions de moins de 2 s peuvent ne pas apparaître.", "সংযোগ দেখা হচ্ছে… শুধু এই উইন্ডো খোলা থাকলে। ২ সেকেন্ডের কম সংযোগ নাও দেখা যেতে পারে।", "Monitorando conexões… só com esta janela aberta. Conexões com menos de 2 s podem não aparecer.", "Соединения отслеживаются только при открытом окне. Короче 2 с могут не отображаться.", "Memantau koneksi… hanya saat jendela ini terbuka. Koneksi kurang dari 2 dtk mungkin tidak muncul.", "Bağlantılar izleniyor… yalnız bu pencere açıkken. 2 sn’den kısa bağlantılar görünmeyebilir."],
        .help: ["Help", "帮助", "सहायता", "Ayuda", "مساعدة", "Aide", "সহায়তা", "Ajuda", "Справка", "Bantuan", "Yardım"],
        .github: ["DataPath on GitHub", "GitHub 上的 DataPath", "GitHub पर DataPath", "DataPath en GitHub", "DataPath على GitHub", "DataPath sur GitHub", "GitHub-এ DataPath", "DataPath no GitHub", "DataPath на GitHub", "DataPath di GitHub", "GitHub'da DataPath"],
        .reportIssue: ["Report an Issue…", "报告问题…", "समस्या की रिपोर्ट करें…", "Informar de un problema…", "الإبلاغ عن مشكلة…", "Signaler un problème…", "সমস্যা জানান…", "Relatar um problema…", "Сообщить о проблеме…", "Laporkan Masalah…", "Sorun Bildir…"],
        .showHide: ["Show/Hide DataPath", "显示/隐藏 DataPath", "DataPath दिखाएँ/छिपाएँ", "Mostrar/ocultar DataPath", "إظهار/إخفاء DataPath", "Afficher/masquer DataPath", "DataPath দেখান/লুকান", "Mostrar/ocultar DataPath", "Показать/скрыть DataPath", "Tampilkan/Sembunyikan DataPath", "DataPath'i Göster/Gizle"],
        .recordShortcut: ["Click to record shortcut", "点按以录制快捷键", "शॉर्टकट रिकॉर्ड करने के लिए क्लिक करें", "Haz clic para grabar un atajo", "انقر لتسجيل اختصار", "Cliquez pour enregistrer un raccourci", "শর্টকাট রেকর্ড করতে ক্লিক করুন", "Clique para gravar um atalho", "Нажмите, чтобы записать сочетание", "Klik untuk merekam pintasan", "Kısayol kaydetmek için tıkla"],
        .typeShortcut: ["Type shortcut…", "请按下快捷键…", "शॉर्टकट दबाएँ…", "Pulsa el atajo…", "اضغط الاختصار…", "Tapez le raccourci…", "শর্টকাট চাপুন…", "Pressione o atalho…", "Нажмите сочетание…", "Tekan pintasan…", "Kısayola bas…"],
        .shortcutHint: ["Use at least one of ⌘, ⌃ or ⌥. Delete clears it, Esc cancels.", "至少使用 ⌘、⌃ 或 ⌥ 中的一个。按 Delete 键清除，按 Esc 键取消。", "⌘, ⌃ या ⌥ में से कम से कम एक का उपयोग करें। Delete से हटाएँ, Esc से रद्द करें।", "Usa al menos ⌘, ⌃ u ⌥. Suprimir lo borra y Esc cancela.", "استخدم واحدًا على الأقل من ⌘ أو ⌃ أو ⌥. يمسحه Delete ويلغي Esc.", "Utilisez au moins ⌘, ⌃ ou ⌥. Supprimer l'efface, Échap annule.", "⌘, ⌃ বা ⌥-এর অন্তত একটি ব্যবহার করুন। Delete মুছে দেয়, Esc বাতিল করে।", "Use pelo menos ⌘, ⌃ ou ⌥. Delete apaga, Esc cancela.", "Используйте хотя бы одну из клавиш ⌘, ⌃ или ⌥. Delete удаляет, Esc отменяет.", "Gunakan setidaknya salah satu dari ⌘, ⌃, atau ⌥. Delete menghapus, Esc membatalkan.", "En az bir ⌘, ⌃ veya ⌥ kullan. Delete siler, Esc iptal eder."],
        .onbWindow: ["Welcome", "欢迎", "स्वागत है", "Bienvenido", "مرحبًا", "Bienvenue", "স্বাগতম", "Boas-vindas", "Добро пожаловать", "Selamat Datang", "Hoş geldin"],
        .onbNext: ["Continue", "继续", "जारी रखें", "Continuar", "متابعة", "Continuer", "চালিয়ে যান", "Continuar", "Продолжить", "Lanjutkan", "Devam"],
        .onbBack: ["Back", "返回", "वापस", "Atrás", "رجوع", "Retour", "পেছনে", "Voltar", "Назад", "Kembali", "Geri"],
        .onbDone: ["Get started", "开始使用", "शुरू करें", "Empezar", "ابدأ", "Commencer", "শুরু করুন", "Começar", "Начать", "Mulai", "Başla"],
        .onbWelcomeTitle: ["Welcome to DataPath", "欢迎使用 DataPath", "DataPath में आपका स्वागत है", "Te damos la bienvenida a DataPath", "مرحبًا بك في DataPath", "Bienvenue dans DataPath", "DataPath-এ স্বাগতম", "Boas-vindas ao DataPath", "Добро пожаловать в DataPath", "Selamat datang di DataPath", "DataPath'e hoş geldin"],
        .onbWelcomeBody: ["See which apps use your data, watch live speed in the menu bar and review reports. Limits are optional.", "查看哪些 App 在使用流量，在菜单栏观察实时速度并查看报告。限制是可选的。", "देखें कौन-से ऐप आपका डेटा इस्तेमाल करते हैं, मेन्यू बार में लाइव स्पीड देखें और रिपोर्ट पढ़ें। सीमाएँ वैकल्पिक हैं।", "Mira qué apps usan tus datos, la velocidad en vivo en la barra de menús y los informes. Los límites son opcionales.", "اعرف أي التطبيقات تستخدم بياناتك، وتابع السرعة الحية في شريط القوائم واطّلع على التقارير. الحدود اختيارية.", "Voyez quelles apps utilisent vos données, la vitesse en direct dans la barre des menus et les rapports. Les limites sont facultatives.", "কোন অ্যাপ আপনার ডেটা ব্যবহার করছে দেখুন, মেনু বারে লাইভ গতি দেখুন এবং রিপোর্ট পড়ুন। সীমা ঐচ্ছিক।", "Veja quais apps usam seus dados, a velocidade ao vivo na barra de menus e os relatórios. Os limites são opcionais.", "Смотрите, какие приложения расходуют ваши данные, скорость в реальном времени в строке меню и отчёты. Лимиты — по желанию.", "Lihat app mana yang memakai data Anda, kecepatan langsung di bilah menu, dan laporan. Batas bersifat opsional.", "Hangi uygulamaların verini kullandığını, menü çubuğunda canlı hızı ve raporları gör. Sınırlar isteğe bağlı."],
        .onbModesTitle: ["Limits (optional)", "限制（可选）", "सीमाएँ (वैकल्पिक)", "Límites (opcional)", "الحدود (اختيارية)", "Limites (facultatif)", "সীমা (ঐচ্ছিক)", "Limites (opcional)", "Лимиты (по желанию)", "Batas (opsional)", "Sınırlar (isteğe bağlı)"],
        .onbModesBody: ["Block apps or set daily limits only where you want them. Automatic mode applies limits over a phone hotspot or a marked Wi-Fi, not at home. Change this in Settings.", "只在你需要的地方阻止 App 或设置每日限额。自动模式会在手机热点或已标记的 Wi-Fi 上应用限制，在家时不应用。可在设置中更改。", "ऐप्स रोकना या रोज़ की सीमा तय करना सिर्फ़ वहीं जहाँ आप चाहें। ऑटो मोड फ़ोन हॉटस्पॉट या चिह्नित Wi-Fi पर सीमाएँ लागू करता है, घर पर नहीं। इसे सेटिंग्स में बदल सकते हैं।", "Bloquea apps o fija límites diarios solo donde quieras. El modo automático aplica los límites con un punto de acceso del móvil o un Wi-Fi marcado, no en casa. Cámbialo en Ajustes.", "احظر التطبيقات أو حدّد حدودًا يومية حيث تريد فقط. يطبّق الوضع التلقائي الحدود عبر نقطة اتصال الهاتف أو شبكة Wi-Fi محدّدة وليس في المنزل. يمكنك تغيير ذلك من الإعدادات.", "Bloquez des apps ou fixez des quotas quotidiens seulement où vous le souhaitez. Le mode automatique applique les limites sur un partage de connexion ou un Wi-Fi marqué, pas à la maison. Modifiable dans les Réglages.", "শুধু যেখানে চান সেখানেই অ্যাপ ব্লক করুন বা দৈনিক সীমা দিন। অটো মোড ফোন হটস্পট বা চিহ্নিত Wi-Fi-তে সীমা প্রয়োগ করে, বাড়িতে নয়। সেটিংসে এটি বদলাতে পারেন।", "Bloqueie apps ou defina limites diários só onde quiser. O modo automático aplica os limites em um ponto de acesso do celular ou em um Wi-Fi marcado, não em casa. Mude nos Ajustes.", "Блокируйте приложения или задавайте дневные лимиты только там, где нужно. Автоматический режим применяет лимиты в точке доступа телефона или отмеченной сети Wi-Fi, но не дома. Это можно изменить в настройках.", "Blokir app atau atur batas harian hanya di tempat yang Anda mau. Mode otomatis menerapkan batas di hotspot ponsel atau Wi-Fi yang ditandai, bukan di rumah. Ubah di Pengaturan.", "Uygulamaları yalnızca istediğin yerde engelle veya günlük sınır koy. Otomatik mod sınırları telefon hotspotunda veya işaretli Wi-Fi'de uygular, evde uygulamaz. Bunu Ayarlar'dan değiştirebilirsin."],
        .onbFilterTitle: ["The network filter", "网络过滤器", "नेटवर्क फ़िल्टर", "El filtro de red", "مرشّح الشبكة", "Le filtre réseau", "নেটওয়ার্ক ফিল্টার", "O filtro de rede", "Сетевой фильтр", "Filter jaringan", "Ağ filtresi"],
        .onbFilterBody: ["The filter is only needed to block apps or enforce limits. Install it now or later; monitoring works without it.", "过滤器仅在阻止 App 或执行限制时才需要。可以现在安装，也可以以后再装；没有它监控照常工作。", "फ़िल्टर सिर्फ़ ऐप्स रोकने या सीमाएँ लागू करने के लिए चाहिए। अभी या बाद में इंस्टॉल करें; इसके बिना निगरानी चलती रहती है।", "El filtro solo hace falta para bloquear apps o aplicar límites. Instálalo ahora o más tarde; la monitorización funciona sin él.", "المرشّح مطلوب فقط لحظر التطبيقات أو فرض الحدود. ثبّته الآن أو لاحقًا؛ المراقبة تعمل بدونه.", "Le filtre n'est nécessaire que pour bloquer des apps ou appliquer des limites. Installez-le maintenant ou plus tard ; le suivi fonctionne sans lui.", "ফিল্টার শুধু অ্যাপ ব্লক করতে বা সীমা কার্যকর করতে লাগে। এখন বা পরে ইনস্টল করুন; এটি ছাড়াও পর্যবেক্ষণ চলে।", "O filtro só é necessário para bloquear apps ou aplicar limites. Instale agora ou depois; o monitoramento funciona sem ele.", "Фильтр нужен только для блокировки приложений и соблюдения лимитов. Установите сейчас или позже; мониторинг работает и без него.", "Filter hanya diperlukan untuk memblokir app atau menegakkan batas. Pasang sekarang atau nanti; pemantauan tetap berjalan tanpanya.", "Filtre yalnızca uygulamaları engellemek veya sınırları uygulamak için gerekir. Şimdi ya da sonra yükle; izleme onsuz da çalışır."],
        .onbFilterOn: ["The filter is on", "过滤器已开启", "फ़िल्टर चालू है", "El filtro está activado", "المرشّح مفعّل", "Le filtre est activé", "ফিল্টার চালু আছে", "O filtro está ativado", "Фильтр включён", "Filter aktif", "Filtre açık"],
        .onbLocationTitle: ["Wi-Fi names", "Wi-Fi 名称", "Wi-Fi नाम", "Nombres de Wi-Fi", "أسماء شبكات Wi-Fi", "Noms Wi-Fi", "Wi-Fi নাম", "Nomes de Wi-Fi", "Имена Wi-Fi", "Nama Wi-Fi", "Wi-Fi adları"],
        .onbLocationBody: ["macOS shares Wi-Fi names only with apps that have Location access. Allow it to mark Wi-Fi networks; phone hotspots work without it.", "macOS 仅向拥有定位权限的 App 提供 Wi-Fi 名称。允许后才能标记 Wi-Fi 网络；手机热点无需此权限。", "macOS Wi-Fi नाम केवल स्थान एक्सेस वाले ऐप्स को देता है। Wi-Fi नेटवर्क चिह्नित करने के लिए अनुमति दें; फ़ोन हॉटस्पॉट इसके बिना भी काम करते हैं।", "macOS solo comparte los nombres de Wi-Fi con apps que tienen acceso a la ubicación. Permítelo para marcar redes Wi-Fi; los puntos de acceso del móvil funcionan sin él.", "لا يشارك macOS أسماء شبكات Wi-Fi إلا مع التطبيقات التي لديها إذن الموقع. اسمح به لتحديد شبكات Wi-Fi؛ تعمل نقاط اتصال الهاتف بدونه.", "macOS ne communique les noms Wi-Fi qu'aux apps ayant accès à la localisation. Autorisez-le pour marquer des réseaux Wi-Fi ; les partages de connexion fonctionnent sans.", "macOS শুধু অবস্থান অ্যাক্সেস থাকা অ্যাপকে Wi-Fi নাম দেয়। Wi-Fi নেটওয়ার্ক চিহ্নিত করতে অনুমতি দিন; ফোন হটস্পট এটি ছাড়াই কাজ করে।", "O macOS só compartilha nomes de Wi-Fi com apps que têm acesso à localização. Permita para marcar redes Wi-Fi; pontos de acesso do celular funcionam sem isso.", "macOS сообщает имена Wi-Fi только приложениям с доступом к геопозиции. Разрешите его, чтобы отмечать сети Wi-Fi; точки доступа телефона работают и без него.", "macOS hanya membagikan nama Wi-Fi ke app yang punya akses lokasi. Izinkan untuk menandai jaringan Wi-Fi; hotspot ponsel berfungsi tanpanya.", "macOS, Wi-Fi adlarını yalnızca Konum erişimi olan uygulamalarla paylaşır. Wi-Fi ağlarını işaretlemek için izin ver; telefon hotspotları bunsuz da çalışır."],
        .onbLocationOn: ["Location access is on", "定位权限已开启", "स्थान एक्सेस चालू है", "El acceso a la ubicación está activado", "الوصول إلى الموقع مفعّل", "La localisation est activée", "অবস্থান অ্যাক্সেস চালু আছে", "O acesso à localização está ativado", "Доступ к геопозиции включён", "Akses lokasi aktif", "Konum erişimi açık"],
        .onbPermTitle: ["Permissions", "权限", "अनुमतियाँ", "Permisos", "الأذونات", "Autorisations", "অনুমতি", "Permissões", "Разрешения", "Izin", "İzinler"],
        .onbPermBody: ["All optional. Monitoring works without any of them.", "均为可选。不授予任何权限也能监控。", "सभी वैकल्पिक हैं। इनके बिना भी निगरानी काम करती है।", "Todo es opcional. La monitorización funciona sin ellos.", "كلها اختيارية. تعمل المراقبة بدونها.", "Tout est facultatif. Le suivi fonctionne sans.", "সবই ঐচ্ছিক। এগুলো ছাড়াই পর্যবেক্ষণ কাজ করে।", "Tudo é opcional. O monitoramento funciona sem elas.", "Всё необязательно. Мониторинг работает и без них.", "Semuanya opsional. Pemantauan tetap berjalan tanpanya.", "Hepsi isteğe bağlı. İzleme bunlar olmadan da çalışır."],
        .permLocationSub: ["To recognize your marked Wi-Fi networks", "用于识别你标记的 Wi-Fi 网络", "आपके चिह्नित Wi-Fi नेटवर्क पहचानने के लिए", "Para reconocer tus redes Wi-Fi marcadas", "للتعرّف على شبكات Wi-Fi التي حدّدتها", "Pour reconnaître vos réseaux Wi-Fi marqués", "আপনার চিহ্নিত Wi-Fi নেটওয়ার্ক চিনতে", "Para reconhecer suas redes Wi-Fi marcadas", "Чтобы узнавать отмеченные сети Wi-Fi", "Untuk mengenali jaringan Wi-Fi yang Anda tandai", "İşaretlediğin Wi-Fi ağlarını tanımak için"],
        .permNotifySub: ["Alerts when a limit is near", "限制将满时提醒", "सीमा के पास पहुँचने पर चेतावनी", "Avisos cuando un límite está cerca", "تنبيهات عند اقتراب الحد", "Alertes quand une limite approche", "সীমার কাছাকাছি হলে সতর্কতা", "Avisos quando um limite está perto", "Оповещения при приближении к лимиту", "Peringatan saat batas hampir tercapai", "Bir sınıra yaklaşıldığında uyarılar"],
        .permFilterSub: ["Only to block apps or enforce limits", "仅用于阻止 App 或执行限制", "केवल ऐप्स ब्लॉक करने या सीमाएँ लागू करने के लिए", "Solo para bloquear apps o aplicar límites", "فقط لحظر التطبيقات أو فرض الحدود", "Seulement pour bloquer des apps ou appliquer des limites", "শুধু অ্যাপ ব্লক বা সীমা প্রয়োগের জন্য", "Só para bloquear apps ou aplicar limites", "Только для блокировки приложений и лимитов", "Hanya untuk memblokir app atau menerapkan batas", "Yalnızca uygulamaları engellemek veya sınırları uygulamak için"],
        .permAllowed: ["Allowed", "已允许", "अनुमत", "Permitido", "مسموح", "Autorisé", "অনুমোদিত", "Permitido", "Разрешено", "Diizinkan", "İzin verildi"],
    ]

    /// Every key exists in every language, nothing is empty, and each translation keeps the English placeholders.
    /// Returns the problems found (empty when fine).
    static func problems() -> [String] {
        func placeholders(_ s: String) -> [String] { s.matches(of: /%[@d]/).map { String($0.output) } }
        var out: [String] = []
        for key in K.allCases {
            let values = table[key] ?? []
            guard values.count == Lang.allCases.count else { out.append("\(key): \(values.count) translations"); continue }
            for (lang, value) in zip(Lang.allCases, values) {
                if value.isEmpty { out.append("\(key) empty in \(lang)") }
                if placeholders(value) != placeholders(values[0]) { out.append("\(key) placeholders differ in \(lang)") }
            }
        }
        for key in table.keys where !K.allCases.contains(key) { out.append("stray key \(key)") }
        return out
    }
}

enum SpeedUnits: String, CaseIterable, Identifiable {
    static let defaultsKey = "speedUnits"
    case bytes, bits
    var id: String { rawValue }
}

/// Current UI language; views re-render when it changes.
@MainActor @Observable
final class Localizer {
    static let shared = Localizer()

    /// nil follows the system language.
    var choice: Lang? = UserDefaults.standard.string(forKey: "language").flatMap(Lang.init(rawValue:)) {
        didSet { UserDefaults.standard.set(choice?.rawValue, forKey: "language") }
    }

    var lang: Lang { choice ?? .system }

    func callAsFunction(_ key: K, _ args: CVarArg...) -> String {
        let value = Strings.table[key]![Lang.allCases.firstIndex(of: lang)!]
        return args.isEmpty ? value : String(format: value, locale: lang.locale, arguments: args)
    }

    /// Bytes (MB/s) or bits (Mbps) for every speed shown; observable, so views redraw when it changes.
    var speedUnits: SpeedUnits = SpeedUnits(rawValue: UserDefaults.standard.string(forKey: SpeedUnits.defaultsKey) ?? "") ?? .bytes {
        didSet { UserDefaults.standard.set(speedUnits.rawValue, forKey: SpeedUnits.defaultsKey) }
    }

    /// Speed like "1.2 MB/s" (or "9.6 Mbps"); below 1 kB/s in kB so that idle reads "0 KB/s".
    func rate(_ bytesPerSecond: Double) -> String {
        if speedUnits == .bits { return Self.bitRate(bytesPerSecond, locale: lang.locale) }
        let n = Int64(max(0, min(bytesPerSecond, 1e15)))
        let text = n < 1000 ? n.formatted(.byteCount(style: .decimal, allowedUnits: .kb, spellsOutZero: false).locale(lang.locale))
                            : bytes(UInt64(n))
        return self(.rateFormat, text)
    }

    /// Bits per second in decimal units: "0 Kbps", "960 Kbps", "9.6 Mbps", "1.2 Gbps".
    nonisolated static func bitRate(_ bytesPerSecond: Double, locale: Locale) -> String {
        let bits = max(0, min(bytesPerSecond, 1e15)) * 8
        let (value, unit) = bits < 1e6 ? (bits / 1e3, "Kbps") : bits < 1e9 ? (bits / 1e6, "Mbps") : (bits / 1e9, "Gbps")
        let digits = value < 100 && bits >= 1e6 ? 1 : 0
        return value.formatted(.number.precision(.fractionLength(0...digits)).locale(locale)) + " " + unit
    }

    /// Bytes in the chosen language's number style.
    func bytes(_ n: UInt64) -> String {
        Int64(clamping: n).formatted(.byteCount(style: .decimal, spellsOutZero: false).locale(lang.locale))
    }
}

@MainActor let L = Localizer.shared

/// Applies the chosen language's locale (dates, digits) and writing direction to a view tree.
struct Localized<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .environment(\.locale, L.lang.locale)
            .environment(\.layoutDirection, L.lang.isRTL ? .rightToLeft : .leftToRight)
            .modifier(AccentTint())
    }
}
