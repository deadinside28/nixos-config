# pixel-fileops — файловые операции «Файлов» и архиватора: вставка,
# копирование и перемещение, распаковка, сжатие, добавление в архив,
# создание новых файлов по типу и шаблону.
#
# Собирается в writeShellApplication (bash, errexit, nounset, pipefail).
# Проверка со сбоями: modules/shell/fileops-test.sh (nix flake check).
#
# Договорённость об ошибках: каждая ошибка пишется в stderr своей строкой,
# последняя строка stderr — итог для пользователя (её показывает окно).
# Код выхода 1, если не получилось хоть что-то — даже когда остальные
# файлы скопировались. Ничего, что уже было у пользователя, при сбое
# не удаляется.

fail() { printf '%s\n' "$*" >&2; }

# Последняя непустая строка вывода команды — обычно в ней причина
lastline() { printf '%s\n' "$1" | sed '/^[[:space:]]*$/d' | tail -n 1; }

# Свободное имя в папке: «имя (2).ext», «имя (3).ext»…
# Третий аргумент noext — не отделять расширение (для папок).
unique() {
    local dest=$1 base=$2 noext=${3:-} target n=2
    target="$dest/$base"
    while [ -e "$target" ] || [ -L "$target" ]; do
        case "$noext:$base" in
            :?*.*) target="$dest/${base%.*} ($n).${base##*.}" ;;
            *) target="$dest/$base ($n)" ;;
        esac
        n=$((n + 1))
    done
    printf '%s' "$target"
}

# Политика совпадения имён (PIXEL_FILEOPS_POLICY):
#   rename  — подобрать свободное имя «имя (2).ext» (по умолчанию);
#   replace — заменить существующий файл или папку;
#   skip    — пропустить существующий файл без ошибки.
policy=${PIXEL_FILEOPS_POLICY:-rename}

# Безопасное декодирование percent-encoded URI-пути: не интерпретирует
# обратные слеши (в отличие от printf '%b') и сохраняет буквальные '%'.
decode_uri_path() {
    local s=$1 out="" ch head
    while [[ $s == *%* ]]; do
        head=${s%%"%"*}
        out+="$head"
        s=${s#"$head"}
        if [[ $s == %[0-9A-Fa-f][0-9A-Fa-f]* ]]; then
            printf -v ch '%b' "\\x${s:1:2}"
            out+="$ch"
            s="${s:3}"
        else
            out+="%"
            s="${s:1}"
        fi
    done
    printf '%s%s\n' "$out" "$s"
}

# clip-files — напечатать список локальных путей из системного буфера обмена
# (text/uri-list) по одному на строку.
clip_files() {
    local types u
    types=$(wl-paste --list-types 2>/dev/null || true)
    if ! grep -qx 'text/uri-list' <<<"$types"; then
        return 0
    fi
    while IFS= read -r u; do
        u=${u%$'\r'}
        case "$u" in file://*) ;; *) continue ;; esac
        decode_uri_path "${u#file://}"
    done < <(wl-paste --type text/uri-list 2>/dev/null || true)
}

# check-conflicts DEST [SRC…] — напечатать имена файлов, которые уже есть
# в папке DEST. Если SRC не переданы, берёт файлы из буфера обмена.
check_conflicts() {
    local dest=$1 src name
    shift
    local list=("$@")
    if [ "${#list[@]}" -eq 0 ]; then
        while IFS= read -r src; do
            [ -n "$src" ] && list+=("$src")
        done < <(clip_files)
    fi
    for src in "${list[@]}"; do
        name=$(basename -- "$src")
        if [ -e "$dest/$name" ] || [ -L "$dest/$name" ]; then
            printf '%s\n' "$name"
        fi
    done
}

# transfer copy|move DEST SRC… — копирование или перемещение с учётом
# выбранной политики при совпадении имён (rename | replace | skip).
# Ошибка одного файла не прерывает остальные и не теряется за успехом следующих.
transfer() {
    local mode=$1 dest=$2 src name target err verb total=0 failed=0 first=""
    shift 2
    if [ "$mode" = move ]; then verb="переместить"; else verb="скопировать"; fi
    for src in "$@"; do
        if [ "$mode" = move ] && [ "$(dirname -- "$src")" = "$dest" ]; then continue; fi
        total=$((total + 1))
        name=$(basename -- "$src")
        if [ ! -e "$src" ] && [ ! -L "$src" ]; then
            err="файла больше нет"
        else
            target="$dest/$name"
            if [ -e "$target" ] || [ -L "$target" ]; then
                case "$policy" in
                    skip)
                        continue ;;
                    replace)
                        if [ "$(realpath -- "$src" 2>/dev/null || printf '%s' "$src")" = "$(realpath -- "$target" 2>/dev/null || printf '%s' "$target")" ]; then
                            continue
                        fi
                        rm -rf -- "$target" ;;
                    *)
                        target=$(unique "$dest" "$name") ;;
                esac
            fi
            if [ "$mode" = move ]; then
                if [ "$policy" = replace ]; then
                    if err=$(mv -f -- "$src" "$target" 2>&1) && [ ! -e "$src" ] && [ ! -L "$src" ]; then
                        continue
                    fi
                else
                    # -n: если имя успели занять, не затирать чужой файл
                    if err=$(mv -n -- "$src" "$target" 2>&1) && [ ! -e "$src" ] && [ ! -L "$src" ]; then
                        continue
                    fi
                fi
                [ -n "$err" ] || err="не перемещено"
            else
                if err=$(cp -a -- "$src" "$target" 2>&1); then
                    continue
                fi
                # Недокопированная копия выглядела бы целой — убираем её.
                # Это только что созданный путь, исходник не трогаем.
                rm -rf -- "$target"
            fi
        fi
        failed=$((failed + 1))
        err=$(lastline "$err")
        fail "Не удалось $verb «$name»: $err"
        [ -n "$first" ] || first="«$name»: $err"
    done
    if [ "$failed" -eq 1 ] && [ "$total" -eq 1 ]; then
        fail "Не удалось $verb $first"
        return 1
    elif [ "$failed" -gt 0 ]; then
        fail "Не удалось $verb $failed из $total (первая ошибка — $first)"
        return 1
    fi
}

