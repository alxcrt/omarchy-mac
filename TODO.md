# Tracker

The running list of what is queued, what only Alex can do, and what landed.
Latest command/package comparison: official `omacom/omarchy` `v4.6.1` (`9cf54d39`,
2026-12-09) and its dev branch `quattro` at `9623d416` (2026-12-19): browser
extensions/native messaging, `default/bash` (aliases, fns, init), mise settings,
OpenCode config, herdr keys, agent CLIs and packages rechecked.
The shell aliases and three usage
collectors retain upstream behavior with the documented macOS adaptations.
Linux desktop/system commands and optional development environments are not
automatically installed on macOS. Keep this file current when scope changes.

## Needs Alex (cannot be scripted)

- **Review and empty the Trash.** The earlier estimate was ~375 GB; the
  Oct 17 audit could not measure its current contents because macOS privacy
  permissions denied access. The Oct 2026 declutter included
  (Downloads ISOs/ROMs/firmware/movies, Xcode device data, Ollama and LM Studio
  models, caches, removed apps).
- **Delete Hue Sync, Fits, Checkm8.info and Run Receipt** in Finder (needs your
  password): root-owned, `trash` can't. (Adobe's ARMDC helpers belong to the
  installed Adobe Acrobat DC; not leftovers.)
- **macOS 27.2 Release Candidate** (26B118) is downloaded; staging it needs
  your password, so finish it in System Settings > Software Update and
  restart. This Mac runs beta 26B5112a, whose nsattributedstringagent logged
  49 faults in a week; the RC should clear them.
- **Safari switch (Dec 19)**: Safari is the default browser (done, confirmed
  in the macOS dialog). uBlock Origin Lite is installed; enable it in
  Safari > Settings > Extensions and give it all sites. Passwords already
  fill through macOS AutoFill (1Password 8's AutoFill extension, enabled in
  System Settings); 1Password for Safari is not used (dropped from the
  Brewfile Dec 19). Import
  Helium's bookmarks (File > Import From > Bookmarks HTML File); reassign
  Raycast Hyper+B to Safari; after relaunching Safari, confirm it shows full
  addresses and that AutoFill > User names and passwords is on (mac-defaults
  wrote both). Helium stays: check its 1Password extension still connects.
- **IINA (Dec 19)**: the three plugins are updated (Online Media 0.9.10,
  OpenSubtitles 0.9.6, User Scripts 0.9.3), installed at 23:30 with Install
  Local Package… after IINA's own update failed on GitHub's spent API quota
  (see SKILL.md); their settings carried over. Still to do: quit and reopen
  IINA once so its player reads hardware decoding on (mac-defaults never quits
  it), then try `mac play` (or Raycast's Omarchy → Media → Play current video
  in IINA) on a YouTube tab. In Safari, "Open in IINA" ships inside IINA.app:
  its process runs, so it looks enabled, but Safari's own list is the record
  (Safari > Settings > Extensions).
- **Optional Safari extensions** (App Store, by hand, only if wanted; from
  the Dec 19 research, prices US): Vinegar ($1.99, YouTube as a plain video
  element: PiP and background audio), SponsorBlock for Safari ($2.99),
  DeArrow ($1.99), Obsidian Web Clipper (free), Hush (free, cookie nags).
  Skip Wipr 2 (uBlock Origin Lite does it), Consent-O-Matic (last release
  Sep 2024) and PiPifier.
- **bento4 (Dec 19)**: installed by hand on Dec 18 (`brew install bento4`,
  MP4 tools such as `mp4decrypt`) but not in the Brewfile, so `test.sh brew`
  fails on it. Declare it (`brew "bento4"`) if it should stay, or
  `brew uninstall bento4`.
- **New shells for the faster `cd` (Dec 19)**: shells opened before the
  4.6.1 sync keep zoxide's foreground hook until they are reopened.
