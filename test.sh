#!/bin/bash
# test.sh — real functional tests for the omarchy-mac setup.
# Every test executes something and checks its effect; nothing here just
# asserts a file exists. Safe to run any time: it works in a temp dir, uses
# throwaway git repos, and never runs macup or touches ~/Movies.
#
#   ./test.sh            run everything
#   ./test.sh <section>  run one section (e.g. ./test.sh rex)
#   ./test.sh --headless [section]  skip desktop automation and live key/window changes

PASS=0; FAIL=0; SKIP=0
ok()   { printf "  \033[0;32mPASS\033[0m %s\n" "$1"; PASS=$((PASS+1)); }
bad()  { printf "  \033[0;31mFAIL\033[0m %s — %s\n" "$1" "$2"; FAIL=$((FAIL+1)); }
skip() { printf "  \033[0;33mSKIP\033[0m %s — %s\n" "$1" "$2"; SKIP=$((SKIP+1)); }
sec()  { printf "\n\033[1m── %s\033[0m\n" "$1"; }
want() {
  [ -z "$ONLY" ] || [ "$ONLY" = "$1" ] || return 1
  if [ "$HEADLESS" = 1 ]; then
    case "$1" in
      browser|extensions|wm|keyremap|notify)
        skip "$1" '--headless: desktop automation or live keyboard/window state required'
        return 1 ;;
    esac
  fi
  return 0
}

