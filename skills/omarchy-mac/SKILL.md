---
name: omarchy-mac
description: >-
  Work on Alex's Omarchy-on-macOS setup — the brew/mise package layering, the
  `mac` CLI and flow scripts, native macOS tiling, hidutil key remapping,
  the Rex terminal config,
  and the omarchy-mac dotfiles repo. Use whenever a request touches package
  installs, updates (`macup`/`mup`), keybindings, window management, terminal
  behaviour, the AI CLIs, or any config under ~/.config that this setup owns.
---

# Omarchy-on-macOS

A port of [Omarchy](https://omarchy.org) (synced with **v4.6.1**, plus a few later fixes from
its dev branch `quattro`, each commented with its commit) to **macOS**: its
philosophy, CLI userland, browser extensions and workflows on top of macOS —
distinct from Omarchy 4.5+/4.6's standalone Linux OS for Apple Silicon Macs.
Everything is version controlled at **`~/omarchy-mac`**
(github.com/alxcrt/omarchy-mac) and installed into `~/.config` + `~/.local/bin`.

## The three rules that define this setup

1. **One package manager per layer, no overlap.** Homebrew owns system + GUI
   apps; **mise** owns *all* dev tooling and AI CLIs. Never `npm -g`, never
   `brew install node`, never pipx/nvm/pyenv/asdf. If a tool appears in both
   layers, that's a bug.
2. **One command updates everything.** `macup` = brew + casks + mas + mise +
   cleanup. `mup` = the fast mise-only half.