- **`grok login`**, if Grok is in use.
- **Karabiner's last trace**: drag
  `~/Library/Containers/org.pqrs.Karabiner-VirtualHIDDevice-Manager` to the
  Trash in Finder (macOS protects it from scripts). The driver itself is gone (Oct 6):
  it survived a reboot, so pqrs's 8.6.0 pkg was reinstalled for its
  `deactivate_driver.sh`, which removed the dext and its files at once
  despite printing "requires reboot"; its pkg receipt is forgotten too.
- **Raycast** (16 Oct): simplified to one **Omarchy** command with a grouped
  action dropdown, following current Omarchy's shared-menu approach. If the
  Script Directory is already registered, the file change should be picked up
  automatically; live UI verification is still unavailable. `mac raycast setup`
  prints the short guide. Quicklink/Snippet imports and extra Store extensions
  are optional. Existing extension cleanup and aliases remain in-app steps.
  The earlier 16 individual launchers remain under `config/raycast/optional`.
- **Zed (Dec 3)**: reassign Raycast's **Hyper+E** to Zed (Settings >
  Shortcuts; it opened VS Code, now uninstalled). On a new Mac, code and text
  files open in Zed only once macOS's dialog for each type is confirmed:
  `mac-defaults --apply` raises them one at a time. On the work Mac,
  uninstall VS Code too (`brew uninstall --zap --cask visual-studio-code`):
  the Brewfile no longer declares it, so `test.sh brew` flags it there.
- **Raycast hotkeys**: assign only frequently used actions. Keep the existing
  hidutil mapping and avoid Rex's ⌥ keys, ⌃←/→ (word movement) and
  Control-number/Mission Control conflicts. No new Hyper mapping is needed for the default menu.
- **Helium extensions (Dec 7)**: native messaging hosts are synced on mac14,
  and `Download Video` is already loaded. Open `chrome://extensions` in Helium
  (or run `chrome-extensions install`) to load `copy-url` and reload `yt-dlp`
  from `~/.config/omarchy-mac/extensions`, then verify with
  `chrome-extensions verify`. On other Macs (e.g. work Mac), also run
  `brew uninstall --cask font-ia-writer-duo` after pulling so `test.sh brew`
  stays green.

## Queued

Nothing queued. Parked for later:

- **Agent account switching** (`omarchy-agent-account-*`): several
  Claude/Codex/Grok subscriptions, auto-switch near limits. Not now; Alex
  may try a CLI-proxy-API console instead (Oct 2026).

Decided (Oct 2026), don't reopen without a new reason: keep `macup` over
topgrade (its App Store skip-list, Touch ID sudo, in-use-safe pruning and
lock would stay custom anyway); keep `install.sh` links over GNU stow;
`test.sh` stays plain bash (no bats); `webdl` stays on yt-dlp (cobalt is a
hosted service). Rechecked Dec 19: the public cobalt instance (11.7.1) lists
20 services and no YouTube, its code has been idle since 6 Apr 2026, and
there is no official browser extension.

## Done (newest first)

- **IINA integration (Dec 19)**: IINA's hardware decoding was off
  (`hardwareDecoder` 0, so every video decoded on the CPU); `mac-defaults`
  turns it back to IINA's default, `auto`. Measured with ffmpeg on this M2 Max,
  4K HEVC at 30 fps took 52% of a core in software and 7% on the GPU. IINA's
  Online Media plugin now runs Homebrew's yt-dlp (2026.12.12) instead of the
  one inside IINA.app (2026.11.23). `~/.config/yt-dlp/config` gives it deno:
  under IINA's launchd PATH YouTube offered 53 formats instead of 61 (no
  720p H.264, no 5.1 audio). The M2 has no AV1 decoder and the plugin's
  default picked AV1 2160p60 (130% of a core); on M1/M2 Macs it now asks
  for the best non-AV1 video (VP9 2160p60 here, 14% of a core on the GPU).
  New `webplay` (`mac play`, Raycast Omarchy → Media → Play current video
  in IINA) hands the current tab to the running IINA. Media file types were
  already IINA's. Grok's survey of what others use is summarised under
  Needs Alex; cobalt rechecked under Decided.