ONLY="${1:-}"; HEADLESS=0
[ "$ONLY" = --headless ] && { HEADLESS=1; ONLY="${2:-}"; }
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
T=$(mktemp -d); trap 'clip_restore; rm -rf "$T"' EXIT; export T
trap 'exit 130' INT TERM   # so Ctrl-C still runs the EXIT cleanup
# Real-clipboard tests: snapshot first, remember the pasteboard's change count
# after each OWN write, and restore (here or on exit/Ctrl-C) only while the
# count still matches. Anything Alex copied since is his and stays.
CLIP_SNAP=""; CLIP_MINE=""
pbcount() { osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSPasteboard.generalPasteboard.changeCount' 2>/dev/null; }
clip_restore() {
  [ -n "$CLIP_MINE" ] && [ "$(pbcount)" = "$CLIP_MINE" ] && mac-pbsnap restore "$CLIP_SNAP"
  CLIP_MINE=""
}
# No test may post a real notification or leave a Show/Copy waiter running:
# mac-notify gets a silent stand-in for terminal-notifier (the notify section
# passes its own recording stub).
printf '#!/bin/bash\nfor a; do [ "$a" = -action ] && { echo @CLOSED; break; }; done\n' >"$T/silent-notifier"
chmod +x "$T/silent-notifier"; export MAC_NOTIFY_BIN="$T/silent-notifier"
ZRUN() { zsh -ic "source ~/.config/zsh/functions.zsh 2>/dev/null; $*" 2>/dev/null; }
# ffp <file> <stream> <fields>: ffprobe one stream's fields as csv. Fields come
# back in ffprobe's own order (codec_name, width, height, pix_fmt), not the
# order asked for, so only compare combinations in that order.
ffp() { ffprobe -v error -select_streams "$2" -show_entries "stream=$3" -of csv=p=0 "$1"; }

# ── 1. package layering ────────────────────────────────────────────────────
if want layering; then
sec "Package layering (one source per tool)"
for t in node claude codex gh bun go opencode grok omp crush agy copilot ghui playwright cf; do
  p=$(zsh -ic "command -v $t" 2>/dev/null)
  case "$p" in */mise/*) ok "$t resolves to mise";; "") bad "$t" "not found";; *) bad "$t" "resolves to $p";; esac
done
for c in claude codex gh opencode grok; do
  v=$(mise exec -- $c --version 2>&1 | head -1)
  [ -n "$v" ] && ok "$c runs ($v)" || bad "$c" "no version output"
done
n=$(zsh -ic 'command -v node' 2>/dev/null); [ -n "$n" ] && [ "$(zsh -ic 'node -e "console.log(1+1)"' 2>/dev/null)" = 2 ] \
  && ok "node executes JS" || bad "node" "cannot execute"
# Type annotations make it fail unless bun really transpiles TypeScript.
[ "$(zsh -ic 'bun -e "const n: number = 1 + 1; console.log(n)"' 2>/dev/null | tail -1)" = 2 ] \
  && ok "bun executes TypeScript ($(zsh -ic 'bun --version' 2>/dev/null | tail -1))" || bad "bun" "cannot execute TypeScript"
# Ask the installed CLI to parse its actual configuration. OpenCode 1 returns
# the merged object; 2 returns ordered sources and normalizes autoupdate:false
# to info.update:"disable". The last explicit update policy takes precedence.
opencode_policy='def disabled: if has("update") then .update == "disable" else .autoupdate == false end;
  if type == "array" then
    ([.[] | select(.type == "document") | .info |
      select(type == "object" and (has("update") or has("autoupdate")))] | last // {}) | disabled
  elif type == "object" then disabled else false end'
[ "$(gtimeout 20 opencode debug config 2>/dev/null | jq -r "$opencode_policy")" = true ] \
  && ok "opencode's parsed self-update policy is disabled (mise owns it)" || bad "opencode" "self-update policy is not disabled in the parsed config"
fi

# ── 2. aliases ─────────────────────────────────────────────────────────────
if want aliases; then
sec "Aliases (values must match upstream Omarchy)"
check_alias() {
  local a="$1" expect="$2"
  local got; got=$(zsh -ic "alias $a" 2>/dev/null | sed "s/^$a=//; s/^'//; s/'$//")
  if [ -z "$got" ]; then bad "alias $a" "undefined"
  elif [ -n "$expect" ] && [ "$got" != "$expect" ]; then bad "alias $a" "got '$got' want '$expect'"
  else ok "alias $a = $got"; fi
}
check_alias o 'omarchy'
check_alias c 'opencode --auto'
check_alias cy 'codex --approve-for-me'
check_alias ca 'agy --dangerously-skip-permissions'
# Upstream's h='herdr' is left out: Rex replaced herdr here.
check_alias d 'docker'
check_alias r 'rails'
check_alias g 'git'
check_alias gcm 'git commit -m'
check_alias gcam 'git commit -a -m'
check_alias gcad 'git commit -a --amend'
check_alias ic 'hdl c'
check_alias ix 'hdl cx'
check_alias icx 'hdl c cx'
check_alias mup 'mise up'
check_alias cd 'zd'
check_alias decompress 'tar -xzf'
for a in ls lsa lt lta ff cx up macup; do check_alias "$a" ""; done
zsh -ic 'alias cx' 2>/dev/null | grep -q 'permission-mode auto' \
  && ok "cx uses --permission-mode auto (upstream)" || bad "cx" "wrong permission mode"
zsh -ic 'alias open' >/dev/null 2>&1 && bad "open" "must NOT be overridden on macOS" || ok "open left native (not overridden)"
# a: launches $OMARCHY_AGENT with its "don't stop to ask" flag, from the work
# dir when started in $HOME, without moving the calling shell.
AS="$T/agent-stub"; mkdir -p "$AS"
for t in claude grok; do printf '#!/bin/sh\necho "$PWD|$*"\n' >"$AS/$t"; chmod +x "$AS/$t"; done
# The stub dir goes on PATH inside -c, after .zshrc: mise activate prepends
# its tool paths, which would otherwise run the REAL agents.
out=$(cd "$T" && AS="$AS" OMARCHY_AGENT=claude zsh -ic 'PATH="$AS:$PATH"; a hello' 2>/dev/null | tail -1)
[ "$out" = "$T|--permission-mode auto hello" ] || [ "$out" = "$(cd "$T" && pwd -P)|--permission-mode auto hello" ] \
  && ok "a passes claude --permission-mode auto plus args" || bad "a" "claude got '$out'"
out=$(cd "$T" && AS="$AS" OMARCHY_AGENT=grok zsh -ic 'PATH="$AS:$PATH"; a' 2>/dev/null | tail -1)
case $out in *"|--permission-mode bypassPermissions") ok "a passes grok its own flag" ;; *) bad "a" "grok got '$out'" ;; esac
if [ -d "$HOME/Developer" ]; then
  out=$(cd "$HOME" && AS="$AS" OMARCHY_AGENT=claude zsh -ic 'PATH="$AS:$PATH"; a; pwd' 2>/dev/null | tail -2 | tr '\n' ' ')
  [ "$out" = "$HOME/Developer|--permission-mode auto $HOME " ] \
    && ok "a from \$HOME runs in ~/Developer and leaves the shell in \$HOME" || bad "a" "from \$HOME: '$out'"
fi
fi

# ── 3. shell functions ─────────────────────────────────────────────────────
if want functions; then
sec "Shell functions defined"
for f in zd eff sff compress ga gd n fip dip lip rsw lsw dsw ssh _ssh_disarm _ssh_interactive iso2sd format-drive \
         hdl hds hdlm hsl _rex_ratio _rex_split _rex_run _rex_name_tab \
         img2jpg img2png img2jpg-small img2jpg-medium img2jpg-large \
         transcode-video-1080p transcode-video-4K transcode-video-gif; do
  ZRUN "typeset -f $f >/dev/null" && ok "$f defined" || bad "$f" "not defined"
done
# both an alias AND a function of the same name must coexist where expected
ZRUN 'typeset -f ga >/dev/null' && ok "ga defined (not shadowed by an alias)" || bad "ga" "clobbered by an alias"
ZRUN 'typeset -f gd >/dev/null' && ok "gd defined (not shadowed by an alias)" || bad "gd" "clobbered by an alias"
# grep the CODE, not comments — the fix is documented in a comment that
# mentions the very string we're banning.
grep -vE '^\s*#' ~/.config/zsh/functions.zsh | grep -q 'pgrep -af' \
  && bad "lip" "uses GNU-only 'pgrep -af'" || ok "lip avoids the GNU-only pgrep -af"
for e in SUDO_EDITOR BROWSER; do
  [ -n "$(zsh -ic "echo \$$e" 2>/dev/null | tail -1)" ] && ok "$e exported" || bad "$e" "not set"
done
zsh -ic '[[ -o hash_cmds ]]' 2>/dev/null && bad "hash_cmds" "on — stale mise shims possible" || ok "hash_cmds off (mise shim correctness)"
zsh -ic 'bindkey' 2>/dev/null | grep -q fzf && ok "fzf widgets loaded (Ctrl-R/Ctrl-T)" || bad "fzf" "widgets not loaded"
# rsw/lsw/dsw: a real watch between two local dirs (rsync works locally too).
# dsw stops EVERY watch, so it is only exercised when no real one is running.
others=$(pgrep -f 'rsw-watch ' | wc -l | tr -d ' ')
mkdir -p "$T/rs/src" "$T/rs/dst"; echo one >"$T/rs/src/a"
ZRUN "rsw '$T/rs/src' '$T/rs/dst'" >/dev/null
for i in $(seq 30); do [ -f "$T/rs/dst/a" ] && break; sleep 0.1; done
[ -f "$T/rs/dst/a" ] && ok "rsw syncs once at start" || bad "rsw" "initial sync missing"
sleep 0.5; echo two >"$T/rs/src/b"
for i in $(seq 50); do [ -f "$T/rs/dst/b" ] && break; sleep 0.1; done
[ -f "$T/rs/dst/b" ] && ok "rsw re-syncs on change (fswatch)" || bad "rsw" "change not synced"
ZRUN lsw | grep -qF "$T/rs/src -> $T/rs/dst" && ok "lsw lists the watch" || bad "lsw" "watch not listed"
# dsw stops EVERY watch. Run it against a stand-in pgrep that reports only
# this test's watch, so a real one (even one started mid-test) is never hit.
mine=$(pgrep -f "rsw-watch $T/rs" | tr '\n' ' ')
mkdir -p "$T/pgstub"; printf '#!/bin/sh\necho %s\n' "$mine" >"$T/pgstub/pgrep"; chmod +x "$T/pgstub/pgrep"
ZRUN "PATH='$T/pgstub':\$PATH; dsw" >/dev/null
# fswatch notices the signal at its batch interval (-l 0.2), so allow it a beat.
for i in $(seq 30); do pgrep -f "rsw-watch $T/rs" >/dev/null || pgrep -f "fswatch .*$T/rs" >/dev/null || break; sleep 0.1; done
if pgrep -f "rsw-watch $T/rs" >/dev/null || pgrep -f "fswatch .*$T/rs" >/dev/null; then
  bad "dsw" "watcher or its fswatch survived"
  for p in $(pgrep -f "rsw-watch $T/rs"); do kill -- -"$p" 2>/dev/null; done
else
  ok "dsw stops the watcher and its fswatch (whole process group)"
fi
[ "$(pgrep -f 'rsw-watch ' | wc -l | tr -d ' ')" = "$others" ] && ok "dsw test left real watches alone" || bad "dsw test" "real watch count changed"
# A source that is not a directory is refused, and no watcher starts for it.
out=$(ZRUN "rsw '$T/rs/src/a' '$T/rs/dst'")
grep -q 'is not a directory' <<<"$out" && ! pgrep -f "rsw-watch $T/rs/src/a" >/dev/null \
  && ok "rsw refuses a source that is not a directory" || bad "rsw" "file source: $out"
ZRUN "rsw '' '$T/rs/dst'" | grep -q 'Usage: rsw' && ok "rsw refuses an empty source" || bad "rsw" "empty source accepted"
# iso2sd / format-drive erase disks: only external physical whole disks may
# pass. Guards run against the real diskutil (disk0 is the internal SSD);
# the rest against a fake that reports one SD card and logs any write.
ZRUN '_drive_check disk0' >/dev/null 2>&1 && bad "_drive_check" "accepted the internal disk" || ok "drives: the internal disk (disk0) is refused"
ZRUN '_drive_check disk4s1' >/dev/null 2>&1 && bad "_drive_check" "accepted a partition" || ok "drives: a partition is refused (whole disks only)"
ZRUN 'iso2sd' 2>&1 | grep -q 'Usage: iso2sd' && ok "iso2sd shows usage with no args" || bad "iso2sd" "no usage"
ZRUN "iso2sd '$T/none.img' disk9" 2>&1 | grep -q 'No such image' && ok "iso2sd rejects a missing image" || bad "iso2sd" "missing image accepted"
# dd reads a plain image as root, so one this user can't read must be refused first.
: >"$T/locked.img"; chmod 000 "$T/locked.img"
ZRUN "iso2sd '$T/locked.img' disk9" 2>&1 | grep -q "Can't read image" && ok "iso2sd rejects an image it can't read" || bad "iso2sd" "unreadable image accepted"
chmod 644 "$T/locked.img"
out=$(ZRUN "format-drive disk0 X 2>&1" </dev/null)   # 2>&1 inside: ZRUN drops stderr
grep -q 'not an external physical disk' <<<"$out" && ! grep -q 'Are you sure' <<<"$out" \
  && ok "format-drive refuses the internal disk before asking anything" || bad "format-drive" "disk0: $out"
DU="$T/du-stub"; DL="$T/du.log"; mkdir -p "$DU"; : >"$DL"
cat >"$DU/diskutil" <<EOF
#!/bin/bash
case "\$*" in
  "list -plist external physical") printf '<?xml version="1.0"?><plist version="1.0"><dict><key>WholeDisks</key><array><string>disk9</string></array></dict></plist>' ;;
  "info -plist /dev/disk9") printf '<?xml version="1.0"?><plist version="1.0"><dict><key>TotalSize</key><integer>31914983424</integer><key>MediaName</key><string>SD Card Reader</string></dict></plist>' ;;
  *) echo "diskutil \$*" >>"$DL"; exit 1 ;;
esac
EOF
chmod +x "$DU/diskutil"
DZ() { ZRUN "PATH='$DU':\$PATH; $*"; }
[ "$(DZ _external_disks)" = "$(printf 'disk9\t31.9 GB\tSD Card Reader')" ] && ok "drives: external disks read from diskutil's plists" || bad "_external_disks" "got '$(DZ _external_disks)'"
[ "$(DZ '_drive_check /dev/rdisk9')" = disk9 ] && ok "drives: /dev/rdisk9 is accepted as disk9" || bad "_drive_check" "rdisk9 not accepted"
: >"$T/img.iso"; DZ "iso2sd '$T/img.iso' disk9" </dev/null >/dev/null 2>&1; DZ "format-drive disk9 TEST" </dev/null >/dev/null 2>&1
[ ! -s "$DL" ] && ok "drives: nothing is unmounted or erased without a yes" || bad "drives" "acted without confirmation: $(cat "$DL")"
# The write path, against fakes only: a fake diskutil whose card name comes
# from a file (so a test can swap the card), a fake sudo that captures what dd
# would write instead of writing, and a gum that says yes. No real disk is
# ever touched.
YES="$T/yes-stub"; SL="$T/sudo.log"; mkdir -p "$YES"; echo A >"$T/du-name"
cat >"$DU/diskutil" <<EOF
#!/bin/bash
case "\$*" in
  "list -plist external physical") printf '<?xml version="1.0"?><plist version="1.0"><dict><key>WholeDisks</key><array><string>disk9</string></array></dict></plist>' ;;
  "info -plist /dev/disk9") printf '<?xml version="1.0"?><plist version="1.0"><dict><key>TotalSize</key><integer>31914983424</integer><key>MediaName</key><string>SD %s</string><key>IORegistryEntryName</key><string>SD Media</string><key>DeviceTreePath</key><string>IODeviceTree:/usb</string></dict></plist>' "\$(cat "$T/du-name")" ;;
  *) echo "diskutil \$*" >>"$DL" ;;
esac
EOF
echo 100 >"$T/io-id"
cat >"$DU/ioreg" <<EOF
#!/bin/bash
[ -s "$T/io-id" ] || exit 0
# also an inserted CD, whose TOC is <data>: \`plutil -convert json\` chokes on it
printf '<?xml version="1.0"?><plist version="1.0"><array><dict><key>BSD Name</key><string>disk5</string><key>IORegistryEntryID</key><integer>55</integer><key>TOC</key><data>AAEC</data></dict><dict><key>BSD Name</key><string>disk9</string><key>IORegistryEntryID</key><integer>%s</integer></dict></array></plist>' "\$(cat "$T/io-id")"
EOF
chmod +x "$DU/ioreg"
cat >"$YES/sudo" <<EOF
#!/bin/bash
echo "sudo \$*" >>"$SL"
[ "\$1" = -n ] && shift   # the write runs as non-interactive sudo
[ "\$1" = dd ] && { case " \$* " in *" if="*) ;; *) cat >"$T/dd-in" ;; esac; }
exit 0
EOF
cat >"$YES/gum" <<EOF
#!/bin/bash
[ "\$1" = confirm ] && { [ -f "$T/swap-on-confirm" ] && echo B >"$T/du-name"; [ -f "$T/same-card-on-confirm" ] && echo 200 >"$T/io-id"; exit 0; }
exit 1
EOF
chmod +x "$DU/diskutil" "$YES/sudo" "$YES/gum"
DY() { : >"$DL"; : >"$SL"; rm -f "$T/dd-in"; ZRUN "PATH='$YES':'$DU':\$PATH; $* 2>&1"; }
printf 'disk image bytes' >"$T/card.img"
out=$(DY "iso2sd '$T/card.img' disk9")
grep -q 'dd if=.*card.img of=/dev/rdisk9' "$SL" && grep -q 'eject /dev/disk9' "$DL" \
  && ok "iso2sd writes to the raw device and ejects" || bad "iso2sd" "write path: $(cat "$SL" "$DL" | tr '\n' ' ')"
touch "$T/swap-on-confirm"; echo A >"$T/du-name"; out=$(DY "iso2sd '$T/card.img' disk9")
! grep -q ' dd ' "$SL" && ! grep -q unmountDisk "$DL" && grep -q 'no longer the disk you confirmed' <<<"$out" \
  && ok "iso2sd writes nothing if the disk changed after the yes" || bad "iso2sd" "wrote to a swapped disk: $(cat "$SL" | tr '\n' ' ')"
rm -f "$T/swap-on-confirm"; echo A >"$T/du-name"
touch "$T/same-card-on-confirm"; out=$(DY "iso2sd '$T/card.img' disk9")
! grep -q ' dd ' "$SL" && grep -q 'no longer the disk you confirmed' <<<"$out" \
  && ok "iso2sd catches an identical card swapped in (new IOKit registry id)" || bad "iso2sd" "identical swapped card written: $(cat "$SL" | tr '\n' ' ')"
rm -f "$T/same-card-on-confirm"; echo 100 >"$T/io-id"
: >"$T/io-id"; out=$(DY "iso2sd '$T/card.img' disk9")
! grep -q -e ' dd ' -e unmountDisk "$SL" "$DL" && grep -q "Can't identify" <<<"$out" \
  && ok "iso2sd refuses when the disk's identity can't be read" || bad "iso2sd" "wrote without an identity: $out"
echo 100 >"$T/io-id"
gzip -c "$T/card.img" | head -c 20 >"$T/broken.img.gz"; out=$(DY "iso2sd '$T/broken.img.gz' disk9")
grep -q 'Write failed' <<<"$out" && ! grep -q eject "$DL" \
  && ok "iso2sd reports a broken archive and never ejects it as done" || bad "iso2sd" "broken .gz: $out"
( cd "$T" && printf 'read me' >README.txt && cp card.img disk.img && zip -q one.zip README.txt disk.img && zip -q two.zip disk.img card.img \
  && cp card.img 'disk[1].img' && zip -q bracket.zip README.txt 'disk[1].img' )
out=$(DY "iso2sd '$T/one.zip' disk9")
[ "$(cat "$T/dd-in" 2>/dev/null)" = "disk image bytes" ] && ok "iso2sd writes only the image from a .zip (not its README)" || bad "iso2sd" "zip stream: '$(cat "$T/dd-in" 2>/dev/null)'"
out=$(DY "iso2sd '$T/bracket.zip' disk9")
[ "$(cat "$T/dd-in" 2>/dev/null)" = "disk image bytes" ] && ok "iso2sd handles a .zip member named like a wildcard (disk[1].img)" || bad "iso2sd" "bracket member: '$(cat "$T/dd-in" 2>/dev/null)' $out"
out=$(DY "iso2sd '$T/two.zip' disk9")
grep -q "Can't tell which file" <<<"$out" && ! grep -q unmountDisk "$DL" && ok "iso2sd refuses a .zip with two images" || bad "iso2sd" "two-image zip: $out"
# format-drive: the card is swapped exactly at the confirmation.
touch "$T/swap-on-confirm"; echo A >"$T/du-name"; out=$(DY "format-drive disk9 TEST")
! grep -q eraseDisk "$DL" && grep -q 'no longer the disk you confirmed' <<<"$out" \
  && ok "format-drive erases nothing if the disk changed after the yes" || bad "format-drive" "erased a swapped disk: $out"
rm -f "$T/swap-on-confirm"; echo A >"$T/du-name"; out=$(DY "format-drive disk9 TEST")
grep -q 'eraseDisk ExFAT TEST GPT /dev/disk9' "$DL" && ok "format-drive erases a confirmed, unchanged disk" || bad "format-drive" "did not erase: $(cat "$DL")"
# ssh reconnect: only a dropped INTERACTIVE session may be replayed.
ZRUN '_ssh_interactive host' && ok "ssh: plain host is interactive" || bad "_ssh_interactive" "host"
ZRUN '_ssh_interactive host uptime' && bad "_ssh_interactive" "remote command treated as interactive" || ok "ssh: a remote command is never replayed"
ZRUN '_ssh_interactive -p 2222 host' && ZRUN '_ssh_interactive -p2222 host' && ok "ssh: option values aren't mistaken for the host" || bad "_ssh_interactive" "-p parsing"
ZRUN '_ssh_interactive -o RemoteCommand=uptime host' && bad "_ssh_interactive" "RemoteCommand treated as interactive" || ok "ssh: a RemoteCommand (via ssh -G) is never replayed"
fi

# ── 4. zoxide / cd wrapper ─────────────────────────────────────────────────
if want cd; then
sec "cd -> zd() zoxide wrapper"
[ "$(zsh -ic 'cd /tmp && pwd' 2>/dev/null | tail -1)" = /tmp ] && ok "cd to absolute path" || bad "cd abs" "wrong dir"
[ "$(zsh -ic 'cd && pwd' 2>/dev/null | tail -1)" = "$HOME" ] && ok "bare cd goes home" || bad "cd bare" "wrong dir"
zsh -ic 'cd /nonexistent-xyz' 2>&1 | grep -qi 'not found' && ok "cd reports missing dir" || bad "cd missing" "no error"
# cd records the directory with zoxide in the background (upstream does too):
# against a zoxide that takes 2s to add, cd must return at once, the add must
# still land, and zoxide's own foreground hook must not be registered as well.
# A throwaway database, so the real one is untouched.
mkdir -p "$T/zo/bin" "$T/zo/db" "$T/zo/dir"
printf '#!/bin/bash
[ "$1" = add ] && { sleep 2; echo "$*" >>"%s"; }
exit 0
' "$T/zo/added" >"$T/zo/bin/zoxide"
chmod +x "$T/zo/bin/zoxide"
out=$(_ZO_DATA_DIR="$T/zo/db" zsh -ic "PATH='$T/zo/bin':\$PATH; zmodload zsh/datetime; s=\$EPOCHREALTIME; cd '$T/zo/dir'; e=\$EPOCHREALTIME; echo \$(( int((e - s) * 1000) )) \${chpwd_functions[(I)__zoxide_hook]}" 2>/dev/null | tail -1)
read -r ms hooked <<<"$out"
[ -n "$ms" ] && [ "$ms" -lt 1000 ] && ok "cd doesn't wait for zoxide add (${ms} ms against a 2 s add)" || bad "cd" "waited for zoxide add: '$out'"
[ "$hooked" = 0 ] && ok "zoxide's foreground hook is not registered" || bad "cd" "__zoxide_hook still in chpwd_functions ($hooked)"
for i in $(seq 50); do [ -s "$T/zo/added" ] && break; sleep 0.1; done
grep -qx "add -- $T/zo/dir" "$T/zo/added" 2>/dev/null || grep -qx "add -- $(cd "$T/zo/dir" && pwd -P)" "$T/zo/added" 2>/dev/null \
  && ok "cd still records the directory with zoxide" || bad "cd" "zoxide add never ran: '$(cat "$T/zo/added" 2>/dev/null)'"
fi

# ── 5. transcode ───────────────────────────────────────────────────────────
if want transcode; then
sec "transcode (real media)"
magick -size 200x150 xc:red "$T/a.png" 2>/dev/null
ffmpeg -hide_banner -loglevel error -y -f lavfi -i testsrc=duration=1:size=160x120:rate=10 "$T/a.mp4" 2>/dev/null
for q in high medium low; do
  out=$(transcode "$T/a.png" jpg $q 2>/dev/null | tail -1)
  [ -s "$out" ] && ok "jpg/$q -> $(stat -f%z "$out")b" || bad "jpg/$q" "no output"
done
out=$(transcode "$T/a.png" png high 2>/dev/null | tail -1); [ -s "$out" ] && ok "png -> $(stat -f%z "$out")b" || bad "png" "no output"
out=$(transcode "$T/a.mp4" mp4 720p 2>/dev/null | tail -1); [ -s "$out" ] && ok "mp4/720p -> $(stat -f%z "$out")b" || bad "mp4" "no output"
out=$(transcode "$T/a.mp4" mp4 4k 2>/dev/null | tail -1);   [ -s "$out" ] && ok "mp4/4k -> $(stat -f%z "$out")b"   || bad "mp4 4k" "no output"
out=$(transcode "$T/a.mp4" gif 720p 2>/dev/null | tail -1); [ -s "$out" ] && ok "gif (gifski) -> $(stat -f%z "$out")b" || bad "gif" "no output"
transcode "$T/missing.png" jpg high >/dev/null 2>&1 && bad "missing file" "should fail" || ok "rejects missing file"
# mp4 share: the copy chat apps play inline. Fixtures are real 1s clips.
mk() { ffmpeg -hide_banner -loglevel error -y -f lavfi -i "testsrc=duration=1:size=$2:rate=24" -f lavfi -i sine=duration=1 "${@:3}" "$T/$1"; }
vp9=(-c:v libvpx-vp9 -deadline realtime -cpu-used 8 -c:a libopus)
mk s-vp9.mp4 640x360 "${vp9[@]}"; mk s-h264.mp4 640x360 -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac
mk s-wide.mp4 2560x1440 "${vp9[@]}"; mk s-tall.mp4 1080x1920 "${vp9[@]}"
moovfirst() { /opt/homebrew/bin/python3 - "$1" <<'PY2'
import struct, sys
f = open(sys.argv[1], 'rb'); seen = []
while True:
    h = f.read(8)
    if len(h) < 8: break
    size, kind = struct.unpack('>I4s', h); seen.append(kind)
    if size == 1: size = struct.unpack('>Q', f.read(8))[0]; f.seek(size - 16, 1)
    else: f.seek(size - 8, 1)
sys.exit(0 if b'moov' in seen and seen.index(b'moov') < seen.index(b'mdat') else 1)
PY2
}
out=$(transcode "$T/s-vp9.mp4" mp4 share 2>/dev/null | tail -1)
[ "$(ffp "$out" v:0 codec_name,pix_fmt)" = h264,yuv420p ] && [ "$(ffp "$out" a:0 codec_name)" = aac ] \
  && ok "share: VP9/Opus becomes H.264/AAC yuv420p" || bad "share" "got $(ffp "$out" v:0 codec_name,pix_fmt)/$(ffp "$out" a:0 codec_name)"
[ "$(ffp "$out" v:0 width,height)" = 640,360 ] && ok "share: small video is not upscaled" || bad "share" "size $(ffp "$out" v:0 width,height)"
moovfirst "$out" && ok "share: index (moov) before data, so previews stream" || bad "share" "moov after mdat (no faststart)"
out=$(transcode "$T/s-h264.mp4" mp4 share 2>/dev/null | tail -1)
[ "$(ffmpeg -v error -i "$out" -map 0:v -c copy -f md5 - 2>/dev/null)" = "$(ffmpeg -v error -i "$T/s-h264.mp4" -map 0:v -c copy -f md5 - 2>/dev/null)" ] \
  && ok "share: compliant H.264 is copied, not re-encoded" || bad "share" "re-encoded an already-compliant video"
out=$(transcode "$T/s-wide.mp4" mp4 share 2>/dev/null | tail -1)
[ "$(ffp "$out" v:0 width,height)" = 1920,1080 ] && ok "share: 1440p is scaled to 1080p" || bad "share" "1440p became $(ffp "$out" v:0 width,height)"
out=$(transcode "$T/s-tall.mp4" mp4 share 2>/dev/null | tail -1)
[ "$(ffp "$out" v:0 width,height)" = 1080,1920 ] && ok "share: portrait keeps its 1080 short side" || bad "share" "portrait became $(ffp "$out" v:0 width,height)"
# A failed encode must publish nothing: no -share.mp4 a later Copy would
# reuse as finished, and no temp file left beside it.
head -c 4096 /dev/urandom >"$T/broken.mp4"
transcode "$T/broken.mp4" mp4 share >/dev/null 2>&1
[ ! -e "$T/broken-share.mp4" ] && [ -z "$(ls -A "$T" | grep -- '-share\.[0-9]*\.mp4$')" ] \
  && ok "share: a failed encode leaves no partial or temp file" || bad "share" "failed encode left a file behind"
# A clip that probes fine but cannot be encoded (read-only folder) must fail,
# not print a path as if it had worked.
mkdir -p "$T/ro"; cp "$T/s-vp9.mp4" "$T/ro/clip.mp4"; chmod 555 "$T/ro"
transcode "$T/ro/clip.mp4" mp4 share >/dev/null 2>&1 && bad "share" "encoder failure reported success" \
  || { [ ! -e "$T/ro/clip-share.mp4" ] && ok "share: an encoder failure fails (exit status, no file)" || bad "share" "encoder failure left a file"; }
chmod 755 "$T/ro"
transcode "$T/a.png" bogus high >/dev/null 2>&1 && bad "bogus format" "should fail" || ok "rejects unknown format"
# wrapper functions call through
cp "$T/a.png" "$T/w.png"; ZRUN "img2jpg '$T/w.png'" >/dev/null 2>&1
[ -s "$T/w-high.jpg" ] && ok "img2jpg wrapper works" || bad "img2jpg wrapper" "no output"
fi

# ── 6. compression ─────────────────────────────────────────────────────────
if want compress; then
sec "compress / decompress"
mkdir -p "$T/dir" && echo payload > "$T/dir/f.txt"
( cd "$T" && ZRUN "compress dir" >/dev/null 2>&1 )
[ -s "$T/dir.tar.gz" ] && ok "compress -> $(stat -f%z "$T/dir.tar.gz")b" || bad "compress" "no tarball"
mkdir -p "$T/x" && tar -xzf "$T/dir.tar.gz" -C "$T/x" 2>/dev/null
[ "$(cat "$T/x/dir/f.txt" 2>/dev/null)" = payload ] && ok "round-trip content intact" || bad "decompress" "content mismatch"
fi

# ── 7. Rex ────────────────────────────────────────────────────────────────
if want rex; then
sec "Rex (terminal + multiplexer)"
if command -v rex >/dev/null 2>&1; then
  # Rex's own loader, against a broken file too so an always-OK check can't pass.
  rex config check >/dev/null 2>&1 && ok "rex loads ~/.config/rex/init.lua" || bad "rex init.lua" "$(rex config check 2>&1 | tail -3)"
  printf 'rex.bind("alt+enter", "pane.split", { direction = \n' >"$T/rex-bad.lua"
  rex config check "$T/rex-bad.lua" >/dev/null 2>&1 && bad "rex config check" "accepted a syntax error" \
    || ok "rex's loader rejects a broken init.lua"
  # The keymap as the running server resolved it, not as the file reads.
  # herdr's split_horizontal (alt+enter) puts the new pane below.
  rk=$(rex keymap 2>/dev/null)
  _rk() { awk -v k="$1" '{ key=$1; if ($2 ~ /^[a-z]/ && $2 !~ /\./) key=$1" "$2 } key==k' <<<"$rk"; }
  for want_row in 'alt+enter|pane.split|"down"' 'alt+shift+enter|pane.split|"right"' \
                  'ctrl+space h|pane.split|"down"' 'ctrl+alt+left|pane.focus|"left"' \
                  'alt+[Digit3]|client.tab.goto|"index":3' 'alt+up|session.previous|' \
                  'ctrl+space ctrl+space|pane.send_key|ctrl+space' 'ctrl+alt+enter|client.tab.new|'; do
    IFS='|' read -r k a arg <<<"$want_row"
    _rk "$k" | grep -q "$a.*$arg" && ok "rex: $k → $a" || bad "rex keymap" "$k is '$(_rk "$k")'"
  done
  grep -q '^resize ' <<<"$rk" && ok "rex has herdr's resize mode" || bad "rex keymap" "no resize mode"
  # Rex's docs want the rex on PATH to be the running server's own CLI. mise
  # puts its tool dirs first, so REX_BIN_DIR can't lead PATH; what matters is
  # which binary answers. The server's pid comes from its own status, and
  # lsof names the executable it really runs: a server the rex CLI
  # autostarted runs as ~/.local/bin/rex, not by its Rex Server.app path,
  # and matching that path in ps skipped this check as "not running".
  # --autostart=false: the check must not start a server of its own.
  _pid=$(rex --autostart=false server status --json 2>/dev/null | jq -r '.pid // empty')
  _srv=$([ -n "$_pid" ] && /usr/sbin/lsof -a -p "$_pid" -d txt -Fn 2>/dev/null | sed -n 's/^n//p' | head -1)
  if [ -n "$_srv" ]; then
    [ "$(/bin/realpath "$(command -v rex)")" = "$(/bin/realpath "$_srv")" ] \
      && ok "rex on PATH is the running server's own CLI" || bad "rex CLI" "$(command -v rex) is not $_srv"
  else
    skip "rex CLI" "no Rex server running"
  fi
  # Outside Rex (agents, Raycast, ssh) only install.sh's link provides rex.
  [ "$(env -i HOME="$HOME" PATH="$HOME/.local/bin:/usr/bin:/bin" /bin/sh -c 'command -v rex')" = "$HOME/.local/bin/rex" ] \
    && [ -x "$HOME/.local/bin/rex" ] && ok "rex is on PATH outside Rex" || bad "rex CLI" "no ~/.local/bin/rex; run install.sh --links"
  # mac-keys lists what the server resolved, not the file.
  mac-keys 2>/dev/null | grep -q 'alt+enter / ctrl+space → h *pane.split down' \
    && ok "mac-keys lists Rex's resolved bindings" || bad "mac-keys" "no Rex alt+enter split row"
  # Rex's agent setup (install.sh runs it): skill and hook current in the two
  # agents with hooks. Machine-readable status lines, not prose.
  _rs=$(rex skill status 2>/dev/null)
  [ "$(printf '%s\n' "$_rs" | grep -cE '^  (skill|hook) +current ')" -ge 4 ] \
    && ok "rex skill setup current for Claude Code and Codex" || bad "rex skill" "$(printf '%s' "$_rs" | grep -vE current | tr -s ' ' | head -3)"
else
  skip "rex" "not installed"
fi
# Rex replaced Ghostty, herdr, tmux and cmux; none may come back.
for t in tmux herdr cmux; do
  command -v $t >/dev/null 2>&1 && bad "$t" "still installed; Rex replaced it" || ok "$t is gone (Rex replaced it)"
done
[ -e /Applications/Ghostty.app ] && bad "Ghostty" "still installed; Rex replaced it" || ok "Ghostty is gone (Rex replaced it)"
# The layouts refuse outside Rex. Unset REX_BLOCK so these run as "outside
# Rex" even from a Rex pane; otherwise hdl would really split panes.
ZRUN 'unset REX_BLOCK; hdl' 2>&1 | grep -qi usage && ok "hdl shows usage with no args" || bad "hdl usage" "no usage text"
for f in hdl hdlm; do
  ZRUN "unset REX_BLOCK; $f c" 2>&1 | grep -qi 'must start Rex' && ok "$f refuses outside Rex" || bad "$f guard" "no guard"
done
ZRUN 'unset REX_BLOCK; hsl 3 x' 2>&1 | grep -qi 'must start Rex' && ok "hsl refuses outside Rex" || bad "hsl guard" "no guard"
ZRUN 'unset REX_BLOCK; hds' 2>&1 | grep -qi 'must start Rex' && ok "hds refuses outside Rex" || bad "hds guard" "no guard"
# A third agent is refused before anything splits (REX_BLOCK is a dummy: a
# split would fail differently).
for f in hdl hdlm; do
  ZRUN "REX_BLOCK=none $f c cx extra" 2>&1 | grep -q "Usage: $f" && ok "$f refuses a third argument" || bad "$f" "third argument accepted"
done
# hds needs hunk and opencode for two of its panes: refuse before splitting.
ZRUN 'PATH=/usr/bin:/bin; REX_BLOCK=none hds' 2>&1 | grep -q 'hds needs hunk opencode' \
  && ok "hds refuses when hunk or opencode is missing" || bad "hds" "no missing-tool guard"
# Fleet: plain ssh over the tailnet; Rex's own ssh guard covers hosts that
# lack its terminfo, so no TERM override.
for h in houston nasa coolify titan; do
  [ "$(fleet $h --print)" = "ssh $h" ] && ok "fleet $h is plain ssh" || bad "fleet $h" "runs '$(fleet $h --print)'"
done
fleet nosuchhost --print >/dev/null 2>&1; [ $? = 2 ] && ok "fleet rejects an unknown host" || bad "fleet" "accepted an unknown host"
grep -q 'config/rex/ssh_config' ~/.ssh/config \
  && ok "~/.ssh/config includes Rex's ssh guard" || bad "ssh guard" "run: rex terminfo setup"
fi

# ── 8. git ─────────────────────────────────────────────────────────────────
if want git; then
sec "git config + worktree functions"
for kv in "pull.rebase true" "push.autoSetupRemote true" "diff.algorithm histogram" \
          "diff.colorMoved plain" "commit.verbose true" "rerere.enabled true" \
          "rerere.autoupdate true" "column.ui auto" "branch.sort -committerdate" \
          "tag.sort -version:refname" "init.defaultBranch main" "alias.st status"; do
  k=${kv%% *}; want_v=${kv#* }
  # NB: --global reads only ~/.gitconfig. Upstream's layering puts the managed
  # values in ~/.config/git/config, so query the merged view instead.
  got=$(git config --get "$k" 2>/dev/null)
  [ "$got" = "$want_v" ] && ok "git $k = $got" || bad "git $k" "got '$got' want '$want_v'"
done
[ -f ~/.config/git/config ] && ok "managed git config layer present" || bad "git layer" "~/.config/git/config missing"
grep -qE '^\s*(email|name) =' ~/.gitconfig 2>/dev/null && ok "~/.gitconfig holds identity only" || bad "gitconfig" "identity missing"
mkdir -p "$T/repo" && ( cd "$T/repo" && git init -q . && git commit -q --allow-empty -m init ) 2>/dev/null
( cd "$T/repo" && ZRUN "ga feat" >/dev/null 2>&1 )
[ -d "$T/repo--feat" ] && ok "ga created ../repo--feat worktree" || bad "ga" "worktree not created"
( cd "$T/repo" && git worktree list 2>/dev/null | grep -q 'repo--feat' ) && ok "ga worktree registered with git" || bad "ga" "not registered"
( cd "$T/repo" && git worktree remove "$T/repo--feat" --force; git branch -D feat ) >/dev/null 2>&1
( cd "$T/repo" && ZRUN "ga feat/nested" >/dev/null 2>&1 )
[ -d "$T/repo--feat-nested" ] && ok "ga sanitizes branch slashes into ../repo--feat-nested" || bad "ga" "slash branch worktree not created"
( cd "$T/repo" && git worktree remove "$T/repo--feat-nested" --force; git branch -D feat/nested ) >/dev/null 2>&1
fi

# ── 9. browser flows ───────────────────────────────────────────────────────
if want browser; then
sec "browser-url / weburl / webdl"
u=$(browser-url 2>/dev/null)
if [ -n "$u" ]; then
  ok "browser-url -> $u"
  # Snapshot the real clipboard with every type (pbpaste only sees text, so a
  # copied file came back as an empty string). Restore it only if it still
  # holds what this test wrote: anything copied meanwhile is Alex's and stays.
  if mac-pbsnap save "$T/clip.json"; then
    CLIP_SNAP="$T/clip.json"; before=$(pbcount)
    w=$(weburl 2>/dev/null | tail -1)   # the URL weburl actually wrote (the tab may change)
    now=$(pbcount)   # read ONCE: exactly one write since `before` is weburl's
    [ "$now" = $(( before + 1 )) ] && CLIP_MINE=$now
    [ -n "$w" ] && [ "$(pbpaste)" = "$w" ] && ok "weburl copied URL to clipboard" || bad "weburl" "clipboard mismatch"
    clip_restore
  else
    skip "weburl" "could not snapshot the clipboard, so it was left alone"
  fi
else
  skip "browser-url" "no Chromium-family browser with an open tab"
fi
webdl "https://github.com/alxcrt/omarchy-mac" 2>&1 | grep -qi 'no video' && ok "webdl rejects non-video URL" || bad "webdl" "should report no video"
webdl "ftp://example.com/x" 2>&1 | grep -qi 'not an http' && ok "webdl rejects non-http scheme" || bad "webdl scheme" "no guard"
grep -q 'OMARCHY_YTDLP_DIR' ~/.local/bin/webdl && ok "webdl honours OMARCHY_YTDLP_DIR" || bad "webdl" "no dir override"
grep -q "title)s \[%(id)s\]" ~/.local/bin/webdl && ok "webdl uses upstream filename template" || bad "webdl" "template differs"
fi

# ── 10. chrome extensions + native host ────────────────────────────────────
if want extensions; then
sec "Extensions + native messaging"
E=~/.config/omarchy-mac/extensions
for x in yt-dlp copy-url whatsapp-slim; do
  python3 -c "import json;json.load(open('$E/$x/manifest.json'))" 2>/dev/null \
    && ok "$x manifest is valid JSON" || bad "$x manifest" "invalid/missing"
done
# Symlinks at all are a bug here: Chrome resolves icons relative to the
# extension dir, and upstream's icon.png symlinks out of the repo root.
# `file` follows symlinks, so test for a REGULAR file explicitly.
for base in "$E" ~/omarchy-mac/config/chromium/extensions; do
  [ -d "$base" ] || continue
  n=$(find "$base" -type l 2>/dev/null | wc -l | tr -d ' ')
  [ "$n" = 0 ] && ok "no symlinks under $(basename "$(dirname "$base")")/$(basename "$base")" \
                || bad "extensions" "$n symlink(s) under $base"
done
# The staged copies Chrome loads must match the repo (they drifted for weeks
# when nothing synced them); `chrome-extensions sync` refreshes them.
for x in yt-dlp copy-url whatsapp-slim; do
  diff -rq ~/omarchy-mac/config/chromium/extensions/$x "$E/$x" >/dev/null 2>&1 \
    && ok "staged $x matches the repo" || bad "extensions" "$x drifted from the repo (run: chrome-extensions sync)"
done
# sync itself runs on scratch copies, never on the folders browsers load.
SX="$T/ext-src"; SD="$T/ext-staged"; SA="$T/ext-support"; SB="$T/ext-apps"
mkdir -p "$SX" "$SA/net.imput.helium" "$SB"
cp -R ~/omarchy-mac/config/chromium/extensions/copy-url "$SX/"
CHROME_EXT_SRC="$SX" CHROME_EXT_DIR="$SD" CHROME_APP_SUPPORT_DIR="$SA" CHROME_APPS_DIR="$SB" chrome-extensions sync >/dev/null 2>&1
diff -rq "$SX/copy-url" "$SD/copy-url" >/dev/null && ok "chrome-extensions sync stages a copy" || bad "chrome-extensions sync" "copy differs"
[ -f "$SA/net.imput.helium/NativeMessagingHosts/com.omarchy.ytdlp.json" ] && ok "chrome-extensions sync writes Helium NativeMessagingHosts" || bad "chrome-extensions sync" "Helium native host missing"
CHROME_EXT_SRC="$SX" CHROME_EXT_DIR="$SD" CHROME_APP_SUPPORT_DIR="$SA" CHROME_APPS_DIR="$SB" chrome-extensions sync 2>&1 | grep -q 'already up to date' && ok "chrome-extensions sync is idempotent" || bad "chrome-extensions sync" "changed files on a clean tree"
echo changed >>"$SX/copy-url/manifest.json"; chmod 000 "$SX/copy-url/manifest.json"
cp -R "$SD/copy-url" "$T/ext-before"   # the staged copy as it was, to compare whole
CHROME_EXT_SRC="$SX" CHROME_EXT_DIR="$SD" CHROME_APP_SUPPORT_DIR="$SA" CHROME_APPS_DIR="$SB" chrome-extensions sync >/dev/null 2>&1 && bad "chrome-extensions sync" "a failed copy exited 0" \
  || { [ -d "$SD/copy-url" ] && diff -r "$T/ext-before" "$SD/copy-url" >/dev/null && ok "a failed copy fails and keeps the old staged copy intact" || bad "chrome-extensions sync" "staged copy damaged or gone"; }
chmod 644 "$SX/copy-url/manifest.json"
for base in "$E" ~/omarchy-mac/config/chromium/extensions; do
  i="$base/copy-url/icon.png"
  [ -f "$i" ] && [ ! -L "$i" ] && file "$i" | grep -q PNG \
    && ok "copy-url icon is a real PNG file ($base)" || bad "copy-url icon" "not a regular PNG at $i"
done
checked_nmh=0
for bdir in "$HOME/Library/Application Support/net.imput.helium" "$HOME/Library/Application Support/Google/Chrome"; do
  [ -d "$bdir" ] || continue
  checked_nmh=1
  NMH="$bdir/NativeMessagingHosts"
  for m in com.omarchy.ytdlp com.omarchy.copy_url; do
    python3 -c "
import json, os; d=json.load(open('$NMH/$m.json'))
assert d['path'] == os.path.expanduser('~/.local/bin/chromium-native-host'), d['path']
assert len(d['allowed_origins']) >= 2, d['allowed_origins']
" 2>/dev/null && ok "$(basename "$bdir"): $m manifest valid + points at host" || bad "$m ($(basename "$bdir"))" "invalid/missing manifest (run: chrome-extensions sync)"
  done
done
[ "$checked_nmh" = 1 ] || skip "NativeMessagingHosts" "neither Helium nor Chrome profile directory exists"
# real native-messaging protocol round trip
python3 - <<'PY' && ok "native host: copy-url mode sets clipboard" || bad "native host copy-url" "protocol failure"
import json,struct,subprocess,os,sys
h=os.path.expanduser("~/.local/bin/chromium-native-host")
def frame(o):
    d=json.dumps(o).encode(); return struct.pack('@I',len(d))+d
# Full snapshot (files too), restored only if the clipboard still holds the
# test's URL; see the weburl test above.
snap=os.path.join(os.environ["T"],"clip-host.json")
if subprocess.run([os.path.expanduser("~/.local/bin/mac-pbsnap"),"save",snap]).returncode != 0:
    sys.exit(1)   # no snapshot, no clipboard change
r=subprocess.run([h,"chrome-extension://bgpiichlckmfanooecilcjemknkcpngb/"],
    input=frame({"url":"https://example.com/native-test"}),capture_output=True)
clip=subprocess.run(["pbpaste"],capture_output=True).stdout.decode()
if clip=="https://example.com/native-test":
    subprocess.run([os.path.expanduser("~/.local/bin/mac-pbsnap"),"restore",snap])
sys.exit(0 if r.returncode==0 and clip=="https://example.com/native-test" else 1)
PY
python3 - <<'PY' && ok "native host: rejects non-http url" || bad "native host guard" "did not reject"
import json,struct,subprocess,os,sys
h=os.path.expanduser("~/.local/bin/chromium-native-host")
def frame(o):
    d=json.dumps(o).encode(); return struct.pack('@I',len(d))+d
r=subprocess.run([h,"chrome-extension://bgpiichlckmfanooecilcjemknkcpngb/"],
    input=frame({"url":"javascript:alert(1)"}),capture_output=True)
sys.exit(0 if r.returncode==0 and not r.stdout else 1)
PY
# Download flow: the host must relay live progress and a real file back, and
# the notification-button actions must refuse a path that isn't a file. Uses a
# 2.8MB sample rather than a stub, so the whole webdl/yt-dlp chain is exercised.
python3 - <<'DLPY' && ok "native host: streams download progress + done" || bad "native host download" "no progress/done relayed"
import json,struct,subprocess,os,sys,tempfile
h=os.path.expanduser("~/.local/bin/chromium-native-host")
def call(msg,env=None):
    d=json.dumps(msg).encode()
    p=subprocess.run([h],input=struct.pack("@I",len(d))+d,capture_output=True,
                     env={**os.environ,**(env or {})},timeout=180)
    out,msgs=p.stdout,[]
    while len(out)>=4:
        (n,)=struct.unpack("@I",out[:4]); msgs.append(json.loads(out[4:4+n])); out=out[4+n:]
    return msgs
with tempfile.TemporaryDirectory() as d:
    m=call({"url":"https://download.samplelib.com/mp4/sample-5s.mp4"},{"OMARCHY_YTDLP_DIR":d})
    prog=[x["progress"] for x in m if "progress" in x]
    done=[x for x in m if x.get("done")]
    ok_dl=bool(prog) and bool(done) and os.path.isfile(done[0]["path"])
guard = call({"action":"reveal","path":"/nope/not-a-file"}) == [{"ok":True}]
sys.exit(0 if ok_dl and guard else 1)
DLPY
chrome-extensions list >/dev/null 2>&1 && ok "chrome-extensions list runs" || bad "chrome-extensions list" "nonzero"
# Match the machine-readable status line, NOT prose: "NOT LOADED in any
# profile" contains the substring "LOADED in ", which false-passed twice.
if chrome-extensions verify 2>/dev/null | grep -qx 'STATUS=loaded'; then
  ok "extensions LOADED in browser"
else
  skip "extensions not loaded (per on-disk Preferences)" "load them, then quit the browser once so it flushes Preferences"
fi
# ⌥⇧D / ⌥⇧L belong to the extensions. AeroSpace used to grab keys globally and
# shadow them; with it gone the only remaining global grabber is macOS itself,
# so assert no system-wide hotkey has claimed them (⌥⇧ mask = 1703936).
_sh=$(defaults read com.apple.symbolichotkeys AppleSymbolicHotKeys 2>/dev/null | tr -d ' \n')
printf '%s' "$_sh" | grep -q "enabled=1;value={parameters=(100,2,1703936)" \
  && bad "keybind conflict" "a macOS hotkey claims ⌥⇧D" || ok "⌥⇧D free for the Download Video extension"
printf '%s' "$_sh" | grep -q "enabled=1;value={parameters=(108,37,1703936)" \
  && bad "keybind conflict" "a macOS hotkey claims ⌥⇧L" || ok "⌥⇧L free for the Copy URL extension"
fi

# ── 11. mac CLI ────────────────────────────────────────────────────────────
if want mac; then
sec "mac CLI"
mac help >/dev/null 2>&1 && ok "mac help" || bad "mac help" "nonzero exit"
for s in update mise dl play url extensions transcode term wm doctor edit usage install dev; do
  mac help 2>/dev/null | grep -q "mac $s" && ok "mac help documents '$s'" || bad "mac help" "missing '$s'"
done
mac wm --status 2>/dev/null | grep -q 'EnableTiledWindowMargins' \
  && ok "mac wm reports native tiling settings" || bad "mac wm --status" "no tiling report"
mac usage 2>/dev/null | grep -q CLAUDE && ok "mac usage reads Claude data" || bad "mac usage" "no claude data"
mac usage 2>/dev/null | grep -q CODEX && ok "mac usage reads Codex data" || bad "mac usage" "no codex data"
mac bogus >/dev/null 2>&1 && bad "mac bogus" "should exit nonzero" || ok "mac rejects unknown subcommand"
mac edit bogus 2>&1 | grep -qi 'mac edit' && ok "mac edit validates target" || bad "mac edit" "no validation"
/opt/homebrew/bin/python3 "$HOME/omarchy-mac/tests/test_mac_doctor.py" \
  && ok "mac doctor preserves diagnostics and reports failures" || bad "mac doctor" "health-check regressions"
/opt/homebrew/bin/python3 "$HOME/omarchy-mac/tests/test_mac_dev.py" \
  && ok "mac dev routes and diagnostics work in isolation" || bad "mac dev" "developer workflow regressions"
/opt/homebrew/bin/python3 "$HOME/omarchy-mac/tests/test_rex_run.py" \
  && ok "Rex launcher preserves commands and arguments" || bad "rex-run" "launcher regressions"
/opt/homebrew/bin/python3 "$HOME/omarchy-mac/tests/test_omarchy.py" \
  && ok "Omarchy command routes preserve arguments and status" || bad "omarchy" "compatibility command regressions"
# rex-run: a real Rex session via Rex's AppleScript, in the caller's cwd,
# running the command through the shell. Removed again by its name.
if [ "$HEADLESS" != 1 ] && [ "$(osascript -e 'application id "com.superlogical.rex" is running' 2>/dev/null)" = true ]; then
  G="$T/rex-run-test-$$"; mkdir -p "$G"; ( cd "$G" && rex-run -s "rex-run-test-$$" 'pwd > marker' ) >/dev/null 2>&1
  for i in $(seq 40); do [ -s "$G/marker" ] && break; sleep 0.1; done
  [ "$(cat "$G/marker" 2>/dev/null)" = "$(cd "$G" && pwd -P)" ] || [ "$(cat "$G/marker" 2>/dev/null)" = "$G" ] \
    && ok "rex-run opens a session in the cwd and runs the command" || bad "rex-run" "marker: '$(cat "$G/marker" 2>/dev/null)'"
  _s=$(rex ls --json 2>/dev/null | jq -r --arg l "rex-run-test-$$" '.sessions[] | select(.label == $l) | .session_id')
  [ -n "$_s" ] && rex kill "$_s" >/dev/null 2>&1
else
  skip "rex-run" "Rex not running, or --headless"
fi
fi

# ── 12. helper scripts ─────────────────────────────────────────────────────
if want scripts; then
sec "Helper scripts"
for s in mac omarchy mac-dev mac-raycast macup mise-install mac-keyremap mac-wm rex-run fleet transcode webdl weburl browser-url \
         chromium-native-host chrome-extensions mac-hook agent-usage-claude agent-usage-codex agent-usage-grok mac-notify mac-clip mac-defaults \
         mac-editor mac-default-app; do
  p="$HOME/.local/bin/$s"
  if [ ! -x "$p" ]; then bad "$s" "missing or not executable"; continue; fi
  case "$(head -1 "$p")" in
    # compile() in memory: py_compile always writes __pycache__ next to $p.
    *python3*) python3 -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' "$p" 2>/dev/null \
                 && ok "$s (python) compiles" || bad "$s" "python syntax error";;
    # swiftc picks the language from the extension.
    *swift*)   cp "$p" "$T/$s.swift" && swiftc -typecheck "$T/$s.swift" 2>/dev/null \
                 && ok "$s (swift) type-checks" || bad "$s" "swift errors";;
    *)         bash -n "$p" 2>/dev/null && ok "$s (bash) syntax ok" || bad "$s" "bash syntax error";;
  esac
done
# mac-editor ($EDITOR): Zed waiting on the files; nvim over SSH or without
# Zed; vi with neither. Stub editors print how they were run.
ES="$T/editors"; mkdir -p "$ES/all" "$ES/nvim" "$ES/vi" "$ES/writer"
for e in zed nvim vi; do printf '#!/bin/sh\necho "%s $*"\n' "$e" >"$ES/all/$e"; done
cp "$ES/all/nvim" "$ES/nvim/"; cp "$ES/all/vi" "$ES/vi/"
# For git: a "zed" that writes the message into the file it was given.
printf '#!/bin/sh\nfor f; do :; done\necho "from zed" >"$f"\n' >"$ES/writer/zed"; chmod +x "$ES"/*/*
ED() { env -u SSH_CONNECTION PATH="$1:/usr/bin:/bin" ~/.local/bin/mac-editor "a file"; }
[ "$(ED "$ES/all")" = "zed --wait -- a file" ] && ok "mac-editor opens Zed and waits for the file" || bad "mac-editor" "ran: $(ED "$ES/all")"
[ "$(SSH_CONNECTION='1.2.3.4 5 6.7.8.9 22' PATH="$ES/all:/usr/bin:/bin" ~/.local/bin/mac-editor "a file")" = "nvim -- a file" ] \
  && ok "mac-editor uses nvim over SSH (Zed's window is on this Mac's screen)" || bad "mac-editor" "over SSH it did not run nvim"
[ "$(ED "$ES/nvim")" = "nvim -- a file" ] && ok "mac-editor falls back to nvim without Zed" || bad "mac-editor" "ran: $(ED "$ES/nvim")"
[ "$(ED "$ES/vi")" = "vi -- a file" ] && ok "mac-editor falls back to vi without nvim" || bad "mac-editor" "ran: $(ED "$ES/vi")"
G="$T/editor-git"; git init -q "$G"
# No global or system git config: its core.editor or signing would decide instead.
( cd "$G" && env -u GIT_EDITOR -u VISUAL -u SSH_CONNECTION GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    PATH="$ES/writer:$PATH" EDITOR="$HOME/.local/bin/mac-editor" \
    git -c user.name=t -c user.email=t@example.com commit -q --allow-empty ) >/dev/null 2>&1
[ "$(git -C "$G" log -1 --format=%s 2>/dev/null)" = "from zed" ] && ok "git commit takes its message from mac-editor" || bad "mac-editor" "git commit got no message through it"
/opt/homebrew/bin/python3 "$HOME/omarchy-mac/tests/test_browser_helpers.py" \
  && ok "Browser helpers work with a GUI PATH" || bad "browser helpers" "interpreter bootstrap regressions"
/opt/homebrew/bin/python3 "$HOME/omarchy-mac/tests/test_mac_keys.py" \
  && ok "Keybinding guide reads effective bindings and scopes" || bad "mac keys" "shortcut documentation regressions"
# Usage collectors print one JSON record (mac usage parses it with jq).
for t in claude codex grok; do
  agent-usage-$t --limits-only 2>/dev/null | /usr/bin/jq -e '.id' >/dev/null 2>&1 \
    && ok "agent-usage-$t prints a JSON record" || bad "agent-usage-$t" "no JSON record"
  # As Raycast or launchd would run it: bare PATH, where python3 is Xcode's 3.9.
  env -i HOME="$HOME" PATH=/usr/bin:/bin ~/.local/bin/agent-usage-$t --limits-only 2>/dev/null | /usr/bin/jq -e '.id' >/dev/null 2>&1 \
    && ok "agent-usage-$t works with a bare PATH" || bad "agent-usage-$t" "fails with a bare PATH"
done
mise-install 2>&1 | grep -qi usage && ok "mise-install shows usage" || bad "mise-install" "no usage"
mise-install jq _ttjq >/dev/null 2>&1
# (The wrapper is not run here: `mise use -g` would write jq into the global
# mise config, which is this repo's config.toml.)
[ -x ~/.local/bin/_ttjq ] && grep -q 'mise use -g --quiet jq' ~/.local/bin/_ttjq \
  && ok "mise-install wrapper is quiet (no 'tools:' line before the tool's output)" || bad "mise-install" "bad wrapper"
rm -f ~/.local/bin/_ttjq
for n in ../evil .hidden -x; do
  mise-install jq "$n" >/dev/null 2>&1 && bad "mise-install" "accepted command name '$n'" || ok "mise-install rejects command name '$n'"
done
# The release cooldown and prune policy live in mise's own config now, so a
# plain `mise up` behaves like mup/macup.
[ "$(mise settings get minimum_release_age 2>/dev/null)" = 0 ] && ok "mise config: minimum_release_age = 0" || bad "mise config" "release cooldown still on"
[ "$(mise settings get upgrade.auto_prune 2>/dev/null)" = false ] && ok "mise config: auto_prune off (live sessions keep their binary)" || bad "mise config" "auto_prune on"
[ "$(mise settings get hook_env.cache_ttl 2>/dev/null)" = 5s ] && ok "mise config: hook_env.cache_ttl = 5s (upstream 4.6)" || bad "mise config" "hook_env.cache_ttl not 5s"
grep -q 'softwareupdate --list' ~/.local/bin/macup && ok "macup only lists macOS updates (never installs)" || bad "macup" "may auto-install OS updates"
for s in "brew update" "brew upgrade" "mas update" "mise install" "mise up" "brew cleanup"; do
  grep -q "$s" ~/.local/bin/macup && ok "macup runs '$s'" || bad "macup" "missing '$s'"
done
grep -q 'mac-hook post-update' ~/.local/bin/macup && ok "macup fires post-update hook" || bad "macup" "no hook call"
# Behaviour, not grep: run macup against stubs that log their argv. brew fails
# on purpose, to prove one broken layer no longer skips the rest.
STUB="$T/macup-stubs"; LOG="$T/macup.log"; mkdir -p "$STUB"; : >"$LOG"
for c in brew mas mise softwareupdate mac-hook; do
  printf '#!/bin/bash\necho "%s $*" >>"%s"\n[ "%s $1" = "brew upgrade" ] && exit 1\nexit 0\n' "$c" "$LOG" "$c" >"$STUB/$c"
  chmod +x "$STUB/$c"
done
# mise reports two old claude versions; lsof says 1.1.0 is open by a running
# process (as a session started via installs/claude/latest would show).
cat >"$STUB/mise" <<EOF
#!/bin/bash
echo "mise \$*" >>"$LOG"
[ "\$1 \$2" = "ls --prunable" ] && printf '%s' '{"claude":[{"version":"1.0.0","install_path":"/x y/mise/installs/claude/1.0.0","installed":true},{"version":"1.1.0","install_path":"/x y/mise/installs/claude/1.1.0","installed":true}]}'
exit 0
EOF
# (paths with a space: lsof's n records carry them whole)
printf '#!/bin/bash\nprintf "p42\\nn/x y/mise/installs/claude/1.1.0/bin/claude\\n"\n' >"$STUB/lsof"
chmod +x "$STUB/mise" "$STUB/lsof"
# brew's stub also records whether macup is being kept awake (caffeinate -w
# on macup's pid, which is the stub's parent).
cat >"$STUB/brew" <<EOF
#!/bin/bash
echo "brew \$*" >>"$LOG"
pgrep -f "caffeinate -i -w \$PPID" >/dev/null && echo caffeinated >>"$T/caf.log"
[ "brew \$1" = "brew upgrade" ] && exit 1
exit 0
EOF
chmod +x "$STUB/brew"
# Own state dir and TMPDIR: the real lock and mas-skip stay untouched, and
# any temp file macup left behind would show up in $T/tmp.
# macOS mktemp ignores TMPDIR when given no template, so a stub routes it into
# $T/tmp: the no-leftover-temp-files check below then sees anything macup
# makes, and nothing lands in the real temp dir.
mkdir -p "$T/tmp"
printf '#!/bin/bash\nexec /usr/bin/mktemp "%s/tmp/tmp.XXXXXX"\n' "$T" >"$STUB/mktemp"; chmod +x "$STUB/mktemp"
XDG_STATE_HOME="$T/state0" TMPDIR="$T/tmp" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null >/dev/null 2>&1; rc=$?
grep -q caffeinated "$T/caf.log" 2>/dev/null && ok "macup keeps the Mac awake while it runs (caffeinate)" || bad "macup" "not caffeinated"
grep -q '^mise uninstall claude@1.0.0' "$LOG" && ok "macup prunes an old tool version nothing is using" || bad "macup" "did not prune claude@1.0.0"
grep -q '^mise uninstall claude@1.1.0' "$LOG" && bad "macup" "pruned a version a running process has open" || ok "macup keeps a version a running session has open (path with a space)"
# If lsof yields nothing, "in use" is unknown: nothing may be pruned.
printf '#!/bin/bash\nexit 1\n' >"$STUB/lsof"; : >"$LOG"
out=$(XDG_STATE_HOME="$T/state0" TMPDIR="$T/tmp" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null 2>&1)
grep -q '^mise uninstall' "$LOG" && bad "macup" "pruned with no process inventory" || ok "macup skips pruning when lsof can't list running executables"
printf '#!/bin/bash\nprintf "p42\\nn/x y/mise/installs/claude/1.1.0/bin/claude\\n"\n' >"$STUB/lsof"
grep -q '^brew upgrade .*--yes' "$LOG" && ok "macup upgrades with --yes (never stalls at y/n)" || bad "macup" "brew upgrade without --yes"
grep -q '^mise up' "$LOG" && ok "macup still updates mise after a brew failure" || bad "macup" "brew failure skipped mise"
[ "$rc" -ne 0 ] && ok "macup exits non-zero when a step failed" || bad "macup" "hid a failed step"
# One macup at a time, via lockf(1): a kernel lock held for the run's
# lifetime, gone the moment it exits or dies.
LK="$T/lockstate/macup/macup.lock"; mkdir -p "${LK%/*}"
runlock() { : >"$LOG"; XDG_STATE_HOME="$T/lockstate" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null 2>&1; }
lockf -k "$LK" sleep 30 & holder=$!; sleep 0.5
out=$(runlock); rc=$?
[ $rc = 75 ] && grep -q 'already running' <<<"$out" && ! grep -q '^brew' "$LOG" \
  && ok "a second macup refuses while one holds the lock" || bad "macup lock" "rc=$rc: $out"
grep -q "held by: $holder lockf -k .* sleep 30" <<<"$out" && ok "the refusal names what holds the lock" || bad "macup lock" "holder not named: $out"
kill $holder 2>/dev/null; wait $holder 2>/dev/null
runlock >/dev/null
grep -q '^brew update' "$LOG" && ok "a leftover lock file with no holder never blocks macup" || bad "macup lock" "stale lock file blocked macup"
# The kernel drops the lock as macup exits, so a run started the moment the
# last one returns is never refused. (A smoke check: a release that lagged by
# milliseconds would usually still pass. The guarantee is that macup holds
# the lock itself, with no helper process to outlive it.)
refused=0
for i in 1 2 3; do runlock >/dev/null; [ $? = 75 ] && refused=$((refused+1)); done
[ $refused = 0 ] && ok "back-to-back runs are never refused" || bad "macup lock" "$refused/3 immediate reruns refused"
# A lock that can't be taken for another reason (state dir is a file here) is
# reported as itself, not as "already running", and nothing runs.
: >"$LOG"; : >"$T/statefile"
out=$(XDG_STATE_HOME="$T/statefile" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null 2>&1); rc=$?
[ $rc = 1 ] && grep -q 'cannot open its lock file' <<<"$out" && ! grep -q 'already running' <<<"$out" && ! grep -q '^brew' "$LOG" \
  && ok "a lock setup error is reported as itself, not as 'already running'" || bad "macup lock" "setup error: rc=$rc: $out"
# Two runs that really overlap: the first is held inside `brew update` until
# the second has tried, so the test can't pass by the runs merely queueing.
cp "$STUB/brew" "$STUB/brew.real"
cat >"$STUB/brew" <<EOF
#!/bin/bash
if [ "\$1" = update ]; then touch "$T/in-update"; for i in \$(seq 100); do [ -e "$T/release" ] && break; sleep 0.1; done; fi
exec "$STUB/brew.real" "\$@"
EOF
chmod +x "$STUB/brew"; rm -f "$T/in-update" "$T/release"; : >"$LOG"
( XDG_STATE_HOME="$T/lockstate" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null >/dev/null 2>&1 ) & first=$!
for i in $(seq 100); do [ -e "$T/in-update" ] && break; sleep 0.1; done
out=$(XDG_STATE_HOME="$T/lockstate" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null 2>&1); second=$?
touch "$T/release"; wait $first
[ -e "$T/in-update" ] && [ $second = 75 ] && [ "$(grep -c '^brew update' "$LOG")" = 1 ] \
  && ok "an overlapping second macup is refused; exactly one updates" || bad "macup lock" "overlap: second rc=$second, updates=$(grep -c '^brew update' "$LOG")"
# Cancelling: macup is one process, so killing it ends the update at once (a
# re-exec under lockf left the real updater running behind a dead wrapper).
# The step it was in carries on, and keeps the lock until it finishes: a new
# run must not collide with it, and is told what it is waiting for.
rm -f "$T/in-update" "$T/release"; : >"$LOG"
XDG_STATE_HOME="$T/lockstate" TMPDIR="$T/tmp" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null >/dev/null 2>&1 & first=$!
for i in $(seq 100); do [ -e "$T/in-update" ] && break; sleep 0.1; done
kill $first; wait $first 2>/dev/null
pgrep -f "$STUB/brew update" >/dev/null; inflight=$?   # 0: macup died first
out=$(XDG_STATE_HOME="$T/lockstate" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null 2>&1); again=$?
touch "$T/release"
lockf -s -t 5 "$LK" true; free=$?   # free once that step has finished
[ -e "$T/in-update" ] && [ $inflight = 0 ] && [ $again = 75 ] && grep -q 'held by: .*brew update' <<<"$out" \
  && [ $free = 0 ] && ! grep -q '^brew upgrade' "$LOG" \
  && ok "killing macup stops it at once; its running step holds the lock until done" \
  || bad "macup lock" "after kill: died-first=$((1-inflight)) rerun rc=$again freed rc=$free later steps=$(grep -c '^brew upgrade' "$LOG"): $out"
mv "$STUB/brew.real" "$STUB/brew"
# A daemon an upgrade starts inherits the lock and outlives the run (brew's
# 1password-cli cask left `op daemon`, and every later macup was refused).
# The run names it and gives up the lock file, so the next run goes ahead.
cp "$STUB/brew" "$STUB/brew.real"
cat >"$STUB/brew" <<EOF
#!/bin/bash
[ "\$1" = upgrade ] && ( sleep 31 </dev/null >/dev/null 2>&1 & echo \$! >>"$T/daemons" )
exec "$STUB/brew.real" "\$@"
EOF
chmod +x "$STUB/brew"; rm -f "$T/daemons"
out=$(runlock)
out2=$(runlock); again=$?
held=$(/usr/sbin/lsof -t -- "$LK" 2>/dev/null | tr '\n' ' ')
[ "$(grep -c . "$T/daemons")" = 2 ] && grep -q 'Left running by an upgrade' <<<"$out" && grep -q 'sleep 31' <<<"$out" \
  && [ $again != 75 ] && grep -q "^brew update" "$LOG" && [ -z "$held" ] \
  && ok "a daemon an upgrade leaves running is named and never blocks the next run" \
  || bad "macup lock" "daemon: rerun rc=$again daemons=$(grep -c . "$T/daemons" 2>/dev/null) lock held by '$held': $out / $out2"
kill $(cat "$T/daemons") 2>/dev/null
mv "$STUB/brew.real" "$STUB/brew"
# App Store: an app owned by another Apple Account pops a modal dialog on every
# update attempt. macup must try it once, report it under "Needs you" (not as
# a failure), and skip it on the next run. Developer's real ADAM ID is used so
# the receipt lookup runs against a real app.
cat >"$STUB/mas" <<EOF
#!/bin/bash
echo "mas \$*" >>"$LOG"
case \$1 in
  outdated) echo "640199958  Developer   (11.0.2 -> 11.1)" ;;
  update)   echo "Error: No downloads initiated for ADAM ID 640199958"; exit 1 ;;
