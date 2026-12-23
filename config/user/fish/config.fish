# Wabi · fish. Yours: change whatever you want, Wabi never writes it again.
set -g fish_greeting ""
if status is-interactive
    # the prompt, with the wallpaper's colors
    set -l prompt ~/.local/state/wabi/colors/starship.toml
    test -f $prompt; and set -gx STARSHIP_CONFIG $prompt
    starship init fish | source
end
abbr -a fetch wabi-fetch
