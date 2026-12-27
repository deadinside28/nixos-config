# Проверка загрузки оболочки и вынесенных приложений: настоящий Quickshell
# под headless sway, все окна, страницы настроек и отдельные процессы
# (app-files, app-store, app-notes, app-calendar) открываются и проверяются
# на отсутствие ошибок QML (ReferenceError, TypeError, неизвестные свойства и т. п.).
#   bash load-test.sh <quickshell> <sway> <каталог конфигурации pixel> <путь QML к Pixel.MD3E>
# Окружения нет (Hyprland, D-Bus, PipeWire) — эти предупреждения не в счёт.
set -u
qs=$1 sway=$2 cfgdir=$3
cfg=$cfgdir/shell.qml
export QML_IMPORT_PATH=$4
work=$(mktemp -d)
export HOME="$work/home" XDG_RUNTIME_DIR="$work/run" LANG=C.UTF-8
export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
printf 'output HEADLESS-1 resolution 1920x1080\n' >"$work/sway.conf"

"$sway" -c "$work/sway.conf" >"$work/sway.log" 2>&1 &
swaypid=$!
for _ in $(seq 100); do ls "$XDG_RUNTIME_DIR"/wayland-? >/dev/null 2>&1 && break; sleep 0.1; done
WAYLAND_DISPLAY=$(basename "$(ls "$XDG_RUNTIME_DIR"/wayland-? | head -n 1)")
export WAYLAND_DISPLAY

QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software "$qs" -p "$cfg" >"$work/qs.log" 2>&1 &
qspid=$!
for _ in $(seq 100); do grep -q "Configuration Loaded\|Failed to load" "$work/qs.log" && break; sleep 0.2; done

call() { "$qs" ipc -p "$cfg" call "$@" >>"$work/ipc.log" 2>&1; sleep 0.6; }
for p in network bluetooth quickshare display sound style desktop quicksettings notifications apps storage menu windows input power system about; do
    call settings open "$p"
done
call taskmanager open
call proton open
call launcher toggle
call quicksettings toggle
call overview toggle
call clipboard toggle
call cheatsheet toggle
call filechooser request '{"id":"t","reply":"'"$work"'/r.json","kind":"open","title":"Тест","acceptLabel":"","multiple":true,"directory":false,"filters":[{"name":"Текст","patterns":[{"mime":false,"pattern":"*.txt"}]}],"currentFilter":"","choices":[{"id":"c","label":"Флаг","options":[],"selected":"false"}],"currentName":"","currentFolder":"/","currentFile":"","files":[]}'
call filechooser cancel t
call quickshare send /etc/hostname
sleep 1.5
kill "$qspid" 2>/dev/null
wait "$qspid" 2>/dev/null

# Проверяем каждое вынесенное приложение в отдельном процессе Quickshell
touch "$work/all-apps.log"
check_app() {
    local app=$1 action=$2 arg=${3:-} ipc_extra=${4:-}
    local qml="$cfgdir/app-$app.qml"
    local alog="$work/app-$app.log"
    PIXEL_APP_ACTION="$action" PIXEL_APP_ARG="$arg" \
        QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software "$qs" -p "$qml" >"$alog" 2>&1 &
    local apid=$!
    for _ in $(seq 100); do grep -q "Configuration Loaded\|Failed to load" "$alog" && break; sleep 0.2; done
    sleep 0.8
    if [ -n "$ipc_extra" ]; then
        # shellcheck disable=SC2086
        "$qs" ipc -p "$qml" call app $ipc_extra >>"$work/ipc.log" 2>&1 || true
        sleep 0.7
    fi
    kill "$apid" 2>/dev/null
    wait "$apid" 2>/dev/null
    cat "$alog" >>"$work/all-apps.log"
    if ! grep -q "Configuration Loaded" "$alog"; then
        echo "FAIL: app-$app не загрузился" >&2
        tail -n 20 "$alog" >&2
        return 1
    fi
    return 0
}

fail=0
check_app files open / "properties /etc/hostname" || fail=1
check_app store open "" "search firefox" || fail=1
check_app notes open "" "" || fail=1
check_app calendar open "" "" || fail=1

kill "$swaypid" 2>/dev/null
wait "$swaypid" 2>/dev/null

log=$(sed 's/\x1b\[[0-9;]*m//g' "$work/qs.log" "$work/all-apps.log")
if ! grep -q "Configuration Loaded" "$work/qs.log"; then
    echo "FAIL: конфигурация оболочки не загрузилась" >&2
    tail -n 20 "$work/sway.log" "$work/qs.log" >&2
    fail=1
fi
errors=$(grep -E "ReferenceError|TypeError|SyntaxError|is not a type|Cannot assign|Unable to assign|non-existent|not defined|Failed to load|ERROR scene|WARN scene: @" <<<"$log" | grep -v "FileView" || true)
if [ -n "$errors" ]; then
    echo "FAIL: ошибки QML:" >&2
    printf '%s\n' "$errors" >&2
    fail=1
fi
if [ ! -s "$work/r.json" ] || ! grep -q '"response":2' "$work/r.json"; then
    echo "FAIL: отмена запроса диалога файлов не записала ответ" >&2
    fail=1
fi
[ "$fail" -eq 0 ] && echo "shell-load: оболочка и все вынесенные приложения (files, store, notes, calendar) загрузились без ошибок QML"
rm -rf "$work"
exit "$fail"
