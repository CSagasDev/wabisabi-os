# Wabi installer

Full-screen guided installer (Rust + ratatui). **Simulation only**: it reads the system, asks,
validates and writes a **plan** (the exact commands, in order, as a bash script). It never runs it.
Real installation (`--real`) is not implemented: it only says what is missing.

## Steps
1 language + keyboard (test `ñ @ ¿`) · 2 network · 3 disk · 4 user · 5 time zone + computer name ·
6 hardware, browsers, hibernation, summary. `Esc` goes back; destructive disk modes ask to type the disk name.

## Build and run
```
mise exec -- cargo build            # cargo is not in the PATH
mise exec -- cargo run              # interface (run from the repo root so ./paquetes is found, or --packages-dir)
mise exec -- cargo test             # unit + plan tests (checks every plan with `bash -n`)
```

## Without the interface
```
wabi-installer --answers tests/cases/laptop-windows-luks/answers.toml \
                   --hardware tests/cases/laptop-windows-luks/hardware.toml \
                   --packages-dir ../packages --out plan.sh [--print]
wabi-installer --dump-hardware   # detected hardware as .toml, to make new test cases
```
Cases in `tests/cases/`: laptop + Windows + LUKS + hibernation (es), PC without Windows, no LUKS (en),
reinstall keeping files. Each has `answers.toml`, `hardware.toml` and the `plan.sh` it produces.
Passwords in those files are fake.

## Texts
`i18n/es.json` is the base, `i18n/en.json` the second language; a missing key falls back to Spanish.
Both are embedded in the binary. Another language: add `<code>.json` to `$WABI_I18N_DIR`
(or `/usr/share/wabi/installer/i18n`). Tests check both files have the same keys and that every key used in code exists.

## Reads (never writes)
`/proc`, `/sys`, `lsblk`, `localectl list-*`, `timedatectl`, `nmcli dev wifi list` and one `curl` to a
geolocation service for the time zone. Package lists come from `packages/*.txt`.
