#!/usr/bin/env bash
# Prints the focused window for Waybar, with a readable name instead of the raw app id.
#   com.discordapp.Discord  -> Discord      (name from the app's .desktop file)
#   steam_app_1245620       -> Elden Ring   (name from your Steam library)
#   anything unknown        -> the last part of the id, tidied up
# Change SHOW to: appid (the name), title (the window title), or both.
SHOW="appid"

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-window-names"

out=$(mmsg get focusing-client 2>/dev/null)

if command -v jq >/dev/null 2>&1; then
  title=$(jq -r '.title // empty' <<<"$out" 2>/dev/null)
  appid=$(jq -r '.appid // empty' <<<"$out" 2>/dev/null)
else
  title=$(sed -n 's/.*"title":"\([^"]*\)".*/\1/p' <<<"$out")
  appid=$(sed -n 's/.*"appid":"\([^"]*\)".*/\1/p' <<<"$out")
fi

# Steam game name from its manifest (checks every Steam library folder)
steam_name() {   # $1 = numeric app id
  local id=$1 root lib f
  for root in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
    while IFS= read -r lib; do
      f="$lib/steamapps/appmanifest_$id.acf"
      if [ -f "$f" ]; then sed -n 's/.*"name"[[:space:]]*"\(.*\)".*/\1/p' "$f" | head -1; return; fi
    done < <(printf '%s\n' "$root"; grep -h '"path"' "$root/steamapps/libraryfolders.vdf" 2>/dev/null | sed 's/.*"path"[[:space:]]*"\(.*\)".*/\1/')
  done
}

# Name= from the app's .desktop file
desktop_name() {   # $1 = app id
  local id=$1 d f dirs
  dirs=("$HOME/.local/share/applications" /usr/share/applications /usr/local/share/applications
        /var/lib/flatpak/exports/share/applications "$HOME/.local/share/flatpak/exports/share/applications")
  IFS=: read -ra extra <<<"${XDG_DATA_DIRS:-}"
  for d in "${extra[@]}"; do [ -n "$d" ] && dirs+=("$d/applications"); done
  for d in "${dirs[@]}"; do
    [ -d "$d" ] || continue
    f="$d/$id.desktop"
    [ -f "$f" ] || f=$(find "$d" -maxdepth 1 -iname "$id.desktop" 2>/dev/null | head -1)
    [ -n "$f" ] && [ -f "$f" ] || f=$(grep -l -i -m1 "^StartupWMClass=$id\$" "$d"/*.desktop 2>/dev/null | head -1)
    if [ -n "$f" ] && [ -f "$f" ]; then sed -n 's/^Name=//p' "$f" | head -1; return; fi
  done
}

# last part of "org.vencord.Vesktop" or "my_app-name", tidied up
tidy() {
  local s=${1##*.} parts
  if [ ${#s} -le 3 ] && [[ $1 == *.*.* ]]; then       # a very short last part: use the last two, e.g. org.vencord.hq -> vencord hq
    IFS=. read -ra parts <<<"$1"; s="${parts[-2]} ${parts[-1]}"
  fi
  s=${s//[-_]/ }
  awk '{ for (i = 1; i <= NF; i++) $i = toupper(substr($i, 1, 1)) substr($i, 2); print }' <<<"$s"
}

resolve() {   # $1 = app id
  local id=$1 name key
  [ -n "$id" ] || return
  key=${id//[^A-Za-z0-9._-]/_}
  [ -s "$CACHE/$key" ] && { cat "$CACHE/$key"; return; }
  if [[ $id =~ ^steam_app_?([0-9]+)$ ]]; then
    name=$(steam_name "${BASH_REMATCH[1]}")
    [ -n "$name" ] || { printf '%s' ""; return; }       # not found yet: leave uncached, fall back to the title
  else
    name=$(desktop_name "$id")
    [ -n "$name" ] || name=$(tidy "$id")
  fi
  mkdir -p "$CACHE"; printf '%s\n' "$name" > "$CACHE/$key"
  printf '%s\n' "$name"
}

name=$(resolve "$appid")
name=${name:-$title}
[ -n "$name" ] || name=$(tidy "$appid")

case "$SHOW" in
  title) echo "${title:-$name}" ;;
  both)  if [[ -n $name && -n $title ]]; then echo "$name — $title"; else echo "${name:-$title}"; fi ;;
  *)     echo "$name" ;;
esac
