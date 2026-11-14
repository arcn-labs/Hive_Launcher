// SPDX-License-Identifier: GPL-3.0-or-later
//! Mock / DeviceList singleton to satisfy legacy QML bindings.

use std::pin::Pin;
use cxx_qt_lib::QString;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(i32, count)]
        type DeviceList = super::DeviceListRust;

        #[qinvokable]
        fn device_id_at(self: &DeviceList, index: i32) -> QString;

        #[qinvokable]
        fn device_name_at(self: &DeviceList, index: i32) -> QString;
    }

    impl cxx_qt::Threading for DeviceList {}
    impl cxx_qt::Initialize for DeviceList {}
}

#[derive(Default)]
pub struct DeviceListRust {
    pub count: i32,
}

impl cxx_qt::Initialize for qobject::DeviceList {
    fn initialize(self: Pin<&mut Self>) {}
}

impl qobject::DeviceList {
    pub fn device_id_at(&self, _index: i32) -> QString {
        QString::from("")
    }

    pub fn device_name_at(&self, _index: i32) -> QString {
        QString::from("")
    }
}
