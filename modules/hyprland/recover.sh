# start-hyprland passes --watchdog-fd N before --safe-mode. Keep all other
# arguments, especially --locked, and exec in place to preserve the watchdog fd.
if [[ ${1-} == --watchdog-fd && ${3-} == --safe-mode ]]; then
  stamp="${XDG_RUNTIME_DIR:?}/pixel-hypr-retry-$PPID"
  read -r uptime _ < /proc/uptime
  now=${uptime%.*}
  last=0
  if [[ -f $stamp ]]; then
    read -r last < "$stamp" || last=0
  fi
  if [[ $last =~ ^[0-9]+$ ]] && (( last == 0 || now - last >= 60 )); then
    printf '%s\n' "$now" > "$stamp"
    set -- "$1" "$2" "${@:4}"
    sleep 2
  else
    printf '%s\n' "$now" > "$stamp"
  fi
fi
exec "$compositor" "$@"
