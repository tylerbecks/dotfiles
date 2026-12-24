# Homebrew packages and apps, installed by brew.sh with `brew bundle`.
# `brew bundle check` lists anything missing; `brew bundle cleanup` lists
# anything installed with Homebrew that isn't here.

# Mirrors lib/profile.sh. brew.sh passes its result as HOMEBREW_DOTFILES_PROFILE
# because brew drops environment variables that don't start with HOMEBREW_.
work = ENV.fetch("HOMEBREW_DOTFILES_PROFILE") { File.directory?("/var/facebook") ? "work" : "personal" } == "work"

# Work laptops preinstall some apps outside Homebrew, and installing the cask on
# top of them fails, so skip a cask when its app exists but Homebrew didn't
# install it.
def app(name, app_name)
  installed_elsewhere = File.exist?("/Applications/#{app_name}.app") &&
                        !File.directory?("#{HOMEBREW_PREFIX}/Caskroom/#{name}")
  cask name unless installed_elsewhere
end

# Core utilities
brew "coreutils"
brew "gnu-sed"
brew "bash"
brew "bash-completion@2"
brew "grep"

# Development
brew "mise"
brew "gh"
brew "difftastic"
brew "git-delta"
brew "shellcheck"
brew "rtk" unless work
brew "git"
brew "gitleaks"
brew "actionlint"
brew "typos-cli"
brew "uv"
# Linux containers, for testing linux.sh on Ubuntu (colima start, then docker run)
brew "colima"
brew "docker"

# CLI tools
brew "ack"
brew "fd"
brew "ripgrep"
brew "fzf"
brew "jq"
brew "bat"
brew "eza"
brew "zoxide"
brew "btop"
brew "starship"
brew "hyperfine"
brew "tree"
brew "imagemagick" # the visual-parity skill diffs screenshots with it
# Third-party taps need trusting first: add each one to TRUSTED_TAP_FORMULAE in brew.sh
brew "smudge/smudge/nightlight"
brew "mas"

# Apps
app "cleanshot", "CleanShot X"
app "raycast", "Raycast"
app "logi-options+", "logioptionsplus"
app "thebrowsercompany-dia", "Dia"
app "wezterm", "WezTerm"
app "1password", "1Password"
cask "1password-cli"
app "slack", "Slack"
app "zoom", "zoom.us"
app "spotify", "Spotify"
cask "font-meslo-lg-nerd-font"

unless work
  app "visual-studio-code", "Visual Studio Code"
  # VS Code extensions whose settings, theme or languages vscode/settings.json
  # uses (Material Icon Theme is the fallback icon theme). Installed with the
  # `code` command, so VS Code's must be on PATH.
  vscode "sdras.night-owl"
  vscode "littensy.charmed-icons"
  vscode "pkief.material-icon-theme"
  vscode "esbenp.prettier-vscode"
  vscode "dbaeumer.vscode-eslint"
  vscode "eamodio.gitlens"
  vscode "bradlc.vscode-tailwindcss"
  vscode "redhat.vscode-yaml"
  vscode "sumneko.lua"
  vscode "github.vscode-github-actions"
  vscode "docker.docker"
  vscode "pflannery.vscode-versionlens"
  vscode "adpyke.codesnap"
  vscode "typescriptteam.native-preview"
  vscode "anthropic.claude-code"
  app "claude", "Claude"
  cask "claude-code"
  app "dropbox", "Dropbox"
  app "whatsapp", "WhatsApp"
  # Needed by the iOS Simulator tools; work laptops install Xcode their own way
  mas "Xcode", id: 497799835
  mas "Bear", id: 1091189122
  mas "CleanMyMac", id: 1339170533
  mas "Telegram", id: 747648890
end

mas "Things 3", id: 904280696
