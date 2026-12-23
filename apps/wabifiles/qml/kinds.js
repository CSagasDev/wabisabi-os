// Wabi Files · what kind of file each one is (by its extension), its icon, and sizes and dates said for people.
.pragma library

const kinds = {
    image: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "avif", "heic", "tif", "tiff", "ico", "jxl"],
    video: ["mp4", "mkv", "webm", "avi", "mov", "flv", "wmv", "m4v", "mpg", "mpeg"],
    audio: ["mp3", "flac", "wav", "ogg", "opus", "m4a", "aac", "wma"],
    pdf: ["pdf"],
    archive: ["zip", "tar", "gz", "xz", "bz2", "7z", "rar", "zst", "tgz", "deb", "rpm"],
    code: ["js", "ts", "py", "rs", "c", "cpp", "h", "hpp", "go", "java", "qml", "sh", "bash", "fish", "lua", "json",
           "toml", "yaml", "yml", "html", "css", "scss", "xml", "sql", "php", "rb", "kt", "swift"],
    text: ["txt", "md", "log", "conf", "ini", "csv", "tsv", "rst", "org"],
    doc: ["doc", "docx", "odt", "rtf"],
    sheet: ["xls", "xlsx", "ods"],
    slides: ["ppt", "pptx", "odp"],
    disc: ["iso", "img"],
    program: ["appimage", "exe", "msi", "run"],
    font: ["ttf", "otf", "woff", "woff2"]
};
const icons = {
    folder: "󰉋", image: "󰋩", video: "󰕧", audio: "󰎆", pdf: "󰈦", archive: "󰗄", code: "󰈮", text: "󰈙",
    doc: "󰈬", sheet: "󰈛", slides: "󰈧", disc: "󰗮", program: "󰣆", font: "󰛖", file: "󰈔"
};

function ext(name) {
    const i = name.lastIndexOf(".");
    return i > 0 ? name.slice(i + 1).toLowerCase() : "";
}

function kindOf(item) {
    if (item.dir) return "folder";
    const e = ext(item.name);
    for (const k in kinds) if (kinds[k].indexOf(e) >= 0) return k;
    return "file";
}

function iconOf(item) { return icons[kindOf(item)] }

// pictures that get a thumbnail (Qt reads them by itself)
function hasThumb(item) {
    return !item.dir && ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "avif", "jxl", "tif", "tiff", "ico"].indexOf(ext(item.name)) >= 0;
}

function size(bytes) {
    if (bytes < 1000) return bytes + " B";
    const units = ["KB", "MB", "GB", "TB"];
    let v = bytes / 1000, i = 0;
    while (v >= 1000 && i < units.length - 1) { v /= 1000; i++ }
    return (v < 10 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
}

// hoy 14:02 · ayer 09:10 · 17 dic · 17 dic 2024
function date(secs, locale, today, yesterday) {
    if (!secs) return "";
    const d = new Date(secs * 1000), now = new Date();
    const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
    const diff = Math.round((day(now) - day(d)) / 86400000);
    if (diff === 0) return today + " " + d.toLocaleTimeString(locale, "HH:mm");
    if (diff === 1) return yesterday + " " + d.toLocaleTimeString(locale, "HH:mm");
    return d.toLocaleDateString(locale, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy").replace(".", "");
}