esac
EOF
printf '#!/bin/bash\nexit 0\n' >"$STUB/sudo"; chmod +x "$STUB/mas" "$STUB/sudo"
for run in 1 2; do
  : >"$LOG"
  out=$(XDG_STATE_HOME="$T/state" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null 2>&1)
  n=$(grep -c '^mas update' "$LOG")
  if [ $run = 1 ]; then
    [ "$n" = 1 ] && ok "macup tries an outdated App Store app" || bad "macup mas" "first run: $n update calls"
  else
    [ "$n" = 0 ] && ok "macup skips a foreign-account app next run (no repeat dialog)" || bad "macup mas" "retried a foreign-account app"
  fi
  grep -q 'Developer (640199958) belongs to another Apple Account' <<<"$out" \
    && ok "run $run: foreign-account app reported under Needs you" || bad "macup mas" "run $run: not reported"
  sed -n '/^.*Failed:/,$p' <<<"$out" | grep -q 'mas update' \
    && bad "macup mas" "run $run: counted as a failure" || ok "run $run: foreign-account app is not a failure"
done
# Killed while inside a $(...) (mas outdated hanging): bash 3.2 with an EXIT
# trap would wait for the substitution to finish before dying. macup must die
# at once, with the stub still blocked; the lock is free once the stub ends.
cp "$STUB/mas" "$STUB/mas.real"
cat >"$STUB/mas" <<EOF
#!/bin/bash
if [ "\$1" = outdated ]; then touch "$T/in-mas"; for i in \$(seq 100); do [ -e "$T/release" ] && break; sleep 0.1; done; fi
exec "$STUB/mas.real" "\$@"
EOF
chmod +x "$STUB/mas"; rm -f "$T/in-mas" "$T/release"; : >"$LOG"
XDG_STATE_HOME="$T/state" TMPDIR="$T/tmp" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null >/dev/null 2>&1 & first=$!
for i in $(seq 100); do [ -e "$T/in-mas" ] && break; sleep 0.1; done
kill $first; wait $first 2>/dev/null
pgrep -f "$STUB/mas outdated" >/dev/null; blocked=$?   # 0: macup died first
# The stub is update work: until it ends, a rerun is refused and names it.
out=$(XDG_STATE_HOME="$T/state" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null 2>&1); again=$?
touch "$T/release"
lockf -s -t 5 "$T/state/macup/macup.lock" true; free=$?
[ -e "$T/in-mas" ] && [ $blocked = 0 ] && [ $again = 75 ] && grep -q 'held by: .*mas outdated' <<<"$out" \
  && [ $free = 0 ] && ! grep -q '^mise ' "$LOG" \
  && ok "killing macup inside a \$(...) ends it at once; the stub holds the lock until it ends" \
  || bad "macup lock" "kill in mas outdated: died-first=$((1-blocked)) rerun rc=$again freed rc=$free later steps=$(grep -c '^mise ' "$LOG"): $out"