3. **AI CLIs are versioned tools.** `claude`, `codex`, `opencode`, `grok`,
   `gh` live in `~/.config/mise/config.toml` at `latest`. Its `[settings]`
   hold `minimum_release_age = "0"` (without it mise's cooldown withholds
   today's releases and the CLIs silently lag days behind) and
   `upgrade.auto_prune = false` (auto-prune deleted versions under live
   claude/codex sessions; `macup` prunes instead, skipping versions `lsof`
   shows open). Don't reintroduce `MISE_MINIMUM_RELEASE_AGE=0` env hacks.
   grok is the registry `grok` (official binary), not `npm:@xai-official/grok`,
   whose launcher ran a stale ~/.grok/bin copy.

## Layout

| Path | Purpose |
|---|---|
| `~/.config/mise/config.toml` | dev + AI CLI layer |
| `~/.config/homebrew/Brewfile` | system + GUI layer (declarative) |
| `~/.config/zsh/aliases.zsh` | Omarchy aliases, macOS-adjusted |
| `~/.config/zsh/functions.zsh` | layouts `hdl`/`hds`/`hdlm`/`hsl` (upstream's herdr layouts, on Rex panes), `ga`/`gd`, transcode wrappers |
| `~/.local/bin/mac-wm` | window management: native tiling + Spaces settings, and the only place the native shortcuts are written down |
| `config/launchd/com.omarchy.keyremap.plist` | login agent that reapplies the hidutil remap |
| `~/.local/bin/mac-defaults` | the macOS preferences (key repeat, Finder hidden files + path bar + status bar, instant Dock autohide, Transmission prefs + magnet/`.torrent` handler, code and text files in Zed, `~/Developer`) as one list; `--status` / `--apply` |
| `~/.config/rex/init.lua` | Rex (the terminal + multiplexer) keybindings: upstream Omarchy's herdr keys, key for key (prefix `ctrl+space`, `⌥Enter` splits, `⌃⌥` arrows focus, `⌥1-9` tabs). Its font and padding come from `mac-defaults`. Rex replaced Ghostty, herdr, cmux (Nov 2026) and tmux (Oct); don't re-add them |
| `~/.config/zed/settings.json` | Zed, the default editor (`$EDITOR` is `mac-editor`: Zed with `--wait`, nvim over SSH). Zed resolves the link before saving, so its settings UI writes into the repo. `auto_update` is off: brew's greedy upgrade updates it |
| `~/.local/bin/` | `mac`, `rex-run`, `fleet`, `macup`, `mac-keys`, `mac-keyremap`, `mac-defaults`, `mac-default-app`, `mac-editor`, `mac-hook`, `transcode`, `webdl`, `webplay`, `weburl`, `browser-url`, `chrome-extensions`, `chromium-native-host`, `mise-install`, `agent-usage-*` |

## Commands

`mac` is the discoverable entry point (`omarchy <verb>` equivalent):
`mac update|mise|install|usage|keys|dl|play|url|extensions|transcode|term|wm|defaults|doctor|edit|dev|raycast`.
`omarchy help` lists the supported Linux-compatible routes, including
`update`, `mise install`, `launch terminal`, `menu keybindings` and explicit
media conversions. It dispatches to existing Mac helpers. Do not copy Linux
system commands into the Mac or imply that all upstream routes are available.

`mac dev` checks the installed web/full-stack toolchain without contacting
services. `mac dev git`, `docker`, `db`, `api` and `ports` group existing tools;
`mac dev help` lists each route. Project Python/pnpm/ShellCheck/shfmt use mise;
Homebrew retains Python dependencies needed by its system utilities. The
declared keg-only libpq clients are appended to PATH after mise. Bruno,
DBeaver Community and Keka use normal Raycast app search; the single Omarchy
menu includes developer checks, Git selection, Docker and CLIamp.

**Omarchy SUPER = ⌥ (Option)** is the port's convention. Inside Rex,
`⌥Enter` splits a pane, `⌥←/→` and `⌥1..9` select tabs and `⌥↑/↓` sessions, as
upstream's herdr keys do. Words move with **`⌃←/→`**, as in Omarchy: `mac-wm`
turns off macOS's ⌃←/→ Desktop switching for that (Alex chose this over
unbinding ⌥←/→, 12 Nov 2026). Native macOS Desktops use `⌃1..9` or a swipe;
global app launchers need Raycast hotkeys configured in its UI.
In `init.lua`, `cmd`/`super` means **⌘**, not Omarchy SUPER (that is `alt`). Full generated list:
`mac keys`, or `KEYBINDINGS.md` in the repo — **regenerate it, never hand-edit**:
`mac keys --md > ~/omarchy-mac/KEYBINDINGS.md`.

## Testing — always run this

`~/omarchy-mac/test.sh` has over 400 functional checks (it executes things and
checks effects; it does not assert files exist). Run a section with
`./test.sh <name>`: `layering aliases functions cd transcode compress
rex git browser extensions mac scripts hooks wm keyremap defaults touchid shell brew repo`.

**Run the relevant section after any change, and the full suite before
committing.** Use `./test.sh --headless` from an agent runner to skip desktop
automation and live key/window changes. Six desktop skips were expected at the
October 2026 audit; report actual results and any unverified UI steps.

## Hard-won gotchas — read before "fixing" these again

- **Tests that assert on proxies lie.** Four false-passes happened this way:
  `grep -q LOADED` matches "NOT **LOADED**"; `file x | grep PNG` follows a
  symlink; a Brewfile *comment* matched a package check; a process-name check
  used `karabiner_grabber`, which no longer exists (it's `Karabiner-Core-Service`).
  Assert on **behaviour and machine-readable status**, not prose or process names.
- **`open -na <App>` spawns a whole new application instance** (its own Dock
  icon). Use `rex-run`, which drives the existing Rex via its AppleScript
  (`run command`, `open`, `show`; none of it needs Remote Control).
  One argument is a raw shell command; multiple arguments are shell-escaped
  individually so paths, quotes and newlines survive. Do not flatten argv.
- **There is no tiling WM any more.** AeroSpace was removed along with Karabiner;
  window management is macOS 26's own tiling (`fn+⌃+arrows`, Window > Move &
  Resize) plus Mission Control Spaces (`⌃1-9`). `mac-wm` turns on what Apple
  ships disabled — edge-drag tiling, tiled margins, the ⌃1-9 hotkeys (symbolic
  hotkey ids 118-126) — and is the single source for the shortcut table, which
  `mac-keys` renders via `mac-wm --keys --porcelain`. Don't duplicate that table.
- **Dropping AeroSpace killed every `SUPER+<key>` app launcher** (`⌥Enter`,
  `⌥⇧B`, `⌥K`, the `⌥⌃` system panels…). macOS has no native global
  launch-hotkey system; Raycast is the intended home for them, and its hotkey
  config is **not scriptable** — that's a human step, report it as pending.
- **macOS will not let a script create Spaces.** `⌃1-9` only reaches Desktops
  that already exist; adding them is Mission Control (`⌃↑`, then `+`) by hand.
  **Desktops are per display** (separate Spaces is the default): `⌃N` reaches
  Desktop N of the focused screen only. `com.apple.spaces` also keeps entries
  for displays no longer connected, so count `type == 0` Spaces per Monitor
  (as `mac wm --status` does), never a total — a total of "11" once hid that
  the MacBook screen had a single Desktop.
- **Tiling shortcuts** (`fn⌃` arrows, `fn⌃F/C/R`) are Apple's documented
  macOS 27 keys (support.apple.com "Tile app windows"); they live in each
  app's Window → Move & Resize menu. Alex reports they work but "not
  perfectly" in some apps (Oct 2026, cause unconfirmed); don't blame the
  terminal for swallowing ⌃ without proof. Reading menus needs Accessibility,
  which this setup's agent does not have.
- **Shell keys are tested by typing into a real zsh over `zpty`**, never by
  grepping `bindkey` (that missed the ↑ cursor bug). Wait for each prompt
  before typing (zle switching bracketed paste on, `\e[?2004h`): keys sent
  early arrive as one queued burst, autosuggest skips suggesting while input
  is queued, and zle skips the redraw that runs syntax highlighting. Assert
  on output only the command can produce (`${(U):-x}` prints `X`; the echoed
  line still shows `x`). `zpty -w z ''` sends nothing: use `$'\r'`. History
  goes to a temp file through a wrapper `.zshrc` under `ZDOTDIR`.
- **Fleet machines are plain ssh over Tailscale** (`fleet <host>`); each
  Raycast fleet entry is one Rex session named after the machine
  (`rex-run -s houston fleet houston`). houston dropped `herdr --remote` with
  herdr (Nov 2026): **never tmux** there either.
  - **xterm-rex is on houston, coolify (alex and root), apollo and yoga**
    (`rex terminfo host install <dest>`, 12 Nov 2026). The record is per
    ssh spelling and per account; `rex terminfo host ls` lists them.
  - **nasa deliberately has no entry.** Unraid's `/root` lives in RAM, so a
    `~/.terminfo` there vanishes at reboot while the Mac's record would keep
    announcing xterm-rex. Rex's guard sends it xterm-256color instead.
  - Offline when this was done, still pending: omarchy (T14) and air.
  - **houston, coolify and yoga run persistent Rex servers** (`rex server
    install ssh://<host> --label <host>`, as alex). Each has rex in
    `~/.local/bin`, a systemd user `rex.socket`, and linger on. Reach them with
    `rex -S <host> ls`. Each is also added in the app by hand (Add Remote Host…
    → `ssh://<host>`). An app host with no server there fails with "Rex is not
    installed there, or it is not on the PATH". Upgrade a server by re-running
    the same install: the user install is not pacman's or apt's, and `omarchy
    update` doesn't touch it.
  - **`rex` outside Rex:** Rex puts its CLI on PATH only inside its own
    terminals. `install.sh` links `~/.local/bin/rex` to
    `RexServer/Versions/Current/…/rex`, so agents, Raycast and `!` commands
    find it. Any `rex` call **autostarts a missing server**, which restores
    the saved sessions (19 Dec 2026: Rex had stopped, and an agent's
    `rex keymap` brought it back as `~/.local/bin/rex server run`). To only
    observe, pass `--autostart=false`; to find the server, use
    `rex server status --json` (its pid), not its path in `ps`.
  - houston's own Omarchy herdr package and its idle server are upstream's.
    They were left in place.
- **zsh arrays are 1-indexed.** Ports of Omarchy's bash functions must use
  `${arr[1]}`, not `${arr[0]}`.
- **A function can't share a name with an alias in zsh** — it's a parse error
  that silently aborts the rest of the file. oh-my-zsh's git plugin used to
  alias `ga`/`gd`; it is gone, but `functions.zsh` still unaliases them first.
- **No oh-my-zsh (removed Oct 2026).** `~/.zshrc` is self-contained and must
  stay under the 100ms startup budget `test.sh shell` enforces. Do not cache
  `mise activate` output: it hard-codes the PATH of the moment it ran. starship
  and zoxide init ARE cached in `~/.cache/zsh/`; starship's RPROMPT is dropped
  (Omarchy's config has no right side, and it cost a process per prompt) and
  PROMPT2 is baked once with `STARSHIP_SHELL=zsh` so its escapes get `%{ %}`.
  zoxide is initialised with `--hook none`, and `.zshrc`'s own chpwd hook runs
  `zoxide add` in the background: in the foreground it cost ~9ms per `cd`
  (upstream backgrounds it too). Most of what a `cd` still costs (~26ms) is
  `mise hook-env`, whose binary takes ~12ms just to start.
  `[[ ]]` never expands globs: `[[ -n f(N.mh+24) ]]` is always true. Profile
  with `zmodload zsh/zprof`, not by guessing.
- **Claude Code on macOS keeps its login in the Keychain** ("Claude
  Code-credentials", same JSON as `~/.claude/.credentials.json`, which is
  only a stale leftover here). `agent-usage-claude` reads it read-only via
  `/usr/bin/security`; the collectors are upstream copies with "macOS port"
  markers, so re-sync by re-copying and re-applying those.
- **Clipboard writes from a short-lived process.** `NSPasteboard writeObjects`
  from `osascript` lost the data 4 times in 5 once the process exited, while
  still reporting success ("Copied" with an empty clipboard). `mac-clip` and
  `mac-pbsnap` use `declareTypes` + `setString`/`setData` (synchronous, like
  `pbcopy`). Verify clipboard work on the REAL general pasteboard after the
  writer exits; a named pasteboard read in-process hides the bug.
- **terminal-notifier: click commands, not buttons.** An `-action` button
  needs a waiting process per notification, and with two pending macOS hands
  the click to the wrong one (Copy on one download copied another). Use
  `-execute` (stored in the notification). Its argument parser treats a value
  starting with `( { < " ' - [` as a plist/option and exits 2 with no
  notification; `mac-notify` backslash-escapes both title and message.
  `-execute` runs under launchd's bare PATH. Tests must never post real
  notifications (test.sh exports a silent `MAC_NOTIFY_BIN`).
- **Safari is the daily browser (19 Dec 2026); Helium is the Chromium one.**
  `browser-url` speaks Safari's own AppleScript (`URL of front document`;
  Chromium browsers use `active tab of front window`). `webdl` passes yt-dlp
  `--cookies-from-browser safari`, which needs Full Disk Access for the
  calling app; without it the probe falls back to no cookies. The custom
  extensions and `chrome-extensions` stay Chromium-only and target Helium
  when Safari is the default. `mac-defaults` writes three Safari keys (full
  URL, hover status bar, AutoFill passwords **on**); Safari 27.4's
  code still contains them, but confirm in Safari's Settings after a
  relaunch, since `defaults` reading back its own write proves nothing.
  Keep Safari's password AutoFill on: 1Password 8 fills Safari through its
  macOS AutoFill extension (`pluginkit -m -p
  com.apple.authentication-services-credential-provider-ui`), which only
  shows when that setting is on. Turning it off "for 1Password" left Safari
  with no autofill at all, because the 1Password for Safari extension
  wasn't installed. It isn't used: it's not in the Brewfile (Alex, Dec 19).
  **`mas` 7.0.0 cannot install on macOS 27.4 beta**: storedownloadd rejects
  its connection (code-signing check -67050) and `mas get` waits forever
  under sudo. Install App Store apps by hand; `brew bundle check` sees them.
- **IINA is the video player; GUI apps get launchd's bare PATH**
  (`/usr/bin:/bin:/usr/sbin:/sbin`, read from the running IINA, Dec 2026).
  So yt-dlp inside IINA found no deno and YouTube lost formats (53 vs 61):
  `~/.config/yt-dlp/config` names deno's path for every yt-dlp run. Check
  with yt-dlp's own `[debug] JS runtimes:` line under `env -i`, not by
  reading the file. IINA's web video runs through its **Online Media
  plugin** (`io.iina.ytdl`): its settings are
  `~/Library/Application Support/com.colliderli.iina/plugins/.preferences/io.iina.ytdl.plist`,
  which IINA writes only when a plugin setting changes, so `mac-defaults`
  creates it. Left alone, the plugin runs IINA.app's bundled `youtube-dl`
  (a yt-dlp that updates only with IINA); `ytdl_path` points it at
  Homebrew's. The legacy `ytdlSearchPath` default is ignored while the plugin
  is on. `hardwareDecoder` 0 is "no" (CPU decoding); 1, `auto`, is IINA's
  default. **mac14 is an M2 Max: no AV1 decoder** (`VTIsHardwareDecodeSupported`
  says so; M3 has one), and YouTube's top format is AV1, so on M1/M2 the
  plugin asks for `bestvideo[vcodec!^=av01]+bestaudio/best`. VP9 reports
  false from the same call but does decode on the GPU (Apple's VP9 decoder
  is registered on request; ffmpeg measured 14% vs 53% of a core at 4K60).
  `webplay` opens `iina://open?url=<all percent-encoded>`: the `iina` CLI
  starts a new IINA process instead of using the running one. Plugin updates
  are IINA's own (Settings > Plugins); there is no SponsorBlock for IINA
  (mpv never calls yt-dlp's SponsorBlock path).
  **IINA's plugin update needs GitHub's unauthenticated API** (60 calls an
  hour per public IP, so the whole home network shares it). When it is spent,
  IINA falls back to the repo's source zip, which has no built `dist/`, and
  says "IINA cannot load this plugin. It might be in the wrong format" (Dec 19:
  a Grok research run's `curl api.github.com` calls had used the hour up).
  Check with `curl -s https://api.github.com/rate_limit` (free to call); the
  fix is to wait for `reset`, or Install Local Package… with the release's
  `.iinaplgz` (`gh release download -R iina/plugin-online-media`, then compare
  its sha256 with the asset's `digest`). A reinstall deletes only the plugin
  folder; its `.preferences` plist stays. Agents query GitHub with `gh api`
  (authenticated, its own quota), never bare `curl` to api.github.com.
- **Browser extensions are staged copies** in `~/.config/omarchy-mac/extensions`
  (never symlinks), and `chrome-extensions sync` also renders
  `config/chromium/native-messaging-hosts/*.json` (expanding `__HOST_PATH__`)
  into every installed Chromium-family browser (`Helium`, `Google Chrome`,
  `Chromium`, `Brave Browser`, `Vivaldi`). Edit extensions in
  `config/chromium/extensions`, run `chrome-extensions sync` (`install.sh`
  does), then reload them in `chrome://extensions`. Rename the service-worker
  file when its code changes: Chromium caches workers by URL. `verify` scans
  both `Preferences` and `Secure Preferences` across all Chromium-family
  browsers and warns if `NativeMessagingHosts` are missing or stale. Download
  outcomes are webdl's notifications; the extension only shows progress.
- **mise's supply-chain guard** refuses npm packages under 1000 weekly
  downloads. Check the publisher and repo, then approve that one package with
  `{ version = "latest", allow_low_downloads = true }` (ghui is). Never
  disable the guard globally. In Oct 2026 npm's stats API returned stale
  (June) numbers, so even official packages (opencode, dsh) read 0.
- **Lazy mise tools** (`lazy = true`, as upstream ships its many agent CLIs)
  install on first run through a shim; `mise up` skips them until then. A
  tool with no registry bin metadata (npm:, amp) gets no shim unless
  `lazy_bins = ["cmd"]` names it. `mise doctor` reports unused ones as "not
  installed"; `test.sh brew` filters exactly those.
- **opencode's config uses `"update": "disable"`** (matching upstream v4.6 and
  OpenCode 2's native schema, without `theme`); verify settings with
  `opencode debug config`, not the file. OpenCode 2 returns ordered
  configuration sources rather than a merged object (`info.update: "disable"`).
- **`/usr/bin/git` is an xcrun stub** that adds ~10ms per call (every prompt in
  a repo pays it via starship). The Brewfile installs git so /opt/homebrew/bin
  wins on PATH.
- **`cp -f` writes *through* a symlink** to its target instead of replacing it.
  Upstream's `copy-url/icon.png` is a symlink out of the repo; `rm` then copy.
- **Default-app changes for file types need a click.** On macOS 27 (Dec
  2026) every type tried (`.json`, `.yaml`, `.rs`, `.go`) raised a dialog,
  and nothing changed until it was answered. `duti -s` returns 0 at once with nothing changed, and fails (-50)
  on extensions with no declared type (`.rs`, `.go`). `mac-defaults --apply`
  sets file types through `mac-default-app` (NSWorkspace), one dialog at a
  time, waiting up to 3 minutes for each; an unanswered dialog stays open and
  still applies when clicked. Run it only while Alex is at the screen, and
  never from tests (they stub it with `MAC_DEFAULT_APP_BIN`). `.ts` stays
  IINA's: it is MPEG-TS video, and TypeScript `.ts` files resolve to it too.
- **VS Code is gone (Dec 2026); Zed replaced it** everywhere, the work Mac
  included. The `hdl` layout's editor pane runs `nvim`, not `$EDITOR`.
- Some things need a human click and cannot be automated: Accessibility and
  Input Monitoring grants, system-extension approval, loading unpacked Chrome
  extensions, and any cask whose installer runs sudo. Report them as pending —
  never claim success.
- **Homebrew 6 refuses untrusted third-party taps** and aborts the whole
  `brew bundle` run. `brew trust <tap>` first. Also: the ✔︎ marks in bundle's
  "Fetching" phase mean *downloaded*, not installed — check `brew list`.
- **Homebrew 6 asks y/n before every upgrade** ("ask mode" is the default).
  Any unattended flow must pass `--yes` (`macup` does).
- **`mas update` needs root, and can't touch apps another Apple Account
  owns.** Developer and TestFlight here were bought under a different account:
  every update attempt pops a modal "Redownload Unavailable with This Apple
  Account" dialog and mas prints "No downloads initiated for ADAM ID <id>".
  That is NOT "Apple's bundled apps" (an old wrong comment in macup). `macup`
  now pre-auths sudo (Touch ID) and remembers such IDs in
  `~/.local/state/macup/mas-skip`, keyed to the app's receipt mtime, so the
  dialog shows once and a reinstall clears the entry. The real fix is per app:
  `mas uninstall <id> && mas get <id>` under the signed-in account. Don't run
  `mas update` to "reproduce" it: each run pops the dialogs on the user's screen.
- **`brew bundle check` reports on stderr**, so a check that reads only
  stdout always passes. `test.sh brew` runs it with `--no-upgrade` (a cask
  that updates itself is ahead of brew's record by design) and judges it by
  its exit status. It catches the reverse of the undeclared check: something
  declared that is missing, which `macup` never restores.
- **A renamed cask keeps its old token as a Caskroom symlink**
  (`cursor -> grok-build-app`, `linear-linear -> linear`): brew's marker
  that the migration ran. It is an alias, not a second install, so
  `test.sh brew` skips symlinks. Never `brew uninstall` the old token: brew
  resolves it to the new cask and removes the app.
- **An app deleted by hand leaves brew's cask record behind.** brew then
  lists it as outdated on every `--greedy` run and never fixes it (zed and
  betterdisplay did this). `brew uninstall --cask <c>` clears the record. The
  reverse, an app installed outside brew (Claude.app), makes `brew bundle`
  fail on "already an App at"; `brew install --cask --adopt <c>` takes it
  over in place without replacing the app, which matters when it's running.
  `--adopt` runs `sudo chgrp -R admin` on the bundle, which macOS's App
  Management protection refuses even as root ("Operation not permitted", Oct
  26); for an app that isn't running, `brew install --cask --force <c>`
  replaces it instead and keeps its ~/Library settings.
- **A stalled `macup` may be a mise prompt.** mise's low-downloads guard asks
  interactively, so `mise up` sits idle in the terminal (no children, stack in
  `demand`/stdin read). Run `mise up <tool> </dev/null` to see the refusal.
- **Locks: use `lockf`, never a hand-rolled one.** `macup` uses the standard
  shell lock: `exec 9>>file; lockf -s -t 0 9` (lockf's descriptor mode,
  ships with macOS). The lock lives in macup itself, so it can't be dropped
  mid-run and the kernel releases it as macup exits. Children inherit it on
  purpose: a step left running by a killed macup keeps it until it finishes,
  so a new run can't collide with it, and the refusal lists the holders
  (`lsof -t file`). Exit status 75 means "held"; anything else is a setup
  error. Four designs failed Codex review first (Oct 2026): an mkdir lock
  (races), a re-exec under `lockf file "$0"` (`kill` hit only the wrapper),
  a `lockf file caffeinate -w $$` helper (released late, and lost the lock
  if caffeinate died), and a background worker (bash makes background jobs
  ignore Ctrl-C, and their children inherit that).
  The inheritance has one cost: a daemon an upgrade starts keeps the lock
  after macup exits (Nov 13: brew's 1password-cli cask left `op daemon`
  holding it, so every later run was refused). A run that ends with other
  holders therefore deletes the lock file while still holding it and names
  them; each run checks, after locking, that its fd is still the file at the
  path (by inode: `stat` of `/dev/fd/9` reports devfs's device).
- **bash 3.2: `exec cmd 9>&-` does not close fd 9.** bash saves a copy (as fd
  10) in case the exec fails, and the copy leaks into cmd. Close it first in
  its own statement: `exec 9>&-; exec cmd`. `cmd 9>&-` (no exec) is fine.
- **macOS `mktemp` ignores `TMPDIR` when given no template** (it uses the
  per-user /var/folders dir). Tests that need temp files contained must pass
  a template or stub mktemp.
- **No EXIT trap in a script that must die on `kill`.** bash 3.2 with an
  EXIT trap defers SIGTERM until a running `$(...)` finishes (measured: 5s
  versus 0.5s). Clean up temp files explicitly instead.
- **`/usr/bin/python3` is Xcode's launcher, not a Python.** Without the
  Command Line Tools it fails (or pops an install dialog), and with them it
  is 3.9 (no `tomllib`). Scripts here call `/opt/homebrew/bin/python3`.
- **Never run two brew bundles at once.** A second run collides with the
  first's download locks and both report spurious failures. Check
  `pgrep -fl brew` before assuming a bundle died.
- **Root-owned apps are not brew's** (Grok Build, formerly Cursor,
  1Password and Docker here, also on this non-Jamf Mac). A Jamf/MDM pkg, a sudo installer or the
  app's own updater (Docker's, Oct 2026) leaves them `root:wheel`, and brew
  then dies on `sudo chgrp` ("Operation not permitted") on every install and
  greedy upgrade, failing the whole `brew bundle`. The Brewfile's `brew_owns`
  lambda declares those casks only while `/Applications/<App>.app` is missing
  or owned by the user; check `brew bundle list --cask` for what it resolves
  to. Microsoft apps stay out of the Brewfile entirely. When a brew-installed
  app turns root-owned later, its cask record stays and `macup`'s greedy
  upgrade fails on it every run. Drop the record with
  `rm -rf "$(brew --prefix)/Caskroom/<cask>"`, never `brew uninstall`, which
  runs the cask's uninstall steps against the live app. A failed upgrade also
  leaves a full backup copy of the app in that folder (2.1 GB for Docker).
- **Karabiner is gone — the modifier remap is `mac-keyremap` (hidutil).** It was
  removed because its DriverKit extension kept breaking on Tahoe ("code
  signature invalid", error 8) and needed re-approval after every macOS bump.
  `hidutil` is Apple's own HID remapper: no driver, no extension, no Input
  Monitoring grant. The price is that it is strictly **key → key** — no
  dual-role keys and no multi-modifier Hyper. Caps Lock is a plain Escape
  (Oct 2026; it was a second ⌥ before) and right ⌘ is ⌥. Route Hyper chords
  through Raycast's own Hyper Key setting instead.
- **hidutil mappings are HID-system state, not files.** They vanish on reboot
  and can drop when a keyboard re-enumerates, so the mapping only persists via
  `~/Library/LaunchAgents/com.omarchy.keyremap.plist`. That plist is **copied,
  not symlinked** (launchd is fussy about plist ownership) — so `install.sh`
  must re-copy it, and the test asserts it matches the repo.
- **An orphaned system extension survives reboots.** Removing a driver-based
  app (Karabiner) leaves its dext `activated enabled` and loaded; it outlived
  three reboots here, so "macOS reaps it at boot" is false.
  `systemextensionsctl uninstall` refuses while SIP is on, and only an app
  signed by the same team can request deactivation. For Karabiner: install
  the Karabiner-DriverKit-VirtualHIDDevice pkg from pqrs-org's GitHub
  releases, then run `deactivate_driver.sh` and `sudo remove_files.sh` from
  `/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/scripts/uninstall/`
  and `sudo killall Karabiner-VirtualHIDDevice-Daemon`. Remove a driver app
  with its own uninstaller first, never by deleting the .app.
- **Live configs drift out of symlink into real files.** `--zap` (and manual
  edits) replaced `~/.config/karabiner/karabiner.json`,
  `~/.config/aerospace/aerospace.toml` and `~/.claude/skills/omarchy-mac/SKILL.md`
  with plain copies, so committed changes silently never reached the machine —
  a Caps-Lock-to-Hyper commit sat unused for weeks. `ls -l` the live path before
  trusting that a repo edit is live. In Sept 2026, 21 of 24 linked paths had
  become copies (a stale `macup` without `--yes` kept hitting brew's y/n prompt).
  `test.sh repo` now asserts every `install.sh` link is a real symlink, and
  `install.sh --links` repairs them (backing up each copy to `.bak`) without
  running the rest of the installer. Diff the `.bak`s afterwards: live copies
  can hold edits the repo lacks, e.g. installer-appended `.zshrc` lines, which
  belong in `~/.zshrc.local`.
- **`mise up` can silently lag behind a tool's real latest release.** codex's
  aqua package enumerates alpha tags but no stable `0.153.x`, so `mise latest
  codex` resolved an older build than codex's own updater reported, while
  `mise install codex@<exact>` worked fine. Neither `mise cache clear` nor
  `MISE_AQUA_BAKED_REGISTRY=false` fixed it. When a CLI reports a newer version
  than `mup` installs, compare `mise latest <t>` against the vendor channel
  (`npm view <pkg> version`, `gh api repos/<o>/<r>/releases/latest`) and switch
  that tool to the `npm:` backend, whose dist-tag is instant.
- **`mise install` fails transiently while brew saturates the network**
  ("address not available"). Just rerun it; already-installed tools are kept.
- **brew formulae can pull `go`/`node` in as build deps**, silently violating
  the one-layer rule. After big brew operations, `test.sh layering` catches
  it; `brew uses --installed <tool>` then `brew uninstall` if nothing needs it.
- **The osascript keystroke tests** (`SUPER binds`, `terminal placement`) can
  only pass from a terminal with Accessibility/Automation grants. From other
  contexts (agents, CI) they fail with "osascript is not allowed to send
  keystrokes" — that is the runner's permission, not a real regression.
- **`op` can fail in the terminal app while it works over SSH** (seen in
  Ghostty; not yet checked in Rex). The 1Password CLI
  reads the desktop app's settings in 1Password's group container. macOS
  app-data protection blames the responsible app, and SSH sessions
  are exempt. Symptoms: `op account list` prints nothing, `op signin`
  offers to "add an account manually" (answer no: that stores the Secret Key
  outside the app), and `op --debug` shows `settings.json: operation not
  permitted`. Fix: `tccutil reset SystemPolicyAppData <the app's bundle id>`
  (it was `com.mitchellh.ghostty`; Rex is `com.superlogical.rex`), run `op` in
  the terminal and click **Allow** on "access data from other apps", or give
  the app Full Disk Access. Test with `op vault list`: under app
  integration `op whoami` reports "not signed in" even when `op` works.
- **A lean Mac uses a local Brewfile subset** (README, "A smaller Mac").
  `test.sh` then fails on the packages left out by design. Report those as
  expected, not as regressions, and never "fix" them by running the full
  `install.sh`.
- **Rex (Rex Beta.app) is the terminal and the multiplexer.** No cask exists;
  it updates itself (Sparkle). Its keys live in `~/.config/rex/init.lua`
  (upstream's herdr `[keys]` ported: `ctrl+space>` sequences are the prefix;
  herdr workspace → Rex session, tab → window). `rex config check` and
  `rex config reload` (Rex does not watch the file), then `rex keymap` for what
  the server resolved. Appearance can't go in init.lua: font, size and padding
  are `com.superlogical.rex` `Workspace.*` defaults, set by `mac-defaults` to
  Omarchy's terminal values. **The app reads them only at launch** (a running window
  kept 269×76 cells through a 15→22pt write); after a relaunch, check
  `rex block call -b <id> size` (JetBrains Mono 15pt = 9×20 px cells).
  Quitting the app is safe: sessions live in the Rex server. Cursor and
  Option-key enums are undocumented, so set those in Rex's Settings.
  `~/.config/rex/ssh_config` is Rex's own (from `rex terminfo setup`); don't
  link or edit it. `rex skill setup` (Claude Code, Codex, OpenCode, Pi) is
  Rex's version of upstream's herdr agent integration. `install.sh` runs it
  and `test.sh rex` checks `rex skill status` (first installed on mac14 on 12 Nov
  2026). It adds a SessionStart hook to `~/.claude/settings.json` and
  `~/.codex/hooks.json`, and Codex runs its hook only after it is approved
  under `/hooks`. A mise postinstall hook, as upstream uses, would change
  nothing: Rex's four agents already have their folders, and the guide text
  comes from `rex` at run time. Rex
  puts `REX_BIN_DIR` first on PATH, but mise's activate re-sorts PATH, so
  `test.sh rex` checks instead that `rex` resolves to the running server's
  own binary. Client actions (`rex -C <app> do …`) need Remote Control, which
  is off: leave it to Alex. Rex scripting inside a pane: `REX_BLOCK`,
  `REX_SESSION`; `rex split --ratio` is the NEW pane's percent (herdr's was
  the kept share).
- **Raycast settings move by Export/Import Settings & Data**, never by copying
  files: hotkeys live in its encrypted database. Delete the `.rayconfig`
  afterwards, because it holds private settings and AI chat history.

## Working rules

- Check upstream before porting: clone `omacom/omarchy` (the current official
  source linked by omarchy.org) and read the real
  file rather than reconstructing it from the manual. Delete the clone after.
- Prefer **behaviour parity** over cosmetic parity; the user does not care about
  theming. Where macOS forces a deviation, keep it and comment *why* in the file.
- After changing anything in `~/.config` or `~/.local/bin`, copy it into
  `~/omarchy-mac`, run the tests, and commit — `test.sh`'s `repo` section checks
  live configs against the committed copies and fails on drift.
- Ask before installing anything new.
- **This repo is public: keep work out of it.** Work-only Mac setup that names
  internal hosts lives in the private `alxcrt/work-knowledge`
  (`~/Developer/work-knowledge`, the `work-fleet` skill): the `pifty-ports`
  preview tunnel and its launchd agent, the 10-minute pull of that repo, the
  VS Code port settings for pifty, and anything about pifty, T3 or nl-lms.
  Host-specific shell lines go in `~/.zshrc.local`.