- **Omarchy 4.6.1, updates and Bun 1.5 (Dec 19)**: upstream `v4.6.1`
  (`9cf54d39`, Dec 9) changed nothing the port carries (Linux hardware,
  boot, update keyring and bash completions only). From the dev branch
  `quattro` (`9623d416`), ported with their commits named in comments:
  `o` alias for `omarchy`; ⌃⌥Enter opens a Rex tab (herdr's new key);
  `rsw` refuses a source that is not a directory (a watcher used to start
  and sync nothing) and keeps `/` intact; `hdl`/`hdlm` refuse a third
  agent; `hds` refuses before splitting when hunk or opencode is missing;
  `iso2sd` refuses an image it can't read (dd reads plain images as root);
  `zoxide add` runs in the background on `cd`, through zoxide's own
  `--hook none` rather than upstream's rewrite of its script text
  (measured 37-39 ms → 28-30 ms per `cd`; mise's hook-env is the rest).
  Regression tests for each. Bun 1.5.0 (released Dec 18) is the latest,
  installed by mise and the one `bun` runs; nothing pins an older one.
  `macup`: brew upgraded fastfetch 2.73.1, mise 2026.12.13, pytorch 2.16.0
  and starship 1.28.1; no cask or App Store update was pending; every mise
  tool was already current (AI CLIs checked against their vendor channels).
  `brew doctor`'s tap-shadowing warnings are known: blacktop/tap's `ipsw`
  is the `_extras` build core's lacks, and crmne/tap carries spotifast.

- **Omarchy 4.6 sync & Helium browser/extension fixes (Dec 7)**: synced against
  upstream `omacom/omarchy` `v4.6.0` (`1b37ae97`, Dec 5). Fixed browser
  extensions and native messaging for Helium and all macOS Chromium-family
  browsers: `config/chromium/native-messaging-hosts/*.json` now use a portable
  `__HOST_PATH__` template with both unpacked and v4.6 CRX extension IDs;
  `chrome-extensions sync` installs/refreshes `NativeMessagingHosts` across
  Helium (`net.imput.helium`), Chrome, Chromium, Brave and Vivaldi; `verify`
  scans both `Preferences` and `Secure Preferences` across all browsers and
  flags missing native hosts; `install` and `relaunch` target the default
  browser (Helium) instead of hardcoding Chrome; `webdl` extracts cookies from
  Helium's profile by default; `mac extensions` exposes the helper. Synced
  upstream 4.6 shell/tool changes: added `ca` alias (`agy`), turned `eff` into a
  cancel-safe function, expanded `a()` with all v4.6 agent flags, fixed `ga` for
  slash-containing branches and `hsl` for multi-word commands, added mise
  `hook_env.cache_ttl = "5s"`, switched OpenCode config to native
  `"update": "disable"`, removed dropped upstream tools (`npm:command-code` in
  mise, `font-ia-writer-duo` in Brewfile), and clarified in `README.md` that
  `omarchy-mac` is Omarchy's userland on macOS (distinct from Omarchy 4.5+/4.6's
  standalone Linux OS for Apple Silicon Macs).

- **Brewfile drift (Dec 3)**: `meta/fb` and `meta-ads` were declared but gone
  from this Mac, and nothing noticed: `test.sh brew` only flagged undeclared
  installs, and `macup` upgrades what is there without reinstalling what is
  missing. Re-tapped, trusted and installed (`meta-ads` 1.3.1); `test.sh brew`
  now also runs `brew bundle check --no-upgrade`. LinearMouse 0.13's own
  schema migration of its config is committed. Left as they are: the `claude`
  and `t3-code@nightly` casks, which update themselves and run ahead of brew's
  record (upgrading through brew quits Claude, which was running a Claude
  Code session, and swaps T3 Code's bundle under a running app; `macup`
  reconciles both when neither is in use).

- **Cursor is Grok Build (Dec 3)**: Homebrew renamed the `cursor` cask to
  `grok-build-app` (app `Grok Build.app`, still linking `cursor`), and this
  Mac had already migrated, leaving `Caskroom/cursor` as brew's symlink
  marker. The Brewfile declares `grok-build-app` behind the same root-owned
  and Jamf guards, and `test.sh brew` treats Caskroom symlinks as rename
  aliases. A root-owned `/usr/local/bin/cursor` from Cursor's own shell-command
  install pointed at the gone `Cursor.app`; it was removed with sudo, so
  `cursor` is brew's alone.

- **Zed replaced VS Code (Dec 3)** in the shared Brewfile (Alex chose the
  work Mac too); on mac14 VS Code was uninstalled with `--zap` (its 2.5 GB of
  settings and extensions went to the Trash). Brew's autoremove also took the
  orphaned `openssl@3` and `icu4c@78`; `openssl@4` and `icu4c@79` serve every
  formula, and nothing in mise's installs linked the old ones. Zed's settings
  are linked from `config/zed` (Alex's March settings without their agent block, which named an old
  Sonnet model;
  `auto_update` off so brew alone updates it; the Nerd Font in its terminal).
  `$EDITOR` is `mac-editor`: Zed with `--wait`, as upstream's
  `omarchy default editor zed` sets it, nvim over SSH. `hdl` keeps nvim in
  its pane. File types go through `mac-default-app`, since duti can't wait
  for macOS's confirmation dialog or set undeclared types. All 29 types were
  confirmed on mac14, and `git commit` through `mac-editor` waited for
  Zed's tab to close, then exited 0.

- Nov 13 macup lock: brew's 1password-cli upgrade left `op daemon` holding
  macup's inherited lock fd, refusing every run ("held by: op daemon").
  macup now deletes its lock file at the end when anything else still holds
  it (and names it), and re-checks the inode after locking. Regression test
  added; the live wedged lock file was replaced (the daemon left running).
- Nov 12 Rex finish: compared with upstream `ac6cb9c`, `init.lua` matches
  its herdr `[keys]` exactly, so ⌥←/→ stay on tabs and ⌥↑/↓ on sessions.
  Words move with ⌃←/→ as in Omarchy: `mac-wm --apply` now disables macOS
  hotkeys 79/81 (Desktop left/right), and `test.sh wm`/`shell` check both.
  Alex confirmed ⌃←/→ moves by word in a Rex tab, with no logout needed.
  `rex skill setup` installed (Claude Code and Codex hooks, skill for all
  four) and added to `install.sh`; `test.sh rex` checks it. Upstream's only
  new userland items since October were herdr's mise agent hook (covered by
  this) and a `[hooks]` mise setting. No Ghostty, cmux, herdr or tmux
  binaries, casks, configs or apps remain. Full headless suite green.