mv "$STUB/mas.real" "$STUB/mas"
# The softwareupdate listing is not update work: killed while macup waits for
# it at the end, the lock must be free at once, with the listing still running.
# The listing stays blocked until the test releases it (30s cap, cleanup
# only), and a cat stub signals that macup really is inside the reader.
cp "$STUB/softwareupdate" "$STUB/softwareupdate.real"
cat >"$STUB/softwareupdate" <<EOF
#!/bin/bash
for i in \$(seq 300); do [ -e "$T/release" ] && break; sleep 0.1; done
exec "$STUB/softwareupdate.real" "\$@"
EOF
printf '#!/bin/bash\ntouch "%s/in-read"\nexec /bin/cat "$@"\n' "$T" >"$STUB/cat"
chmod +x "$STUB/softwareupdate" "$STUB/cat"; rm -f "$T/in-read" "$T/release"; : >"$LOG"
XDG_STATE_HOME="$T/state" TMPDIR="$T/tmp" PATH="$STUB:/usr/bin:/bin" ~/.local/bin/macup </dev/null >/dev/null 2>&1 & first=$!
for i in $(seq 200); do [ -e "$T/in-read" ] && break; sleep 0.1; done
if [ -e "$T/in-read" ]; then
  kill $first; wait $first 2>/dev/null
  lockf -s -t 1 "$T/state/macup/macup.lock" true; free=$?
  pgrep -f "$STUB/softwareupdate" >/dev/null; listing=$?   # still blocked: 0
  touch "$T/release"
  [ $free = 0 ] && [ $listing = 0 ] && ! grep -q '^mac-hook' "$LOG" \
    && ok "killed while reading the macOS update list: the lock is free at once" \
    || bad "macup lock" "kill in the listing read: lock-free rc=$free listing-running=$((1-listing)) hook-ran=$(grep -c '^mac-hook' "$LOG")"
