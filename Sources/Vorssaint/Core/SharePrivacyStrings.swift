// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

struct SharePrivacyStrings {
    let title: String
    let caption: String
    let limits: String
    let always: String
    let mirroring: String
    let notice: String
    let sharingNow: String
    let hiddenNow: String
    let cannotDetect: String
}

extension FeatureStrings {
    static func sharePrivacy(_ language: AppLanguage) -> SharePrivacyStrings {
        switch language {
        case .enUS: return .init(
            title: "Screen sharing privacy",
            caption: "Hides Vorssaint’s windows from the people watching while your screen is shared or recorded. You still see them.",
            limits: "Windows already open can show for a moment as sharing starts; hiding all the time avoids that. While hidden, they are also missing from your own screenshots and recordings. Menu bar items and the camera preview always show. A share that starts while Vorssaint records your screen or system audio is noticed once that recording ends.",
            always: "Hide them all the time",
            mirroring: "Hide the island’s contents while displays are mirrored",
            notice: "Tell me when hiding starts",
            sharingNow: "Your screen is being shared or recorded, and Vorssaint is hidden.",
            hiddenNow: "Vorssaint is hidden from viewers",
            cannotDetect: "This version of macOS doesn’t say when the screen is shared. Hide the windows all the time instead.")
        case .nl: return .init(
            title: "Privacy bij schermdeling",
            caption: "Verbergt de vensters van Vorssaint voor kijkers zolang je scherm wordt gedeeld of opgenomen. Zelf blijf je ze zien.",
            limits: "Vensters die al open zijn, kunnen heel even te zien zijn als het delen begint; altijd verbergen voorkomt dat. Zolang ze verborgen zijn, ontbreken ze ook in je eigen schermafbeeldingen en opnamen. Onderdelen in de menubalk en het camerabeeld blijven altijd zichtbaar. Begint het delen terwijl Vorssaint je scherm of systeemgeluid opneemt, dan wordt dat pas na die opname opgemerkt.",
            always: "Verberg ze altijd",
            mirroring: "Verberg de inhoud van het eiland bij synchrone weergave",
            notice: "Laat weten wanneer het verbergen begint",
            sharingNow: "Je scherm wordt gedeeld of opgenomen en Vorssaint is verborgen.",
            hiddenNow: "Vorssaint is verborgen voor kijkers",
            cannotDetect: "Deze versie van macOS meldt niet wanneer het scherm wordt gedeeld. Verberg de vensters dan altijd.")
        case .ptBR: return .init(
            title: "Privacidade ao compartilhar a tela",
            caption: "Oculta as janelas do Vorssaint de quem assiste enquanto sua tela é compartilhada ou gravada. Você continua vendo tudo.",
            limits: "Janelas já abertas podem aparecer por um instante quando o compartilhamento começa; ocultar sempre evita isso. Enquanto ocultas, elas também não aparecem nas suas capturas e gravações. Os itens da barra de menus e a prévia da câmera sempre aparecem. Um compartilhamento iniciado enquanto o Vorssaint grava a tela ou o áudio do sistema só é percebido quando a gravação termina.",
            always: "Ocultar sempre",
            mirroring: "Ocultar o conteúdo da ilha com telas espelhadas",
            notice: "Avisar quando a ocultação começar",
            sharingNow: "Sua tela está sendo compartilhada ou gravada, e o Vorssaint está oculto.",
            hiddenNow: "O Vorssaint está oculto para quem assiste",
            cannotDetect: "Esta versão do macOS não informa quando a tela é compartilhada. Oculte as janelas sempre.")
        case .tr: return .init(
            title: "Ekran paylaşımı gizliliği",
            caption: "Ekranınız paylaşılırken veya kaydedilirken Vorssaint pencerelerini izleyenlerden gizler. Siz görmeye devam edersiniz.",
            limits: "Açık olan pencereler paylaşım başlarken bir an görünebilir; her zaman gizlemek bunu önler. Gizliyken kendi ekran görüntülerinizde ve kayıtlarınızda da yer almazlar. Menü çubuğu öğeleri ve kamera önizlemesi her zaman görünür. Vorssaint ekranı veya sistem sesini kaydederken başlayan bir paylaşım, kayıt bitince fark edilir.",
            always: "Her zaman gizle",
            mirroring: "Ekranlar yansıtılırken adanın içeriğini gizle",
            notice: "Gizleme başladığında bana bildir",
            sharingNow: "Ekranınız paylaşılıyor veya kaydediliyor ve Vorssaint gizli.",
            hiddenNow: "Vorssaint izleyenlerden gizlendi",
            cannotDetect: "Bu macOS sürümü ekranın ne zaman paylaşıldığını bildirmiyor. Pencereleri her zaman gizleyin.")
        case .ru: return .init(
            title: "Конфиденциальность при показе экрана",
            caption: "Скрывает окна Vorssaint от зрителей, пока экран демонстрируется или записывается. Вы их по-прежнему видите.",
            limits: "Уже открытые окна могут мелькнуть в начале показа; постоянное скрытие это исключает. Пока окна скрыты, их нет и на ваших снимках и записях экрана. Значки в строке меню и предпросмотр камеры видны всегда. Показ, начатый во время записи экрана или системного звука в Vorssaint, будет замечен после её окончания.",
            always: "Скрывать всегда",
            mirroring: "Скрывать содержимое островка при видеоповторе",
            notice: "Сообщать, когда окна скрываются",
            sharingNow: "Экран демонстрируется или записывается, Vorssaint скрыт.",
            hiddenNow: "Vorssaint скрыт от зрителей",
            cannotDetect: "Эта версия macOS не сообщает о показе экрана. Скрывайте окна всегда.")
        case .es: return .init(
            title: "Privacidad al compartir pantalla",
            caption: "Oculta las ventanas de Vorssaint a quienes miran mientras tu pantalla se comparte o se graba. Tú las sigues viendo.",
            limits: "Las ventanas ya abiertas pueden verse un instante al empezar a compartir; ocultarlas siempre lo evita. Mientras están ocultas, tampoco aparecen en tus capturas y grabaciones. Los elementos de la barra de menús y la vista previa de la cámara siempre se ven. Si empiezas a compartir mientras Vorssaint graba la pantalla o el audio del sistema, se detecta cuando termina la grabación.",
            always: "Ocultarlas siempre",
            mirroring: "Ocultar el contenido de la isla al duplicar pantallas",
            notice: "Avisarme cuando empiece a ocultarlas",
            sharingNow: "Tu pantalla se está compartiendo o grabando, y Vorssaint está oculto.",
            hiddenNow: "Vorssaint está oculto para quienes miran",
            cannotDetect: "Esta versión de macOS no indica cuándo se comparte la pantalla. Oculta las ventanas siempre.")
        case .sk: return .init(
            title: "Súkromie pri zdieľaní obrazovky",
            caption: "Skryje okná Vorssaint pred divákmi, kým sa obrazovka zdieľa alebo nahráva. Vy ich stále vidíte.",
            limits: "Už otvorené okná sa môžu na začiatku zdieľania na okamih ukázať; trvalé skrytie tomu zabráni. Kým sú skryté, chýbajú aj na vašich snímkach a nahrávkach. Položky v lište a náhľad kamery sú viditeľné vždy. Zdieľanie začaté počas nahrávania obrazovky alebo systémového zvuku vo Vorssaint sa zistí až po jeho skončení.",
            always: "Skryť ich vždy",
            mirroring: "Skryť obsah ostrova pri zrkadlení displejov",
            notice: "Oznámiť, keď sa skrývanie začne",
            sharingNow: "Obrazovka sa zdieľa alebo nahráva a Vorssaint je skrytý.",
            hiddenNow: "Vorssaint je pred divákmi skrytý",
            cannotDetect: "Táto verzia macOS neoznamuje zdieľanie obrazovky. Skryte okná natrvalo.")
        case .cs: return .init(
            title: "Soukromí při sdílení obrazovky",
            caption: "Skryje okna Vorssaint před diváky, když se obrazovka sdílí nebo nahrává. Vy je stále vidíte.",
            limits: "Už otevřená okna se mohou na začátku sdílení na okamžik ukázat; trvalé skrytí tomu zabrání. Dokud jsou skrytá, chybí i na vašich snímcích a nahrávkách. Položky v řádku nabídek a náhled kamery jsou vidět vždy. Sdílení zahájené během nahrávání obrazovky nebo systémového zvuku ve Vorssaint se zjistí až po jeho skončení.",
            always: "Skrýt je vždy",
            mirroring: "Skrýt obsah ostrova při zrcadlení displejů",
            notice: "Oznámit, když skrývání začne",
            sharingNow: "Obrazovka se sdílí nebo nahrává a Vorssaint je skrytý.",
            hiddenNow: "Vorssaint je před diváky skrytý",
            cannotDetect: "Tato verze macOS neoznamuje sdílení obrazovky. Skryjte okna natrvalo.")
        case .de: return .init(
            title: "Privatsphäre bei Bildschirmfreigabe",
            caption: "Blendet die Fenster von Vorssaint für Zuschauer aus, solange dein Bildschirm geteilt oder aufgenommen wird. Du siehst sie weiterhin.",
            limits: "Bereits geöffnete Fenster können zu Beginn der Freigabe kurz zu sehen sein; immer ausblenden verhindert das. Solange sie ausgeblendet sind, fehlen sie auch in deinen eigenen Bildschirmfotos und Aufnahmen. Symbole in der Menüleiste und die Kameravorschau bleiben immer sichtbar. Eine Freigabe, die beginnt, während Vorssaint Bildschirm oder Systemton aufnimmt, wird erst nach der Aufnahme bemerkt.",
            always: "Immer ausblenden",
            mirroring: "Inhalt der Insel beim Synchronisieren von Displays ausblenden",
            notice: "Mitteilen, wenn das Ausblenden beginnt",
            sharingNow: "Dein Bildschirm wird geteilt oder aufgenommen, und Vorssaint ist ausgeblendet.",
            hiddenNow: "Vorssaint ist für Zuschauer ausgeblendet",
            cannotDetect: "Diese macOS-Version meldet nicht, wann der Bildschirm geteilt wird. Blende die Fenster stattdessen immer aus.")
        case .fr: return .init(
            title: "Confidentialité du partage d’écran",
            caption: "Masque les fenêtres de Vorssaint aux spectateurs pendant que votre écran est partagé ou enregistré. Vous les voyez toujours.",
            limits: "Les fenêtres déjà ouvertes peuvent apparaître un instant au début du partage ; les masquer en permanence l’évite. Tant qu’elles sont masquées, elles manquent aussi dans vos captures et enregistrements. Les éléments de la barre des menus et l’aperçu de la caméra restent toujours visibles. Un partage commencé pendant que Vorssaint enregistre l’écran ou le son du système n’est remarqué qu’à la fin de l’enregistrement.",
            always: "Toujours les masquer",
            mirroring: "Masquer le contenu de l’îlot pendant la recopie d’écran",
            notice: "M’avertir quand le masquage commence",
            sharingNow: "Votre écran est partagé ou enregistré, et Vorssaint est masqué.",
            hiddenNow: "Vorssaint est masqué aux spectateurs",
            cannotDetect: "Cette version de macOS n’indique pas quand l’écran est partagé. Masquez plutôt les fenêtres en permanence.")
        case .it: return .init(
            title: "Privacy nella condivisione schermo",
            caption: "Nasconde le finestre di Vorssaint a chi guarda mentre lo schermo è condiviso o registrato. Tu continui a vederle.",
            limits: "Le finestre già aperte possono comparire per un istante all’inizio della condivisione; nasconderle sempre lo evita. Finché sono nascoste, mancano anche dalle tue istantanee e registrazioni. Gli elementi della barra dei menu e l’anteprima della videocamera restano sempre visibili. Una condivisione iniziata mentre Vorssaint registra lo schermo o l’audio di sistema viene rilevata al termine della registrazione.",
            always: "Nascondile sempre",
            mirroring: "Nascondi il contenuto dell’isola durante la duplicazione degli schermi",
            notice: "Avvisami quando inizia a nasconderle",
            sharingNow: "Lo schermo è condiviso o registrato e Vorssaint è nascosto.",
            hiddenNow: "Vorssaint è nascosto a chi guarda",
            cannotDetect: "Questa versione di macOS non segnala quando lo schermo è condiviso. Nascondi sempre le finestre.")
        case .ja: return .init(
            title: "画面共有のプライバシー",
            caption: "画面の共有中や録画中は、Vorssaintのウインドウを見ている人から隠します。自分の画面には表示されたままです。",
            limits: "すでに開いているウインドウは、共有の開始時に一瞬見えることがあります。常に隠せば防げます。隠している間は、自分のスクリーンショットや録画にも写りません。メニューバー項目とカメラプレビューは常に表示されます。Vorssaintで画面やシステム音声を録画・録音している間に始まった共有は、終了後に検出されます。",
            always: "常に隠す",
            mirroring: "ディスプレイのミラーリング中はアイランドの内容を隠す",
            notice: "隠し始めたら知らせる",
            sharingNow: "画面が共有または録画されているため、Vorssaintを隠しています。",
            hiddenNow: "Vorssaintは見ている人から隠れています",
            cannotDetect: "このバージョンのmacOSでは画面共有を検出できません。代わりにウインドウを常に隠してください。")
        case .ko: return .init(
            title: "화면 공유 개인정보 보호",
            caption: "화면을 공유하거나 녹화하는 동안 보는 사람에게 Vorssaint 윈도우를 숨깁니다. 내 화면에는 그대로 보입니다.",
            limits: "이미 열려 있는 윈도우는 공유가 시작될 때 잠시 보일 수 있으며, 항상 숨기면 이를 막을 수 있습니다. 숨겨진 동안에는 내 스크린샷과 녹화에도 나타나지 않습니다. 메뉴 막대 항목과 카메라 미리보기는 항상 보입니다. Vorssaint가 화면이나 시스템 오디오를 녹화하는 동안 시작된 공유는 녹화가 끝난 뒤에 감지됩니다.",
            always: "항상 숨기기",
            mirroring: "디스플레이 미러링 중 아일랜드 내용 숨기기",
            notice: "숨기기 시작하면 알리기",
            sharingNow: "화면이 공유되거나 녹화되고 있어 Vorssaint를 숨겼습니다.",
            hiddenNow: "보는 사람에게 Vorssaint가 숨겨졌습니다",
            cannotDetect: "이 버전의 macOS는 화면 공유 시점을 알려주지 않습니다. 대신 윈도우를 항상 숨기세요.")
        case .uk: return .init(
            title: "Приватність під час показу екрана",
            caption: "Приховує вікна Vorssaint від глядачів, поки екран демонструється або записується. Ви їх і далі бачите.",
            limits: "Уже відкриті вікна можуть на мить з’явитися на початку показу; постійне приховування цьому запобігає. Поки вікна приховані, їх немає і на ваших знімках та записах екрана. Елементи смуги меню й перегляд камери видно завжди. Показ, розпочатий під час запису екрана або системного звуку у Vorssaint, буде помічено після завершення запису.",
            always: "Приховувати завжди",
            mirroring: "Приховувати вміст острівця під час дублювання дисплеїв",
            notice: "Повідомляти, коли вікна приховуються",
            sharingNow: "Екран демонструється або записується, Vorssaint приховано.",
            hiddenNow: "Vorssaint приховано від глядачів",
            cannotDetect: "Ця версія macOS не повідомляє про показ екрана. Приховуйте вікна завжди.")
        case .zhHans: return .init(
            title: "屏幕共享隐私",
            caption: "共享或录制屏幕时，对观看者隐藏 Vorssaint 的窗口。你自己仍能看到。",
            limits: "共享开始时，已打开的窗口可能会短暂显示；始终隐藏可避免这种情况。隐藏期间，它们也不会出现在你自己的截图和录屏中。菜单栏项目和摄像头预览始终可见。如果在 Vorssaint 录制屏幕或系统音频时开始共享，要等录制结束后才能检测到。",
            always: "始终隐藏",
            mirroring: "镜像显示器时隐藏灵动岛的内容",
            notice: "开始隐藏时通知我",
            sharingNow: "屏幕正在共享或录制，Vorssaint 已隐藏。",
            hiddenNow: "观看者看不到 Vorssaint",
            cannotDetect: "此版本的 macOS 不会告知屏幕何时被共享。请改为始终隐藏窗口。")
        case .zhTW: return .init(
            title: "螢幕分享隱私",
            caption: "分享或錄製螢幕時，對觀看者隱藏 Vorssaint 的視窗。你自己仍看得到。",
            limits: "分享開始時，已開啟的視窗可能會短暫顯示；一律隱藏可避免這種情況。隱藏期間，它們也不會出現在你自己的截圖和錄影中。選單列項目和攝影機預覽一律可見。如果在 Vorssaint 錄製螢幕或系統音訊時開始分享，要等錄製結束後才會偵測到。",
            always: "一律隱藏",
            mirroring: "鏡像顯示器時隱藏動態島的內容",
            notice: "開始隱藏時通知我",
            sharingNow: "螢幕正在分享或錄製，Vorssaint 已隱藏。",
            hiddenNow: "觀看者看不到 Vorssaint",
            cannotDetect: "此版本的 macOS 不會告知螢幕何時被分享。請改為一律隱藏視窗。")
        case .zhHK: return .init(
            title: "螢幕分享私隱",
            caption: "分享或錄製螢幕時，對觀看者隱藏 Vorssaint 的視窗。你自己仍看得到。",
            limits: "分享開始時，已開啟的視窗可能會短暫顯示；永遠隱藏可避免這種情況。隱藏期間，它們也不會出現在你自己的截圖和錄影中。選單列項目和鏡頭預覽會一直可見。如果在 Vorssaint 錄製螢幕或系統音訊時開始分享，要等錄製結束後才會偵測到。",
            always: "永遠隱藏",
            mirroring: "鏡像顯示器時隱藏動態島的內容",
            notice: "開始隱藏時通知我",
            sharingNow: "螢幕正在分享或錄製，Vorssaint 已隱藏。",
            hiddenNow: "觀看者看不到 Vorssaint",
            cannotDetect: "此版本的 macOS 不會告知螢幕何時被分享。請改為永遠隱藏視窗。")
        case .ca: return .init(
            title: "Privadesa en compartir la pantalla",
            caption: "Amaga les finestres de Vorssaint a qui mira mentre la pantalla es comparteix o es grava. Tu les continues veient.",
            limits: "Les finestres ja obertes es poden veure un instant en començar a compartir; amagar-les sempre ho evita. Mentre estan amagades, tampoc no surten a les teves captures i gravacions. Els elements de la barra de menús i la previsualització de la càmera es veuen sempre. Si comences a compartir mentre Vorssaint grava la pantalla o l’àudio del sistema, es detecta quan acaba la gravació.",
            always: "Amaga-les sempre",
            mirroring: "Amaga el contingut de l’illa en duplicar pantalles",
            notice: "Avisa’m quan comenci a amagar-les",
            sharingNow: "La pantalla s’està compartint o gravant, i Vorssaint està amagat.",
            hiddenNow: "Vorssaint està amagat per a qui mira",
            cannotDetect: "Aquesta versió del macOS no indica quan es comparteix la pantalla. Amaga les finestres sempre.")
        }
    }
}
