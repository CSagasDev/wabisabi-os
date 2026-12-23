# WabiSabi OS

*The beauty of simple things.* A Linux distribution based on Arch, with the CachyOS kernel and a desktop of its own.
· [En español](README.es.md)

| Folder | What it is |
|---|---|
| `config/`, `shared/`, `scripts/`, `theme/`, `i18n/` | the desktop (Quickshell/QML on Hyprland) |
| `apps/` | our own apps, in Rust and QML: files, images, text |
| `installer/`, `packages/` | the installer (Rust) and the lists of what it installs |
| `iso/` | the recipe of the ISO |
| `packaging/` | the recipe of the package `wabisabi-shell` (it also works alone, on an Arch you already have) |
| `wallpapers/`, `cursors/`, `branding/` | the pictures, the pointer, the logo |
| `testing/` | virtual machines to try everything without touching your computer |

## Versions

Three numbers from 0 to 9: `major.feature.fix`. After the 9 it goes back to 0 and the one before goes up. Each version with new
features has a name and its own wallpaper (`versions.tsv`); the first one is **0.1 · Ensō**.

    packaging/version              the one now
    packaging/version fix          0.1.0 → 0.1.1
    packaging/version feature      0.1.1 → 0.2.0

## Build and try

    cd installer && cargo build --release && cd ..
    cd packaging && makepkg --nodeps -f && cd ..
    testing/vm create              downloads Arch's ISO (once)
    testing/iso build              builds the ISO inside a virtual machine
    testing/iso install            opens it with an empty disk

## Updates

They come from the store, [wabisabi-packages](https://github.com/CSagasDev/wabisabi-packages), signed. Whoever has WabiSabi OS gets
them with Update, in the menu. To put a new one there:

    packaging/version fix          its number, and commit
    testing/package                builds it in a clean virtual machine
    packaging/publish              signs it and uploads it (needs the key)

## Credits

The pointer is Minimalistic V3, by [SkyeO84](https://www.deviantart.com/skyeo84), with permission (`cursors/CREDITS.md`).
The font is AdwaitaMono Nerd Font; the boot menu's, Terminus.

## License

WabiSabi OS is free software under the [GNU GPL, version 3](LICENSE): use it, study it, change it and share it; whoever shares a
version of it shares its code too. Not included in that license:

- **the pointer** (`cursors/`), which belongs to SkyeO84 and is here with permission for this project only;
- **the name and the logo** of WabiSabi OS: a changed version has to be called something else;
- the fonts, under their own licenses (SIL Open Font License).
