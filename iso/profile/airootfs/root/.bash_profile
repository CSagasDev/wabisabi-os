# the first screen is the installer; the others (Ctrl+Alt+F2…) are plain terminals
[ "$(tty)" = /dev/tty1 ] && exec /usr/local/bin/wabi-live