- Oct 26 lag pass: WindowServer was the hot process (spikes to ~90% CPU).
  The portrait Dell S2721QS rendered 3780x6720 ("looks like 1890x3360", 3x
  its native 4K) and the ZQE ultrawide ran 165 Hz. Set the Dell to "looks
  like 1440x2560" (renders 2880x5120) and the ultrawide to 120 Hz, both
  saved as permanent display modes: WindowServer's 15 s average fell from 33%
  to 25%. Reduce transparency is Alex's switch (scripts can't write
  com.apple.universalaccess). Codex Computer Use (SkyComputerUseService) keeps
  replayd capturing the screens from login; left running by choice.

- Oct 26 health pass: brew doctor, mac doctor and SMART clean; nothing
  outdated in brew, casks or the App Store; no failing launch agents; the
  stale Bitwarden login item removed. Compared with upstream `4601078`:
  every Omarchy app has a Mac equivalent here except Superwhisper,
  tesseract/qrencode/zbar, mpv and the web apps (Alex: not wanted now). The
  rest of upstream's agent CLIs are declared in mise as `lazy` tools
  (installed on first run; devin and kiro-cli skipped, Linux-only URLs);
  `test.sh` ignores mise doctor's "not installed" for unused lazy tools.

- Oct 26 cleanup: removed Sideloadly (and its login daemon), PlayTorrio,
  Hopper, RustRover, Telegram, Hermes and calibre with their leftovers;
  CuaDriver kept (OpenAI's computer-use service, still in use). 1Password is
  the only password manager (Bitwarden uninstalled). Plex HTPC, Plexamp,
  Raspberry Pi Imager and AppCleaner moved under brew (`--adopt` is blocked
  by macOS App Management protection even with sudo, so brew reinstalled them
  with `--force`; settings in ~/Library kept). `macup` completed: opencode
  2.1.4 was held by mise's low-downloads guard (npm's stats API reports 0 for
  `@opencode/cli`), so that official package is approved in mise's config;
  the interactive guard prompt is what stalled the earlier run. Purged
  pnpm/npm/go/Playwright, Hugging Face + whisper models and Chrome/Helium disk
  caches (Raycast Hyper+P now opens 1Password, set by Alex); Docker build cache and unused images pruned and the VM trimmed
  (45 → 20 GB, volumes and containers kept). The uv cache was left: a
  long-running `uv run targ serve` holds its lock. `mac-defaults` now sets
  ⌃⌘-drag-anywhere to move windows: Helium/Chrome windows seemed "stuck" on
  the built-in display because a full tab strip leaves no title bar to grab
  (moving them by script worked, so macOS was not blocking them).

