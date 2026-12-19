# ~/.config/zsh/functions.zsh
# Omarchy's shell functions, ported to zsh (basecamp/omarchy default/bash/fns).
# NOTE: zsh arrays are 1-indexed, so bash's ${panes[0]} becomes ${panes[1]}.
# Sourced from ~/.zshrc.
#
# In zsh you cannot define a function whose name is an existing alias — it's a
# parse error that aborts sourcing the rest of this file. oh-my-zsh's git
# plugin used to alias `ga`/`gd`; it is gone, but drop them defensively.
unalias ga gd 2>/dev/null || true

# ── Compression ────────────────────────────────────────────────────────────
compress() { tar -czf "${1%/}.tar.gz" "${1%/}"; }

# ── Git worktrees ──────────────────────────────────────────────────────────
# ga <branch> — add a worktree as ../<repo>--<branch-slug> and cd into it
ga() {
  if [[ -z $1 ]]; then
    echo "Usage: ga [branch name]"
    return 1
  fi

  local branch="$1"
  local base="${PWD##*/}"
  local slug="${branch//\//-}"
  local wt_path="../${base}--${slug}"

  git worktree add -b "$branch" "$wt_path" || return 1
  mise trust "$wt_path"
  cd "$wt_path" || return 1
}

# gd — remove the worktree you are standing in, and its branch.
# Hardened vs upstream: upstream derives root/branch from `basename $PWD` and
# runs `worktree remove --force` + `branch -D` on that guess, so a plain
# directory named `notes--drafts` would nuke branch `drafts` in ../notes.
# It also used `cd`, which is aliased to zd() here — on a bad path zoxide
# fuzzy-jumps to an unrelated directory and returns 0, so the force-remove ran
# against a repo the user never named. Everything below is git-verified and
# uses `builtin cd`.
gd() {
  local wt root branch
  wt=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "not a git worktree"; return 1; }
  if [[ $(git rev-parse --git-common-dir) == $(git rev-parse --git-dir) ]]; then
    echo "refusing: this is the main checkout, not a linked worktree"; return 1
  fi
  branch=$(git symbolic-ref --quiet --short HEAD) || { echo "detached HEAD; refusing"; return 1; }

  git status --short
  echo "worktree: $wt"
  echo "branch:   $branch"
  if command -v gum >/dev/null 2>&1; then
    gum confirm "Remove THIS worktree and branch '$branch'? (discards the above)" || return 0
  else
    local confirm
    read "confirm?Remove worktree '$wt' and branch '$branch'? [y/N] "
    [[ "$confirm" == [yY]* ]] || return 0
  fi

  root=$(git rev-parse --path-format=absolute --git-common-dir); root=${root:h}
  builtin cd "$root" || return 1
  git worktree remove "$wt" --force || return 1
  git branch -D -- "$branch"
}

# ── Transcoding (Omarchy wrappers; `transcode` is the macOS port) ──────────
transcode-video-1080p() { transcode "$1" mp4 1080p; }
transcode-video-4K()    { transcode "$1" mp4 4k; }
transcode-video-gif()   { transcode "$1" gif 1080p; }
img2jpg()               { transcode "$1" jpg high; }
img2jpg-small()         { transcode "$1" jpg low; }
img2jpg-medium()        { transcode "$1" jpg medium; }
img2jpg-large()         { transcode "$1" jpg high; }
img2png()               { transcode "$1" png high; }

