# Wabi · fish
set -g fish_greeting ""
if status is-interactive
    set -gx STARSHIP_CONFIG (status dirname)/../starship.toml
    starship init fish | source
end

# Wabi commands by hand (in the installed distro they live in /usr/bin)
fish_add_path -g (status dirname)/../../scripts
abbr -a fetch wabi-fetch