- Oct 17 maintenance: pulled the repo and official upstream reference; ran
  `mac update` successfully (12 Homebrew packages/apps and four AI CLIs).
  Added the approved Python, pnpm, ShellCheck and shfmt through mise, and
  Bruno, DBeaver Community and Keka through Homebrew. CLIamp was already
  installed at 2.3.0. Keka is Alex's chosen native archive app; the official
  Mac RAR cask is disabled by Homebrew for Gatekeeper failures.
- `mac doctor` now retains all diagnostic output, finishes every layer, and
  reports failure correctly. Docker completions register before the cached
  completion setup, with no hardcoded home or second `compinit` run.
- The single Raycast Omarchy menu now includes developer checks, a Git
  repository picker and CLIamp. `mac dev` groups existing Git/Docker/API/DB
  tools and listening-port checks; no services start during its status check.
  PostgreSQL's keg-only clients now work in a fresh shell. Declared the
  existing git-filter-repo installation; adjusted the OpenCode check for its
  version 2 parsed configuration format. Standard uv cache pruning reclaimed
  4.7 GiB; downloads and the stopped Docker VM were preserved.
- Brewfile drift (Oct 6): 15 formulae were installed but undeclared.
  awscli, glab and exercism moved to mise (dev CLIs); the other 12 are
  declared; `test.sh brew` now fails on any undeclared formula. Docker's
  unused images pruned (35 GB). The six casks the Brewfile had dropped
  (libreoffice, kdenlive, obs, losslesscut, zed, betterdisplay) uninstalled.
  linear is declared. `linear-linear` was its pre-rename token, not a second
  install: brew resolves it to `linear`, so uninstalling it would have removed
  Linear.app. Only the stale Caskroom symlink went.
- Casks (Oct 6): retroarch-metal declared; lm-studio, microsoft-edge,
  opencode-desktop, rebased and stats uninstalled (untouched 5 weeks to a
  year; no --zap, so settings remain). Teams, 365 Copilot and AutoUpdate are
  Jamf/Microsoft-owned pkgs: only brew's records of them were removed (apps
  kept). LM Studio's PATH entry left ~/.zshrc.local. `test.sh brew` now also
  fails on any undeclared cask.