else
  touch "$T/release"; kill $first 2>/dev/null; wait $first 2>/dev/null
  bad "macup lock" "macup never reached the listing read (20s)"
fi
# Nothing holds the lock to wait on here, so wait for the stub itself: it must
# not outlive the suite (which deletes $T, its release signal, at the end).
for i in $(seq 50); do pgrep -f "$STUB/softwareupdate" >/dev/null || break; sleep 0.1; done
rm -f "$STUB/cat"; mv "$STUB/softwareupdate.real" "$STUB/softwareupdate"
# Normal and killed runs above all used TMPDIR=$T/tmp and the mktemp stub.
[ -z "$(ls -A "$T/tmp")" ] && ok "macup leaves no temp files behind, even when killed" || bad "macup" "left temp files: $(ls -A "$T/tmp" | head -3)"
fi

# ── 13. hooks ──────────────────────────────────────────────────────────────
if want hooks; then
sec "Hook system"
mkdir -p ~/.config/omarchy-mac/hooks/_t.d
echo 'echo HOOK_D_FIRED' > ~/.config/omarchy-mac/hooks/_t.d/a
echo 'echo HOOK_MAIN_FIRED' > ~/.config/omarchy-mac/hooks/_t
mac-hook _t 2>/dev/null | grep -q HOOK_MAIN_FIRED && ok "hook file runs" || bad "hook file" "did not run"
mac-hook _t 2>/dev/null | grep -q HOOK_D_FIRED && ok "hook .d/ dir runs" || bad "hook .d" "did not run"
echo 'echo SHOULD_NOT_RUN' > ~/.config/omarchy-mac/hooks/_t.d/b.sample
mac-hook _t 2>/dev/null | grep -q SHOULD_NOT_RUN && bad "hook .sample" "should be skipped" || ok "hook skips .sample files"
mac-hook 2>&1 | grep -qi usage && ok "mac-hook shows usage" || bad "mac-hook" "no usage"
rm -rf ~/.config/omarchy-mac/hooks/_t ~/.config/omarchy-mac/hooks/_t.d
fi

# ── 14. window manager ─────────────────────────────────────────────────────
if want wm; then
sec "Window management (macOS native)"
# AeroSpace was dropped; a leftover install would fight the native tiler.
command -v aerospace >/dev/null 2>&1 && bad "aerospace" "CLI still on PATH" || ok "aerospace CLI gone"
[ -e /Applications/AeroSpace.app ] && bad "aerospace" "app still installed" || ok "AeroSpace.app removed"
[ -e "$HOME/.config/aerospace" ] && bad "aerospace" "~/.config/aerospace still present" \
  || ok "~/.config/aerospace removed"
grep -qi aerospace ~/.config/homebrew/Brewfile && bad "Brewfile" "still declares aerospace" \
  || ok "Brewfile no longer declares aerospace"

# The native tiler is configured entirely through defaults, so assert the
# defaults system actually holds the values — not that mac-wm printed them.
mac-wm --apply >/dev/null 2>&1
for k in EnableTilingByEdgeDrag EnableTopTilingByEdgeDrag \
         EnableTilingOptionAccelerator EnableTiledWindowMargins; do
  [ "$(defaults read com.apple.WindowManager "$k" 2>/dev/null)" = "1" ] \
    && ok "WindowManager $k on" || bad "$k" "not enabled"
done

# ⌃1-9 -> Desktop 1-9 are symbolic hotkeys 118-126, off by Apple's default.
_sh=$(defaults read com.apple.symbolichotkeys AppleSymbolicHotKeys 2>/dev/null | tr -d ' \n')
_on=0
for i in 118 119 120 121 122 123 124 125 126; do
  printf '%s' "$_sh" | grep -q "$i={enabled=1;" && _on=$((_on+1))
done
[ "$_on" = 9 ] && ok "⌃1-9 switch-to-Desktop hotkeys enabled (9/9)" \
               || bad "space hotkeys" "only $_on of 9 enabled"
# ⌃1 must carry the ⌃ mask (262144) and the keycode for '1' (18).
printf '%s' "$_sh" | grep -q "118={enabled=1;value={parameters=(49,18,262144)" \
  && ok "⌃1 is bound to keycode 18 with the ⌃ mask" || bad "⌃1" "wrong parameters"
# ⌃←/→ (hotkeys 79, 81) are Omarchy's word movement, so macOS must not take
# them for Desktop switching; ⌥←/→ are Rex's tab keys.
printf '%s' "$_sh" | grep -q "79={enabled=0;" && printf '%s' "$_sh" | grep -q "81={enabled=0;" \
  && ok "⌃←/→ Desktop switching off (left to the terminal)" || bad "⌃←/→" "macOS still switches Desktops"

# Behaviour, not prose: the tiling menu Apple exposes must actually be there,
# since every documented shortcut hangs off it.
_mr=$(osascript -e 'tell application "System Events" to tell process "Finder" to return name of menu items of menu "Move & Resize" of menu item "Move & Resize" of menu "Window" of menu bar item "Window" of menu bar 1' 2>/dev/null)
printf '%s' "$_mr" | grep -q "Left" && ok "native Move & Resize menu present (tiling available)" \
  || skip "could not read the Move & Resize menu" "grant Accessibility to the terminal"

# mac-wm is the only place the native shortcuts are written down; mac-keys
# renders the same table, so a drift between them is a real bug.
mac-wm --keys --porcelain | grep -q '^Spaces (Mission Control)|⌃ 1..9|' \
  && ok "mac-wm exposes a machine-readable key table" || bad "mac-wm --porcelain" "table missing"
_a=$(mac-wm --keys --porcelain | wc -l | tr -d ' ')
_b=$(mac-keys | grep -cE '^  (fn ⌃|⌃ |drag )')
[ "$_a" = "$_b" ] && ok "mac-keys renders all $_a native shortcuts" \
                  || bad "mac-keys" "renders $_b of $_a native shortcuts"
# Desktops are counted per display (⌃N only reaches Desktop N of the display
# you're on), matching macOS's own Spaces data, not a total across displays.
want=$(defaults export com.apple.spaces - 2>/dev/null | plutil -convert json -o - - 2>/dev/null | jq -r '[.SpacesDisplayConfiguration["Management Data"].Monitors[]? | [.Spaces[]? | select(.type == 0)] | length | select(. > 0)] | map(tostring) | join(",")')
got=$(mac-wm --status | sed -n 's/^ *Desktops per display *//p' | sed 's/ (main display)//' | tr -d ' ')
[ -n "$want" ] && [ "$got" = "$want" ] && ok "mac-wm reports Desktops per display ($got)" || bad "mac-wm" "Desktops per display: got '$got', want '$want'"
fi

# ── 15. modifier remap ─────────────────────────────────────────────────────
if want keyremap; then
sec "Modifier remap (hidutil, ex-Karabiner)"
LO=30064771298   # 0x7000000E2 left_option   CAPS=0x700000039  RCMD=0x7000000E7
CAPS=30064771129; RCMD=30064771303; ESC=30064771113   # ESC=0x700000029

