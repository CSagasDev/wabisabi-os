// Wabi Files · build: cxx-qt reads the Rust bridge, generates the C++ glue and packs the QML into the binary.
use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(QmlModule::new("wabi.files").qml_files([
        "qml/main.qml", "qml/FileRow.qml", "qml/FileTile.qml", "qml/PopupMenu.qml", "qml/AskName.qml", "qml/PropsCard.qml", "qml/Chip.qml", "qml/kinds.js",
    ]))
        .files(["src/folder.rs", "src/theme.rs"])
        .build();
}
