// «Proton» — MD3E-приложение для управления глобальными флагами Proton,
// апскейлерами (DLSS 4 / FSR 4 / OptiScaler) и подмены DLL в играх Steam.
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

Scope {
    id: root

    LazyLoader {
        active: Ui.protonOpen

        FloatingWindow {
            id: win
            title: "Proton"
            implicitWidth: 1080
            implicitHeight: 760
            minimumSize: Qt.size(760, 520)
            color: Theme.surfaceContainer
            visible: true
            onVisibleChanged: if (!visible)
                Ui.protonOpen = false

            property string tab: "flags" // flags | dlls | builds | bine
            property string gameFilter: ""

            Component.onCompleted: {
                Proton.refresh();
                Proton.scanGames();
            }

            WindowBar {
                id: winBar
                window: win
                icon: "sports_esports"
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                anchors.topMargin: winBar.height + 12
                spacing: 12

                // --- Левая навигация -------------------------------------------------
                ColumnLayout {
                    Layout.preferredWidth: 248
                    Layout.maximumWidth: 248
                    Layout.fillHeight: true
                    spacing: 4

                    RowLayout {
                        Layout.leftMargin: 12
                        Layout.topMargin: 8
                        Layout.bottomMargin: 12
                        spacing: 12
                        Rectangle {
                            implicitWidth: 40
                            implicitHeight: 40
                            radius: 12
                            color: Theme.primaryContainer
                            MIcon {
                                anchors.centerIn: parent
                                icon: "sports_esports"
                                fill: 1
                                color: Theme.fgPrimaryContainer
                            }
                        }
                        ColumnLayout {
                            spacing: 0
                            MText {
                                text: "Proton"
                                size: Theme.type.titleL
                            }
                            MText {
                                text: "Флаги и DLL"
                                size: Theme.type.bodyS
                                color: Theme.fgSurfaceVariant
                            }
                        }
                    }

                    Repeater {
                        model: [
                            { id: "flags", icon: "tune", label: "Глобальные флаги" },
                            { id: "dlls", icon: "extension", label: "Игры и DLL" },
                            { id: "bine", icon: "layers", label: "bine Layer" },
                            { id: "builds", icon: "inventory_2", label: "Сборки Proton" }
                        ]
                        Rectangle {
                            id: navBtn
                            required property var modelData
                            readonly property bool active: win.tab === modelData.id
                            Layout.fillWidth: true
                            implicitHeight: 48
                            radius: 24
                            color: active ? Theme.secondaryContainer : "transparent"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14
                                MIcon {
                                    icon: navBtn.modelData.icon
                                    fill: navBtn.active ? 1 : 0
                                    color: navBtn.active ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                                }
                                MText {
                                    Layout.fillWidth: true
                                    text: navBtn.modelData.label
                                    weight: navBtn.active ? Theme.strongWeight : Theme.fontWeight
                                    color: navBtn.active ? Theme.fgSecondaryContainer : Theme.fgSurface
                                }
                            }
                            StateLayer {
                                onClicked: win.tab = navBtn.modelData.id
                            }
                        }
                    }

                    Item {
                        Layout.fillHeight: true
                    }

                    // Статус сохранения / операций
                    Rectangle {
                        Layout.fillWidth: true
                        visible: Proton.statusText !== "" || Proton.errorText !== ""
                        implicitHeight: stText.implicitHeight + 24
                        radius: Theme.radius.l
                        color: Proton.errorText !== "" ? Theme.errorContainer : Theme.tertiaryContainer
                        MText {
                            id: stText
                            anchors.fill: parent
                            anchors.margins: 12
                            text: Proton.errorText !== "" ? Proton.errorText : Proton.statusText
                            size: Theme.type.bodyS
                            color: Proton.errorText !== "" ? Theme.fgErrorContainer : Theme.fgTertiaryContainer
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                // --- Основная карточка -----------------------------------------------
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius.xl
                    color: Theme.surface
                    clip: true

                    Flickable {
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: contentCol.implicitHeight + 48
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: contentCol
                            x: 24
                            y: 24
                            width: parent.width - 48
                            spacing: 20

                            // =========================================================
                            // ВКЛАДКА 1: ГЛОБАЛЬНЫЕ ФЛАГИ PROTON
                            // =========================================================
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: win.tab === "flags"
                                spacing: 16

                                MText {
                                    text: "Глобальные флаги Proton"
                                    size: Theme.type.headlineM
                                }
                                MText {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    color: Theme.fgSurfaceVariant
                                    text: "Применяются сразу ко всем установленным сборкам Proton (через user_settings.py) — перезапускать Steam и прописывать параметры для каждой игры не нужно."
                                }

                                Group {
                                    title: "Апскейлеры (DLSS / FSR / OptiScaler)"
                                    ChoiceItem {
                                        icon: "auto_awesome"
                                        title: "DLSS Override (драйвер NVIDIA)"
                                        options: [
                                            { value: "off", label: "Выключено" },
                                            { value: "latest", label: "Последний пресет (Latest)" },
                                            { value: "preset_k", label: "Preset K (Transformer)" },
                                            { value: "preset_j", label: "Preset J" }
                                        ]
                                        current: Proton.flags.dlssPreset ?? "off"
                                        onSelected: v => Proton.setFlag("dlssPreset", v)
                                    }
                                    SwitchItem {
                                        icon: "memory"
                                        title: "NVIDIA NVAPI (PROTON_ENABLE_NVAPI)"
                                        subtitle: "Включает DLSS, Reflex и PhysX в играх через Proton"
                                        checked: !!Proton.flags.nvapi
                                        onToggled: v => Proton.setFlag("nvapi", v)
                                    }
                                    SwitchItem {
                                        icon: "hd"
                                        title: "Авто-апгрейд FSR 4 (PROTON_FSR4_UPGRADE)"
                                        subtitle: "Подменяет старые версии FSR на FSR 4 (в GE-Proton / Proton-CachyOS)"
                                        checked: !!Proton.flags.fsr4Upgrade
                                        onToggled: v => Proton.setFlag("fsr4Upgrade", v)
                                    }
                                    SwitchItem {
                                        icon: "layers"
                                        title: "OptiScaler (PROTON_USE_OPTISCALER)"
                                        subtitle: "Подмена апскейлеров на лету (меню в игре по клавише Insert)"
                                        checked: !!Proton.flags.optiscaler
                                        onToggled: v => Proton.setFlag("optiscaler", v)
                                    }
                                }

                                Group {
                                    title: "Дисплей и производительность"
                                    SwitchItem {
                                        icon: "bolt"
                                        title: "NTSync (PROTON_USE_NTSYNC)"
                                        subtitle: "Синхронизация потоков ядра Linux вместо esync/fsync"
                                        checked: !!Proton.flags.ntsync
                                        onToggled: v => Proton.setFlag("ntsync", v)
                                    }
                                    SwitchItem {
                                        icon: "desktop_windows"
                                        title: "Нативный Wayland (PROTON_ENABLE_WAYLAND)"
                                        subtitle: "Запуск игр напрямую в Wayland без XWayland (экспериментально)"
                                        checked: !!Proton.flags.wayland
                                        onToggled: v => Proton.setFlag("wayland", v)
                                    }
                                    SwitchItem {
                                        icon: "hdr_on"
                                        title: "HDR (PROTON_ENABLE_HDR)"
                                        subtitle: "Передача HDR-метаданных (требует Wayland или Gamescope)"
                                        checked: !!Proton.flags.hdr
                                        onToggled: v => Proton.setFlag("hdr", v)
                                    }
                                    SwitchItem {
                                        icon: "monitoring"
                                        title: "MangoHud (MANGOHUD=1)"
                                        subtitle: "Оверлей FPS и телеметрии во всех играх"
                                        checked: !!Proton.flags.mangohud
                                        onToggled: v => Proton.setFlag("mangohud", v)
                                    }
                                    SwitchItem {
                                        icon: "speed"
                                        title: "GameMode (GAMEMODERUN=1)"
                                        subtitle: "Автоматический режим производительности CPU"
                                        checked: !!Proton.flags.gamemode
                                        onToggled: v => Proton.setFlag("gamemode", v)
                                    }
                                    SwitchItem {
                                        icon: "bug_report"
                                        title: "Логи Proton (PROTON_LOG=1)"
                                        subtitle: "Сохранять журнал запуска игр в ~/steam-<appid>.log"
                                        checked: !!Proton.flags.protonLog
                                        onToggled: v => Proton.setFlag("protonLog", v)
                                    }
                                }

                                Group {
                                    title: "Свои переменные окружения (KEY=VALUE)"
                                    Rectangle {
                                        readonly property bool groupItem: true
                                        property bool first: true
                                        property bool last: true
                                        Layout.fillWidth: true
                                        implicitHeight: customCol.implicitHeight + 24
                                        color: Theme.dark ? Theme.surfaceContainerHigh : Theme.surfaceContainerLowest
                                        radius: 24
                                        ColumnLayout {
                                            id: customCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 14
                                            spacing: 8
                                            TextEdit {
                                                id: customEnvEdit
                                                Layout.fillWidth: true
                                                Layout.minimumHeight: 72
                                                Layout.preferredHeight: Math.max(72, contentHeight + 16)
                                                font.family: Theme.monoFont
                                                font.pixelSize: Theme.type.bodyM
                                                color: Theme.fgSurface
                                                selectionColor: Theme.primaryContainer
                                                selectedTextColor: Theme.fgPrimaryContainer
                                                wrapMode: TextEdit.WrapAnywhere
                                                text: Proton.flags.customEnv ?? ""
                                                onEditingFinished: Proton.setFlag("customEnv", text)
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                MText {
                                                    Layout.fillWidth: true
                                                    text: "Файл окружения: " + (Proton.envPath || "~/.local/state/pixel-proton/env")
                                                    size: Theme.type.bodyS
                                                    color: Theme.fgSurfaceVariant
                                                    elide: Text.ElideMiddle
                                                }
                                                Button {
                                                    variant: "tonal"
                                                    icon: "save"
                                                    text: "Сохранить"
                                                    onClicked: {
                                                        Proton.setFlag("customEnv", customEnvEdit.text);
                                                        Proton.saveNow();
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =========================================================
                            // ВКЛАДКА 2: ИГРЫ И DLL (DLSS / FSR / XeSS SWAPPER)
                            // =========================================================
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: win.tab === "dlls"
                                spacing: 16

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    MText {
                                        Layout.fillWidth: true
                                        text: "Игры Steam и подмена DLL"
                                        size: Theme.type.headlineM
                                    }
                                    Button {
                                        variant: "tonal"
                                        icon: "add"
                                        text: "В библиотеку DLL"
                                        onClicked: dllPicker.openForImport()
                                    }
                                    IconButton {
                                        icon: "refresh"
                                        tooltip: "Пересканировать библиотеки Steam"
                                        onClicked: {
                                            Proton.refresh();
                                            Proton.scanGames();
                                        }
                                    }
                                }

                                TextField {
                                    Layout.fillWidth: true
                                    icon: "search"
                                    placeholder: "Поиск игры…"
                                    onTextChanged: win.gameFilter = text.trim().toLowerCase()
                                }

                                LinearProgress {
                                    Layout.fillWidth: true
                                    visible: Proton.scanning
                                    value: -1
                                    thickness: 4
                                }

                                // Сохранённая библиотека DLL
                                Group {
                                    title: "Локальная библиотека DLL (" + Proton.dllLibrary.length + ")"
                                    visible: Proton.dllLibrary.length > 0
                                    Repeater {
                                        model: Proton.dllLibrary
                                        ListItem {
                                            required property var modelData
                                            icon: "description"
                                            title: modelData.name
                                            subtitle: modelData.kind + " · " + Files.humanSize(modelData.size)
                                            clickable: false
                                        }
                                    }
                                    ListItem {
                                        icon: "folder_open"
                                        title: "Открыть папку библиотеки DLL"
                                        subtitle: Proton.dllLibraryDir
                                        chevron: true
                                        onClicked: Files.open(Proton.dllLibraryDir)
                                    }
                                }

                                // Список игр
                                Repeater {
                                    model: Proton.games.filter(g => !win.gameFilter || g.name.toLowerCase().includes(win.gameFilter))
                                    Group {
                                        id: gameGrp
                                        required property var modelData
                                        title: modelData.name + (modelData.dlls.length ? " · " + modelData.dlls.length + " DLL" : " · апскейлеры не найдены")

                                        Repeater {
                                            model: gameGrp.modelData.dlls
                                            ListItem {
                                                id: dllRow
                                                required property var modelData
                                                icon: modelData.hasBackup ? "verified" : "extension"
                                                title: modelData.kind + " · " + modelData.filename
                                                subtitle: modelData.relPath + " (" + Files.humanSize(modelData.size) + ")" + (modelData.hasBackup ? " · подменена" : "")
                                                clickable: false

                                                RowLayout {
                                                    spacing: 6
                                                    Button {
                                                        visible: dllRow.modelData.hasBackup
                                                        variant: "outlined"
                                                        icon: "undo"
                                                        text: "Откатить"
                                                        onClicked: Proton.restoreDll(dllRow.modelData.path)
                                                    }
                                                    Button {
                                                        variant: "tonal"
                                                        icon: "swap_horiz"
                                                        text: "Заменить…"
                                                        onClicked: dllPicker.openForSwap(dllRow.modelData.path, dllRow.modelData.filename)
                                                    }
                                                }
                                            }
                                        }

                                        ListItem {
                                            visible: gameGrp.modelData.dlls.length === 0
                                            icon: "folder_open"
                                            title: "Открыть папку игры"
                                            subtitle: gameGrp.modelData.path
                                            chevron: true
                                            onClicked: Files.open(gameGrp.modelData.path)
                                        }
                                    }
                                }
                            }

                            // =========================================================
                            // ВКЛАДКА 3: СБОРКИ PROTON
                            // =========================================================
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: win.tab === "builds"
                                spacing: 16

                                MText {
                                    text: "Установленные сборки Proton"
                                    size: Theme.type.headlineM
                                }

                                Group {
                                    title: "compatibilitytools.d (" + Proton.protons.length + ")"
                                    Repeater {
                                        model: Proton.protons
                                        ListItem {
                                            required property var modelData
                                            icon: "inventory_2"
                                            title: modelData.name
                                            subtitle: modelData.path
                                            chevron: true
                                            onClicked: Files.open(modelData.path)
                                        }
                                    }
                                    ListItem {
                                        visible: Proton.protons.length === 0
                                        icon: "info"
                                        title: "Пользовательские сборки Proton не найдены"
                                        subtitle: "Установи GE-Proton или Proton-CachyOS через ProtonPlus"
                                        clickable: false
                                    }
                                }

                                Group {
                                    title: "Инструменты"
                                    ListItem {
                                        icon: "download"
                                        title: "Открыть ProtonPlus"
                                        subtitle: "Скачивание и обновление GE-Proton, Proton-CachyOS, Wine-GE"
                                        chevron: true
                                        onClicked: Apps.run(["protonplus"])
                                    }
                                    ListItem {
                                        icon: "build"
                                        title: "Открыть Protontricks"
                                        subtitle: "Установка библиотек Windows (vcrun, d3dcompiler) в префиксы игр"
                                        chevron: true
                                        onClicked: Apps.run(["protontricks", "--gui"])
                                    }
                                }
                            }

                            // =========================================================
                            // ВКЛАДКА 4: BINE VULKAN LAYER И ПРОФИЛИ ИГР
                            // =========================================================
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: win.tab === "bine"
                                spacing: 16

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    MText {
                                        Layout.fillWidth: true
                                        text: "VkLayer_bine_shader_mods и профили"
                                        size: Theme.type.headlineM
                                    }
                                    Button {
                                        variant: "tonal"
                                        icon: "add"
                                        text: "Новый профиль"
                                        onClicked: bineEditor.openNew()
                                    }
                                    IconButton {
                                        icon: "refresh"
                                        tooltip: "Обновить слои и профили bine"
                                        onClicked: Proton.refresh()
                                    }
                                }

                                MText {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    color: Theme.fgSurfaceVariant
                                    text: "Управление implicit/explicit Vulkan-слоем bine (VK_LAYER_BINE_implicit / VK_LAYER_BINE_shader_mods) и профилями игр в ~/.config/bine/games (BINE_MODS_CONFIG_DIR)."
                                }

                                Group {
                                    title: "Слой Vulkan и глобальные параметры"
                                    SwitchItem {
                                        icon: "block"
                                        title: "Глобально отключить bine (DISABLE_BINE_MODS=1)"
                                        subtitle: "Полный passthrough слоя во всех играх и Proton"
                                        checked: !!Proton.flags.disableBineMods
                                        onToggled: v => Proton.setFlag("disableBineMods", v)
                                    }
                                    Repeater {
                                        model: Proton.bine.layers ?? []
                                        ListItem {
                                            required property var modelData
                                            icon: modelData.libraryExists ? "verified" : "warning"
                                            title: modelData.name + " (" + modelData.kind + ", " + modelData.arch + "-bit)"
                                            subtitle: (modelData.libraryExists ? "Активен · " : "Библиотека не найдена · ") + (modelData.libraryPath || modelData.path)
                                            clickable: false
                                        }
                                    }
                                    ListItem {
                                        visible: (Proton.bine.layers ?? []).length === 0
                                        icon: "info"
                                        title: "Манифесты VkLayer_bine не обнаружены"
                                        subtitle: "Установи слой через bine-mod-ctl install-layer в ~/.local/share/vulkan/implicit_layer.d"
                                        clickable: false
                                    }
                                    ListItem {
                                        icon: "folder_open"
                                        title: "Папка профилей игр"
                                        subtitle: Proton.bine.profilesDir || "~/.config/bine/games"
                                        chevron: true
                                        onClicked: Files.open(Proton.bine.profilesDir || (Settings.configDir + "/bine/games"))
                                    }
                                    RowLayout {
                                        readonly property bool groupItem: true
                                        property bool first: false
                                        property bool last: true
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 16
                                        Layout.rightMargin: 16
                                        spacing: 8
                                        TextField {
                                            id: bineDirField
                                            Layout.fillWidth: true
                                            icon: "folder"
                                            placeholder: "BINE_MODS_CONFIG_DIR (пусто = ~/.config/bine/games)"
                                            text: Proton.flags.bineConfigDir ?? ""
                                            onAccepted: {
                                                Proton.setFlag("bineConfigDir", text.trim());
                                                Proton.saveNow();
                                            }
                                        }
                                        Button {
                                            variant: "tonal"
                                            text: "Применить"
                                            onClicked: {
                                                Proton.setFlag("bineConfigDir", bineDirField.text.trim());
                                                Proton.saveNow();
                                            }
                                        }
                                    }
                                }

                                Group {
                                    title: "Профили игр (" + ((Proton.bine.profiles ?? []).length) + ")"
                                    Repeater {
                                        model: Proton.bine.profiles ?? []
                                        ListItem {
                                            id: profRow
                                            required property var modelData
                                            icon: modelData.brokenSymlink ? "link_off" : (modelData.enabled ? "auto_fix_high" : "layers_clear")
                                            title: modelData.name + " (" + modelData.file + ")"
                                            subtitle: modelData.brokenSymlink
                                                ? "Битая ссылка → " + modelData.symlinkTarget
                                                : [
                                                    modelData.steamId ? "AppID " + modelData.steamId : (modelData.exe || ""),
                                                    modelData.scaleMode,
                                                    "×" + Number(modelData.renderScale).toFixed(2),
                                                    modelData.upscalerBackend !== "none" ? modelData.upscalerBackend : modelData.upscalerRole
                                                ].filter(x => x).join(" · ")
                                            clickable: true
                                            onClicked: bineEditor.openExisting(profRow.modelData)

                                            RowLayout {
                                                spacing: 6
                                                MSwitch {
                                                    visible: !profRow.modelData.brokenSymlink
                                                    checked: !!profRow.modelData.enabled
                                                    onToggled: v => Proton.toggleBineProfile(profRow.modelData.file, v)
                                                }
                                                IconButton {
                                                    icon: "edit"
                                                    tooltip: "Редактировать профиль"
                                                    onClicked: bineEditor.openExisting(profRow.modelData)
                                                }
                                                IconButton {
                                                    icon: "delete"
                                                    tooltip: "Удалить профиль"
                                                    onClicked: Proton.deleteBineProfile(profRow.modelData.file)
                                                }
                                            }
                                        }
                                    }
                                    ListItem {
                                        visible: (Proton.bine.profiles ?? []).length === 0
                                        icon: "sports_esports"
                                        title: "Профилей пока нет"
                                        subtitle: "Нажми «Новый профиль», чтобы создать steam_<appid>.conf или exe_<name>.conf"
                                        clickable: false
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // =================================================================
            // Встроенный MD3E-редактор профиля bine (*.conf)
            // =================================================================
            Item {
                id: bineEditor
                anchors.fill: parent
                visible: false
                z: 42

                property bool isNew: true
                property string file: ""
                property string name: ""
                property string steamId: ""
                property string exe: ""
                property bool enabled: true
                property string plugin: ""
                property string pluginMode: "replace"
                property string interceptRoles: "upscaler"
                property string upscalerRole: "synthesized"
                property string upscalerBackend: "fsr3"
                property string scaleMode: "drs_viewport"
                property real renderScale: 0.67
                property string jitterMode: "viewport"
                property bool uiBypass: true
                property bool drsUiLayersNative: true
                property bool overlay: true
                property real sharpness: 0.0
                property string hints: ""
                property string fsr4AssetsDir: ""
                property string shaderMods: ""
                property string shaderDump: ""
                property string extraLines: ""

                function openNew() {
                    isNew = true;
                    file = "";
                    name = "";
                    steamId = "";
                    exe = "";
                    enabled = true;
                    plugin = Proton.bine.upscalerPlugin || "";
                    pluginMode = "replace";
                    interceptRoles = "upscaler";
                    upscalerRole = "synthesized";
                    upscalerBackend = "fsr3";
                    scaleMode = "drs_viewport";
                    renderScale = 0.67;
                    jitterMode = "viewport";
                    uiBypass = true;
                    drsUiLayersNative = true;
                    overlay = true;
                    sharpness = 0.0;
                    hints = "";
                    fsr4AssetsDir = "";
                    shaderMods = "";
                    shaderDump = "";
                    extraLines = "";
                    visible = true;
                }

                function openExisting(p) {
                    isNew = false;
                    file = p.file || "";
                    name = p.name || "";
                    steamId = p.steamId || "";
                    exe = p.exe || "";
                    enabled = !!p.enabled;
                    plugin = p.plugin || Proton.bine.upscalerPlugin || "";
                    pluginMode = p.pluginMode || "replace";
                    interceptRoles = p.interceptRoles ?? "upscaler";
                    upscalerRole = p.upscalerRole || "off";
                    upscalerBackend = p.upscalerBackend || "none";
                    scaleMode = p.scaleMode || "native_split";
                    renderScale = Number(p.renderScale) || 0.67;
                    jitterMode = p.jitterMode || "off";
                    uiBypass = p.uiBypass !== false;
                    drsUiLayersNative = p.drsUiLayersNative !== undefined ? !!p.drsUiLayersNative : (scaleMode === "drs_viewport");
                    overlay = p.overlay !== false;
                    sharpness = Number(p.sharpness) || 0.0;
                    hints = p.hints || "";
                    fsr4AssetsDir = p.fsr4AssetsDir || "";
                    shaderMods = p.shaderMods || "";
                    shaderDump = p.shaderDump || "";
                    extraLines = p.extraLines || "";
                    visible = true;
                }

                function save() {
                    let targetFile = file.trim();
                    if (!targetFile) {
                        if (steamId.trim())
                            targetFile = "steam_" + steamId.trim() + ".conf";
                        else if (exe.trim())
                            targetFile = "exe_" + exe.trim().replace(/[^A-Za-z0-9._+-]/g, "_") + ".conf";
                        else
                            return;
                    }
                    Proton.saveBineProfile({
                        file: targetFile,
                        name: name.trim(),
                        steamId: steamId.trim(),
                        exe: exe.trim(),
                        enabled,
                        plugin: plugin.trim(),
                        pluginMode: pluginMode.trim(),
                        interceptRoles: interceptRoles.trim(),
                        upscalerRole,
                        upscalerBackend,
                        scaleMode,
                        renderScale,
                        jitterMode,
                        uiBypass,
                        drsUiLayersNative,
                        overlay,
                        sharpness,
                        hints: hints.trim(),
                        fsr4AssetsDir: fsr4AssetsDir.trim(),
                        shaderMods: shaderMods.trim(),
                        shaderDump: shaderDump.trim(),
                        extraLines: extraEdit.text
                    });
                    visible = false;
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.alpha(Theme.scrim, 0.45)
                    MouseArea {
                        anchors.fill: parent
                        onClicked: bineEditor.visible = false
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(720, parent.width - 48)
                    height: Math.min(660, parent.height - 48)
                    radius: Theme.radius.xl
                    color: Theme.surfaceContainerHigh
                    MouseArea {
                        anchors.fill: parent
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            MText {
                                Layout.fillWidth: true
                                text: bineEditor.isNew ? "Новый профиль bine" : "Профиль: " + bineEditor.file
                                size: Theme.type.titleL
                                elide: Text.ElideMiddle
                            }
                            IconButton {
                                icon: "close"
                                onClicked: bineEditor.visible = false
                            }
                        }

                        // Быстрое заполнение из установленной игры Steam
                        Flow {
                            Layout.fillWidth: true
                            visible: bineEditor.isNew && Proton.games.length > 0
                            spacing: 6
                            Repeater {
                                model: Proton.games.slice(0, 8)
                                Button {
                                    required property var modelData
                                    variant: "outlined"
                                    text: modelData.name
                                    onClicked: {
                                        bineEditor.name = modelData.name;
                                        bineEditor.steamId = modelData.appid;
                                        bineEditor.file = "steam_" + modelData.appid + ".conf";
                                    }
                                }
                            }
                        }

                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: edCol.implicitHeight + 12
                            clip: true

                            ColumnLayout {
                                id: edCol
                                width: parent.width
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "Файл (напр. steam_2679460.conf)"
                                        text: bineEditor.file
                                        onTextChanged: bineEditor.file = text
                                    }
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "Название игры"
                                        text: bineEditor.name
                                        onTextChanged: bineEditor.name = text
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "Steam AppID"
                                        text: bineEditor.steamId
                                        onTextChanged: bineEditor.steamId = text
                                    }
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "Исполняемый файл (exe)"
                                        text: bineEditor.exe
                                        onTextChanged: bineEditor.exe = text
                                    }
                                }

                                Group {
                                    title: "Апскейлер и DRS"
                                    SwitchItem {
                                        icon: "power_settings_new"
                                        title: "Профиль включён (enabled)"
                                        checked: bineEditor.enabled
                                        onToggled: v => bineEditor.enabled = v
                                    }
                                    ChoiceItem {
                                        icon: "auto_awesome"
                                        title: "Режим апскейлера (upscaler_role)"
                                        options: [
                                            { value: "off", label: "Выкл (off)" },
                                            { value: "synthesized", label: "Synthesized (Scenario 4)" },
                                            { value: "layer", label: "Layer" }
                                        ]
                                        current: bineEditor.upscalerRole
                                        onSelected: v => {
                                            bineEditor.upscalerRole = v;
                                            if (v !== "off") {
                                                if (!bineEditor.pluginMode || bineEditor.pluginMode === "off")
                                                    bineEditor.pluginMode = "replace";
                                                if (!bineEditor.interceptRoles)
                                                    bineEditor.interceptRoles = "upscaler";
                                            }
                                        }
                                    }
                                    ChoiceItem {
                                        icon: "swap_horiz"
                                        title: "Режим плагина (plugin_mode)"
                                        options: [
                                            { value: "replace", label: "Замена прохода (replace)" },
                                            { value: "observe", label: "Наблюдение (observe)" },
                                            { value: "off", label: "Выкл (off)" }
                                        ]
                                        current: ["replace", "observe", "off"].includes(bineEditor.pluginMode) ? bineEditor.pluginMode : "replace"
                                        onSelected: v => bineEditor.pluginMode = v
                                    }
                                    ChoiceItem {
                                        icon: "memory"
                                        title: "Бэкенд (upscaler_backend)"
                                        options: [
                                            { value: "none", label: "Встроенный / выкл" },
                                            { value: "fsr3", label: "FSR 3" },
                                            { value: "fsr4", label: "FSR 4" },
                                            { value: "xess", label: "XeSS" },
                                            { value: "dlss", label: "DLSS" }
                                        ]
                                        current: ["none", "fsr3", "fsr4", "xess", "dlss"].includes(bineEditor.upscalerBackend) ? bineEditor.upscalerBackend : "none"
                                        onSelected: v => bineEditor.upscalerBackend = v
                                    }
                                    ChoiceItem {
                                        icon: "aspect_ratio"
                                        title: "Режим масштабирования (scale_mode)"
                                        options: [
                                            { value: "native_split", label: "Native Split" },
                                            { value: "drs_viewport", label: "DRS Viewport" },
                                            { value: "swapchain_upscale", label: "Swapchain Upscale" }
                                        ]
                                        current: bineEditor.scaleMode
                                        onSelected: v => {
                                            bineEditor.scaleMode = v;
                                            if (v === "drs_viewport")
                                                bineEditor.drsUiLayersNative = true;
                                        }
                                    }
                                    ChoiceItem {
                                        icon: "photo_size_select_large"
                                        title: "Пресет render_scale"
                                        options: [
                                            { value: "1", label: "Native (1.00)" },
                                            { value: "0.67", label: "Quality (0.67)" },
                                            { value: "0.59", label: "Balanced (0.59)" },
                                            { value: "0.5", label: "Performance (0.50)" },
                                            { value: "0.33", label: "Ultra Performance (0.33)" }
                                        ]
                                        current: String(bineEditor.renderScale)
                                        onSelected: v => bineEditor.renderScale = Number(v)
                                    }
                                    ChoiceItem {
                                        icon: "grain"
                                        title: "Jitter (jitter_mode)"
                                        options: [
                                            { value: "off", label: "Выкл" },
                                            { value: "viewport", label: "Viewport (Halton)" },
                                            { value: "projection", label: "Projection" }
                                        ]
                                        current: bineEditor.jitterMode
                                        onSelected: v => bineEditor.jitterMode = v
                                    }
                                    SwitchItem {
                                        icon: "layers"
                                        title: "Сохранять нативный HUD (ui_bypass)"
                                        checked: bineEditor.uiBypass
                                        onToggled: v => bineEditor.uiBypass = v
                                    }
                                    SwitchItem {
                                        visible: bineEditor.scaleMode === "drs_viewport"
                                        icon: "filter_none"
                                        title: "1:1 нативные UI-слои в DRS (drs_ui_layers_native)"
                                        checked: bineEditor.drsUiLayersNative
                                        onToggled: v => bineEditor.drsUiLayersNative = v
                                    }
                                    SwitchItem {
                                        icon: "dashboard"
                                        title: "Оверлей bine (overlay)"
                                        checked: bineEditor.overlay
                                        onToggled: v => bineEditor.overlay = v
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "plugin (путь к libbine_upscaler.so)"
                                        text: bineEditor.plugin
                                        onTextChanged: bineEditor.plugin = text
                                    }
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "intercept_roles (напр. upscaler)"
                                        text: bineEditor.interceptRoles
                                        onTextChanged: bineEditor.interceptRoles = text
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "fsr4_assets_dir (каталог ресурсов FSR 4)"
                                        text: bineEditor.fsr4AssetsDir
                                        onTextChanged: bineEditor.fsr4AssetsDir = text
                                    }
                                    TextField {
                                        Layout.fillWidth: true
                                        placeholder: "hints (напр. skinning,cel_shading)"
                                        text: bineEditor.hints
                                        onTextChanged: bineEditor.hints = text
                                    }
                                }
                                TextField {
                                    Layout.fillWidth: true
                                    placeholder: "shader_mods (папка SPIR-V модов)"
                                    text: bineEditor.shaderMods
                                    onTextChanged: bineEditor.shaderMods = text
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: extraEdit.contentHeight + 24
                                    Layout.minimumHeight: 68
                                    radius: Theme.radius.l
                                    color: Theme.surface
                                    TextEdit {
                                        id: extraEdit
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        font.family: Theme.monoFont
                                        font.pixelSize: Theme.type.bodyS
                                        color: Theme.fgSurface
                                        wrapMode: TextEdit.WrapAnywhere
                                        text: bineEditor.extraLines
                                    }
                                    MText {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.margins: 10
                                        visible: extraEdit.text === ""
                                        text: "Доп. ключи профиля (ui_fragment_shaders=..., camera_ubo=..., drs_*=...)"
                                        size: Theme.type.bodyS
                                        color: Theme.fgSurfaceVariant
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Item {
                                Layout.fillWidth: true
                            }
                            Button {
                                variant: "text"
                                text: "Отмена"
                                onClicked: bineEditor.visible = false
                            }
                            Button {
                                icon: "save"
                                text: "Сохранить профиль"
                                disabled: bineEditor.file.trim() === "" && bineEditor.steamId.trim() === "" && bineEditor.exe.trim() === ""
                                onClicked: bineEditor.save()
                            }
                        }
                    }
                }
            }

            // =================================================================
            // Встроенный MD3E-выборщик DLL (без QtQuick.Dialogs)
            // =================================================================
            Item {
                id: dllPicker
                anchors.fill: parent
                visible: false
                z: 40
                property string mode: "swap" // swap | import
                property string targetPath: ""
                property string targetName: ""
                property string browseDir: Settings.home + "/Downloads"

                function openForSwap(path, filename) {
                    mode = "swap";
                    targetPath = path;
                    targetName = filename;
                    browseDir = Settings.home + "/Downloads";
                    visible = true;
                }
                function openForImport() {
                    mode = "import";
                    targetPath = "";
                    targetName = "";
                    browseDir = Settings.home + "/Downloads";
                    visible = true;
                }
                function choose(dllPath) {
                    visible = false;
                    if (mode === "swap" && targetPath)
                        Proton.swapDll(targetPath, dllPath);
                    else if (mode === "import")
                        Proton.importDll(dllPath);
                }

                FolderListModel {
                    id: pickerModel
                    folder: dllPicker.visible ? "file://" + dllPicker.browseDir : ""
                    showDirsFirst: true
                    showDotAndDotDot: false
                    nameFilters: ["*.dll", "*.DLL"]
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.alpha(Theme.scrim, 0.45)
                    MouseArea {
                        anchors.fill: parent
                        onClicked: dllPicker.visible = false
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(640, parent.width - 64)
                    height: Math.min(540, parent.height - 64)
                    radius: Theme.radius.xl
                    color: Theme.surfaceContainerHigh
                    MouseArea {
                        anchors.fill: parent
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            MText {
                                Layout.fillWidth: true
                                text: dllPicker.mode === "swap" ? "Заменить " + dllPicker.targetName : "Добавить DLL в библиотеку"
                                size: Theme.type.titleL
                                elide: Text.ElideMiddle
                            }
                            IconButton {
                                icon: "close"
                                onClicked: dllPicker.visible = false
                            }
                        }

                        // Быстрый выбор из сохранённой библиотеки DLL
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: dllPicker.mode === "swap" && Proton.dllLibrary.length > 0
                            spacing: 6
                            MText {
                                text: "Из библиотеки DLL"
                                size: Theme.type.labelL
                                weight: Theme.strongWeight
                                color: Theme.fgSurfaceVariant
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: Proton.dllLibrary
                                    Button {
                                        required property var modelData
                                        variant: "tonal"
                                        icon: "extension"
                                        text: modelData.name
                                        onClicked: dllPicker.choose(modelData.path)
                                    }
                                }
                            }
                        }

                        // Панель пути
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            IconButton {
                                icon: "arrow_upward"
                                tooltip: "Наверх"
                                onClicked: {
                                    const p = dllPicker.browseDir;
                                    const parentDir = p.slice(0, p.lastIndexOf("/")) || "/";
                                    dllPicker.browseDir = parentDir;
                                }
                            }
                            Button {
                                variant: "text"
                                text: "Загрузки"
                                onClicked: dllPicker.browseDir = Settings.home + "/Downloads"
                            }
                            Button {
                                variant: "text"
                                text: "Домашняя"
                                onClicked: dllPicker.browseDir = Settings.home
                            }
                            MText {
                                Layout.fillWidth: true
                                text: dllPicker.browseDir
                                size: Theme.type.bodyS
                                color: Theme.fgSurfaceVariant
                                elide: Text.ElideLeft
                            }
                        }

                        // Список папок и .dll файлов
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Theme.radius.l
                            color: Theme.surface
                            clip: true

                            ListView {
                                anchors.fill: parent
                                anchors.margins: 8
                                clip: true
                                spacing: 2
                                model: pickerModel
                                delegate: Rectangle {
                                    id: pRow
                                    required property string fileName
                                    required property string filePath
                                    required property bool fileIsDir
                                    width: ListView.view.width
                                    height: 44
                                    radius: Theme.radius.m
                                    color: "transparent"
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10
                                        MIcon {
                                            icon: pRow.fileIsDir ? "folder" : "extension"
                                            fill: pRow.fileIsDir ? 1 : 0
                                            color: pRow.fileIsDir ? Theme.primary : Theme.secondary
                                        }
                                        MText {
                                            Layout.fillWidth: true
                                            text: pRow.fileName
                                            elide: Text.ElideMiddle
                                        }
                                    }
                                    StateLayer {
                                        onClicked: {
                                            if (pRow.fileIsDir)
                                                dllPicker.browseDir = pRow.filePath;
                                            else
                                                dllPicker.choose(pRow.filePath);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
