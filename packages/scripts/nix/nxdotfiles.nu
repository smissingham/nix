#!/usr/bin/env nu

def main [] {
  let dotfiles = ($env.NIX_CONFIG_HOME | path join dotfiles)

  if not ($dotfiles | path exists) {
    print $"dotfiles dir not found: ($dotfiles)"
    exit 1
  }

  # Keep Codex's writable home separate from the checkout.
  mkdir ($env.HOME | path join .codex)
  ^stow --ignore='^\.codex/config\.toml$' -t $env.HOME -d $dotfiles -R .
}