# The assertion is the HID system's own state, not anything mac-keyremap prints.
_map() { hidutil property --get "UserKeyMapping" 2>/dev/null | tr -d ' \n'; }
_has() { _map | grep -q "MappingDst=$2;HIDKeyboardModifierMappingSrc=$1;"; }

mac-keyremap --apply >/dev/null 2>&1
_has $CAPS $ESC && ok "Caps Lock is remapped to Escape in the HID system" || bad "keyremap" "caps lock not mapped to Escape"
_has $RCMD $LO  && ok "Right ⌘ is remapped to ⌥ in the HID system"  || bad "keyremap" "right ⌘ not mapped to ⌥"

# Prove --clear/--apply actually mutate HID state (a print-only script passes
# every "does it exist" check and still does nothing).
mac-keyremap --clear >/dev/null 2>&1
_has $CAPS $ESC && bad "keyremap --clear" "mapping survived a clear" || ok "--clear really removes the mapping"
mac-keyremap --apply >/dev/null 2>&1
_has $CAPS $ESC && ok "--apply restores it (round-trip works)" || bad "keyremap --apply" "did not restore mapping"
mac-keyremap --show 2>/dev/null | grep -q "$LO" && ok "--show reports the live mapping" || bad "keyremap --show" "no mapping reported"

# The mapping is HID-system state and dies on reboot; the login agent is what
# makes it survive. Assert launchd actually holds it.
AGENT="$HOME/Library/LaunchAgents/com.omarchy.keyremap.plist"
plutil -lint "$AGENT" >/dev/null 2>&1 && ok "login agent plist is valid" || bad "keyremap agent" "plist invalid or missing"
diff -q "$AGENT" ~/omarchy-mac/config/launchd/com.omarchy.keyremap.plist >/dev/null 2>&1 \
  && ok "installed agent matches the repo copy" || bad "drift" "installed agent differs from repo"
launchctl print "gui/$UID/com.omarchy.keyremap" >/dev/null 2>&1 \
  && ok "login agent is bootstrapped in gui/$UID" \
  || bad "keyremap agent" "not loaded (launchctl bootstrap gui/$UID $AGENT)"

# Karabiner must be gone, not merely unused — a live Karabiner would silently
# fight hidutil for the same keys.
brew list --cask 2>/dev/null | grep -q karabiner && bad "karabiner" "cask still installed" \
  || ok "karabiner-elements cask removed"
[ -e /Applications/Karabiner-Elements.app ] && bad "karabiner" "app still present" \
  || ok "Karabiner-Elements.app removed"
[ -e "$HOME/.config/karabiner" ] && bad "karabiner" "~/.config/karabiner still present" \
  || ok "~/.config/karabiner removed"
# Its DriverKit extension does NOT go away at reboot once the app is gone (it
# survived three, Sep–Oct 2026): SIP blocks `systemextensionsctl uninstall`,
# and only an app signed by the same team can ask macOS to deactivate it. The
# fix (in SKILL.md): reinstall Karabiner-DriverKit-VirtualHIDDevice's pkg and
# run its deactivate_driver.sh + remove_files.sh.
if systemextensionsctl list 2>/dev/null | grep -qi 'karabiner.*activated'; then
  bad "karabiner driver" "DriverKit extension still loaded; see SKILL.md 'orphaned system extension'"
else
  ok "Karabiner DriverKit extension gone"
fi
ls -d "$HOME/Library/Containers/org.pqrs."* >/dev/null 2>&1 && bad "karabiner" "sandbox container left in ~/Library/Containers" \
  || ok "no Karabiner sandbox container left"
# No synthetic-keypress check here: System Events injects CGEvents above the
# HID layer, so hidutil never sees them and such a test proves nothing about
# the remap. The HID-state assertions above are the real check.
fi

# ── 16. Touch ID ───────────────────────────────────────────────────────────
if want touchid; then
sec "Touch ID for sudo"
if [ -f /etc/pam.d/sudo_local ]; then
  grep -q pam_tid /etc/pam.d/sudo_local && ok "pam_tid enabled" || bad "pam_tid" "missing"
  grep -q pam_reattach /etc/pam.d/sudo_local && ok "pam_reattach enabled (Touch ID in Rex/detached sessions)" || bad "pam_reattach" "missing"
  awk '/pam_reattach/{r=NR} /pam_tid/{t=NR} END{exit !(r && t && r<t)}' /etc/pam.d/sudo_local \
    && ok "pam_reattach ordered before pam_tid" || bad "PAM order" "reattach must come first"
else
  bad "sudo_local" "not installed"
fi
[ -f /opt/homebrew/lib/pam/pam_reattach.so ] && ok "pam_reattach.so present" || bad "pam_reattach.so" "missing"
bioutil -r 2>/dev/null | grep -q 'unlock: 1' && ok "Touch ID enrolled" || skip "Touch ID enrollment" "not detected"
fi

# ── 17. prompt / env ───────────────────────────────────────────────────────
if want shell; then
sec "Prompt + environment"
[ "$(zsh -ic 'echo $STARSHIP_SHELL' 2>/dev/null | tail -1)" = zsh ] && ok "starship active" || bad "starship" "not initialised"
# No oh-my-zsh: zshrc sets what it used to provide, at ~half the startup cost.
[ -z "$(zsh -ic 'echo ${ZSH:-}' 2>/dev/null | tail -1)" ] && ok "oh-my-zsh not loaded" || bad "zshrc" "oh-my-zsh still loaded"
[ -e "$HOME/.oh-my-zsh" ] && bad "cleanup" "~/.oh-my-zsh still present" || ok "~/.oh-my-zsh removed"
if [ -S "$HOME/.1password/agent.sock" ]; then
  [ "$(SSH_AUTH_SOCK=/nonexistent zsh -ic 'echo $SSH_AUTH_SOCK' 2>/dev/null | tail -1)" = "$HOME/.1password/agent.sock" ] \
    && ok "shells use 1Password's SSH agent" || bad "SSH_AUTH_SOCK" "zshrc does not point it at ~/.1password/agent.sock"
fi
if [ -r "$HOME/.docker/completions/_docker" ]; then
  zsh -ic '[[ ${_comps[docker]} == _docker ]]' 2>/dev/null \
    && ok "Docker completion registered in the cached shell" || bad "Docker completion" "not registered"