# paste copy|cut DEST [SRC…] — вставка. Вырезанное в «Файлах» (cut)
# перемещается; иначе источник — системный буфер: файлы (text/uri-list —
# из «Файлов», Nemo, браузера…) копируются, картинка сохраняется файлом.
paste_clip() {
    local mode=$1 dest=$2 types u img ext f
    shift 2
    if [ "$mode" = cut ]; then
        transfer move "$dest" "$@"
        return
    fi
    if [ "$#" -gt 0 ]; then
        transfer copy "$dest" "$@"
        return
    fi
    types=$(wl-paste --list-types 2>/dev/null || true)
    if grep -qx 'text/uri-list' <<<"$types"; then
        local list=()
        while IFS= read -r u; do
            [ -n "$u" ] && list+=("$u")
        done < <(clip_files)
        if [ "${#list[@]}" -eq 0 ]; then
            fail "В буфере обмена нет локальных файлов"
            return 1
        fi
        transfer copy "$dest" "${list[@]}"
        return
    fi
    img=$(grep -m1 '^image/' <<<"$types" || true)
    if [ -z "$img" ]; then
        fail "В буфере обмена нет файлов или изображения"
        return 1
    fi
    ext=${img#image/}
    ext=${ext%%;*}
    if [ "$ext" = jpeg ]; then ext=jpg; fi
    f=$(unique "$dest" "Снимок экрана $(date '+%Y-%m-%d %H-%M-%S').$ext")
    if ! wl-paste --type "$img" >"$f" || [ ! -s "$f" ]; then
        rm -f -- "$f"
        fail "Не удалось сохранить изображение из буфера обмена"
        return 1
    fi
}

# create-file DEST KIND NAME [TEMPLATE_PATH] — создать новый файл в папке DEST
# (как в контекстном меню «Создать» в Windows: текстовый, Markdown, Office
# .docx/.xlsx/.pptx, скрипт bash/python, JSON/HTML или свой шаблон из ~/Templates).
# Важно для ShellCheck (SC2327/SC2328): порядок редиректов `2>&1 >"$target"`
# отправляет stderr в переменную $err, а stdout — в файл $target.
create_file() {
    local dest=$1 kind=$2 name=$3 tmpl=${4:-} target err
    if [ ! -d "$dest" ]; then
        fail "Нет папки «$dest»"
        return 1
    fi
    target=$(unique "$dest" "$name")
    case "$kind" in
        template)
            if [ -z "$tmpl" ] || [ ! -e "$tmpl" ]; then
                fail "Шаблон «$tmpl» не найден"
                return 1
            fi
            if ! err=$(cp -a -- "$tmpl" "$target" 2>&1); then
                rm -f -- "$target"
                fail "Не удалось создать файл «$name»: $(lastline "$err")"
                return 1
            fi ;;
        docx)
            if ! err=$(base64 -d <<'EOF' 2>&1 >"$target"
UEsDBBQAAAAIADGYY13XeYTq8QAAALgBAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbH2QzU7DMBCE730Ky9cqccoBIZSkB36OwKE8wMreJFb9J69b2rdn00KREOVozXwz62nXB+/EHjPZGDq5qhspMOhobBg7+b55ru6koALBgIsBO3lEkut+0W6OCUkwHKiTUynpXinSE3qgOiYMrAwxeyj8zKNKoLcworppmlulYygYSlXmDNkvhGgfcYCdK+LpwMr5loyOpHg4e+e6TkJKzmoorKt9ML+Kqq+SmsmThyabaMkGqa6VzOL1jh/0lSfK1qB4g1xewLNRfcRslIl65xmu/0/649o4DFbjhZ/TUo4aiXh77+qL4sGG71+06jR8/wlQSwMEFAAAAAgAMZhjXSAbhuqyAAAALgEAAAsAAABfcmVscy8ucmVsc43Puw6CMBQG4J2naM4uBQdjDIXFmLAafICmPZRGeklbL7y9HRzEODie23fyN93TzOSOIWpnGdRlBQStcFJbxeAynDZ7IDFxK/nsLDJYMELXFs0ZZ57yTZy0jyQjNjKYUvIHSqOY0PBYOo82T0YXDE+5DIp6Lq5cId1W1Y6GTwPagpAVS3rJIPSyBjIsHv/h3ThqgUcnbgZt+vHlayPLPChMDB4uSCrf7TKzQHNKuorZvgBQSwMEFAAAAAgAMZhjXZ/dzJKSAAAAswAAABEAAAB3b3JkL2RvY3VtZW50LnhtbDWNQQ7CIBBF9z0Fmb2lujCmKXTnCfQACGNtUmYIg9beXkx09f/PT94bxndc1AuzzEwG9m0HCslzmGkycL2cdydQUhwFtzChgQ0FRtsMax/YPyNSUZVA0q8GHqWkXmvxD4xOWk5I9btzjq7UmSe9cg4ps0eRKoiLPnTdUUc3E9hGqUq9cdhszaTtoH+z+ba/zn4AUEsBAhQDFAAAAAgAMZhjXdd5hOrxAAAAuAEAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAMUAAAACAAxmGNdIBuG6rIAAAAuAQAACwAAAAAAAAAAAAAAgAEiAQAAX3JlbHMvLnJlbHNQSwECFAMUAAAACAAxmGNdn93MkpIAAACzAAAAEQAAAAAAAAAAAAAAgAH9AQAAd29yZC9kb2N1bWVudC54bWxQSwUGAAAAAAMAAwC5AAAAvgIAAAAA
EOF
            ); then
                rm -f -- "$target"
                fail "Не удалось создать документ «$name»: $(lastline "$err")"
                return 1
            fi ;;
        xlsx)
            if ! err=$(base64 -d <<'EOF' 2>&1 >"$target"
UEsDBBQAAAAIAESYY125mqGQAQEAADsCAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbK1RyU7DMBC99yssX6vYKQeEUJIeWI7AoXzA4EwSK97kcUv69zgpi4Qo4sBpNHqrZqrtZA07YCTtXc03ouQMnfKtdn3Nn3f3xRVnlMC1YLzDmh+R+LZZVbtjQGJZ7KjmQ0rhWkpSA1og4QO6jHQ+Wkh5jb0MoEboUV6U5aVU3iV0qUizB29WjFW32MHeJHY3ZeTUJaIhzm5O3Dmu5hCC0QpSxuXBtd+CivcQkZULhwYdaJ0JXJ4LmcHzGV/Sx3yiqFtkTxDTA9hMlJORrz6OL96P4nefH7r6rtMKW6/2NksEhYjQ0oCYrBHLFBa0W/+pwsInuYzNP3f59P+oUsnl980bUEsDBBQAAAAIAESYY11dh/QutAAAACwBAAALAAAAX3JlbHMvLnJlbHONz78OgjAQBvCdp2hul4KDMYbCYkxYDT5ALcefUHpNWxXe3o5iHBwvd9/v8hXVMmv2ROdHMgLyNAOGRlE7ml7ArbnsjsB8kKaVmgwKWNFDVSbFFbUMMeOH0XoWEeMFDCHYE+deDThLn5JFEzcduVmGOLqeW6km2SPfZ9mBu08DyoSxDcvqVoCr2xxYs1r8h6euGxWeST1mNOHHl6+LKEvXYxCwaP4iN92JpjSiwGNHvilZvgFQSwMEFAAAAAgARJhjXWMB4RjOAAAAIwEAAA8AAAB4bC93b3JrYm9vay54bWyNj01OwzAQhfc5hTV76oQFqiLH3SCk7uEAJp40VuOZyOMWWLbX4CI9RnsjDIE9q/nT++Y9s3mPkzpiksDUQbOqQSH17APtOnh5frpbg5LsyLuJCTv4QIGNrcwbp/0r814VPUkHY85zq7X0I0YnK56RymXgFF0uY9ppmRM6LyNijpO+r+sHHV0gWAht+g+DhyH0+Mj9ISLlBZJwcrm4lzHMArZSyvw8EbtURS4W49fP6+V2up2bkud7vfUlLqjUhtKkrW9AW6N/lZXRfwHtF1BLAwQUAAAACABEmGNd9WADgrcAAAAtAQAAGgAAAHhsL19yZWxzL3dvcmtib29rLnhtbC5yZWxzjc/NCsIwDAfw+56i5O6yeRCRdbuIsKvMByhd9oFbW5r6sbe3eBAHHjyFJOQX/kX1nCdxJ8+jNRLyNANBRtt2NL2ES3Pa7EFwUKZVkzUkYSGGqkyKM00qxBseRsciIoYlDCG4AyLrgWbFqXVk4qazflYhtr5Hp/RV9YTbLNuh/zagTIRYsaJuJfi6zUE0i6N/eNt1o6aj1beZTPjxBR/WX3kgChFVvqcg4TNifJc8jSpgDImrlOULUEsDBBQAAAAIAESYY12Hk91ChwAAAKEAAAAYAAAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sPcxLDsIwDATQfU8ReU9dWCCEknaDOAEcwGpMW9E4URzxuT1RFyxnRvPs8AmreXHWJYqDfduBYRmjX2RycL9ddycwWkg8rVHYwZcVhr6x75ifOjMXUwFRB3Mp6Yyo48yBtI2JpS6PmAOVGvOEmjKT305hxUPXHTHQItA3xtitvlAhrDj+9f4HUEsBAhQDFAAAAAgARJhjXbmaoZABAQAAOwIAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAMUAAAACABEmGNdXYf0LrQAAAAsAQAACwAAAAAAAAAAAAAAgAEyAQAAX3JlbHMvLnJlbHNQSwECFAMUAAAACABEmGNdYwHhGM4AAAAjAQAADwAAAAAAAAAAAAAAgAEPAgAAeGwvd29ya2Jvb2sueG1sUEsBAhQDFAAAAAgARJhjXfVgA4K3AAAALQEAABoAAAAAAAAAAAAAAIABCgMAAHhsL19yZWxzL3dvcmtib29rLnhtbC5yZWxzUEsBAhQDFAAAAAgARJhjXYeT3UKHAAAAoQAAABgAAAAAAAAAAAAAAIAB+QMAAHhsL3dvcmtzaGVldHMvc2hlZXQxLnhtbFBLBQYAAAAABQAFAEUBAAC2BAAAAAA=
EOF
            ); then
                rm -f -- "$target"
                fail "Не удалось создать таблицу «$name»: $(lastline "$err")"
                return 1
            fi ;;
        pptx)
            if ! err=$(base64 -d <<'EOF' 2>&1 >"$target"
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
EOF
            ); then
                rm -f -- "$target"
                fail "Не удалось создать презентацию «$name»: $(lastline "$err")"
                return 1
            fi ;;
        sh)
            if ! err=$({ printf '#!/usr/bin/env bash\nset -euo pipefail\n\n' >"$target" && chmod +x -- "$target"; } 2>&1); then
                rm -f -- "$target"
                fail "Не удалось создать скрипт «$name»: $(lastline "$err")"
                return 1
            fi ;;
        py)
            if ! err=$({ printf '#!/usr/bin/env python3\n\n\ndef main() -> None:\n    pass\n\n\nif __name__ == "__main__":\n    main()\n' >"$target" && chmod +x -- "$target"; } 2>&1); then
                rm -f -- "$target"
                fail "Не удалось создать скрипт «$name»: $(lastline "$err")"
                return 1
            fi ;;
        md)
            local title=${name%.*}
            if ! err=$(printf '# %s\n\n' "$title" 2>&1 >"$target"); then
                rm -f -- "$target"
                fail "Не удалось создать заметку «$name»: $(lastline "$err")"
                return 1
            fi ;;
        json)
            if ! err=$(printf '{\n  \n}\n' 2>&1 >"$target"); then
                rm -f -- "$target"
                fail "Не удалось создать файл «$name»: $(lastline "$err")"
                return 1
            fi ;;
        *)
            if ! err=$(: 2>&1 >"$target"); then
                rm -f -- "$target"
                fail "Не удалось создать файл «$name»: $(lastline "$err")"
                return 1
            fi ;;
    esac
    printf '%s\n' "$target"
}

