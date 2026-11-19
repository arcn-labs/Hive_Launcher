// SPDX-License-Identifier: GPL-3.0-or-later
//! Qt calls that cxx-qt-lib doesn't wrap (see `cpp/app_helpers.cpp`).

#[cxx::bridge]
pub mod ffi {
    unsafe extern "C++" {
        include!("app_helpers.h");
        include!("cxx-qt-lib/qguiapplication.h");
        include!("cxx-qt-lib/qqmlapplicationengine.h");
        type QGuiApplication = cxx_qt_lib::QGuiApplication;
        type QQmlApplicationEngine = cxx_qt_lib::QQmlApplicationEngine;

        #[allow(dead_code)]
        fn create_qt_app() -> UniquePtr<QGuiApplication>;

        fn prepare_qt(log_dir: &str);
        fn prepare_qt_without_log();
        fn prepare_qt_for_ui_check();

        fn set_ui_scale(percent: i32);
        fn qml_problem_count() -> i32;
        fn add_app_icon_image(size: i32, rgba: &[u8]);
        fn apply_app_icon();
        fn keep_running_without_windows();
        fn load_bundled_fonts() -> i32;
        fn trim_memory_caches();
        fn register_qml_app_engine(engine: Pin<&mut QQmlApplicationEngine>);
        fn show_main_window();
        fn start_external_drag(file_path: &str, text_fallback: &str) -> bool;
        fn copy_text_to_clipboard(text: &str) -> bool;
        fn copy_image_file_to_clipboard(file_path: &str) -> bool;

        fn install_translator(dir: &str, language: &str) -> bool;
        fn system_ui_languages() -> Vec<String>;
        fn translate(context: &str, text: &str) -> String;
        fn decode_image(bytes: &[u8]) -> Vec<u8>;
    }
}
