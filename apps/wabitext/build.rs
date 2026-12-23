// Wabi Text · build: cxx-qt reads the Rust bridge, generates the C++ glue and packs the QML into the binary.
use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(QmlModule::new("wabi.text").qml_files(["qml/main.qml", "qml/Prompt.qml"]))
        .files(["src/files.rs", "src/theme.rs"])
        .build();
}