# extract SRC DEST NAME — распаковать в папку NAME рядом (если внутри
# один каталог — просто его). Распаковка идёт во временную папку внутри
# DEST; если финальный перенос не удался, распакованное остаётся там,
# и путь к нему попадает в сообщение об ошибке.
extract() {
    local src=$1 dest=$2 name=$3 tmp err f items=0 one="" from target
    if ! tmp=$(mktemp -d "$dest/.pixel-extract.XXXXXX" 2>&1); then
        fail "Не удалось распаковать «$(basename -- "$src")»: $(lastline "$tmp")"
        return 1
    fi
    if ! err=$(bsdtar -xf "$src" -C "$tmp" 2>&1); then
        rm -rf -- "$tmp"
        fail "Не удалось распаковать «$(basename -- "$src")»: $(lastline "$err")"
        return 1
    fi
    for f in "$tmp"/* "$tmp"/.[!.]* "$tmp"/..?*; do
        if [ -e "$f" ] || [ -L "$f" ]; then
            items=$((items + 1))
            one=$f
        fi
    done
    if [ "$items" -eq 1 ] && [ -d "$one" ] && [ ! -L "$one" ]; then
        from=$one
        name=$(basename -- "$one")
    else
        from=$tmp
    fi
    target=$(unique "$dest" "$name" noext)
    # -T: переносим саму папку, а не внутрь одноимённой; -n: не затирать
    if ! err=$(mv -n -T -- "$from" "$target" 2>&1) || [ -e "$from" ]; then
        fail "Не удалось перенести распакованное в «$target»: $(lastline "${err:-путь занят}"). Файлы сохранены в $tmp"
        return 1
    fi
    # Если переносили единственную папку изнутри — временная теперь пуста
    if [ "$from" != "$tmp" ]; then rmdir -- "$tmp" 2>/dev/null || true; fi
}

# add-to-archive ARCHIVE ROOT DIR SUFFIX PATH… — кладём файлы в
# распакованную копию (ROOT — её корень, DIR — текущая папка в ней) и
# собираем архив заново в том же формате (bsdtar выбирает его по SUFFIX).
# Исходный архив заменяется только готовым новым.
add_to_archive() {
    local archive=$1 root=$2 dir=$3 suffix=$4 tmp err
    shift 4
    if ! err=$(cp -a -- "$@" "$dir"/ 2>&1); then
        # Копия в кеше разошлась с архивом — при следующем открытии
        # архиватор распакует его заново
        rm -f -- "$root/.pixel-done"
        fail "Не удалось добавить файлы в архив: $(lastline "$err")"
        return 1
    fi
    tmp="$(dirname -- "$archive")/.pixel-repack-$$$suffix"
    if ! err=$(cd "$root" && find . -mindepth 1 -maxdepth 1 ! -name .pixel-done -printf '%P\0' | xargs -0 bsdtar -a -cf "$tmp" 2>&1); then
        rm -f -- "$tmp" "$root/.pixel-done"
        fail "Не удалось пересобрать архив: $(lastline "$err")"
        return 1
    fi
    if ! err=$(mv -f -- "$tmp" "$archive" 2>&1); then
        rm -f -- "$tmp" "$root/.pixel-done"
        fail "Не удалось заменить архив: $(lastline "$err")"
        return 1
    fi
    touch -- "$root/.pixel-done"
}

# compress DIR NAME FILE… — сжать FILE… (имена внутри DIR) в «NAME.zip»
compress() {
    local dir=$1 name=$2 t err
    shift 2
    if ! cd -- "$dir" 2>/dev/null; then
        fail "Нет папки «$dir»"
        return 1
    fi
    t=$(unique . "$name.zip")
    t=${t#./}
    if ! err=$(bsdtar -a -cf "$t" -- "$@" 2>&1); then
        # Недописанный архив выглядел бы целым — убираем
        rm -f -- "$t"
        fail "Не удалось создать «$t»: $(lastline "$err")"
        return 1
    fi
}

cmd=${1:-}
[ "$#" -eq 0 ] || shift
case "$cmd" in
    transfer) transfer "$@" ;;
    paste) paste_clip "$@" ;;
    check-conflicts) check_conflicts "$@" ;;
    create-file) create_file "$@" ;;
    extract) extract "$@" ;;
    add-to-archive) add_to_archive "$@" ;;
    compress) compress "$@" ;;
    *)
        fail "pixel-fileops transfer|paste|check-conflicts|create-file|extract|add-to-archive|compress …"
        exit 2
        ;;
esac
