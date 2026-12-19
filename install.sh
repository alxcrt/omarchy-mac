#!/bin/bash
# omarchy-mac installer — idempotent. Symlinks configs into place, ensures
# Homebrew + mise, then reconciles both layers. Safe to re-run.
set -e

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
section() { echo -e "\n\033[0;32m$1\033[0m"; }

# link <src-in-repo> <dest-in-home>
link() {
  local src="$REPO/$1" dest="$HOME/$2"
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    cp "$dest" "$dest.bak" && echo "backed up $dest -> $dest.bak"
  fi
  ln -sfn "$src" "$dest"
  echo "linked ~/$2"
}

section "Symlinking configs"
link config/mise/config.toml   .config/mise/config.toml
link config/homebrew/Brewfile  .config/homebrew/Brewfile
link config/zsh/aliases.zsh    .config/zsh/aliases.zsh
link config/starship.toml      .config/starship.toml
link config/zsh/functions.zsh  .config/zsh/functions.zsh
link config/btop/btop.conf     .config/btop/btop.conf
link config/opencode/opencode.jsonc .config/opencode/opencode.jsonc
# Zed resolves the link before saving, so its settings UI writes into the repo.
link config/zed/settings.json  .config/zed/settings.json
link config/git/config         .config/git/config
# Every yt-dlp run reads it, IINA's included (deno for YouTube; see the file).
link config/yt-dlp/config      .config/yt-dlp/config
# Only init.lua: Rex owns and rewrites ssh_config in the same folder.
link config/rex/init.lua       .config/rex/init.lua
# Link individual files so existing third-party Script Commands are preserved.
mkdir -p "$HOME/.config/raycast/scripts"
# Migrate the earlier 16-command pack. Remove only symlinks that we installed;
# standalone sources remain optional, and user files/other symlinks stay put.
for f in "$REPO"/config/raycast/optional/*.sh; do
  old="$HOME/.config/raycast/scripts/${f##*/}"
  if [ -L "$old" ] && [ "$(readlink "$old")" = "$REPO/config/raycast/scripts/${f##*/}" ]; then
    rm "$old"
  fi
done
for f in "$REPO"/config/raycast/scripts/*.sh; do
  link "config/raycast/scripts/${f##*/}" ".config/raycast/scripts/${f##*/}"
  chmod +x "$f"
done
link config/raycast/snippets.json .config/raycast/omarchy-snippets.json
link config/raycast/hotkeys.tsv .config/raycast/omarchy-hotkeys.tsv
# Every script in local/bin — no hand-kept list to fall out of date.
for f in "$REPO"/local/bin/*; do
  s=$(basename "$f")
  link "local/bin/$s" ".local/bin/$s"
  chmod +x "$f"
done
# Rex's CLI lives in its server bundle, and Rex puts it on PATH only inside its
# own terminals. Link it so shells started elsewhere (agents, Raycast, ssh into
# this Mac) find it too. Versions/Current follows the app's updates, so this
# stays the running server's own CLI.
REX_CLI="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
if [ -x "$REX_CLI" ]; then
  ln -sfn "$REX_CLI" "$HOME/.local/bin/rex"
  echo "linked ~/.local/bin/rex"
  # Rex's skill and SessionStart hook for Claude Code, Codex, OpenCode and Pi:
  # what upstream's mise hook does with herdr's integration. Idempotent, and
  # the text comes from rex at run time, so a Rex update needs no rerun.
  # Codex then asks once, under /hooks, before it runs the new hook.
  "$REX_CLI" skill setup >/dev/null && echo "rex skill setup done"
fi
# .zshrc is linked separately so you can opt out (it is a self-contained zsh config).
link zsh/zshrc                 .zshrc
# Both agents read the same setup skill, keeping package and workflow rules in sync.
link skills/omarchy-mac/SKILL.md .claude/skills/omarchy-mac/SKILL.md
link skills/omarchy-mac/SKILL.md .codex/skills/omarchy-mac/SKILL.md

# --links: just repair the symlinks (live files drift into plain copies after
# --zap, installers appending to .zshrc, or editors that write via rename).
[ "${1:-}" = "--links" ] && exit 0

section "Staging browser extensions and native messaging hosts"
# Real copies (Chromium resolves icons relative to the folder) plus native
# messaging host manifests for every installed Chromium-family browser (Helium,
# Chrome, Chromium, Brave, Vivaldi). Reload in chrome://extensions after updates.
"$HOME/.local/bin/chrome-extensions" sync

section "Installing the modifier-remap login agent"
# Replaces Karabiner-Elements: hidutil is Apple's own HID remapper, so there is
# no driver or system extension to approve. The plist is COPIED, not symlinked —
# launchd is fussy about plist ownership and a symlink into the repo is not
# worth the risk. Re-running install.sh re-copies it.
AGENT="$HOME/Library/LaunchAgents/com.omarchy.keyremap.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cp "$REPO/config/launchd/com.omarchy.keyremap.plist" "$AGENT"
launchctl bootout "gui/$UID/com.omarchy.keyremap" 2>/dev/null || true
launchctl bootstrap "gui/$UID" "$AGENT" 2>/dev/null || true
"$HOME/.local/bin/mac-keyremap" --apply

section "Configuring native window management"
# Window management is macOS's own tiling + Mission Control Spaces now
# (AeroSpace was dropped). This only flips on what Apple ships disabled.
"$HOME/.local/bin/mac-wm" --apply

section "Ensuring Homebrew"
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
eval "$($(command -v brew || echo /opt/homebrew/bin/brew) shellenv)"

section "Ensuring mise"
command -v mise >/dev/null 2>&1 || brew install mise

section "Reconciling Homebrew layer (Brewfile)"
# Homebrew 6 aborts the whole bundle on a formula from an untrusted tap, so
# tap and trust the third-party ones first. Trust the formula, not the tap.
for t in bjarneo/cliamp blacktop/tap mateussiqueira/unleash crmne/tap meta/fb; do brew tap "$t"; done
# ipsw declares conflicts_with "ipsw-frida", so brew loads that formula too.
brew trust --formula bjarneo/cliamp/cliamp blacktop/tap/ipsw blacktop/tap/ipsw-frida mateussiqueira/unleash/unleash meta/fb/meta-ads
brew trust --cask crmne/tap/spotifast
brew bundle --file="$HOME/.config/homebrew/Brewfile" || true

section "Applying macOS defaults"
# Key repeat, Finder hidden files/path bar/status bar, instant Dock autohide,
# Transmission's prefs + magnet/.torrent handler, code and text files in Zed
# (macOS shows a dialog to confirm each file type), ~/Developer. After the
# Brewfile, since the default apps need duti, Transmission and Zed installed.
"$HOME/.local/bin/mac-defaults" --apply

section "Reconciling mise layer"
mise trust "$HOME/.config/mise/config.toml"
mise install
mise reshim

section "Done"
echo "Open a new terminal (or 'exec zsh -l') to load the prompt and aliases."
echo "Update everything anytime with: macup"
