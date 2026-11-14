// SPDX-License-Identifier: GPL-3.0-or-later
//! Internationalization helper.

use std::path::{Path, PathBuf};

pub const LANGUAGES: &[(&str, &str)] = &[
    ("", ""),
    ("en", "English"),
    ("de", "Deutsch"),
    ("zh_CN", "简体中文"),
    ("tr", "Türkçe"),
    ("pt_BR", "Português (Brasil)"),
    ("vi", "Tiếng Việt"),
    ("es", "Español"),
    ("ru", "Русский"),
];

pub fn languages_json() -> String {
    let list: Vec<_> = LANGUAGES
        .iter()
        .filter(|(code, _)| !code.is_empty())
        .map(|(code, name)| serde_json::json!({ "code": code, "name": name }))
        .collect();
    serde_json::Value::Array(list).to_string()
}

pub fn is_known(language: &str) -> bool {
    LANGUAGES.iter().any(|(code, _)| *code == language)
}

fn exe_dir() -> Option<PathBuf> {
    std::env::current_exe().ok().and_then(|exe| exe.parent().map(Path::to_path_buf))
}

pub fn install(language: &str) {
    let chosen = if is_known(language) { language } else { "" };
    let Some(exe) = exe_dir() else { return };
    crate::bridge::native::ffi::install_translator(&exe.to_string_lossy(), chosen);
}

pub fn translate(context: &str, text: &str) -> String {
    crate::bridge::native::ffi::translate(context, text)
}

pub fn fill(text: &str, args: &[&dyn std::fmt::Display]) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        if c != '%' {
            out.push(c);
            continue;
        }
        match chars.peek().copied() {
            Some('%') => {
                chars.next();
                out.push('%');
            }
            Some(d @ '1'..='9') => {
                chars.next();
                match args.get(d as usize - '1' as usize) {
                    Some(arg) => out.push_str(&arg.to_string()),
                    None => {
                        out.push('%');
                        out.push(d);
                    }
                }
            }
            _ => out.push('%'),
        }
    }
    out
}

#[macro_export]
macro_rules! tr {
    ($context:literal, $text:literal $(,)?) => {
        $crate::i18n::translate($context, $text)
    };
    ($context:literal, $text:literal, $($arg:expr),+ $(,)?) => {
        $crate::i18n::fill(&$crate::i18n::translate($context, $text), &[$(&$arg as &dyn std::fmt::Display),+])
    };
}
pub(crate) use tr;
