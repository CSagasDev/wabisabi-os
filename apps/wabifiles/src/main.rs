// Wabi Files · proof of concept: QML screens + Rust engine (cxx-qt), with the shared theme (module Wabi).
mod folder;
mod theme;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

fn main() {
    let mut app = QGuiApplication::new();
    let mut engine = QQmlApplicationEngine::new();
    if let Some(mut engine) = engine.as_mut() {
        // the module Wabi (Theme and the pieces) lives in the project's shared/qml; installed, in Qt's standard path
        let shared = theme::root().join("shared/qml");
        engine.as_mut().add_import_path(&QString::from(shared.to_string_lossy().as_ref()));
        engine.load(&QUrl::from("qrc:/qt/qml/wabi/files/qml/main.qml"));
    }
    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