fi
# Startup budget: the median of 7 interactive starts must stay under 100ms
# (oh-my-zsh + uncached inits was ~132ms; this zshrc is ~70ms).
ms=$(for i in 1 2 3 4 5 6 7; do /opt/homebrew/bin/python3 -c 'import subprocess,time;t=time.time();subprocess.run(["zsh","-i","-c","exit"],capture_output=True);print(int((time.time()-t)*1000))'; done | sort -n | sed -n 4p)
[ "${ms:-999}" -lt 100 ] && ok "interactive zsh starts in ${ms}ms (<100)" || bad "startup" "${ms}ms (budget 100ms)"
SC="$HOME/.cache/zsh/starship.zsh"
[ -s "$SC" ] && ok "starship init is cached" || bad "starship cache" "missing"
grep -q '^RPROMPT=' "$SC" && bad "starship cache" "keeps an RPROMPT (a starship process per prompt)" || ok "no per-prompt RPROMPT process"
grep -q '^PROMPT2=.*%{' "$SC" && ok "PROMPT2 baked with zsh %{ %} escapes" || bad "starship cache" "PROMPT2 missing or unescaped"
[ "$(zsh -ic 'whence -w try' 2>/dev/null | tail -1)" = "try: function" ] && ok "try is a lazy shell function" || bad "try" "not defined"
# ↑ recalls by prefix with the cursor at the END. A real zsh in a pty: type
# "print", press ↑, type X, Enter. Only the matching line with X appended
# prints MARKERX (the cursor left at column 0 made it "Xprint ..."). History
# goes to a temp file via a wrapper .zshrc, never ~/.zsh_history.
mkdir -p "$T/zle"; printf 'source ~/.zshrc\nHISTFILE=%s/zle/hist\n' "$T" >"$T/zle/.zshrc"
zle_res=$(ZDOTDIR="$T/zle" zsh -f <<'EOF' 2>&1
zmodload zsh/zpty || exit 2
zpty z 'zsh -i'
upto() { local buf= c; for i in {1..100}; do zpty -rt z c && buf+=$c; [[ $buf == *$1* ]] && return 0; sleep 0.05; done; return 1; }
zpty -w z 'print -r -- ${(U):-marker}'; upto MARKER || { echo "no first prompt"; exit 1; }
zpty -w z 'echo ${(L):-OTHER}'; upto other || { echo "no second command"; exit 1; }
zpty -wn z 'print'; zpty -wn z $'\e[A'; zpty -w z 'X'
upto MARKERX && echo PASS || echo "cursor not at end, or not a prefix match"
zpty -d z
EOF
)
[ "$zle_res" = PASS ] && ok "↑ recalls by prefix with the cursor at the end" || bad "↑ history" "$zle_res"
# Inside Rex, Option-arrows switch tabs (herdr's keys), so Ctrl-arrows are the
# word keys there, as in Omarchy (mac-wm frees them from Desktop switching).
# Both must edit by words in the shell; inspect expanded command output.
word_res=$(ZDOTDIR="$T/zle" zsh -f <<'EOF' 2>&1
zmodload zsh/zpty || exit 2
zpty z 'TERM=xterm-256color zsh -i'
log=; upto() { local c; for i in {1..100}; do zpty -rt z c && log+=$c; [[ $log == *"$1"*$'\e[?2004h'* ]] && return 0; sleep 0.05; done; return 1; }
zpty -w z 'print -r -- ${(U):-ready}'; upto READY || { echo "no prompt"; exit 1; }
log=; zpty -wn z 'print -r -- ${(U):-left} right'; zpty -wn z $'\e[1;3D'; zpty -wn z $'zz\r'
upto 'LEFT zzright' || echo "Option-left did not move to word start"
log=; zpty -wn z 'print -r -- ${(U):-left} right'; zpty -wn z $'\e[1;3D\e[1;3C'; zpty -wn z $'zz\r'
upto 'LEFT rightzz' || echo "Option-right did not move to word end"
log=; zpty -wn z 'print -r -- ${(U):-left} right'; zpty -wn z $'\e[1;5D'; zpty -wn z $'zz\r'
upto 'LEFT zzright' || echo "Ctrl-left did not move to word start"
log=; zpty -wn z 'print -r -- ${(U):-left} right'; zpty -wn z $'\e[1;5D\e[1;5C'; zpty -wn z $'zz\r'
upto 'LEFT rightzz' || echo "Ctrl-right did not move to word end"
zpty -d z
EOF
)
[ -z "$word_res" ] && ok "Ctrl and Option arrows move by word in zsh" || bad "word arrows" "$word_res"
# Autosuggestions and syntax highlighting, typed for real in the same kind of
# pty: a prefix of an earlier command gets that command suggested (→ accepts
# it, and only the full command prints SUGG2), and an unknown command is
# drawn red. Each step waits for the next prompt (bracketed paste switching
# on): autosuggest skips suggestions while typed input is still queued.
plug_res=$(ZDOTDIR="$T/zle" zsh -f <<'EOF' 2>&1
zmodload zsh/zpty || exit 2
zpty z 'TERM=xterm-256color zsh -i'
log=; upto() { local c; for i in {1..100}; do zpty -rt z c && log+=$c; [[ $log == *"$1"*${2:+$'\e[?2004h'}* ]] && return 0; sleep 0.05; done; return 1; }
zpty -w z 'n=0'
zpty -w z 'print -r -- ${(U):-sugg}$((++n))'; upto SUGG1 ready || { echo "no prompt"; exit 1; }
log=; zpty -wn z 'print -r -- ${(U):-su'
# zle may emit SGR grey (\e[90m) per token inside the suggestion, so strip it
# when matching the suggested suffix (and still require \e[90m to be present).
for i in {1..100}; do zpty -rt z c && log+=$c; [[ $log == *$'\e[90m'* && ${log//$'\e[90m'/} == *'gg}$((++n))'* ]] && break; sleep 0.05; done
[[ $log == *$'\e[90m'* && ${log//$'\e[90m'/} == *'gg}$((++n))'* ]] || echo "no suggestion drawn;"
zpty -wn z $'\e[C'; zpty -wn z $'\r'; upto SUGG2 ready || echo "suggestion not accepted;"
log=; zpty -wn z 'nosuchcmd-hl-test'; upto $'\e[31mn' || echo "unknown command not drawn red;"
zpty -d z
EOF
)
[ -z "$plug_res" ] && ok "autosuggestions (→ accepts) and syntax highlighting work" || bad "zsh plugins" "$(echo $plug_res)"
# An over-a-day-old dump gets the full compinit audit once, then is fresh
# again (compinit alone leaves an unchanged dump's mtime alone, which made
# every later shell re-audit). No half-written cache temp files may linger.
ZD="$HOME/.cache/zsh/zcompdump"
if [ -f "$ZD" ]; then
  touch -t "$(date -v-2d +%Y%m%d%H%M)" "$ZD"; zsh -i -c exit >/dev/null 2>&1
  [ -z "$(find "$ZD" -mtime +1)" ] && ok "zshrc: a stale completion dump is audited once, then fresh" || bad "zshrc" "dump stays stale, so every shell re-audits"
fi
[ -z "$(ls "$HOME/.cache/zsh/" 2>/dev/null | grep -E '\.zsh\.[0-9]+$')" ] && ok "zshrc: no half-written cache files" || bad "zshrc" "temp cache files left"
[ "$(zsh -ic 'whence -p git' 2>/dev/null | tail -1)" = /opt/homebrew/bin/git ] && ok "git is brew's (no xcrun stub)" || bad "git" "resolves to $(zsh -ic 'whence -p git' 2>/dev/null | tail -1)"
[ "$(env -u EDITOR -u SUDO_EDITOR zsh -ic 'echo $EDITOR' 2>/dev/null | tail -1)" = "$HOME/.local/bin/mac-editor" ] \
  && ok "EDITOR is mac-editor (Zed)" || bad "EDITOR" "$(env -u EDITOR zsh -ic 'echo $EDITOR' 2>/dev/null | tail -1), want ~/.local/bin/mac-editor"
[ "$(zsh -ic 'echo $BAT_THEME' 2>/dev/null | tail -1)" = ansi ] && ok "BAT_THEME=ansi" || bad "BAT_THEME" "not ansi"
zsh -ic 'psql --version && pg_dump --version' >/dev/null 2>&1 \
  && ok "PostgreSQL clients are available in a dev shell" || bad "PostgreSQL clients" "psql or pg_dump missing from PATH"
zsh -ic 'echo $MANPAGER' 2>/dev/null | grep -q bat && ok "MANPAGER uses bat" || bad "MANPAGER" "not bat"
zsh -ic 'echo $PATH' 2>/dev/null | tr ':' '\n' | grep -qx "$HOME/.local/bin" && ok "~/.local/bin on PATH" || bad "PATH" "~/.local/bin missing"
# ~/.bun/bin is the old curl installer. ~/.bun/install/cache is fine: it is the
# package cache the mise-managed bun itself writes, so ~/.bun reappears there.
for gone in "$HOME/.bun/bin" "$HOME/.pixi" "$HOME/.local/bin/uv"; do
  [ -e "$gone" ] && bad "cleanup" "$gone still present" || ok "removed: $(basename "$gone")"
done
starship_cfg=~/.config/starship.toml
grep -q 'add_newline' "$starship_cfg" && ok "starship.toml is Omarchy's" || bad "starship.toml" "unexpected content"
fi

# ── 18. brew / mise layer integrity ────────────────────────────────────────
if want brew; then
sec "Homebrew + mise layers"
brew list --formula >/dev/null 2>&1 && ok "brew responds" || bad "brew" "not working"
for f in git bat eza fd fzf ripgrep zoxide jq gum try cliamp btop fastfetch starship neovim lazygit gifski mas pam-reattach; do
  brew list "$f" >/dev/null 2>&1 && ok "formula $f installed" || bad "formula $f" "missing"
done
# mise doctor lists a lazy tool nobody has run yet as "not installed", which
# is lazy's whole point. Drop exactly those (matched on the version mise
# resolves for each lazy = true tool) and fail on any other problem.
lazy_versions=$(/opt/homebrew/bin/python3 -c '
import json, subprocess, tomllib, os
cfg = tomllib.load(open(os.path.expanduser("~/.config/mise/config.toml"), "rb"))["tools"]
lazy = [k for k, v in cfg.items() if isinstance(v, dict) and v.get("lazy")]
ls = json.loads(subprocess.run(["mise", "ls", "--json"], capture_output=True, text=True).stdout)
for k in lazy:
    for e in ls.get(k, []):
        if not e["installed"]: print("@" + e["version"] + " is not installed")
')
# PATH order is judged by the fresh-login-shell check below: this script
# prepends ~/.local/bin itself, which mise doctor would report here.
doctor_problems=$(mise doctor 2>&1 | grep -E '^[0-9]+\. ' | grep -v 'not first in PATH' | grep -vF -- "${lazy_versions:-@@none@@}")
[ -z "$doctor_problems" ] && ok "mise doctor clean (unused lazy tools aside)" \
  || bad "mise doctor" "problems reported: $(echo "$doctor_problems" | head -2 | tr '\n' ' ')"
for t in claude codex gh opencode bun node go; do
  # tolerate a backend prefix (codex is npm:@openai/codex, not the aqua shortname)
  mise ls 2>/dev/null | grep -qE "(^|[:/])$t " && ok "mise manages $t" || bad "mise" "$t not managed"
done
# match real declarations only — the Brewfile mentions these in a comment
grep -qE '^\s*(cask|brew)\s+"(claude-code|codex|gh)"' ~/.config/homebrew/Brewfile \
  && bad "Brewfile" "declares an AI CLI that mise owns" || ok "Brewfile excludes mise-managed AI CLIs"
brew list --cask claude-code >/dev/null 2>&1 && bad "layering" "claude-code cask still installed" || ok "no duplicate claude install"
# The reverse: a formula installed by hand and never declared is lost on a
# fresh Mac and never reconciled. Leaves only; dependencies come with them.
undeclared=$(brew leaves --installed-on-request 2>/dev/null | while read -r f; do
  grep -qE "^\s*brew\s+\"([^\"]*/)?${f##*/}\"" ~/.config/homebrew/Brewfile || echo "$f"; done)
[ -z "$undeclared" ] && ok "every hand-installed formula is in the Brewfile" \
  || bad "Brewfile" "installed but undeclared: $(echo $undeclared)"
# A renamed cask leaves its old token in the Caskroom as a symlink to the new
# one (brew's migration marker): an alias, not a second install.
undeclared=$(brew list --cask -1 2>/dev/null | while read -r c; do
  [ -L "$(brew --prefix)/Caskroom/$c" ] && continue
  grep -qE "^\s*cask\s+\"([^\"]*/)?$c\"" ~/.config/homebrew/Brewfile || echo "$c"; done)
[ -z "$undeclared" ] && ok "every installed cask is in the Brewfile" \
  || bad "Brewfile" "cask installed but undeclared: $(echo $undeclared)"
# And the other way: everything the Brewfile declares is tapped and installed.
# macup only upgrades what is there, so a lost formula or tap stayed lost
# (meta/fb and meta-ads, found Dec 2026). --no-upgrade: casks that update
# themselves run ahead of brew's record by design, which macup reconciles.
# Judged by its exit status; it lists what is missing on stderr.
if out=$(brew bundle check --no-upgrade --verbose --file="$HOME/.config/homebrew/Brewfile" 2>&1); then
  ok "everything the Brewfile declares is installed"
else
  bad "Brewfile" "declared but missing: $(printf '%s\n' "$out" | sed -n 's/^→ //p' | tr '\n' ' ')"
fi
# Root-owned apps are not brew's: a cask whose /Applications copy this user
# does not own must not resolve into the bundle (it fails every run on
# `sudo chgrp`); one that is missing or user-owned must. Assert on what the
# Brewfile resolves to, in both directions.
resolved=$(brew bundle list --cask --file="$HOME/.config/homebrew/Brewfile" 2>/dev/null)
casks=$(brew list --cask -1 2>/dev/null)
for pair in "grok-build-app:Grok Build" "1password:1Password" "docker-desktop:Docker"; do
  c=${pair%%:*}; app="/Applications/${pair#*:}.app"
  listed=0; echo "$resolved" | grep -qx "$c" && listed=1
  if [ -e "$app" ] && [ "$(stat -f %u "$app")" != "$(id -u)" ]; then
    [ $listed = 0 ] && ok "Brewfile skips root-owned $c" || bad "Brewfile" "$c resolves although $app is root-owned"
    # A record left from before the app went root-owned fails macup's greedy upgrade.
    echo "$casks" | grep -qx "$c" && bad "Brewfile" "brew still records $c; rm -rf \"\$(brew --prefix)/Caskroom/$c\""
  else
    [ $listed = 1 ] && ok "Brewfile keeps $c (not root-owned)" || bad "Brewfile" "$c skipped although $app is missing or user-owned"
  fi
done
# THE core rule: nothing mise manages may also be installed by Homebrew.
# `brew upgrade` reinstalled opencode from a tap once and shadowed the mise one.
for t in $(mise ls --installed 2>/dev/null | awk '{print $1}' | sed 's|.*[:/]||'); do
  # `claude` is a name collision, not a layering breach: the cask is the Claude
  # DESKTOP app (/Applications/Claude.app, no CLI), while mise owns the Claude
  # Code CLI. The dangerous cask is claude-code, checked separately above.
  [ "$t" = claude ] && continue
  if brew list "$t" >/dev/null 2>&1 || brew list --cask "$t" >/dev/null 2>&1; then
    # Homebrew's system utilities require its Python formula. Project Python
    # must still resolve through mise; deleting the formula breaks those tools.
    if [ "$t" = python ] && [ -n "$(brew uses --installed python 2>/dev/null)" ] &&
       [[ "$(mise which python 2>/dev/null)" == "${MISE_DATA_DIR:-$HOME/.local/share/mise}/installs/python/"* ]]; then
      ok "project Python uses mise; Homebrew Python is required by system utilities"
    else
      bad "layering" "$t is installed by BOTH brew and mise"
    fi
  fi
done
ok "no tool installed by both brew and mise"
# mise's tool paths must outrank ~/.local/bin, or shims lose to stale binaries.
env -i HOME="$HOME" TERM=xterm /bin/zsh -l -i -c 'mise doctor' 2>/dev/null | grep -q 'warnings found' \
  && bad "mise doctor" "warnings in a clean login shell (PATH order?)" \
  || ok "mise doctor clean in a fresh login shell"
fi

# ── macOS defaults ─────────────────────────────────────────────────────────
if want defaults; then
sec "macOS defaults (key repeat, Finder, Dock, Transmission, Docker)"
# Sandboxed first: a stub `defaults` and `duti` backed by temp files and a stub
# `killall` that logs, so drift detection and --apply are exercised for real without
# touching this Mac's preferences.
DS="$T/defaults-stub"; mkdir -p "$DS" "$T/dhome"; DB="$T/defaults.db"; KL="$T/killall.log"; : >"$DB"; : >"$KL"
cat >"$DS/defaults" <<EOF
#!/bin/bash
op=\$1 dom=\$2 key=\$3 val=\$5
case \$op in
  read)  v=\$(grep "^\$dom \$key=" "$DB" | tail -1 | cut -d= -f2); [ -n "\$v" ] && echo "\$v" || exit 1 ;;
  write) [ "\$val" = true ] && val=1; [ "\$val" = false ] && val=0; echo "\$dom \$key=\$val" >>"$DB" ;;
esac
EOF
UB="$T/duti.db"; : >"$UB"
cat >"$DS/duti" <<EOF
#!/bin/bash
case \$1 in
  -s) echo "\$3=\$2" >>"$UB" ;;
  -d) v=\$(grep "^\$2=" "$UB" | tail -1 | cut -d= -f2); [ -n "\$v" ] && echo "\$v" || exit 1 ;;
  -x) v=\$(grep "^\\.\$2=" "$UB" | tail -1 | cut -d= -f2); [ -n "\$v" ] && printf 'App.app\n/Applications/App.app\n%s\n' "\$v" || exit 1 ;;
esac
EOF
# File types go through mac-default-app, whose real run raises a macOS dialog
# per type: the stub records its calls and answers yes through duti's db.
AL="$T/default-app.log"; : >"$AL"
cat >"$DS/mac-default-app" <<EOF
#!/bin/bash
echo "\$*" >>"$AL"
b=\$1; shift; for e in "\$@"; do echo "\$e=\$b" >>"$UB"; done
EOF
printf '#!/bin/bash\necho "$*" >>"%s"\n' "$KL" >"$DS/killall"; chmod +x "$DS/defaults" "$DS/duti" "$DS/killall" "$DS/mac-default-app"
# MAC_AV1_DECODE stands in for the chip's answer: false (M1/M2) unless a test says otherwise.
MD() { HOME="$T/dhome" PATH="$DS:/usr/bin:/bin" MAC_DEFAULT_APP_BIN="$DS/mac-default-app" MAC_AV1_DECODE="${MAC_AV1_DECODE:-false}" ~/.local/bin/mac-defaults "$@"; }
# Docker's settings are a real JSON file (plutil, no stub), as Docker leaves it.
DJ="$T/dhome/Library/Group Containers/group.com.docker/settings-store.json"
mkdir -p "$(dirname "$DJ")"; echo '{"AutoStart":false}' >"$DJ"
# IINA writes a plugin's plist only once a setting changes, into a folder its
# first run makes: start with the folder and no file, as on mac14.
IP="$T/dhome/Library/Application Support/com.colliderli.iina/plugins/.preferences"; mkdir -p "$IP"
IY="$IP/io.iina.ytdl.plist"
MD --status >/dev/null 2>&1 && bad "mac-defaults" "unset prefs reported as fine" || ok "--status flags unset prefs (exit 1)"
MD --apply >/dev/null 2>&1
MD --status >/dev/null 2>&1 && ok "--apply makes --status clean" || bad "mac-defaults --apply" "drift remains after apply"
grep -qx "org.m0k.transmission DownloadFolder=$T/dhome/Downloads" "$DB" && ok "--apply expands ~ in Transmission's download folder" || bad "mac-defaults" "DownloadFolder not \$HOME/Downloads"
grep -qx "magnet=org.m0k.transmission" "$UB" && grep -qx ".torrent=org.m0k.transmission" "$UB" \
  && ok "--apply points magnet links and .torrent files at Transmission" || bad "mac-defaults" "default apps not set: $(tr '\n' ' ' <"$UB")"
grep -qx ".json=dev.zed.Zed" "$UB" && grep -qx ".rs=dev.zed.Zed" "$UB" && grep -qx ".txt=dev.zed.Zed" "$UB" \
  && ok "--apply points code and text files at Zed" || bad "mac-defaults" "Zed not the default for code files: $(tr '\n' ' ' <"$UB")"
grep -q '^\.ts=' "$UB" && bad "mac-defaults" "claimed .ts, which is MPEG-TS video" || ok "--apply leaves .ts (MPEG-TS video) alone"
[ "$(grep -c '^dev\.zed\.Zed ' "$AL")" = 1 ] && ok "Zed's file types go to one helper run (one dialog at a time)" || bad "mac-defaults" "helper runs: $(grep -c . "$AL")"
grep -q Transmission "$KL" && bad "mac-defaults" "quit Transmission (cuts off downloads)" || ok "--apply never quits Transmission"
grep -q Dock "$KL" && grep -q Finder "$KL" && ok "--apply restarts Dock and Finder after changing them" || bad "mac-defaults" "did not restart Dock/Finder"
[ -d "$T/dhome/Developer" ] && ok "--apply creates ~/Developer" || bad "mac-defaults" "no ~/Developer"
[ "$(plutil -extract MemoryMiB raw -o - "$DJ")" = 4096 ] && [ "$(plutil -extract AutoStart raw -o - "$DJ")" = false ] \
  && ok "--apply caps Docker's VM in its JSON settings, keeping the rest" || bad "mac-defaults" "Docker settings: $(cat "$DJ")"
grep -qx "com.colliderli.iina hardwareDecoder=1" "$DB" && ok "--apply turns IINA's hardware decoding on" || bad "mac-defaults" "IINA hardwareDecoder not set to 1"
[ "$(plutil -extract ytdl_path raw -o - "$IY" 2>/dev/null)" = /opt/homebrew/bin/yt-dlp ] \
  && [ "$(plutil -extract video_quality raw -o - "$IY" 2>/dev/null)" = custom ] \
  && [ "$(plutil -extract custom_ytdl_format raw -o - "$IY" 2>/dev/null)" = 'bestvideo[vcodec!^=av01]+bestaudio/best' ] \
  && ok "--apply starts IINA's plugin plist: Homebrew's yt-dlp, no AV1 without an AV1 decoder" || bad "mac-defaults" "IINA plugin plist: $(plutil -p "$IY" 2>&1 | tr '\n' ' ')"
: >"$KL"; : >"$AL"; MD --apply >/dev/null 2>&1
[ -s "$KL" ] && bad "mac-defaults" "restarts Dock/Finder with nothing to change" || ok "a second --apply changes nothing and restarts nothing"
[ -s "$AL" ] && bad "mac-defaults" "asks again for file types already set (a dialog each)" || ok "a second --apply raises no file-type dialogs"
# A Mac that decodes AV1 in hardware (M3 and later) keeps IINA's own format
# choice; a plist IINA already wrote keeps its other settings.
rm "$IY"; plutil -create xml1 "$IY"; plutil -replace include_subs -bool false "$IY"
MAC_AV1_DECODE=true MD --apply >/dev/null 2>&1
[ "$(plutil -extract ytdl_path raw -o - "$IY" 2>/dev/null)" = /opt/homebrew/bin/yt-dlp ] \
  && ! plutil -extract video_quality raw -o - "$IY" >/dev/null 2>&1 \
  && [ "$(plutil -extract include_subs raw -o - "$IY" 2>/dev/null)" = false ] \
  && ok "with an AV1 decoder IINA keeps its format choice and its other plugin settings" || bad "mac-defaults" "IINA plugin plist: $(plutil -p "$IY" 2>&1 | tr '\n' ' ')"
MAC_AV1_DECODE=true MD --status >/dev/null 2>&1 && ok "--status is clean then, with no AV1 rows to check" || bad "mac-defaults" "drift on a Mac with an AV1 decoder"
# A fresh Mac runs this before brew has installed duti, or Docker or IINA has
# ever launched (no settings file or folder yet): it must skip, not abort.
chmod -x "$DS/duti"; : >"$DB"; rm "$DJ"; rm -rf "$T/dhome/Library/Application Support/com.colliderli.iina"
MD --apply >/dev/null 2>&1 && grep -q "InitialKeyRepeat" "$DB" && [ ! -e "$DJ" ] && [ ! -e "$IP" ] && ok "--apply without duti, Docker's settings or IINA's folder still sets the prefs" || bad "mac-defaults" "aborts when duti, Docker's settings or IINA's folder are missing"
MD --status >/dev/null 2>&1 && bad "mac-defaults" "--status clean without duti" || ok "--status flags missing duti as drift"
chmod +x "$DS/duti"
# Then the real Mac, read straight from cfprefs rather than through the script.
for kv in "-g InitialKeyRepeat 15" "-g KeyRepeat 1" "com.apple.finder AppleShowAllFiles 1" \
          "com.apple.finder ShowPathbar 1" "com.apple.finder ShowStatusBar 1" \
          "com.apple.dock autohide 1" "com.apple.dock autohide-delay 0" "com.apple.dock autohide-time-modifier 0" \
          "org.m0k.transmission DownloadLocationConstant 1" "org.m0k.transmission DownloadFolder $HOME/Downloads" \
          "org.m0k.transmission WarningDonate 0" "org.m0k.transmission WarningLegal 0" \
          "com.colliderli.iina hardwareDecoder 1"; do
  set -- $kv
  [ "$(defaults read "$1" "$2" 2>/dev/null)" = "$3" ] && ok "live: $2 = $3" || bad "live default" "$2 is $(defaults read "$1" "$2" 2>&1), want $3"
done
[ "$(duti -d magnet 2>/dev/null)" = org.m0k.transmission ] && ok "live: magnet links open in Transmission" || bad "live handler" "magnet → $(duti -d magnet 2>&1)"
[ "$(duti -x torrent 2>/dev/null | sed -n 3p)" = org.m0k.transmission ] && ok "live: .torrent files open in Transmission" || bad "live handler" ".torrent → $(duti -x torrent 2>&1 | sed -n 3p)"
# A declared type (.json), a dynamic one (.rs), plain text and TypeScript.
# Each needed a click in macOS's dialog: `mac-defaults --apply` asks again.
for e in json rs txt tsx; do
  [ "$(duti -x $e 2>/dev/null | sed -n 3p)" = dev.zed.Zed ] && ok "live: .$e files open in Zed" || bad "live handler" ".$e → $(duti -x $e 2>&1 | sed -n 3p) (mac-defaults --apply, then confirm the dialog)"
done
[ "$(duti -x ts 2>/dev/null | sed -n 3p)" != dev.zed.Zed ] && ok "live: .ts (video) does not open in Zed" || bad "live handler" ".ts opens in Zed"
# IINA's web video: the yt-dlp its Online Media plugin runs, as IINA runs it
# (launchd's bare PATH), and the format it asks for.
LY="$HOME/Library/Application Support/com.colliderli.iina/plugins/.preferences/io.iina.ytdl.plist"
ly=$(plutil -extract ytdl_path raw -o - "$LY" 2>/dev/null)
[ "$ly" = /opt/homebrew/bin/yt-dlp ] && [ -x "$ly" ] && ok "live: IINA plays web video with Homebrew's yt-dlp" || bad "live IINA" "plugin's yt-dlp is '${ly:-(unset)}' (mac-defaults --apply)"
env -i HOME="$HOME" PATH=/usr/bin:/bin:/usr/sbin:/sbin "${ly:-/opt/homebrew/bin/yt-dlp}" -v --simulate https://example.invalid/ 2>&1 | grep -q '^\[debug\] JS runtimes: deno-' \
  && ok "live: yt-dlp finds deno with IINA's bare PATH (~/.config/yt-dlp/config)" || bad "live IINA" "no JS runtime for YouTube under launchd's PATH"
if [ "$(osascript -l JavaScript -e "ObjC.import('VideoToolbox'); \$.VTIsHardwareDecodeSupported(0x61763031)" 2>/dev/null)" = false ]; then
  # What the selector actually picks for a 4K60 video YouTube offers in AV1 too.
  lf=$(plutil -extract custom_ytdl_format raw -o - "$LY" 2>/dev/null)
  if [ "$(plutil -extract video_quality raw -o - "$LY" 2>/dev/null)" != custom ] || [ -z "$lf" ]; then
    bad "live IINA" "IINA asks for AV1 web video, which this Mac decodes on the CPU (mac-defaults --apply)"
  else
    v=$(yt-dlp --no-warnings -f "$lf" --print vcodec --simulate 'https://www.youtube.com/watch?v=aqz-KE-bpKQ' 2>/dev/null | head -1)
    case $v in
      "") skip "live IINA format" "YouTube unreachable" ;;
      av01*) bad "live IINA" "IINA's format picks AV1 ($v)" ;;
      *) ok "live: IINA asks YouTube for $v, not AV1 (no AV1 decoder here)" ;;
    esac
  fi