- ↑/↓ history (Oct 6): prefix search now leaves the cursor at the end of the
  recalled line (up/down-line-or-beginning-search, as oh-my-zsh had);
  history-beginning-search-* kept it at column 0 on an empty prompt. The
  test drives a real zsh in a pty instead of reading the binding's name.
- zsh-autosuggestions and zsh-syntax-highlighting (Oct 6), from brew; no
  framework. Highlighting costs ~15 ms of startup, suggestions ~0; tested by
  typing into a real zsh (→ accepts a suggestion, unknown commands are red).
- Memory (Oct 6): swap was 50 of 52 GB on 36 GB. Docker's VM is capped at
  4 GB through `mac-defaults`, which now also edits apps' JSON settings files
  with plutil (Docker's VM had held ~19 GB with 25 MB of containers). Its
  100 GB build cache was pruned. Shells start in ~50 ms again: `.zshrc.local`
  reloaded every Keychain SSH key per shell (250 ms) and prepended
  `~/.hunk/bin` ahead of mise's hunk. `install.sh` trusts `ipsw-frida` too:
  ipsw's `conflicts_with` loads it, and bundle refused ipsw without it.
- `macup`'s lock, through Codex review rounds 2–10 (gpt-6.1-sol, xhigh) until
  a round came back clean: now the standard shell lock (`exec 9>>file;
  lockf -s -t 0 9`) held by macup itself. Killing macup stops it at once (no
  traps); a step still running keeps the lock until it ends and a refused
  run names it; setup errors show as themselves; no temp files. Drive
  checks use brew's python3. Lessons in SKILL.md.
- Upstream's agent CLIs via mise: crush, agy (antigravity-cli), copilot,
  ghui (approved past mise's low-download guard after checking its
  publisher), playwright, cf (npm, not Cloud Foundry). `a` knows the first
  three's auto-approve flags.
- `mac keys` merges herdr's built-in bindings with the config's overrides;
  opencode's self-update is off (tracked config); `macup` has an update lock
  and stays awake (caffeinate); `iso2sd` / `format-drive` ported to diskutil
  (external physical disks only, confirm first, compressed images stream).
- Codex review (gpt-6.1-sol, xhigh) of the day's work: fixed the clipboard
  write that silently vanished, notification text starting with ( { < " '
  being rejected, macup pruning with no process list, partial share files,
  slow webdl kills, compinit re-auditing forever, racy shell caches, Python
  3.9 under a bare PATH, and test-isolation gaps. Buttons replaced by click
  commands. Karabiner's orphaned driver removed.
- Usage collectors re-synced from upstream (Codex limits work again; new
  Grok collector in `mac usage`); Claude's reads the macOS Keychain, where
  Claude Code keeps its live login.
- `a` passes each agent upstream's "don't stop to ask" flag and starts in
  ~/Developer when launched from $HOME.
- `rsw`/`lsw`/`dsw` (fswatch + perl setsid) and the `ssh` reconnect wrapper,
  ported from upstream.
- `ghostty-run` on Ghostty's AppleScript (no keystrokes, no AeroSpace wait).
- mise: official `grok` (was stuck on 1.0.5), `hunk` for `hds`, release
  cooldown and auto-prune policy in config; `macup` prunes unused versions.
- Notifications: terminal-notifier with Show / Copy buttons; Copy makes an
  H.264/AAC `-share.mp4` (hardware encode) and puts the file on the
  clipboard; `webdl` titles, thumbnails and failure handling.
- zsh without oh-my-zsh: ~65 ms startup (was ~132), cached starship/zoxide
  init, `try`, brew git.
- tmux removed (herdr); declutter; Brewfile declares every installed tool;
  `mac-defaults`; Caps Lock = Escape; `macup` App Store dialogs; Helium.
