if status is-interactive
    set -g fish_greeting
    zoxide init fish --cmd cd | source
end

fish_add_path -g ~/.local/bin
set -gx RIPGREP_CONFIG_PATH ~/.config/ripgrep/config