fi
# The VM Docker actually booted, not just the file: Docker rewrites it.
docker info >/dev/null 2>&1 && { m=$(docker info --format '{{.MemTotal}}'); [ "$m" -le $((4096*1024*1024)) ] && ok "live: Docker VM has ≤ 4 GB" || bad "live Docker" "VM has $((m>>20)) MiB, want ≤ 4096"; }
fi

# ── notifications ──────────────────────────────────────────────────────────
if want notify; then
sec "Notifications (mac-notify -> terminal-notifier)"
/opt/homebrew/bin/terminal-notifier -version >/dev/null 2>&1 && ok "terminal-notifier installed" || bad "terminal-notifier" "missing"
# A stub records the argv mac-notify would hand terminal-notifier, one per
# line. A fake `open` logs what it was asked to reveal.
NS="$T/tn-stub"; NL="$T/tn.log"; OL="$T/open.log"
cat >"$NS" <<EOF
#!/bin/bash
printf '%s\n' "\$@" >"$NL"
EOF
chmod +x "$NS"
mkdir -p "$T/openstub"; printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s"\n' "$OL" >"$T/openstub/open"; chmod +x "$T/openstub/open"
N() { MAC_NOTIFY_BIN="$NS" ~/.local/bin/mac-notify "$@"; }
touch "$T/shot.png"; N "Transcode complete" "shot.png" "$T/shot.png"
grep -qx -- '-execute' "$NL" && ok "clicking a file notification runs a command" || bad "mac-notify" "no -execute for a file"
grep -qx -- '-contentImage' "$NL" && ok "image results attach a thumbnail" || bad "mac-notify" "no thumbnail for a .png"
( cd "$T" && N "Done" "x" "shot.png" )
grep -qxF -- "open -R $T/shot.png" "$NL" && ok "a relative file is stored as an absolute path" || bad "mac-notify" "click command: $(grep -A1 -x -- -execute "$NL" | tail -1)"
N "Copied URL" "https://example.com"
grep -qx -- '-execute' "$NL" && bad "mac-notify" "click action without a file" || ok "no click action when there is no file"
N "Title" "-looks-like-a-flag"
grep -qxF -- '\-looks-like-a-flag' "$NL" && ok "a message starting with - is escaped" || bad "mac-notify" "leading - not escaped"
# The click command goes through sh -c: a path with a quote and spaces must
# reach `open -R` intact (stub `open` prints its last argument).
f="$T/it's a clip.mp4"; touch "$f"; N "Download complete" "x" "$f"
cmd=$(grep -A1 -x -- '-execute' "$NL" | tail -1)
mkdir -p "$T/ostub"; printf '#!/bin/sh\nfor a; do last=$a; done; printf "%%s\\n" "$last"\n' >"$T/ostub/open"; chmod +x "$T/ostub/open"
[ "$(PATH="$T/ostub:$PATH" sh -c "$cmd")" = "$f" ] && ok "click reveals the exact file (quotes/spaces survive)" || bad "mac-notify" "click command mangles the path"
# osascript notifications open Script Editor when clicked; none may remain.
left=$(grep -l 'display notification' ~/.local/bin/webdl ~/.local/bin/weburl ~/.local/bin/transcode-pick ~/.local/bin/chromium-native-host 2>/dev/null)
[ -z "$left" ] && ok "no script posts osascript notifications" || bad "notifications" "still osascript: $left"
# mac-clip puts the FILE on the pasteboard (as Finder's ⌘C does), checked on a
# private named pasteboard so the real clipboard is never touched.
PB="omarchy-test-$$"
pbfile() { osascript -l JavaScript -e 'ObjC.import("AppKit"); function run(a){ const u=$.NSPasteboard.pasteboardWithName(a[0]).readObjectsForClassesOptions($.NSArray.arrayWithObject($.NSURL),$.NSDictionary.dictionary); return u.count ? ObjC.unwrap(u.objectAtIndex(0).path) : ""; }' "$PB" 2>/dev/null; }
MAC_CLIP_PASTEBOARD=$PB ~/.local/bin/mac-clip "$T/shot.png" && [ "$(pbfile)" = "$T/shot.png" ] \
  && ok "mac-clip puts the file itself on the pasteboard" || bad "mac-clip" "pasteboard holds '$(pbfile)'"
MAC_CLIP_PASTEBOARD=$PB ~/.local/bin/mac-clip "$T/nope.mp4" 2>/dev/null && bad "mac-clip" "accepted a missing file" || ok "mac-clip rejects a missing file"
MAC_CLIP_PASTEBOARD=$PB MAC_CLIP_COUNT_FILE=/dev/null/nope ~/.local/bin/mac-clip "$T/shot.png" >/dev/null 2>&1 \
  && bad "mac-clip" "succeeded without recording its change count" || ok "mac-clip fails when it can't record its change count"
# On the REAL clipboard, where the bug was: writeObjects from a process that
# exits at once lost the file 4 times in 5. Snapshot first, restore after,
# and only touch the clipboard if the snapshot worked.
if mac-pbsnap save "$T/clip-real.json"; then
  CLIP_SNAP="$T/clip-real.json"; CLIP_MINE=$(pbcount); kept=0; foreign=0; broke=0
  for i in 1 2 3 4 5; do
    # Someone else copied since our last write: stop, and leave it alone.
    [ "$(pbcount)" = "$CLIP_MINE" ] || { foreign=1; CLIP_MINE=""; break; }
    # The count of OUR write, as the write itself returned it, never a later
    # read (that could adopt something copied in between).
    # Fresh file each time: a stale count must never be taken as ours.
    rm -f "$T/clip-count"
    if MAC_CLIP_COUNT_FILE="$T/clip-count" ~/.local/bin/mac-clip "$T/shot.png" >/dev/null && [ -s "$T/clip-count" ]; then
      CLIP_MINE=$(cat "$T/clip-count")
    else
      # Our own failure, not a foreign copy: report it, and keep the last
      # count we know is ours so cleanup can still restore (if this attempt
      # changed the clipboard anyway, the count no longer matches and cleanup
      # rightly leaves it).
      broke=1; break
    fi
    sleep 0.3
    osascript -l JavaScript -e 'ObjC.import("AppKit"); function run(){ const u=$.NSPasteboard.generalPasteboard.readObjectsForClassesOptions($.NSArray.arrayWithObject($.NSURL),$.NSDictionary.dictionary); return (u && u.count > 0) ? ObjC.unwrap(u.objectAtIndex(0).path) : ""; }' 2>/dev/null | grep -qxF "$T/shot.png" && kept=$((kept+1))
  done
  if [ $broke = 1 ]; then
    bad "mac-clip" "a write or its change-count record failed on the real clipboard"
  elif [ $foreign = 1 ]; then
    skip "mac-clip (real clipboard)" "something else was copied mid-test; left it alone"
  else
    [ "$kept" = 5 ] && ok "mac-clip's copy survives on the real clipboard (5/5)" || bad "mac-clip" "copy survived only $kept/5 times"
  fi
  clip_restore   # also restores when the copies vanished (the bug this guards)
else
  skip "mac-clip (real clipboard)" "could not snapshot the clipboard, so it was left alone"
fi
# End to end: webdl against a fake yt-dlp. Clicking the finished download's
# notification puts a share-ready copy on the pasteboard; clicking the
# confirmation reveals that copy.
YS="$T/ytdlp-stub"; mkdir -p "$YS" "$T/dl"
# What yt-dlp often really saves: VP9 + Opus inside .mp4.
ffmpeg -hide_banner -loglevel error -y -f lavfi -i testsrc=duration=1:size=320x240:rate=24 -f lavfi -i sine=duration=1 \
  -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -c:a libopus "$T/fixture.mp4"
pbclear() { osascript -l JavaScript -e 'ObjC.import("AppKit"); function run(a){ $.NSPasteboard.pasteboardWithName(a[0]).clearContents; }' "$PB" >/dev/null 2>&1; }
# The stub's behaviour comes from YTMODE: ok (a video), none (a page with no
# video: prints nothing, exits 0, like the YouTube homepage), fail (download
# errors out), hang (download never finishes).
cat >"$YS/yt-dlp" <<EOF
#!/bin/bash
for a; do
  if [ "\$a" = --simulate ]; then
    [ "\${YTMODE:-ok}" = none ] || printf 'abc\tTest clip\n'; exit 0
  fi
done
case "\${YTMODE:-ok}" in fail) exit 1 ;; hang) sleep 31 & wait ;; esac
p="$T/dl/Test_clip [abc].mp4"; cp "$T/fixture.mp4" "\$p"; echo "\$p"
EOF
chmod +x "$YS/yt-dlp"
W() { PATH="$T/openstub:$YS:$PATH" OMARCHY_YTDLP_DIR="$T/dl" MAC_CLIP_PASTEBOARD=$PB MAC_NOTIFY_BIN="$NS" ~/.local/bin/webdl "$@"; }
F="$T/dl/Test_clip [abc].mp4"
pbclear; s0=$(date +%s); W "https://example.com/v" >/dev/null 2>&1
[ $(( $(date +%s) - s0 )) -lt 5 ] && ok "webdl returns without waiting for a click" || bad "webdl" "blocked on the notification"
grep -qx 'Download complete' "$NL" && grep -qx -- '-execute' "$NL" && ! grep -qx -- '-action' "$NL" \
  && ok "finished download is a click command (no button, no waiting process)" || bad "webdl" "notification: $(tr '\n' ' ' <"$NL")"
grep -qx 'Test clip — click to copy' "$NL" && ok "notification shows the video title, not the filename" || bad "webdl" "no title in: $(tr '\n' ' ' <"$NL")"
[ -z "$(pbfile)" ] && ok "nothing is copied until the notification is clicked" || bad "webdl" "copied without a click"
# Click it: run the stored command as macOS does, through sh under launchd's
# bare PATH (no /opt/homebrew/bin, no ~/.local/bin).
click=$(grep -A1 -x -- '-execute' "$NL" | tail -1)
env -i HOME="$HOME" MAC_NOTIFY_BIN="$NS" MAC_CLIP_PASTEBOARD="$PB" PATH=/usr/bin:/bin:/usr/sbin:/sbin sh -c "$click" >/dev/null 2>&1
SF="$T/dl/Test_clip [abc]-share.mp4"
[ "$(pbfile)" = "$SF" ] && ok "clicking copies a share-ready copy (even under launchd's PATH)" || bad "webdl click" "pasteboard holds '$(pbfile)'"
[ "$(ffp "$SF" v:0 codec_name)" = h264 ] && [ -s "$F" ] && ok "the share copy is H.264 and the original is kept" || bad "webdl click" "share copy: $(ffp "$SF" v:0 codec_name)"
grep -qx 'Copied · ready to paste' "$NL" && ok "the click confirms with a notification" || bad "webdl click" "last notification: $(tr '\n' ' ' <"$NL")"
click=$(grep -A1 -x -- '-execute' "$NL" | tail -1); : >"$OL"
PATH="$T/openstub:$PATH" sh -c "$click" >/dev/null 2>&1
grep -qxF -- "-R $SF" "$OL" && ok "the confirmation's click shows the copy in Finder" || bad "webdl" "open got: $(cat "$OL")"
rm -f "$T/dl/"*; YTMODE=none W "https://www.youtube.com/" >/dev/null 2>&1
grep -qx 'No video found for download' "$NL" && [ -z "$(ls "$T/dl")" ] \
  && ok "a page with no video (exit 0, no ID) is rejected" || bad "webdl" "accepted a page with no video"
# An early failure (the download folder can't be created) still reports.
: >"$NL"; PATH="$YS:$PATH" OMARCHY_YTDLP_DIR=/dev/null/nope MAC_NOTIFY_BIN="$NS" ~/.local/bin/webdl "https://example.com/v" >/dev/null 2>&1
grep -qx 'Download failed' "$NL" && ok "an early webdl failure still posts \"Download failed\"" || bad "webdl" "silent early failure: $(tr '\n' ' ' <"$NL")"
YTMODE=fail W "https://example.com/v" >/dev/null 2>&1
grep -qx 'Download failed' "$NL" && ok "a failing download says so (pipefail no longer exits early)" || bad "webdl" "no failure notification: $(tr '\n' ' ' <"$NL")"
( YTMODE=hang W "https://example.com/v" >/dev/null 2>&1 ) & wpid=$!
sleep 2; k0=$(date +%s); pkill -TERM -f "$HOME/.local/bin/webdl https://example.com/v" 2>/dev/null; wait $wpid 2>/dev/null
kt=$(( $(date +%s) - k0 )); sleep 0.3; stray=$(pgrep -f "^sleep 31$" 2>/dev/null | tr '\n' ' ')   # the grandchild
[ "$kt" -le 2 ] && [ -z "$stray" ] \
  && ok "a killed webdl stops at once and takes its download with it" || bad "webdl" "kill took ${kt}s; stray download pids: [$stray]"
grep -qx -- '-remove' "$NL" && ok "a killed run removes its \"Downloading…\" notification" || bad "webdl" "killed run left: $(tr '\n' ' ' <"$NL")"
pkill -f "$YS/yt-dlp" 2>/dev/null
osascript -l JavaScript -e 'ObjC.import("AppKit"); function run(a){ $.NSPasteboard.pasteboardWithName(a[0]).releaseGlobally; }' "$PB" 2>/dev/null
fi

# Raycast and browser selection are tested with isolated command stubs, never
# by opening a real terminal/browser, signing in, updating, or contacting hosts.
if want raycast; then
sec "Raycast commands and browser selection"
/opt/homebrew/bin/python3 "$HOME/omarchy-mac/tests/test_raycast.py" \
  && ok "Raycast dispatch, imports, and browser selection" \
  || bad "Raycast" "isolated functional tests failed"
fi

# ── 19. repo ───────────────────────────────────────────────────────────────
if want repo; then
sec "Repo integrity"
R=~/omarchy-mac
if [ -d "$R/.git" ]; then
  ( cd "$R" && [ -z "$(git status --porcelain)" ] ) && ok "working tree clean" || bad "repo" "uncommitted changes"
  ( cd "$R" && bash -n install.sh ) && ok "install.sh syntax ok" || bad "install.sh" "syntax error"
  n=$( cd "$R" && git ls-files | wc -l | tr -d ' ' ); [ "$n" -ge 20 ] && ok "$n files tracked" || bad "repo" "only $n files"
  for f in config/mise/config.toml config/zsh/aliases.zsh config/zsh/functions.zsh \
           config/rex/init.lua local/bin/mac-keyremap local/bin/mac-wm \
           config/launchd/com.omarchy.keyremap.plist \
           config/pam/sudo_local local/bin/mac local/bin/macup; do
    [ -f "$R/$f" ] && ok "tracked: $f" || bad "repo" "$f missing"
  done
  # Every path install.sh links must still BE a symlink into the repo. A
  # content diff isn't enough: a plain copy matches until the next commit, then
  # silently stays behind (a stale macup kept prompting y/n this way).
  # Repair with: ~/omarchy-mac/install.sh --links
  # (process substitution, not a pipe: a piped loop's ok/bad counts are lost)
  while read -r src dest; do
    [ "$(readlink "$HOME/$dest")" = "$R/$src" ] && ok "linked: ~/$dest" \
      || bad "drift" "~/$dest is not a symlink to the repo (install.sh --links)"
  done < <(grep -E '^link ' "$R/install.sh" | awk '{print $2, $3}'
           for f in "$R"/local/bin/*; do echo "local/bin/${f##*/} .local/bin/${f##*/}"; done
           for f in "$R"/config/raycast/scripts/*.sh; do echo "config/raycast/scripts/${f##*/} .config/raycast/scripts/${f##*/}"; done)
else
  skip "repo tests" "~/omarchy-mac not a git repo"
fi
fi

printf "\n\033[1m════ RESULT: %d passed, %d failed, %d skipped ════\033[0m\n" "$PASS" "$FAIL" "$SKIP"
exit $(( FAIL > 0 ))