# ── SSH port forwarding (upstream fns/ssh-port-forwarding) ─────────────────
fip() {
  (( $# < 2 )) && echo "Usage: fip <host> <port1> [port2] ..." && return 1
  local host="$1"
  shift
  for port in "$@"; do
    ssh -f -N -L "${port}:localhost:${port}" "$host" && echo "Forwarding localhost:$port -> $host:$port"
  done
}

dip() {
  (( $# == 0 )) && echo "Usage: dip <port1> [port2] ..." && return 1
  for port in "$@"; do
    pkill -f "ssh.*-L ${port}:localhost:${port}" && echo "Stopped forwarding port $port" || echo "No forwarding on port $port"
  done
}

lip() {
  # Upstream uses `pgrep -af`, which is a GNU-ism: on macOS -a means "include
  # process ancestors", not "print the command line", so it printed bare PIDs
  # and could match the caller's own shell.
  ps -axo pid,command | grep -E 'ssh .*-L [0-9]+:localhost:[0-9]+' | grep -v grep \
    || echo "No active forwards"
}

# ── Rsync-on-change watchers (upstream fns/rsyncing) ──────────────────────
# rsw <source> <destination> — sync once, then again on every change, in the
# background. lsw lists the watches, dsw stops them all.
# macOS: fswatch replaces inotifywait (-o: one line per batch of events; -l 0.2:
# batch every 0.2s instead of 1s, so a change syncs, and dsw stops it, sooner), and
# perl's POSIX::setsid replaces `setsid --fork`: the watcher leads its own
# session, so it survives the terminal and dsw can kill its whole group.
# Upstream dev 01b90212 (after v4.6.1): refuse a source that is not a
# directory (the watcher used to start anyway and sync nothing), and strip
# trailing slashes without turning / into an empty path.
rsw() {
  if (( $# != 2 )) || [[ -z $1 || -z $2 ]]; then
    echo "Usage: rsw <source> <destination>"
    return 1
  fi
  if [[ ! -d $1 ]]; then
    echo "Error: $1 is not a directory."
    return 1
  fi
  local src="$1" dest="$2"
  while [[ $src == */ && $src != / ]]; do src="${src%/}"; done
  # Reuse one SSH connection per login, so 1Password only prompts once.
  local sockets="${XDG_RUNTIME_DIR:-$HOME/.ssh/sockets}"
  mkdir -p "$sockets"
  local rsh="ssh -o ControlMaster=auto -o ControlPath=$sockets/rsw-%r@%h:%p -o ControlPersist=yes"
  RSYNC_RSH="$rsh" perl -MPOSIX -e 'fork and exit; POSIX::setsid(); exec @ARGV' \
    bash -c 'rsync -a "${1%/}/" "$2"; fswatch -o -r -l 0.2 "$1" | while read -r _; do rsync -a "${1%/}/" "$2"; done' \
    rsw-watch "$src" "$dest" >/dev/null 2>&1 </dev/null
  echo "Watching $src -> $dest"
}

lsw() {
  local pid cmd rest found=0
  # pgrep -fl, not upstream's -af: on macOS -a means "include ancestors".
  while read -r pid cmd; do
    rest="${cmd##*rsw-watch }"
    echo "$pid: ${rest% *} -> ${rest##* }"
    found=1
  done < <(pgrep -fl 'rsw-watch ')
  (( found )) || echo "No active watches"
}

dsw() {
  local pid found=0
  for pid in $(pgrep -f 'rsw-watch '); do
    kill -- -"$pid" 2>/dev/null && echo "Stopped watch (pid $pid)" && found=1
  done
  (( found )) || echo "No active watches"
}

# ── Drives (upstream fns/drives), rewritten for diskutil ───────────────────
# On a Mac the wrong /dev/diskN is the internal SSD, so only whole, external,
# physical disks are ever offered or accepted, read from diskutil's plists
# (not its prose), and both commands confirm with the disk's name and size.

# _external_disks — one line per external physical whole disk:
#   diskN<TAB>size<TAB>name
_external_disks() {
  local d info
  for d in $(diskutil list -plist external physical 2>/dev/null |
             plutil -extract WholeDisks json -o - - 2>/dev/null | jq -r '.[]?'); do
    info=$(diskutil info -plist "/dev/$d" 2>/dev/null) || continue
    printf '%s\t%s\t%s\n' "$d" \
      "$(plutil -extract TotalSize raw -o - - <<<"$info" | awk '{ printf "%.1f GB", $1 / 1e9 }')" \
      "$(plutil -extract MediaName raw -o - - <<<"$info")"
  done
}

# _drive_check <disk> — print diskN if it is an external physical whole disk.
_drive_check() {
  local d=${1#/dev/}; d=${d#r}   # disk4, /dev/disk4 and /dev/rdisk4 all mean disk4
  if [[ $d != disk<-> ]]; then
    echo "Give a whole disk like disk4, not '$1'" >&2; return 1
  fi
  if ! _external_disks | cut -f1 | grep -qx "$d"; then
    echo "/dev/$d is not an external physical disk; refusing. See: diskutil list external physical" >&2
    return 1
  fi
  echo "$d"
}

_drive_confirm() {
  if command -v gum >/dev/null; then gum confirm "$1"; else
    local confirm; read "confirm?$1 (y/N): "; [[ $confirm == [yY]* ]]; fi
}

# _drive_identity <diskN> — what the disk is, compared again right before
# anything destructive: if the card is pulled while a prompt is open, macOS
# can hand diskN to different media. The IOKit registry ID is new on every
# attach, so even an identical card swapped into the same reader differs;
# size, media name and device path back it up. Fails (and so refuses) when
# the identity can't be read.
# Parsed with plistlib, not `plutil -convert json`: that rejects <data> values,
# and an inserted CD's IOMedia carries one (its TOC), which made every disk
# unidentifiable. Brew's python3, not /usr/bin/python3, which is Xcode's
# launcher and fails (so every disk would be refused) without the CLT.
_drive_regid() {
  ioreg -r -c IOMedia -a 2>/dev/null | /opt/homebrew/bin/python3 -c '
import plistlib, sys
def walk(o):
    if isinstance(o, dict):
        if o.get("BSD Name") == sys.argv[1] and "IORegistryEntryID" in o:
            print(o["IORegistryEntryID"]); sys.exit(0)
        for v in o.values(): walk(v)
    elif isinstance(o, list):
        for v in o: walk(v)
walk(plistlib.loads(sys.stdin.buffer.read()))
sys.exit(1)' "$1" 2>/dev/null
}
_drive_identity() {
  local reg info
  reg=$(_drive_regid "$1") && [[ -n $reg ]] || return 1
  info=$(diskutil info -plist "/dev/$1" 2>/dev/null | /opt/homebrew/bin/python3 -c '
import plistlib, sys
d = plistlib.loads(sys.stdin.buffer.read())
print("|".join(str(d.get(k, "")) for k in ("TotalSize", "MediaName", "IORegistryEntryName", "DeviceTreePath")))' 2>/dev/null) &&
    [[ -n $info ]] || return 1
  print -r -- "$reg|$info"
}

# _drive_still <diskN> <identity> — still an external physical disk, and the
# same one. Run immediately before each destructive step.
_drive_still() {
  _drive_check "$1" >/dev/null || return 1
  local now; now=$(_drive_identity "$1")
  if [[ -z $2 || $now != "$2" ]]; then
    echo "/dev/$1 is no longer the disk you confirmed (was it unplugged?); nothing was written." >&2
    return 1
  fi
}

# iso2sd <image> [disk] — write an image to an SD card or USB stick. Plain
# images go straight through dd; .gz/.xz/.zst/.zip stream-decompress to it.
iso2sd() {
  # zsh leaves pipefail off: without it a truncated archive's partial image
  # would be written, ejected and reported as done.
  setopt local_options pipe_fail
  if (( $# < 1 )); then
    echo "Usage: iso2sd <image> [disk]"
    echo "Example: iso2sd ~/Downloads/ROCKNIX.img.gz disk4"
    echo; echo "External disks:"; _external_disks
    return 1
  fi
  local img=$1 disk=${2:-} member=""
  # Readable too (upstream dev 0e9f6037, after v4.6.1): dd reads a plain image
  # as root, so an image this user can't read would otherwise still be written.
  [[ -f $img ]] || { echo "No such image: $img"; return 1; }
  [[ -r $img ]] || { echo "Can't read image: $img"; return 1; }

  # A .zip must hold exactly one disk image: `unzip -p` with no member would
  # concatenate every file in it (a README first) onto the card.
  if [[ $img == *.zip ]]; then
    local -a members=("${(@f)$(unzip -Z1 -- "$img" 2>/dev/null | grep -v -e '/$' -e '^__MACOSX/')}")
    members=(${members:#})
    local -a images=(${(M)members:#*.(img|iso|raw|bin)})
    if (( $#members == 1 )); then member=${members[1]}
    elif (( $#images == 1 )); then member=${images[1]}
    else
      echo "Can't tell which file in $(basename "$img") is the disk image:"; printf '  %s\n' "${members[@]}"
      return 1
    fi
  fi

  if [[ -z $disk ]]; then
    local -a disks=("${(@f)$(_external_disks)}")
    disks=(${disks:#})
    (( $#disks )) || { echo "No external disk found and no disk given"; return 1; }
    if (( $#disks == 1 )); then
      disk=${disks[1]%%$'\t'*}
    else
      disk=$(printf '%s\n' "${disks[@]}" | gum choose --header "Write $(basename "$img") to:" | cut -f1)
    fi
    [[ -n $disk ]] || { echo "No disk selected"; return 1; }
  fi
  disk=$(_drive_check "$disk") || return 1
  local id; id=$(_drive_identity "$disk") || { echo "Can't identify /dev/$disk; nothing written."; return 1; }
  local desc=$(_external_disks | awk -F'\t' -v d="$disk" '$1 == d { print $2 ", " $3 }')

  _drive_confirm "ERASE /dev/$disk ($desc) and write $(basename "$img")${member:+ ($member)} to it?" || return 1
  sudo -v || return 1                      # authenticate first, then check last
  _drive_still "$disk" "$id" || return 1
  diskutil unmountDisk "/dev/$disk" || return 1
  # Unmounting can wait on a busy volume; check again after it, and write
  # with non-interactive sudo so nothing can pause between check and write.
  _drive_still "$disk" "$id" || return 1
  # unzip reads a member name as a wildcard pattern: escape [ ] * ? \ in it.
  local pattern=$(printf '%s' "$member" | sed 's/[][*?\\]/\\&/g')
  # /dev/rdiskN (raw) skips the buffer cache: several times faster. For a pipe,
  # obs=4m makes dd collect whole blocks, since a raw disk rejects writes that
  # aren't sector-aligned.
  case $img in
    *.gz)  gzip -dc -- "$img"           | sudo -n dd of="/dev/r$disk" ibs=64k obs=4m status=progress ;;
    *.xz)  xz -dc -- "$img"             | sudo -n dd of="/dev/r$disk" ibs=64k obs=4m status=progress ;;
    *.zst) zstd -dc -- "$img"           | sudo -n dd of="/dev/r$disk" ibs=64k obs=4m status=progress ;;
    *.zip) unzip -p -- "$img" "$pattern" | sudo -n dd of="/dev/r$disk" ibs=64k obs=4m status=progress ;;
    *)     sudo -n dd if="$img" of="/dev/r$disk" bs=4m status=progress ;;
  esac || { echo "Write failed: the card is incomplete; don't boot from it."; return 1; }
  sync
  diskutil eject "/dev/$disk"
}

# format-drive <disk> <name> — one exFAT partition over the whole disk (GPT),
# which is what upstream's wipefs/dd/parted/mkfs.exfat sequence produces.
format-drive() {
  if (( $# != 2 )); then
    echo "Usage: format-drive <disk> <name>"
    echo "Example: format-drive disk4 'My Stuff'"
    echo; echo "External disks:"; _external_disks
    return 1
  fi
  local disk; disk=$(_drive_check "$1") || return 1
  local id; id=$(_drive_identity "$disk") || { echo "Can't identify /dev/$disk; nothing erased."; return 1; }
  local desc=$(_external_disks | awk -F'\t' -v d="$disk" '$1 == d { print $2 ", " $3 }')
  echo "WARNING: This will completely erase all data on /dev/$disk ($desc) and label it '$2'."
  _drive_confirm "Erase /dev/$disk and label it '$2'?" || return 1
  _drive_still "$disk" "$id" || return 1
  diskutil eraseDisk ExFAT "$2" GPT "/dev/$disk" && echo "Drive /dev/$disk formatted as exFAT and labeled '$2'."
}

# ── SSH reconnect (upstream fns/ssh-reconnect) ─────────────────────────────
# Wrap ssh to clean up the terminal and reconnect when a connection drops.
#
# A remote herdr, tmux, or editor arms terminal modes over the SSH pipe (mouse
# tracking, focus reporting, the alternate screen) that only it can disarm. If
# the connection dies instead of exiting cleanly, those modes stay armed on the
# local terminal, and every mouse move floods the prompt with escape junk.
ssh() {
  local rc started

  started=$SECONDS
  command ssh "$@"
  rc=$?

  [[ -t 1 ]] || return $rc
  _ssh_disarm

  # Reconnect only when an interactive session drops: ssh exits 255 for
  # transport failures, but a fast 255 with no established session is a
  # connect/auth failure, a remote command's own 255 passes through
  # indistinguishably and must not replay its side effects, and redirected
  # stdin would feed the remaining piped input to a fresh remote shell.
  if (( rc != 255 )) || [[ ! -t 0 ]] || ! _ssh_interactive "$@" ||
    (( SECONDS - started < 30 )); then
    return $rc
  fi

  # Retry in a subshell: Ctrl-C reaches the whole foreground process group,
  # so it cancels both the in-flight attempt and the loop itself. Keep
  # retrying fast failures, since a rebooting server refuses connections too.
  (
    while true; do
      echo "Connection lost. Reconnecting (Ctrl-C to stop)..."
      sleep 2
      command ssh "$@"
      rc=$?
      _ssh_disarm
      (( rc != 255 )) && exit $rc
    done
  )
}

# Disarm mouse tracking (1000/1002/1003, 1006 encoding), focus reporting
# (1004), and the alternate screen (1049), and show the cursor again.
_ssh_disarm() {
  printf '\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[?1004l\e[?1049l\e[?25h'
}

# True for an interactive session: a destination and no remote command. The
# letters are the ssh(1) options that consume a value, so their arguments are
# not mistaken for the destination.
# zsh: upstream's `local argv=("$@")` would clobber the positional parameters
# (argv IS "$@" in zsh), so the copy is called args here.
_ssh_interactive() {
  local value_opts="BbcDEeFIiJLlmOoPpQRSWw"
  local -a args=("$@")
  local arg letters i dest="" opts_done=""

  while (($#)); do
    arg="$1"
    shift

    if [[ -z $opts_done && $arg == "--" ]]; then
      opts_done=1
    elif [[ -z $opts_done && $arg == -?* ]]; then
      letters="${arg#-}"
      for ((i = 0; i < ${#letters}; i++)); do
        if [[ $value_opts == *"${letters:$i:1}"* ]]; then
          # The value is glued to the letter (-p2222) unless the letter ends
          # the argument, in which case it consumes the next one (-p 2222).
          (( i == ${#letters} - 1 )) && shift
          break
        fi
      done
    elif [[ -z $dest ]]; then
      dest="$arg"
    else
      return 1
    fi
  done

  [[ -n $dest ]] || return 1

  # A RemoteCommand from ssh_config or -o replays on reconnect just like a
  # positional command; ssh -G resolves the effective configuration for this
  # exact invocation without connecting. Fail closed when it cannot resolve,
  # since an undetected RemoteCommand must not replay. The explicit "none"
  # cancels a configured command, and some versions emit it when unset.
  local resolved
  resolved=$(command ssh -G "${args[@]}" 2>/dev/null) || return 1
  ! grep -i '^remotecommand ' <<<"$resolved" | grep -qvi '^remotecommand none$'
}

# ── Rex layouts (upstream fns/herdr, on Rex) ───────────────────────────────
# Upstream drives herdr; Rex replaced herdr here, so the same layouts split
# Rex panes. Commands are typed into each pane's shell (as herdr pane run
# did), so the shell stays open when the program exits.
# herdr's --ratio is the share the ORIGINAL pane keeps; Rex's --ratio is the
# NEW pane's percent, hence 100*(1-r) below.
# zsh note: upstream indexes arrays from 0 (`${columns[index]}`); zsh arrays are
# 1-indexed, so every index below is +1 relative to upstream.

_rex_ratio() {
  awk -v a="$1" -v b="$2" 'BEGIN { printf "%.4f", a / b }'
}

# _rex_split <block> <right|below> <ratio kept by block> <cwd> -> new block id
_rex_split() {
  local pct
  pct=$(awk -v r="$3" 'BEGIN { printf "%d", (1 - r) * 100 + 0.5 }')
  rex split -b "$1" --split "$2" --ratio "$pct" -c "$4" --focus=false --json |
    jq -r '.block_ids[0]'
}

_rex_run() { rex send -b "$1" "$2"$'\n' >/dev/null; }

_rex_name_tab() {
  local window
  window=$(rex block inspect "$REX_BLOCK" --json | jq -r '.block.window_id')
  rex window rename "$window" "$1" >/dev/null
}

# hdl <ai> [<second_ai>] — editor + AI + terminal
# A third argument is refused, as upstream dev a0ee7e9a does (after v4.6.1).
hdl() {
  if [[ -z ${1:-} ]] || (( $# > 2 )); then
    echo "Usage: hdl <c|cx|codex|other_ai> [<second_ai>]"
    return 1
  fi
  [[ -z $REX_BLOCK ]] && { echo "You must start Rex to use hdl."; return 1; }

  local current_dir="${PWD}"
  local editor_pane ai_pane ai2_pane
  local ai="$1" ai2="${2:-}"

  editor_pane="$REX_BLOCK"
  _rex_name_tab "$(basename "$current_dir")"
  _rex_split "$editor_pane" below 0.85 "$current_dir" >/dev/null
  ai_pane=$(_rex_split "$editor_pane" right 0.7 "$current_dir")

  if [[ -n $ai2 ]]; then
    ai2_pane=$(_rex_split "$ai_pane" below 0.5 "$current_dir")
    _rex_run "$ai2_pane" "$ai2"
  fi

  _rex_run "$ai_pane" "$ai"
  # nvim, not $EDITOR: Zed (mac-editor) opens a window and would leave this
  # pane waiting on it. hds already runs nvim.
  _rex_run "$editor_pane" "nvim ."
}

# hds — editor + diff watch + terminal + opencode
hds() {
  [[ -n $1 ]] && { echo "Usage: hds"; return 1; }
  [[ -z $REX_BLOCK ]] && { echo "You must start Rex to use hds."; return 1; }

  # Upstream dev ed323953 (after v4.6.1): refuse before splitting anything
  # when a pane's program is missing. macOS: both come from mise, not
  # upstream's Install menu.
  local -a missing
  command -v hunk >/dev/null || missing+=(hunk)
  command -v opencode >/dev/null || missing+=(opencode)
  if (( ${#missing} )); then
    echo "hds needs ${missing[*]}. Both are declared in ~/.config/mise/config.toml: run mise install."
    return 1
  fi

  local current_dir="${PWD}"
  local editor_pane diff_pane terminal_pane opencode_pane

  editor_pane="$REX_BLOCK"
  _rex_name_tab "$(basename "$current_dir")"

  terminal_pane=$(_rex_split "$editor_pane" below 0.5 "$current_dir")
  diff_pane=$(_rex_split "$editor_pane" right 0.5 "$current_dir")
  opencode_pane=$(_rex_split "$terminal_pane" right 0.5 "$current_dir")

  _rex_run "$editor_pane" "nvim ."
  _rex_run "$diff_pane" "hunk diff --watch"
  _rex_run "$opencode_pane" "opencode"
}

# hdlm <ai> [<second_ai>] — one hdl tab per subdirectory
hdlm() {
  if [[ -z ${1:-} ]] || (( $# > 2 )); then
    echo "Usage: hdlm <c|cx|codex|other_ai> [<second_ai>]"
    return 1
  fi
  [[ -z $REX_BLOCK ]] && { echo "You must start Rex to use hdlm."; return 1; }

  local ai="$1" ai2="${2:-}"
  local base_dir="$PWD"
  local first=true
  local dir dirpath hdl_command block

  rex session rename "$REX_SESSION" "$(basename "$base_dir")" >/dev/null

  for dir in "$base_dir"/*/; do
    [[ -d $dir ]] || continue
    dirpath="${dir%/}"

    hdl_command="hdl ${(q)ai}"
    [[ -n $ai2 ]] && hdl_command="$hdl_command ${(q)ai2}"

    if $first; then
      _rex_run "$REX_BLOCK" "cd ${(q)dirpath} && $hdl_command"
      first=false
    else
      block=$(rex window new -s "$REX_SESSION" -c "$dirpath" --focus=false --json |
        jq -r '.block_ids[0] // .blocks[0].block_id')
      _rex_run "$block" "$hdl_command"
    fi
  done
}

# hsl <pane_count> <command...> — swarm grid, same command in every pane
hsl() {
  [[ ! $1 =~ ^[1-9][0-9]*$ || -z $2 ]] && { echo "Usage: hsl <pane_count> <command>"; return 1; }
  [[ -z $REX_BLOCK ]] && { echo "You must start Rex to use hsl."; return 1; }

  local count="$1"
  shift
  local cmd
  if (( $# == 1 )); then
    cmd="$1"
  else
    cmd="${(j: :)${(q)@}}"
  fi
  local current_dir="${PWD}"
  local -a columns panes
  local cols=1 k col index rows j last pane

  _rex_name_tab "$(basename "$current_dir")"

  while (( cols * cols < count )); do ((cols++)); done

  columns=("$REX_BLOCK")
  for (( k = 1; k < cols; k++ )); do
    columns+=("$(_rex_split "${columns[-1]}" right "$(_rex_ratio 1 $((cols - k + 1)))" "$current_dir")")
  done

  for (( index = 0; index < cols; index++ )); do
    col="${columns[index+1]}"          # +1: zsh arrays are 1-indexed
    rows=$(( count / cols ))
    (( index < count % cols )) && (( rows++ ))
    panes+=("$col")
    last="$col"
    for (( j = 1; j < rows; j++ )); do
      last=$(_rex_split "$last" below "$(_rex_ratio 1 $((rows - j + 1)))" "$current_dir")
      panes+=("$last")
    done
  done

  for pane in "${panes[@]}"; do
    _rex_run "$pane" "$cmd"
  done
}
