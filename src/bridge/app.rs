// SPDX-License-Identifier: GPL-3.0-or-later
//! `AppController`: Central state and controls for the Hive Minecraft Launcher.

use std::pin::Pin;
use cxx_qt::Threading;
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
        #[qproperty(QString, status)]
        #[qproperty(QString, error)]
        #[qproperty(QString, current_page)]
        #[qproperty(QString, highlight_target)]
        #[qproperty(QString, system_accent)]
        #[qproperty(bool, system_dark)]
        #[qproperty(bool, reduce_motion)]
        #[qproperty(bool, power_saver)]
        #[qproperty(i32, current_device)]
        #[qproperty(QString, ringing_from)]
        #[qproperty(QString, version)]
        #[qproperty(bool, notifications_paused)]
        #[qproperty(bool, toasts_enabled)]
        #[qproperty(bool, has_devices)]
        #[qproperty(bool, command_palette_open)]
        #[qproperty(QString, command_palette_results)]
        #[qproperty(f32, command_palette_open_ms)]
        #[qproperty(bool, pc_mirror_active)]
        #[qproperty(QString, pc_mirror_device_name)]
        #[qproperty(QString, remote_prompt_device_id)]
        #[qproperty(QString, remote_prompt_device_name)]
        #[qproperty(QString, pc_mirror_prompt_device_id)]
        #[qproperty(QString, pc_mirror_prompt_device_name)]
        #[qproperty(bool, continuity_paste_prompt_visible)]
        #[qproperty(QString, continuity_paste_prompt_title)]
        #[qproperty(QString, continuity_paste_prompt_body)]
        #[qproperty(QString, pending_dial)]
        #[qproperty(bool, doctor_busy)]
        #[qproperty(bool, localsend_enabled)]
        #[qproperty(QString, localsend_peers_json)]
        #[qproperty(i32, caps_revision)]
        #[qproperty(i32, toggles_revision)]
        #[qproperty(i32, phone_toggles_revision)]

        // Minecraft Launcher Properties
        #[qproperty(QString, active_instance_name)]
        #[qproperty(QString, active_instance_version)]
        #[qproperty(QString, active_instance_loader)]
        #[qproperty(bool, is_launching)]
        #[qproperty(QString, running_instance_id)]
        #[qproperty(QString, launch_status)]
        #[qproperty(f32, launch_progress)]
        #[qproperty(QString, wallpaper_colors)]

        // Minecraft Account & Auth Properties
        #[qproperty(QString, active_account_name)]
        #[qproperty(QString, active_account_avatar)]
        #[qproperty(QString, active_account_kind)]
        #[qproperty(QString, auth_status)]
        #[qproperty(QString, accounts_json)]
        #[qproperty(QString, device_auth_user_code)]
        #[qproperty(QString, device_auth_url)]
        #[qproperty(bool, device_auth_pending)]
        #[qproperty(QString, device_auth_error)]
        #[qproperty(i32, device_total_ram_mb)]
        #[qproperty(f32, device_total_ram_gb)]
        #[qproperty(QString, device_total_ram_display)]

        // Minecraft Instance Properties & Icon Generator
        #[qproperty(QString, instances_json)]
        #[qproperty(i32, instance_count)]
        #[qproperty(QString, active_instance_id)]
        #[qproperty(QString, active_instance_icon)]
        #[qproperty(i32, instance_icon_revision)]
        #[qproperty(QString, symbols_json)]
        #[qproperty(QString, icon_presets_json)]
        #[qproperty(QString, available_mc_versions_json)]
        #[qproperty(QString, available_fabric_loaders_json)]
        #[qproperty(QString, wallpapers_json)]
        type AppController = super::AppControllerRust;

        #[qinvokable]
        #[cxx_name = "refreshWallpaperColors"]
        fn refresh_wallpaper_colors(self: Pin<&mut AppController>);

        #[qinvokable]
        fn clear_highlight(self: Pin<&mut AppController>);

        #[qinvokable]
        fn trigger_highlight(self: Pin<&mut AppController>, target: &QString);

        #[qinvokable]
        fn open_command_palette(self: Pin<&mut AppController>);

        #[qinvokable]
        fn close_command_palette(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "noteCommandPaletteShown"]
        fn note_command_palette_shown(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "searchCommandPalette"]
        fn search_command_palette(self: Pin<&mut AppController>, query: &QString);

        #[qinvokable]
        #[cxx_name = "runCommandPalette"]
        fn run_command_palette(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        fn run_doctor(self: Pin<&mut AppController>);

        #[qinvokable]
        fn sync_now(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "refreshToastsEnabled"]
        fn refresh_toasts_enabled(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "stopPcMirror"]
        fn stop_pc_mirror(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "stopRinging"]
        fn stop_ringing(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "dismissRemotePrompt"]
        fn dismiss_remote_prompt(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "allowRemoteInput"]
        fn allow_remote_input(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "dismissPcMirrorPrompt"]
        fn dismiss_pc_mirror_prompt(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "allowPcMirrorOnce"]
        fn allow_pc_mirror_once(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "allowPcMirrorDevice"]
        fn allow_pc_mirror_device(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "dismissContinuityPaste"]
        fn dismiss_continuity_paste(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "confirmContinuityPaste"]
        fn confirm_continuity_paste(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "runClipSuggestion"]
        fn run_clip_suggestion(self: Pin<&mut AppController>);

        #[qinvokable]
        fn launch_game(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "loginMicrosoft"]
        fn login_microsoft(self: Pin<&mut AppController>) -> QString;

        #[qinvokable]
        #[cxx_name = "cancelMicrosoftLogin"]
        fn cancel_microsoft_login(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "addOfflineAccount"]
        fn add_offline_account(self: Pin<&mut AppController>, username: QString);

        #[qinvokable]
        #[cxx_name = "selectAccount"]
        fn select_account(self: Pin<&mut AppController>, id: QString);

        #[qinvokable]
        #[cxx_name = "removeAccount"]
        fn remove_account(self: Pin<&mut AppController>, id: QString);

        #[qinvokable]
        #[cxx_name = "refreshAccounts"]
        fn refresh_accounts(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "copyToClipboard"]
        fn copy_to_clipboard(self: Pin<&mut AppController>, text: &QString);

        #[qinvokable]
        #[cxx_name = "copyImageToClipboard"]
        fn copy_image_to_clipboard(self: Pin<&mut AppController>, file_path: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "refreshInstances"]
        fn refresh_instances(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "selectInstance"]
        fn select_instance(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "createInstance"]
        fn create_instance(
            self: Pin<&mut AppController>,
            name: &QString,
            mc_version: &QString,
            loader: &QString,
            loader_version: &QString,
            symbol: &QString,
            bg_type: &QString,
            color1: &QString,
            color2: &QString,
        ) -> QString;

        #[qinvokable]
        #[cxx_name = "deleteInstance"]
        fn delete_instance(self: Pin<&mut AppController>, id: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "duplicateInstance"]
        fn duplicate_instance(self: Pin<&mut AppController>, id: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "toggleInstanceFavorite"]
        fn toggle_instance_favorite(self: Pin<&mut AppController>, id: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "launchInstance"]
        fn launch_instance(self: Pin<&mut AppController>, id: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "stopInstance"]
        fn stop_instance(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "setDiscordRpcEnabled"]
        fn set_discord_rpc_enabled(self: Pin<&mut AppController>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "openInstanceFolder"]
        fn open_instance_folder(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "openInstanceSubfolder"]
        fn open_instance_subfolder(self: Pin<&mut AppController>, id: &QString, subfolder: &QString);

        #[qinvokable]
        #[cxx_name = "getInstanceMods"]
        fn get_instance_mods(self: Pin<&mut AppController>, id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "toggleInstanceMod"]
        fn toggle_instance_mod(self: Pin<&mut AppController>, id: &QString, filename: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "getInstanceContent"]
        fn get_instance_content(self: Pin<&mut AppController>, id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "getInstanceContentFingerprint"]
        fn get_instance_content_fingerprint(self: Pin<&mut AppController>, id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "toggleInstanceContent"]
        fn toggle_instance_content(
            self: Pin<&mut AppController>,
            id: &QString,
            subfolder: &QString,
            filename: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "toggleInstanceContentJson"]
        fn toggle_instance_content_json(
            self: Pin<&mut AppController>,
            id: &QString,
            subfolder: &QString,
            filename: &QString,
        ) -> QString;

        #[qinvokable]
        #[cxx_name = "deleteInstanceContent"]
        fn delete_instance_content(
            self: Pin<&mut AppController>,
            id: &QString,
            subfolder: &QString,
            filename: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "getInstanceFiles"]
        fn get_instance_files(self: Pin<&mut AppController>, id: &QString, rel_path: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "getInstanceFilesFingerprint"]
        fn get_instance_files_fingerprint(self: Pin<&mut AppController>, id: &QString, rel_path: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "createInstanceFolder"]
        fn create_instance_folder(
            self: Pin<&mut AppController>,
            id: &QString,
            rel_path: &QString,
            folder_name: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "createInstanceFile"]
        fn create_instance_file(
            self: Pin<&mut AppController>,
            id: &QString,
            rel_path: &QString,
            file_name: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "renameInstanceFile"]
        fn rename_instance_file(
            self: Pin<&mut AppController>,
            id: &QString,
            rel_path: &QString,
            new_name: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "deleteInstanceFile"]
        fn delete_instance_file(self: Pin<&mut AppController>, id: &QString, rel_path: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "readInstanceTextFile"]
        fn read_instance_text_file(self: Pin<&mut AppController>, id: &QString, rel_path: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "writeInstanceTextFile"]
        fn write_instance_text_file(
            self: Pin<&mut AppController>,
            id: &QString,
            rel_path: &QString,
            content: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "openInstancePath"]
        fn open_instance_path(self: Pin<&mut AppController>, id: &QString, rel_path: &QString);

        #[qinvokable]
        #[cxx_name = "getInstanceFileAbsPath"]
        fn get_instance_file_abs_path(self: Pin<&mut AppController>, id: &QString, rel_path: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "getInstanceScreenshots"]
        fn get_instance_screenshots(self: Pin<&mut AppController>, id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "getInstanceWorlds"]
        fn get_instance_worlds(self: Pin<&mut AppController>, id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "getInstanceLog"]
        fn get_instance_log(self: Pin<&mut AppController>, id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "getInstanceLogsList"]
        fn get_instance_logs_list(self: Pin<&mut AppController>, id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "getInstanceLogFileContent"]
        fn get_instance_log_file_content(self: Pin<&mut AppController>, id: &QString, filename: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "clearInstanceLiveLog"]
        fn clear_instance_live_log(self: Pin<&mut AppController>, id: &QString);

        #[qinvokable]
        #[cxx_name = "uploadToMclogs"]
        fn upload_to_mclogs(self: Pin<&mut AppController>, content: &QString);

        #[qinvokable]
        #[cxx_name = "updateInstanceSettings"]
        fn update_instance_settings(
            self: Pin<&mut AppController>,
            id: &QString,
            name: &QString,
            ram_mb: i32,
            java_path: &QString,
            jvm_args: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "updateInstanceSettingsFull"]
        fn update_instance_settings_full(
            self: Pin<&mut AppController>,
            id: &QString,
            name: &QString,
            author: &QString,
            override_java_memory: bool,
            ram_mb: i32,
            java_path: &QString,
            jvm_args: &QString,
            override_window: bool,
            force_fullscreen: bool,
            game_width: i32,
            game_height: i32,
            override_hooks: bool,
            wrapper_cmd: &QString,
            pre_launch_cmd: &QString,
            post_exit_cmd: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "fetchMcVersions"]
        fn fetch_mc_versions(self: Pin<&mut AppController>);

        #[qinvokable]
        #[cxx_name = "fetchFabricLoaders"]
        fn fetch_fabric_loaders(self: Pin<&mut AppController>, mc_version: &QString);

        #[qinvokable]
        #[cxx_name = "fetchLoaders"]
        fn fetch_loaders(self: Pin<&mut AppController>, loader: &QString, mc_version: &QString);

        #[qinvokable]
        #[cxx_name = "updateInstanceIcon"]
        fn update_instance_icon(
            self: Pin<&mut AppController>,
            id: &QString,
            symbol: &QString,
            bg_type: &QString,
            color1: &QString,
            color2: &QString,
        ) -> bool;

        #[qinvokable]
        #[cxx_name = "searchContent"]
        fn search_content(self: Pin<&mut AppController>, query_json: &QString);

        #[qinvokable]
        #[cxx_name = "resolveContentDependencies"]
        fn resolve_content_dependencies(
            self: Pin<&mut AppController>,
            source: &QString,
            project_id: &QString,
            version_id: &QString,
            mc_version: &QString,
            loader: &QString,
            content_type: &QString,
        );

        #[qinvokable]
        #[cxx_name = "installContentBatch"]
        fn install_content_batch(
            self: Pin<&mut AppController>,
            instance_id: &QString,
            files_json: &QString,
        );

        #[qinvokable]
        #[cxx_name = "getBestContentVersion"]
        fn get_best_content_version(
            self: Pin<&mut AppController>,
            source: &QString,
            project_id: &QString,
            mc_version: &QString,
            loader: &QString,
            content_type: &QString,
        ) -> QString;

        #[qinvokable]
        #[cxx_name = "fetchProjectDetail"]
        fn fetch_project_detail(
            self: Pin<&mut AppController>,
            source: &QString,
            project_id: &QString,
        );

        #[qinvokable]
        #[cxx_name = "installModpackRemote"]
        fn install_modpack_remote(
            self: Pin<&mut AppController>,
            source: &QString,
            project_id: &QString,
            name_override: &QString,
        );

        #[qinvokable]
        #[cxx_name = "installModpackArchive"]
        fn install_modpack_archive(
            self: Pin<&mut AppController>,
            file_path: &QString,
            name_override: &QString,
        );

        #[qinvokable]
        #[cxx_name = "scanExternalLaunchers"]
        fn scan_external_launchers(self: Pin<&mut AppController>) -> QString;

        #[qinvokable]
        #[cxx_name = "listExternalInstances"]
        fn list_external_instances(self: Pin<&mut AppController>, launcher_id: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "importExternalInstances"]
        fn import_external_instances(
            self: Pin<&mut AppController>,
            launcher_id: &QString,
            paths_json: &QString,
        );

        #[qinvokable]
        #[cxx_name = "deleteExternalInstances"]
        fn delete_external_instances(self: Pin<&mut AppController>, paths_json: &QString) -> QString;

        #[qinvokable]
        #[cxx_name = "checkModUpdates"]
        fn check_mod_updates(
            self: Pin<&mut AppController>,
            instance_id: &QString,
            mc_version: &QString,
            loader: &QString,
        );

        #[qinvokable]
        #[cxx_name = "applyModUpdate"]
        fn apply_mod_update(
            self: Pin<&mut AppController>,
            instance_id: &QString,
            old_filename: &QString,
            download_url: &QString,
            new_filename: &QString,
        );

        #[qinvokable]
        #[cxx_name = "listModVersionsByHash"]
        fn list_mod_versions_by_hash(
            self: Pin<&mut AppController>,
            instance_id: &QString,
            filename: &QString,
            mc_version: &QString,
            loader: &QString,
        );

        #[qinvokable]
        #[cxx_name = "getManagedJavas"]
        fn get_managed_javas(self: Pin<&mut AppController>) -> QString;

        #[qinvokable]
        #[cxx_name = "installManagedJava"]
        fn install_managed_java(self: Pin<&mut AppController>, major: i32);

        #[qinvokable]
        #[cxx_name = "removeManagedJava"]
        fn remove_managed_java(self: Pin<&mut AppController>, major: i32);

        #[qinvokable]
        #[cxx_name = "openManagedJavaFolder"]
        fn open_managed_java_folder(self: Pin<&mut AppController>);

        #[qsignal]
        #[cxx_name = "javaInstallProgress"]
        fn java_install_progress(
            self: Pin<&mut AppController>,
            major: i32,
            progress: f32,
            status: QString,
        );

        #[qsignal]
        #[cxx_name = "javaInstallFinished"]
        fn java_install_finished(
            self: Pin<&mut AppController>,
            major: i32,
            success: bool,
            message: QString,
        );

        #[qinvokable]
        #[cxx_name = "getBundledSkins"]
        fn get_bundled_skins(self: Pin<&mut AppController>) -> QString;

        #[qinvokable]
        #[cxx_name = "fetchProfileSkins"]
        fn fetch_profile_skins(self: Pin<&mut AppController>, account_id: &QString);

        #[qinvokable]
        #[cxx_name = "applySkin"]
        fn apply_skin(
            self: Pin<&mut AppController>,
            account_id: &QString,
            texture: &QString,
            variant: &QString,
            skin_key: &QString,
        );

        #[qinvokable]
        #[cxx_name = "addCustomSkin"]
        fn add_custom_skin(
            self: Pin<&mut AppController>,
            account_id: &QString,
            file_path: &QString,
            name: &QString,
            variant: &QString,
        );

        #[qinvokable]
        #[cxx_name = "removeCustomSkin"]
        fn remove_custom_skin(
            self: Pin<&mut AppController>,
            account_id: &QString,
            skin_key: &QString,
        );

        #[qinvokable]
        #[cxx_name = "setOfficialCape"]
        fn set_official_cape(
            self: Pin<&mut AppController>,
            account_id: &QString,
            cape_id: &QString,
        );

        #[qinvokable]
        #[cxx_name = "addCustomCape"]
        fn add_custom_cape(
            self: Pin<&mut AppController>,
            account_id: &QString,
            file_path: &QString,
            name: &QString,
        );

        #[qinvokable]
        #[cxx_name = "selectCustomCape"]
        fn select_custom_cape(
            self: Pin<&mut AppController>,
            account_id: &QString,
            cape_id: &QString,
        );

        #[qinvokable]
        #[cxx_name = "removeCustomCape"]
        fn remove_custom_cape(
            self: Pin<&mut AppController>,
            account_id: &QString,
            cape_id: &QString,
        );

        #[qsignal]
        #[cxx_name = "profileSkinsLoaded"]
        fn profile_skins_loaded(self: Pin<&mut AppController>, json: QString);

        #[qsignal]
        #[cxx_name = "skinActionFinished"]
        fn skin_action_finished(
            self: Pin<&mut AppController>,
            success: bool,
            message: QString,
        );

        #[qinvokable]
        #[cxx_name = "renderSkin3D"]
        fn render_skin_3d(
            self: Pin<&mut AppController>,
            skin_src: &QString,
            variant: &QString,
            cape_src: &QString,
            yaw_deg: f32,
            pitch_deg: f32,
        );

        #[qsignal]
        #[cxx_name = "skin3DRendered"]
        fn skin_3d_rendered(self: Pin<&mut AppController>, data_url: QString);

        #[qinvokable]
        #[cxx_name = "requestSkin3DParts"]
        fn request_skin_3d_parts(
            self: Pin<&mut AppController>,
            skin_src: &QString,
            variant: &QString,
            cape_src: &QString,
        );

        #[qsignal]
        #[cxx_name = "skin3DPartsReady"]
        fn skin_3d_parts_ready(self: Pin<&mut AppController>, json: QString);

        #[qsignal]
        fn toast(self: Pin<&mut AppController>, message: QString);

        #[qsignal]
        #[cxx_name = "modUpdatesChecked"]
        fn mod_updates_checked(
            self: Pin<&mut AppController>,
            success: bool,
            updates_json: QString,
        );

        #[qsignal]
        #[cxx_name = "modVersionsListed"]
        fn mod_versions_listed(
            self: Pin<&mut AppController>,
            success: bool,
            versions_json: QString,
        );

        #[qsignal]
        #[cxx_name = "modpackInstallFinished"]
        fn modpack_install_finished(
            self: Pin<&mut AppController>,
            success: bool,
            result_json: QString,
        );

        #[qsignal]
        #[cxx_name = "externalImportFinished"]
        fn external_import_finished(
            self: Pin<&mut AppController>,
            success: bool,
            result_json: QString,
        );

        #[qsignal]
        #[cxx_name = "downloadProgress"]
        fn download_progress(
            self: Pin<&mut AppController>,
            task_id: QString,
            title: QString,
            detail: QString,
            progress: f32,
            done: bool,
            error: bool,
        );

        #[qsignal]
        #[cxx_name = "projectDetailFetched"]
        fn project_detail_fetched(
            self: Pin<&mut AppController>,
            success: bool,
            detail_json: QString,
        );

        #[qsignal]
        #[cxx_name = "contentSearchFinished"]
        fn content_search_finished(self: Pin<&mut AppController>, success: bool, results_json: QString);

        #[qsignal]
        #[cxx_name = "contentDependenciesResolved"]
        fn content_dependencies_resolved(self: Pin<&mut AppController>, success: bool, dependencies_json: QString);

        #[qsignal]
        #[cxx_name = "contentInstallFinished"]
        fn content_install_finished(self: Pin<&mut AppController>, success: bool, message: QString);

        #[qsignal]
        #[cxx_name = "mclogsUploadFinished"]
        fn mclogs_upload_finished(self: Pin<&mut AppController>, success: bool, url_or_error: QString);

        #[qsignal]
        #[cxx_name = "toastWithAction"]
        fn toast_with_action(self: Pin<&mut AppController>, message: QString, action_label: QString);

        #[qsignal]
        #[cxx_name = "doctorRequested"]
        fn doctor_requested(self: Pin<&mut AppController>);

        #[qsignal]
        fn activate_requested(self: Pin<&mut AppController>);

        #[qsignal]
        fn quit_requested(self: Pin<&mut AppController>);
    }

    impl cxx_qt::Threading for AppController {}
    impl cxx_qt::Initialize for AppController {}
}

pub struct AppControllerRust {
    pub status: QString,
    pub error: QString,
    pub current_page: QString,
    pub highlight_target: QString,
    pub system_accent: QString,
    pub system_dark: bool,
    pub reduce_motion: bool,
    pub power_saver: bool,
    pub current_device: i32,
    pub ringing_from: QString,
    pub version: QString,
    pub notifications_paused: bool,
    pub toasts_enabled: bool,
    pub has_devices: bool,
    pub command_palette_open: bool,
    pub command_palette_results: QString,
    pub command_palette_open_ms: f32,
    pub pc_mirror_active: bool,
    pub pc_mirror_device_name: QString,
    pub remote_prompt_device_id: QString,
    pub remote_prompt_device_name: QString,
    pub pc_mirror_prompt_device_id: QString,
    pub pc_mirror_prompt_device_name: QString,
    pub continuity_paste_prompt_visible: bool,
    pub continuity_paste_prompt_title: QString,
    pub continuity_paste_prompt_body: QString,
    pub pending_dial: QString,
    pub doctor_busy: bool,
    pub localsend_enabled: bool,
    pub localsend_peers_json: QString,
    pub caps_revision: i32,
    pub toggles_revision: i32,
    pub phone_toggles_revision: i32,
    pub active_instance_name: QString,
    pub active_instance_version: QString,
    pub active_instance_loader: QString,
    pub is_launching: bool,
    pub running_instance_id: QString,
    pub launch_status: QString,
    pub launch_progress: f32,
    pub wallpaper_colors: QString,
    pub active_account_name: QString,
    pub active_account_avatar: QString,
    pub active_account_kind: QString,
    pub auth_status: QString,
    pub accounts_json: QString,
    pub device_auth_user_code: QString,
    pub device_auth_url: QString,
    pub device_auth_pending: bool,
    pub device_auth_error: QString,
    pub device_total_ram_mb: i32,
    pub device_total_ram_gb: f32,
    pub device_total_ram_display: QString,
    pub instances_json: QString,
    pub instance_count: i32,
    pub active_instance_id: QString,
    pub active_instance_icon: QString,
    pub instance_icon_revision: i32,
    pub symbols_json: QString,
    pub icon_presets_json: QString,
    pub available_mc_versions_json: QString,
    pub available_fabric_loaders_json: QString,
    pub wallpapers_json: QString,
}

fn detect_system_ram() -> (i32, f32, String) {
    #[cfg(target_os = "linux")]
    {
        if let Ok(content) = std::fs::read_to_string("/proc/meminfo") {
            for line in content.lines() {
                if line.starts_with("MemTotal:") {
                    let parts: Vec<&str> = line.split_whitespace().collect();
                    if parts.len() >= 2 {
                        if let Ok(kb) = parts[1].parse::<u64>() {
                            let mb = (kb / 1024) as i32;
                            let gb = (kb as f32) / (1024.0 * 1024.0);
                            let display = format!("{:.1} GB", gb);
                            return (mb, gb, display);
                        }
                    }
                }
            }
        }
    }
    (16384, 16.0, "16.0 GB".to_string())
}

impl Default for AppControllerRust {
    fn default() -> Self {
        let wallpaper_json = crate::wallpaper::scheme_json().unwrap_or_default();
        let (ram_mb, ram_gb, ram_display) = detect_system_ram();
        Self {
            status: QString::from("ready"),
            error: QString::from(""),
            current_page: QString::from("home"),
            highlight_target: QString::from(""),
            system_accent: QString::from(""),
            system_dark: true,
            reduce_motion: false,
            power_saver: false,
            current_device: 0,
            ringing_from: QString::from(""),
            version: QString::from(env!("CARGO_PKG_VERSION")),
            notifications_paused: false,
            toasts_enabled: true,
            has_devices: false,
            command_palette_open: false,
            command_palette_results: QString::from("[]"),
            command_palette_open_ms: 0.0,
            pc_mirror_active: false,
            pc_mirror_device_name: QString::from(""),
            remote_prompt_device_id: QString::from(""),
            remote_prompt_device_name: QString::from(""),
            pc_mirror_prompt_device_id: QString::from(""),
            pc_mirror_prompt_device_name: QString::from(""),
            continuity_paste_prompt_visible: false,
            continuity_paste_prompt_title: QString::from(""),
            continuity_paste_prompt_body: QString::from(""),
            pending_dial: QString::from(""),
            doctor_busy: false,
            localsend_enabled: false,
            localsend_peers_json: QString::from("[]"),
            caps_revision: 0,
            toggles_revision: 0,
            phone_toggles_revision: 0,
            active_instance_name: QString::from("1.21.4 Fabric"),
            active_instance_version: QString::from("1.21.4"),
            active_instance_loader: QString::from("Fabric"),
            is_launching: false,
            running_instance_id: QString::from(""),
            launch_status: QString::from("Ready to play"),
            launch_progress: 0.0,
            wallpaper_colors: QString::from(wallpaper_json.as_str()),
            active_account_name: QString::from("Steve"),
            active_account_avatar: QString::from("https://minotar.net/helm/Steve/64.png"),
            active_account_kind: QString::from("offline"),
            auth_status: QString::from("idle"),
            accounts_json: QString::from("[]"),
            device_auth_user_code: QString::from(""),
            device_auth_url: QString::from(""),
            device_auth_pending: false,
            device_auth_error: QString::from(""),
            device_total_ram_mb: ram_mb,
            device_total_ram_gb: ram_gb,
            device_total_ram_display: QString::from(ram_display.as_str()),
            instances_json: QString::from("[]"),
            instance_count: 0,
            active_instance_id: QString::from(""),
            active_instance_icon: QString::from(""),
            instance_icon_revision: 0,
            symbols_json: QString::from(crate::instance::icon::symbols_catalog_json().as_str()),
            icon_presets_json: QString::from(crate::instance::icon::presets_catalog_json().as_str()),
            available_mc_versions_json: QString::from("[]"),
            available_fabric_loaders_json: QString::from("[]"),
            wallpapers_json: QString::from(crate::wallpaper::wallpapers_catalog_json().as_str()),
        }
    }
}

#[derive(serde::Serialize)]
struct AccountViewModel {
    id: String,
    username: String,
    kind: String,
    avatar: String,
    is_active: bool,
}

fn build_accounts_json() -> String {
    let auth = crate::auth::global_auth_service();
    let runtime = crate::auth::runtime();
    let accounts = runtime.block_on(auth.list_accounts());
    let default_acc = runtime.block_on(auth.default_account());
    let default_id = default_acc.as_ref().map(|a| a.id);

    let view_models: Vec<AccountViewModel> = accounts
        .into_iter()
        .map(|acc| {
            let is_active = Some(acc.id) == default_id;
            let kind = match acc.kind {
                crate::auth::data::AccountKind::Microsoft => "microsoft",
                crate::auth::data::AccountKind::Offline => "offline",
            };
            let avatar = acc.avatar_url();
            AccountViewModel {
                id: acc.id.to_string(),
                username: acc.username,
                kind: kind.to_string(),
                avatar,
                is_active,
            }
        })
        .collect();

    serde_json::to_string(&view_models).unwrap_or_else(|_| "[]".to_string())
}

impl cxx_qt::Initialize for qobject::AppController {
    fn initialize(mut self: Pin<&mut Self>) {
        if self.wallpaper_colors().is_empty() {
            if let Some(json) = crate::wallpaper::scheme_json() {
                self.as_mut().set_wallpaper_colors(QString::from(json.as_str()));
            }
        }
        self.as_mut().refresh_accounts();
        self.as_mut().refresh_instances();
        self.as_mut().fetch_mc_versions();
    }
}

fn running_pids() -> &'static std::sync::Mutex<std::collections::HashMap<String, u32>> {
    static MAP: std::sync::OnceLock<std::sync::Mutex<std::collections::HashMap<String, u32>>> =
        std::sync::OnceLock::new();
    MAP.get_or_init(|| std::sync::Mutex::new(std::collections::HashMap::new()))
}

fn launch_tasks(
) -> &'static std::sync::Mutex<std::collections::HashMap<String, tokio::task::AbortHandle>> {
    static MAP: std::sync::OnceLock<
        std::sync::Mutex<std::collections::HashMap<String, tokio::task::AbortHandle>>,
    > = std::sync::OnceLock::new();
    MAP.get_or_init(|| std::sync::Mutex::new(std::collections::HashMap::new()))
}

impl qobject::AppController {
    pub fn clear_highlight(mut self: Pin<&mut Self>) {
        self.as_mut().set_highlight_target(QString::from(""));
    }

    pub fn trigger_highlight(mut self: Pin<&mut Self>, target: &QString) {
        self.as_mut().set_highlight_target(target.clone());
    }

    pub fn open_command_palette(mut self: Pin<&mut Self>) {
        self.as_mut().set_command_palette_open(true);
    }

    pub fn close_command_palette(mut self: Pin<&mut Self>) {
        self.as_mut().set_command_palette_open(false);
    }

    pub fn note_command_palette_shown(self: Pin<&mut Self>) {}

    pub fn search_command_palette(self: Pin<&mut Self>, _query: &QString) {}

    pub fn run_command_palette(self: Pin<&mut Self>, _id: &QString) {}

    pub fn run_doctor(self: Pin<&mut Self>) {
        tracing::info!("Diagnostics requested");
    }

    pub fn sync_now(self: Pin<&mut Self>) {
        tracing::info!("Sync requested");
    }

    pub fn refresh_toasts_enabled(self: Pin<&mut Self>) {}

    pub fn stop_pc_mirror(self: Pin<&mut Self>) {}

    pub fn stop_ringing(self: Pin<&mut Self>) {}

    pub fn dismiss_remote_prompt(self: Pin<&mut Self>) {}

    pub fn allow_remote_input(self: Pin<&mut Self>, _id: &QString) {}

    pub fn dismiss_pc_mirror_prompt(self: Pin<&mut Self>) {}

    pub fn allow_pc_mirror_once(self: Pin<&mut Self>, _id: &QString) {}

    pub fn allow_pc_mirror_device(self: Pin<&mut Self>, _id: &QString) {}

    pub fn dismiss_continuity_paste(self: Pin<&mut Self>) {}

    pub fn confirm_continuity_paste(self: Pin<&mut Self>) {}

    pub fn run_clip_suggestion(self: Pin<&mut Self>) {}

    pub fn launch_game(mut self: Pin<&mut Self>) {
        tracing::info!("Launch game requested!");
        self.as_mut().set_is_launching(true);
        self.as_mut().set_launch_status(QString::from("Launching Minecraft..."));
        self.as_mut().set_launch_progress(1.0);
    }

    pub fn refresh_accounts(mut self: Pin<&mut Self>) {
        let json = build_accounts_json();
        self.as_mut().set_accounts_json(QString::from(json.as_str()));

        let auth = crate::auth::global_auth_service();
        let runtime = crate::auth::runtime();
        if let Some(default_acc) = runtime.block_on(auth.default_account()) {
            self.as_mut().set_active_account_name(QString::from(default_acc.username.as_str()));
            self.as_mut().set_active_account_avatar(QString::from(default_acc.avatar_url().as_str()));
            let kind_str = match default_acc.kind {
                crate::auth::data::AccountKind::Microsoft => "microsoft",
                crate::auth::data::AccountKind::Offline => "offline",
            };
            self.as_mut().set_active_account_kind(QString::from(kind_str));
        }
    }

    pub fn add_offline_account(mut self: Pin<&mut Self>, username: QString) {
        let name_str = username.to_string();
        let clean = name_str.trim();
        if !clean.is_empty() {
            let auth = crate::auth::global_auth_service();
            let runtime = crate::auth::runtime();
            let res = runtime.block_on(auth.add_offline_account(clean.to_string()));
            match res {
                Ok(account) => {
                    self.as_mut().set_active_account_name(QString::from(account.username.as_str()));
                    self.as_mut().set_active_account_avatar(QString::from(account.avatar_url().as_str()));
                    self.as_mut().set_active_account_kind(QString::from("offline"));
                    self.as_mut().refresh_accounts();
                    self.as_mut().toast(QString::from(format!("Offline profile \"{}\" saved", account.username).as_str()));
                }
                Err(err) => {
                    tracing::warn!("Failed to create offline account: {err}");
                    self.as_mut().toast(QString::from(format!("Error: {err}").as_str()));
                }
            }
        }
    }

    pub fn select_account(mut self: Pin<&mut Self>, id: QString) {
        let id_str = id.to_string();
        if let Ok(uuid) = uuid::Uuid::parse_str(&id_str) {
            let auth = crate::auth::global_auth_service();
            let runtime = crate::auth::runtime();
            let _ = runtime.block_on(auth.set_default_account(Some(uuid)));
            self.as_mut().refresh_accounts();
        }
    }

    pub fn remove_account(mut self: Pin<&mut Self>, id: QString) {
        let id_str = id.to_string();
        if let Ok(uuid) = uuid::Uuid::parse_str(&id_str) {
            let auth = crate::auth::global_auth_service();
            let runtime = crate::auth::runtime();
            let _ = runtime.block_on(auth.remove_account(uuid));
            self.as_mut().refresh_accounts();
        }
    }

    pub fn login_microsoft(mut self: Pin<&mut Self>) -> QString {
        let auth = crate::auth::global_auth_service();
        let runtime = crate::auth::runtime();
        let flow_res = runtime.block_on(auth.begin_login());

        match flow_res {
            Ok(session) => {
                let browser_url = session.browser.auth_url.clone();
                let code = session.device.user_code.clone();
                let device_url = session.device.verification_uri.clone();
                self.as_mut().set_device_auth_user_code(QString::from(code.as_str()));
                self.as_mut().set_device_auth_url(QString::from(device_url.as_str()));
                self.as_mut().set_device_auth_pending(true);
                self.as_mut().set_device_auth_error(QString::from(""));
                self.as_mut().set_auth_status(QString::from(
                    "Waiting for sign-in in browser or via code...",
                ));

                let qt_thread = self.qt_thread();
                let auth_service = auth.clone();
                runtime.spawn(async move {
                    let progress_qt = qt_thread.clone();
                    let result = auth_service
                        .finish_login(move |step_label, _current, _total| {
                            let label = step_label.to_string();
                            let _ = progress_qt.queue(move |mut app| {
                                app.as_mut().set_auth_status(QString::from(label.as_str()));
                            });
                        })
                        .await;

                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().set_device_auth_pending(false);
                        match result {
                            Ok(account) => {
                                app.as_mut().set_active_account_name(QString::from(account.username.as_str()));
                                app.as_mut().set_active_account_avatar(QString::from(account.avatar_url().as_str()));
                                app.as_mut().set_active_account_kind(QString::from("microsoft"));
                                app.as_mut().set_auth_status(QString::from("Signed in"));
                                app.as_mut().refresh_accounts();
                                app.as_mut().toast(QString::from(
                                    format!("Signed in as {}", account.username).as_str(),
                                ));
                            }
                            Err(err) => {
                                tracing::warn!("Microsoft authentication error: {err}");
                                app.as_mut().set_device_auth_error(QString::from(err.to_string().as_str()));
                                app.as_mut().set_auth_status(QString::from(err.to_string().as_str()));
                            }
                        }
                    });
                });

                // Return the direct browser OAuth URL so the browser opens directly to Microsoft login!
                QString::from(browser_url.as_str())
            }
            Err(err) => {
                let err_msg = err.to_string();
                self.as_mut().set_device_auth_error(QString::from(err_msg.as_str()));
                self.as_mut().set_auth_status(QString::from(err_msg.as_str()));
                QString::from("https://microsoft.com/link")
            }
        }
    }

    pub fn cancel_microsoft_login(mut self: Pin<&mut Self>) {
        let auth = crate::auth::global_auth_service();
        let runtime = crate::auth::runtime();
        runtime.block_on(auth.cancel_login());
        self.as_mut().set_device_auth_pending(false);
        self.as_mut().set_auth_status(QString::from("idle"));
    }

    pub fn refresh_wallpaper_colors(mut self: Pin<&mut Self>) {
        if let Some(json) = crate::wallpaper::scheme_json() {
            self.as_mut().set_wallpaper_colors(QString::from(json.as_str()));
        }
    }

    pub fn copy_to_clipboard(self: Pin<&mut Self>, text: &QString) {
        let s = text.to_string();
        crate::bridge::native::ffi::copy_text_to_clipboard(&s);
    }

    pub fn copy_image_to_clipboard(self: Pin<&mut Self>, file_path: &QString) -> bool {
        let p = file_path.to_string();
        crate::bridge::native::ffi::copy_image_file_to_clipboard(&p)
    }

    pub fn refresh_instances(mut self: Pin<&mut Self>) {
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let instances = runtime.block_on(instance_svc.list_instances());
        let count = instances.len() as i32;
        let json_str = runtime.block_on(instance_svc.instances_json());

        self.as_mut().set_instance_count(count);
        self.as_mut().set_instances_json(QString::from(json_str.as_str()));

        // If no active instance selected or if current active was deleted, select first if available
        let current_id = self.active_instance_id().to_string();
        if let Some(first) = instances.first() {
            if current_id.is_empty() || !instances.iter().any(|i| i.id == current_id) {
                self.as_mut().set_active_instance_id(QString::from(first.id.as_str()));
                self.as_mut().set_active_instance_name(QString::from(first.name.as_str()));
                self.as_mut().set_active_instance_version(QString::from(first.mc_version.as_str()));
                self.as_mut().set_active_instance_loader(QString::from(first.loader.display_name()));
                let icon_path = first.icon_path.as_deref().unwrap_or("");
                self.as_mut().set_active_instance_icon(QString::from(icon_path));
            }
        } else {
            self.as_mut().set_active_instance_id(QString::from(""));
            self.as_mut().set_active_instance_name(QString::from(""));
            self.as_mut().set_active_instance_version(QString::from(""));
            self.as_mut().set_active_instance_loader(QString::from(""));
            self.as_mut().set_active_instance_icon(QString::from(""));
        }
    }

    pub fn select_instance(mut self: Pin<&mut Self>, id: &QString) {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        if let Some(inst) = runtime.block_on(instance_svc.get_instance(&id_str)) {
            self.as_mut().set_active_instance_id(QString::from(inst.id.as_str()));
            self.as_mut().set_active_instance_name(QString::from(inst.name.as_str()));
            self.as_mut().set_active_instance_version(QString::from(inst.mc_version.as_str()));
            self.as_mut().set_active_instance_loader(QString::from(inst.loader.display_name()));
            let icon_path = inst.icon_path.as_deref().unwrap_or("");
            self.as_mut().set_active_instance_icon(QString::from(icon_path));
        }
    }

    pub fn create_instance(
        mut self: Pin<&mut Self>,
        name: &QString,
        mc_version: &QString,
        loader: &QString,
        loader_version: &QString,
        symbol: &QString,
        bg_type: &QString,
        color1: &QString,
        color2: &QString,
    ) -> QString {
        let name_str = name.to_string();
        let mc_ver_str = mc_version.to_string();
        let loader_str = loader.to_string();
        let loader_ver_str = loader_version.to_string();
        let symbol_str = symbol.to_string();
        let bg_type_str = bg_type.to_string();
        let color1_str = color1.to_string();
        let color2_str = color2.to_string();

        let loader_type = crate::instance::LoaderType::parse(&loader_str);
        let loader_ver_opt = if loader_ver_str.trim().is_empty() {
            None
        } else {
            Some(loader_ver_str.trim().to_string())
        };

        let background = if bg_type_str == "solid" || bg_type_str == "color" {
            crate::instance::IconBackground::Color {
                color: if color1_str.is_empty() { "#18181B".into() } else { color1_str },
            }
        } else {
            crate::instance::IconBackground::LinearGradient {
                top_color: if color1_str.is_empty() { "#FF7E47".into() } else { color1_str },
                bottom_color: if color2_str.is_empty() { "#631F00".into() } else { color2_str },
            }
        };

        let icon_config = crate::instance::IconConfig {
            background,
            symbol: if symbol_str.is_empty() { "grass-block".into() } else { symbol_str },
        };

        let params = crate::instance::CreateInstanceParams {
            name: name_str,
            mc_version: mc_ver_str,
            loader: loader_type,
            loader_version: loader_ver_opt,
            icon_config: Some(icon_config),
            ram_mb: None,
        };

        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.create_instance(params)) {
            Ok(inst) => {
                self.as_mut().refresh_instances();
                self.as_mut().select_instance(&QString::from(inst.id.as_str()));
                self.as_mut().toast(QString::from(format!("Created \"{}\"", inst.name).as_str()));
                QString::from(inst.id.as_str())
            }
            Err(err) => {
                tracing::warn!("Failed to create instance: {err}");
                self.as_mut().toast(QString::from(format!("Error: {err}").as_str()));
                QString::from("")
            }
        }
    }

    pub fn delete_instance(mut self: Pin<&mut Self>, id: &QString) -> bool {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.delete_instance(&id_str)) {
            Ok(()) => {
                self.as_mut().refresh_instances();
                self.as_mut().toast(QString::from("Instance deleted"));
                true
            }
            Err(err) => {
                tracing::warn!("Failed to delete instance: {err}");
                self.as_mut().toast(QString::from(format!("Error: {err}").as_str()));
                false
            }
        }
    }

    pub fn duplicate_instance(mut self: Pin<&mut Self>, id: &QString) -> bool {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.duplicate_instance(&id_str)) {
            Ok(copy) => {
                self.as_mut().refresh_instances();
                self.as_mut().toast(QString::from(format!("Duplicated as \"{}\"", copy.name).as_str()));
                true
            }
            Err(err) => {
                tracing::warn!("Failed to duplicate instance: {err}");
                self.as_mut().toast(QString::from(format!("Error: {err}").as_str()));
                false
            }
        }
    }

    pub fn toggle_instance_favorite(mut self: Pin<&mut Self>, id: &QString) -> bool {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.toggle_favorite(&id_str)) {
            Ok(fav) => {
                self.as_mut().refresh_instances();
                let msg = if fav { "Added to favorites" } else { "Removed from favorites" };
                self.as_mut().toast(QString::from(msg));
                true
            }
            Err(err) => {
                tracing::warn!("Failed to toggle favorite: {err}");
                false
            }
        }
    }

    pub fn launch_instance(mut self: Pin<&mut Self>, id: &QString) -> bool {
        let id_str = id.to_string();
        self.as_mut().select_instance(id);
        let instance_svc = crate::instance::global_instance_service().clone();
        let auth_svc = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let now = chrono::Local::now().format("%H:%M:%S");

        let Some(inst) = runtime.block_on(instance_svc.get_instance(&id_str)) else {
            self.as_mut().set_launch_status(QString::from("Instance not found"));
            self.as_mut().toast(QString::from("Instance not found"));
            return false;
        };

        let Some(raw_account) = runtime.block_on(auth_svc.default_account()) else {
            let msg = "No Minecraft account selected. Add a Microsoft or Offline account first.";
            runtime.block_on(instance_svc.append_live_log(
                &id_str,
                format!("[{now}] [Hive/ERROR]: {msg}"),
            ));
            self.as_mut().set_launch_status(QString::from(msg));
            self.as_mut().toast(QString::from(msg));
            return false;
        };
        let account = runtime.block_on(auth_svc.ensure_fresh_account(raw_account));

        let loader_label = match inst.loader_version.as_deref() {
            Some(v) if !v.is_empty() => format!("{} {}", inst.loader.display_name(), v),
            _ => inst.loader.display_name().to_string(),
        };
        let global_ram = crate::bridge::prefs::load_persisted_prefs()
            .allocated_ram_mb
            .max(512) as u32;
        let ram = if inst.override_java_memory {
            inst.ram_mb.unwrap_or(global_ram)
        } else {
            global_ram
        };
        runtime.block_on(async {
            instance_svc.append_live_log(
                &id_str,
                format!(
                    "[{now}] [Hive/INFO]: Preparing launch for '{}' (Minecraft {} • {})",
                    inst.name, inst.mc_version, loader_label
                ),
            ).await;
            instance_svc.append_live_log(
                &id_str,
                format!(
                    "[{now}] [Hive/INFO]: Account: {} • Memory: {} MB",
                    account.username, ram
                ),
            ).await;
        });

        self.as_mut().set_is_launching(true);
        self.as_mut().set_launch_status(QString::from(format!("Preparing {}...", inst.name).as_str()));
        self.as_mut().set_launch_progress(0.02);

        let qt_thread = self.qt_thread();
        let inst_name = inst.name.clone();
        let task_id = id_str.clone();
        // Cancel any previous in-flight launch task for the same instance
        if let Some(prev) = launch_tasks().lock().unwrap().remove(&id_str) {
            prev.abort();
        }
        let join_handle = runtime.spawn(async move {
            let qt_prog = qt_thread.clone();
            let on_progress = std::sync::Arc::new(move |prog: f32, status: String| {
                let _ = qt_prog.queue(move |mut app| {
                    app.as_mut().set_launch_progress(prog);
                    app.as_mut().set_launch_status(QString::from(status.as_str()));
                });
            });
            match crate::instance::launch::launch_instance_process(&inst, &account, &instance_svc, on_progress).await {
                Ok(mut child) => {
                    launch_tasks().lock().unwrap().remove(&id_str);
                    if let Some(pid) = child.id() {
                        running_pids().lock().unwrap().insert(id_str.clone(), pid);
                    }
                    crate::discord::set_playing(
                        &inst_name,
                        &inst.mc_version,
                        inst.loader.display_name(),
                    );
                    let _ = instance_svc.mark_played(&id_str).await;
                    let qt_ok = qt_thread.clone();
                    let name_ok = inst_name.clone();
                    let id_running = id_str.clone();
                    let _ = qt_ok.queue(move |mut app| {
                        app.as_mut().set_is_launching(false);
                        app.as_mut().set_running_instance_id(QString::from(id_running.as_str()));
                        app.as_mut().set_launch_progress(1.0);
                        app.as_mut().set_launch_status(QString::from(format!("Running {}", name_ok).as_str()));
                        app.as_mut().refresh_instances();
                    });

                    // Wait for game exit and log status
                    match child.wait().await {
                        Ok(status) => {
                            let ts = chrono::Local::now().format("%H:%M:%S");
                            instance_svc
                                .append_live_log(
                                    &id_str,
                                    format!("[{ts}] [Hive/INFO]: Game exited with status: {status}"),
                                )
                                .await;
                        }
                        Err(err) => {
                            let ts = chrono::Local::now().format("%H:%M:%S");
                            instance_svc
                                .append_live_log(
                                    &id_str,
                                    format!("[{ts}] [Hive/ERROR]: Process wait error: {err}"),
                                )
                                .await;
                        }
                    }
                    running_pids().lock().unwrap().remove(&id_str);
                    crate::discord::set_idle();
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().set_running_instance_id(QString::from(""));
                        app.as_mut().set_launch_status(QString::from(""));
                        app.as_mut().set_launch_progress(0.0);
                    });
                }
                Err(err) => {
                    let err_msg = format!("Launch failed: {err}");
                    launch_tasks().lock().unwrap().remove(&id_str);
                    let ts = chrono::Local::now().format("%H:%M:%S");
                    instance_svc
                        .append_live_log(&id_str, format!("[{ts}] [Hive/ERROR]: {err_msg}"))
                        .await;
                    tracing::error!("{err_msg}");
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().set_is_launching(false);
                        app.as_mut().set_launch_progress(0.0);
                        app.as_mut().set_launch_status(QString::from(err_msg.as_str()));
                        app.as_mut().toast(QString::from(err_msg.as_str()));
                    });
                }
            }
        });
        launch_tasks()
            .lock()
            .unwrap()
            .insert(task_id, join_handle.abort_handle());
        true
    }

    pub fn stop_instance(mut self: Pin<&mut Self>, id: &QString) {
        let id_str = id.to_string();
        let aborted_launch = if let Some(handle) = launch_tasks().lock().unwrap().remove(&id_str) {
            handle.abort();
            true
        } else {
            // Also allow killing the active launching task if an empty id is passed
            let mut tasks = launch_tasks().lock().unwrap();
            let had_any = !tasks.is_empty();
            for (_, handle) in tasks.drain() {
                handle.abort();
            }
            had_any
        };
        let pid_opt = running_pids().lock().unwrap().remove(&id_str);
        if let Some(pid) = pid_opt {
            #[cfg(windows)]
            {
                let _ = std::process::Command::new("taskkill")
                    .args(["/PID", &pid.to_string(), "/F"])
                    .spawn();
            }
            #[cfg(not(windows))]
            {
                let _ = std::process::Command::new("kill")
                    .args(["-TERM", &pid.to_string()])
                    .spawn();
            }
        }
        if aborted_launch {
            let instance_svc = crate::instance::global_instance_service().clone();
            let log_id = id_str.clone();
            let runtime = crate::auth::runtime();
            let ts = chrono::Local::now().format("%H:%M:%S");
            runtime.spawn(async move {
                instance_svc
                    .append_live_log(&log_id, format!("[{ts}] [Hive/WARN]: Launch cancelled by user."))
                    .await;
            });
            self.as_mut().set_is_launching(false);
            self.as_mut().set_launch_status(QString::from("Launch cancelled"));
            self.as_mut().set_launch_progress(0.0);
            crate::discord::set_idle();
        }
        if self.running_instance_id.to_string() == id_str {
            self.as_mut().set_running_instance_id(QString::from(""));
            self.as_mut().set_launch_status(QString::from(""));
            self.as_mut().set_launch_progress(0.0);
            crate::discord::set_idle();
        }
    }

    pub fn set_discord_rpc_enabled(self: Pin<&mut Self>, enabled: bool) {
        crate::discord::set_enabled(enabled);
    }

    pub fn open_instance_folder(self: Pin<&mut Self>, id: &QString) {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let root = runtime.block_on(instance_svc.get_instances_dir());
        let path = if id_str.is_empty() {
            root
        } else {
            root.join(id_str)
        };
        let _ = std::process::Command::new("xdg-open")
            .arg(&path)
            .spawn();
    }

    pub fn open_instance_subfolder(self: Pin<&mut Self>, id: &QString, subfolder: &QString) {
        let id_str = id.to_string();
        let sub_str = subfolder.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let root = runtime.block_on(instance_svc.get_instances_dir());
        let path = root.join(&id_str).join("minecraft").join(&sub_str);
        let _ = std::fs::create_dir_all(&path);
        let _ = std::process::Command::new("xdg-open")
            .arg(&path)
            .spawn();
    }

    pub fn get_instance_mods(self: Pin<&mut Self>, id: &QString) -> QString {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let mods = runtime.block_on(instance_svc.list_mods(&id_str));
        let json = serde_json::to_string(&mods).unwrap_or_else(|_| "[]".into());
        QString::from(json.as_str())
    }

    pub fn toggle_instance_mod(self: Pin<&mut Self>, id: &QString, filename: &QString) -> bool {
        let id_str = id.to_string();
        let file_str = filename.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        runtime.block_on(instance_svc.toggle_mod(&id_str, &file_str)).unwrap_or(false)
    }

    pub fn get_instance_content(self: Pin<&mut Self>, id: &QString) -> QString {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let items = runtime.block_on(instance_svc.list_content(&id_str));
        let json = serde_json::to_string(&items).unwrap_or_else(|_| "[]".into());
        QString::from(json.as_str())
    }

    pub fn get_instance_content_fingerprint(self: Pin<&mut Self>, id: &QString) -> QString {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let fp = runtime.block_on(instance_svc.content_fingerprint(&id_str));
        QString::from(fp.as_str())
    }

    pub fn toggle_instance_content(
        mut self: Pin<&mut Self>,
        id: &QString,
        subfolder: &QString,
        filename: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let sub_str = subfolder.to_string();
        let file_str = filename.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.toggle_content(&id_str, &sub_str, &file_str)) {
            Ok(now_enabled) => now_enabled,
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                false
            }
        }
    }

    pub fn toggle_instance_content_json(
        mut self: Pin<&mut Self>,
        id: &QString,
        subfolder: &QString,
        filename: &QString,
    ) -> QString {
        let id_str = id.to_string();
        let sub_str = subfolder.to_string();
        let file_str = filename.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.toggle_content_detailed(&id_str, &sub_str, &file_str)) {
            Ok((now_enabled, new_filename)) => {
                let fp = runtime.block_on(instance_svc.content_fingerprint(&id_str));
                let payload = serde_json::json!({
                    "ok": true,
                    "enabled": now_enabled,
                    "new_filename": new_filename,
                    "fingerprint": fp,
                });
                QString::from(payload.to_string().as_str())
            }
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                QString::from("{\"ok\":false}")
            }
        }
    }

    pub fn delete_instance_content(
        mut self: Pin<&mut Self>,
        id: &QString,
        subfolder: &QString,
        filename: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let sub_str = subfolder.to_string();
        let file_str = filename.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.delete_content(&id_str, &sub_str, &file_str)) {
            Ok(()) => true,
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                false
            }
        }
    }

    pub fn get_instance_files(self: Pin<&mut Self>, id: &QString, rel_path: &QString) -> QString {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let files = runtime.block_on(instance_svc.list_instance_files(&id_str, &path_str));
        let json = serde_json::to_string(&files).unwrap_or_else(|_| "[]".into());
        QString::from(json.as_str())
    }

    pub fn get_instance_files_fingerprint(self: Pin<&mut Self>, id: &QString, rel_path: &QString) -> QString {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let fp = runtime.block_on(instance_svc.files_fingerprint(&id_str, &path_str));
        QString::from(fp.as_str())
    }

    pub fn create_instance_folder(
        mut self: Pin<&mut Self>,
        id: &QString,
        rel_path: &QString,
        folder_name: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let name_str = folder_name.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.create_instance_dir(&id_str, &path_str, &name_str)) {
            Ok(()) => true,
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                false
            }
        }
    }

    pub fn create_instance_file(
        mut self: Pin<&mut Self>,
        id: &QString,
        rel_path: &QString,
        file_name: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let name_str = file_name.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.create_instance_file(&id_str, &path_str, &name_str)) {
            Ok(()) => true,
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                false
            }
        }
    }

    pub fn rename_instance_file(
        mut self: Pin<&mut Self>,
        id: &QString,
        rel_path: &QString,
        new_name: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let name_str = new_name.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.rename_instance_path(&id_str, &path_str, &name_str)) {
            Ok(()) => true,
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                false
            }
        }
    }

    pub fn delete_instance_file(
        mut self: Pin<&mut Self>,
        id: &QString,
        rel_path: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.delete_instance_path(&id_str, &path_str)) {
            Ok(()) => true,
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                false
            }
        }
    }

    pub fn read_instance_text_file(
        mut self: Pin<&mut Self>,
        id: &QString,
        rel_path: &QString,
    ) -> QString {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.read_instance_text_file(&id_str, &path_str)) {
            Ok(text) => QString::from(text.as_str()),
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                QString::from("")
            }
        }
    }

    pub fn write_instance_text_file(
        mut self: Pin<&mut Self>,
        id: &QString,
        rel_path: &QString,
        content: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let content_str = content.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.write_instance_text_file(&id_str, &path_str, &content_str)) {
            Ok(()) => {
                self.as_mut().toast(QString::from("File saved"));
                true
            }
            Err(e) => {
                self.as_mut().toast(QString::from(e.as_str()));
                false
            }
        }
    }

    pub fn open_instance_path(self: Pin<&mut Self>, id: &QString, rel_path: &QString) {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        if let Ok(target) = runtime.block_on(instance_svc.resolve_instance_path(&id_str, &path_str)) {
            let _ = std::process::Command::new("xdg-open")
                .arg(target.to_string_lossy().to_string())
                .spawn();
        }
    }

    pub fn get_instance_file_abs_path(self: Pin<&mut Self>, id: &QString, rel_path: &QString) -> QString {
        let id_str = id.to_string();
        let path_str = rel_path.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.resolve_instance_path(&id_str, &path_str)) {
            Ok(target) => QString::from(target.to_string_lossy().as_ref()),
            Err(_) => QString::from(""),
        }
    }

    pub fn get_instance_screenshots(self: Pin<&mut Self>, id: &QString) -> QString {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let list = runtime.block_on(instance_svc.list_screenshots(&id_str));
        let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".into());
        QString::from(json.as_str())
    }

    pub fn get_instance_worlds(self: Pin<&mut Self>, id: &QString) -> QString {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let list = runtime.block_on(instance_svc.list_worlds(&id_str));
        let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".into());
        QString::from(json.as_str())
    }

    pub fn get_instance_log(self: Pin<&mut Self>, id: &QString) -> QString {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let log = runtime.block_on(instance_svc.read_latest_log(&id_str));
        QString::from(log.as_str())
    }

    pub fn get_instance_logs_list(self: Pin<&mut Self>, id: &QString) -> QString {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let list = runtime.block_on(instance_svc.list_instance_logs(&id_str));
        let json = serde_json::to_string(&list).unwrap_or_else(|_| "[\"Live Log\"]".into());
        QString::from(json.as_str())
    }

    pub fn get_instance_log_file_content(
        self: Pin<&mut Self>,
        id: &QString,
        filename: &QString,
    ) -> QString {
        let id_str = id.to_string();
        let file_str = filename.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        let content = runtime.block_on(instance_svc.read_instance_log_file(&id_str, &file_str));
        QString::from(content.as_str())
    }

    pub fn clear_instance_live_log(self: Pin<&mut Self>, id: &QString) {
        let id_str = id.to_string();
        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        runtime.block_on(instance_svc.clear_live_log(&id_str));
    }

    pub fn upload_to_mclogs(self: Pin<&mut Self>, content: &QString) {
        let text = content.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let res: Result<String, String> = async {
                if text.trim().is_empty() {
                    return Err("Log is empty".to_string());
                }
                let client = reqwest::Client::new();
                let resp = client
                    .post("https://api.mclo.gs/1/log")
                    .json(&serde_json::json!({
                        "content": text,
                        "source": "Hive Launcher"
                    }))
                    .send()
                    .await
                    .map_err(|e| format!("Network error: {}", e))?;

                let body: serde_json::Value = resp
                    .json()
                    .await
                    .map_err(|e| format!("Invalid response: {}", e))?;

                if body["success"].as_bool() == Some(true) {
                    if let Some(url) = body["url"].as_str() {
                        return Ok(url.to_string());
                    }
                }
                let err = body["error"].as_str().unwrap_or("Upload failed");
                Err(err.to_string())
            }.await;

            let _ = qt_thread.queue(move |mut app| {
                match res {
                    Ok(url) => {
                        app.as_mut().mclogs_upload_finished(true, QString::from(url.as_str()));
                    }
                    Err(err) => {
                        app.as_mut().mclogs_upload_finished(false, QString::from(err.as_str()));
                    }
                }
            });
        });
    }

    pub fn update_instance_settings(
        mut self: Pin<&mut Self>,
        id: &QString,
        name: &QString,
        ram_mb: i32,
        java_path: &QString,
        jvm_args: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let name_str = name.to_string();
        let jp_str = java_path.to_string();
        let jvm_str = jvm_args.to_string();
        let ram_opt = if ram_mb > 512 { Some(ram_mb as u32) } else { None };

        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.update_instance_settings(
            &id_str,
            if name_str.trim().is_empty() { None } else { Some(name_str) },
            ram_opt,
            if jp_str.trim().is_empty() { None } else { Some(jp_str) },
            if jvm_str.trim().is_empty() { None } else { Some(jvm_str) },
        )) {
            Ok(_inst) => {
                self.as_mut().refresh_instances();
                self.as_mut().toast(QString::from("Settings saved"));
                true
            }
            Err(e) => {
                tracing::warn!("Failed to update settings: {e}");
                self.as_mut().toast(QString::from(format!("Error: {e}").as_str()));
                false
            }
        }
    }

    #[allow(clippy::too_many_arguments)]
    pub fn update_instance_settings_full(
        mut self: Pin<&mut Self>,
        id: &QString,
        name: &QString,
        author: &QString,
        override_java_memory: bool,
        ram_mb: i32,
        java_path: &QString,
        jvm_args: &QString,
        override_window: bool,
        force_fullscreen: bool,
        game_width: i32,
        game_height: i32,
        override_hooks: bool,
        wrapper_cmd: &QString,
        pre_launch_cmd: &QString,
        post_exit_cmd: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let name_str = name.to_string();
        let author_str = author.to_string();
        let jp_str = java_path.to_string();
        let jvm_str = jvm_args.to_string();
        let ram_opt = if ram_mb > 512 { Some(ram_mb as u32) } else { None };
        let gw_opt = if game_width > 0 { Some(game_width as u32) } else { None };
        let gh_opt = if game_height > 0 { Some(game_height as u32) } else { None };
        let wrapper_str = wrapper_cmd.to_string();
        let pre_str = pre_launch_cmd.to_string();
        let post_str = post_exit_cmd.to_string();

        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.update_instance_settings_full(
            &id_str,
            if name_str.trim().is_empty() { None } else { Some(name_str) },
            if author_str.trim().is_empty() { None } else { Some(author_str) },
            override_java_memory,
            ram_opt,
            if jp_str.trim().is_empty() { None } else { Some(jp_str) },
            if jvm_str.trim().is_empty() { None } else { Some(jvm_str) },
            override_window,
            Some(force_fullscreen),
            gw_opt,
            gh_opt,
            override_hooks,
            if wrapper_str.trim().is_empty() { None } else { Some(wrapper_str) },
            if pre_str.trim().is_empty() { None } else { Some(pre_str) },
            if post_str.trim().is_empty() { None } else { Some(post_str) },
        )) {
            Ok(_inst) => {
                self.as_mut().refresh_instances();
                self.as_mut().toast(QString::from("Settings saved"));
                true
            }
            Err(e) => {
                tracing::warn!("Failed to update instance settings: {e}");
                self.as_mut().toast(QString::from(format!("Error: {e}").as_str()));
                false
            }
        }
    }

    pub fn fetch_mc_versions(self: Pin<&mut Self>) {
        let instance_svc = crate::instance::global_instance_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let releases = instance_svc.versions().list_releases().await;
            let json = serde_json::to_string(&releases).unwrap_or_else(|_| "[]".into());
            let _ = qt_thread.queue(move |mut app| {
                app.as_mut().set_available_mc_versions_json(QString::from(json.as_str()));
            });
        });
    }

    pub fn fetch_fabric_loaders(self: Pin<&mut Self>, mc_version: &QString) {
        self.fetch_loaders(&QString::from("fabric"), mc_version);
    }

    pub fn fetch_loaders(self: Pin<&mut Self>, loader: &QString, mc_version: &QString) {
        let loader_str = loader.to_string();
        let mc_ver_str = mc_version.to_string();
        let instance_svc = crate::instance::global_instance_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let loaders = instance_svc.versions().list_loaders(&loader_str, &mc_ver_str).await;
            let json = serde_json::to_string(&loaders).unwrap_or_else(|_| "[]".into());
            let _ = qt_thread.queue(move |mut app| {
                app.as_mut().set_available_fabric_loaders_json(QString::from(json.as_str()));
            });
        });
    }

    pub fn update_instance_icon(
        mut self: Pin<&mut Self>,
        id: &QString,
        symbol: &QString,
        bg_type: &QString,
        color1: &QString,
        color2: &QString,
    ) -> bool {
        let id_str = id.to_string();
        let symbol_str = symbol.to_string();
        let bg_type_str = bg_type.to_string();
        let color1_str = color1.to_string();
        let color2_str = color2.to_string();

        let background = if bg_type_str == "solid" || bg_type_str == "color" {
            crate::instance::IconBackground::Color {
                color: if color1_str.is_empty() { "#18181B".into() } else { color1_str },
            }
        } else {
            crate::instance::IconBackground::LinearGradient {
                top_color: if color1_str.is_empty() { "#FF7E47".into() } else { color1_str },
                bottom_color: if color2_str.is_empty() { "#631F00".into() } else { color2_str },
            }
        };

        let icon_config = crate::instance::IconConfig {
            background,
            symbol: if symbol_str.is_empty() { "grass-block".into() } else { symbol_str },
        };

        let instance_svc = crate::instance::global_instance_service();
        let runtime = crate::auth::runtime();
        match runtime.block_on(instance_svc.update_instance_icon(&id_str, icon_config)) {
            Ok(inst) => {
                self.as_mut().refresh_instances();
                if self.active_instance_id().to_string() == inst.id {
                    let icon_path = inst.icon_path.as_deref().unwrap_or("");
                    self.as_mut().set_active_instance_icon(QString::from(icon_path));
                }
                self.as_mut().toast(QString::from("Icon updated!"));
                true
            }
            Err(err) => {
                tracing::warn!("Failed to update instance icon: {err}");
                self.as_mut().toast(QString::from(format!("Error: {err}").as_str()));
                false
            }
        }
    }

    pub fn search_content(self: Pin<&mut Self>, query_json: &QString) {
        let q_str = query_json.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let res: Result<String, String> = async {
                let query: crate::explore::types::ExploreSearchQuery =
                    serde_json::from_str(&q_str).map_err(|e| format!("Invalid search query: {}", e))?;
                let results = crate::explore::search_content(query)
                    .await
                    .map_err(|e| format!("Search error: {}", e))?;
                serde_json::to_string(&results).map_err(|e| format!("JSON serialize error: {}", e))
            }
            .await;

            let _ = qt_thread.queue(move |mut app| match res {
                Ok(json) => {
                    app.as_mut().content_search_finished(true, QString::from(json.as_str()));
                }
                Err(err) => {
                    app.as_mut().content_search_finished(false, QString::from(err.as_str()));
                }
            });
        });
    }

    pub fn fetch_project_detail(self: Pin<&mut Self>, source: &QString, project_id: &QString) {
        let s_source = source.to_string();
        let s_proj = project_id.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();

        runtime.spawn(async move {
            let res: Result<String, String> = async {
                let detail = crate::explore::get_project_detail(&s_source, &s_proj)
                    .await
                    .map_err(|e| format!("Fetch project detail error: {}", e))?;
                serde_json::to_string(&detail).map_err(|e| format!("JSON serialize error: {}", e))
            }
            .await;

            let _ = qt_thread.queue(move |mut app| match res {
                Ok(json) => {
                    app.as_mut().project_detail_fetched(true, QString::from(json.as_str()));
                }
                Err(err) => {
                    app.as_mut().project_detail_fetched(false, QString::from(err.as_str()));
                }
            });
        });
    }

    pub fn install_modpack_remote(
        self: Pin<&mut Self>,
        source: &QString,
        project_id: &QString,
        name_override: &QString,
    ) {
        let s_source = source.to_string();
        let s_proj = project_id.to_string();
        let s_name = name_override.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        let task_id = format!("mp-{}", s_proj);
        let display_title = if s_name.trim().is_empty() {
            format!("Modpack ({s_proj})")
        } else {
            s_name.trim().to_string()
        };

        let prog_thread = qt_thread.clone();
        let prog_task_id = task_id.clone();
        let prog_title = display_title.clone();
        let emit_progress = move |pct: f32, detail: &str| {
            let tid = prog_task_id.clone();
            let t = prog_title.clone();
            let d = detail.to_string();
            let _ = prog_thread.queue(move |mut app| {
                app.as_mut().download_progress(
                    QString::from(tid.as_str()),
                    QString::from(t.as_str()),
                    QString::from(d.as_str()),
                    pct,
                    false,
                    false,
                );
            });
        };

        runtime.spawn(async move {
            let res: Result<String, String> = async {
                let name_opt = if s_name.trim().is_empty() { None } else { Some(s_name.as_str()) };
                let installed = crate::explore::modpack::install_modpack_from_remote(
                    &s_source,
                    &s_proj,
                    name_opt,
                    emit_progress,
                )
                .await
                .map_err(|e| format!("{e}"))?;
                serde_json::to_string(&installed).map_err(|e| format!("JSON serialize error: {e}"))
            }
            .await;

            let _ = qt_thread.queue(move |mut app| match res {
                Ok(json) => {
                    app.as_mut().refresh_instances();
                    app.as_mut().download_progress(
                        QString::from(task_id.as_str()),
                        QString::from(display_title.as_str()),
                        QString::from("Installed successfully"),
                        1.0,
                        true,
                        false,
                    );
                    app.as_mut().modpack_install_finished(true, QString::from(json.as_str()));
                    app.as_mut().toast(QString::from("Modpack installed as new instance!"));
                }
                Err(err) => {
                    app.as_mut().download_progress(
                        QString::from(task_id.as_str()),
                        QString::from(display_title.as_str()),
                        QString::from(err.as_str()),
                        1.0,
                        true,
                        true,
                    );
                    app.as_mut().modpack_install_finished(false, QString::from(err.as_str()));
                    app.as_mut().toast(QString::from(format!("Modpack install failed: {err}").as_str()));
                }
            });
        });
    }

    pub fn install_modpack_archive(
        self: Pin<&mut Self>,
        file_path: &QString,
        name_override: &QString,
    ) {
        let raw_path = file_path.to_string();
        let clean_path = raw_path
            .strip_prefix("file://")
            .unwrap_or(&raw_path)
            .to_string();
        let s_name = name_override.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        let task_id = format!("archive-{}", uuid::Uuid::new_v4());
        let display_title = if s_name.trim().is_empty() {
            std::path::Path::new(&clean_path)
                .file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or("Modpack Archive")
                .to_string()
        } else {
            s_name.trim().to_string()
        };

        let prog_thread = qt_thread.clone();
        let prog_task_id = task_id.clone();
        let prog_title = display_title.clone();
        let emit_progress = move |pct: f32, detail: &str| {
            let tid = prog_task_id.clone();
            let t = prog_title.clone();
            let d = detail.to_string();
            let _ = prog_thread.queue(move |mut app| {
                app.as_mut().download_progress(
                    QString::from(tid.as_str()),
                    QString::from(t.as_str()),
                    QString::from(d.as_str()),
                    pct,
                    false,
                    false,
                );
            });
        };

        runtime.spawn(async move {
            let res: Result<String, String> = async {
                let name_opt = if s_name.trim().is_empty() { None } else { Some(s_name.as_str()) };
                let installed = crate::explore::modpack::install_modpack_from_archive(
                    std::path::Path::new(&clean_path),
                    name_opt,
                    None,
                    Some("Local Archive"),
                    emit_progress,
                )
                .await
                .map_err(|e| format!("{e}"))?;
                serde_json::to_string(&installed).map_err(|e| format!("JSON serialize error: {e}"))
            }
            .await;

            let _ = qt_thread.queue(move |mut app| match res {
                Ok(json) => {
                    app.as_mut().refresh_instances();
                    app.as_mut().download_progress(
                        QString::from(task_id.as_str()),
                        QString::from(display_title.as_str()),
                        QString::from("Archive imported successfully"),
                        1.0,
                        true,
                        false,
                    );
                    app.as_mut().modpack_install_finished(true, QString::from(json.as_str()));
                    app.as_mut().toast(QString::from("Modpack archive imported!"));
                }
                Err(err) => {
                    app.as_mut().download_progress(
                        QString::from(task_id.as_str()),
                        QString::from(display_title.as_str()),
                        QString::from(err.as_str()),
                        1.0,
                        true,
                        true,
                    );
                    app.as_mut().modpack_install_finished(false, QString::from(err.as_str()));
                    app.as_mut().toast(QString::from(format!("Archive import failed: {err}").as_str()));
                }
            });
        });
    }

    pub fn scan_external_launchers(self: Pin<&mut Self>) -> QString {
        let found = crate::instance::importer::scan_launchers();
        let json = serde_json::to_string(&found).unwrap_or_else(|_| "[]".to_string());
        QString::from(json.as_str())
    }

    pub fn list_external_instances(self: Pin<&mut Self>, launcher_id: &QString) -> QString {
        let lid = launcher_id.to_string();
        let found = crate::instance::importer::list_launcher_instances(&lid);
        let json = serde_json::to_string(&found).unwrap_or_else(|_| "[]".to_string());
        QString::from(json.as_str())
    }

    pub fn import_external_instances(
        self: Pin<&mut Self>,
        launcher_id: &QString,
        paths_json: &QString,
    ) {
        let lid = launcher_id.to_string();
        let paths: Vec<String> = serde_json::from_str(&paths_json.to_string()).unwrap_or_default();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();

        runtime.spawn(async move {
            let summary = crate::instance::importer::import_external_instances(&lid, paths).await;
            let json = serde_json::to_string(&summary).unwrap_or_else(|_| "{}".to_string());
            let _ = qt_thread.queue(move |mut app| {
                app.as_mut().refresh_instances();
                app.as_mut().external_import_finished(summary.imported > 0, QString::from(json.as_str()));
            });
        });
    }

    pub fn delete_external_instances(self: Pin<&mut Self>, paths_json: &QString) -> QString {
        let paths: Vec<String> = serde_json::from_str(&paths_json.to_string()).unwrap_or_default();
        match crate::instance::importer::delete_external_instances(paths) {
            Ok(count) => QString::from(format!("{{\"ok\":true,\"deleted\":{count}}}").as_str()),
            Err(err) => QString::from(format!("{{\"ok\":false,\"error\":{:?}}}", err).as_str()),
        }
    }

    pub fn check_mod_updates(
        self: Pin<&mut Self>,
        instance_id: &QString,
        mc_version: &QString,
        loader: &QString,
    ) {
        let id = instance_id.to_string();
        let mc = mc_version.to_string();
        let ldr = loader.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();

        runtime.spawn(async move {
            let res = crate::explore::updates::check_instance_updates(&id, &mc, &ldr).await;
            let _ = qt_thread.queue(move |mut app| match res {
                Ok(list) => {
                    let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string());
                    app.as_mut().mod_updates_checked(true, QString::from(json.as_str()));
                }
                Err(err) => {
                    app.as_mut().mod_updates_checked(false, QString::from(format!("{err}").as_str()));
                }
            });
        });
    }

    pub fn apply_mod_update(
        self: Pin<&mut Self>,
        instance_id: &QString,
        old_filename: &QString,
        download_url: &QString,
        new_filename: &QString,
    ) {
        let id = instance_id.to_string();
        let old_f = old_filename.to_string();
        let url = download_url.to_string();
        let new_f = new_filename.to_string();
        let task_id = format!("upd-{}", new_f);
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();

        runtime.spawn(async move {
            let t_id = task_id.clone();
            let title = new_f.clone();
            let _ = qt_thread.queue(move |mut app| {
                app.as_mut().download_progress(
                    QString::from(t_id.as_str()),
                    QString::from(title.as_str()),
                    QString::from("Downloading update…"),
                    0.35,
                    false,
                    false,
                );
            });
            let res = crate::explore::updates::apply_mod_update(&id, &old_f, &url, &new_f).await;
            let _ = qt_thread.queue(move |mut app| match res {
                Ok(()) => {
                    app.as_mut().download_progress(
                        QString::from(task_id.as_str()),
                        QString::from(new_f.as_str()),
                        QString::from("Updated successfully"),
                        1.0,
                        true,
                        false,
                    );
                    app.as_mut().toast(QString::from(format!("Updated {new_f}").as_str()));
                }
                Err(err) => {
                    app.as_mut().download_progress(
                        QString::from(task_id.as_str()),
                        QString::from(new_f.as_str()),
                        QString::from(format!("{err}").as_str()),
                        1.0,
                        true,
                        true,
                    );
                    app.as_mut().toast(QString::from(format!("Update failed: {err}").as_str()));
                }
            });
        });
    }

    pub fn list_mod_versions_by_hash(
        self: Pin<&mut Self>,
        instance_id: &QString,
        filename: &QString,
        mc_version: &QString,
        loader: &QString,
    ) {
        let id = instance_id.to_string();
        let fname = filename.to_string();
        let mc = mc_version.to_string();
        let ldr = loader.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();

        runtime.spawn(async move {
            let res = crate::explore::updates::list_compatible_versions_by_hash(&id, &fname, &mc, &ldr).await;
            let _ = qt_thread.queue(move |mut app| match res {
                Ok(list) => {
                    let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string());
                    app.as_mut().mod_versions_listed(true, QString::from(json.as_str()));
                }
                Err(err) => {
                    app.as_mut().mod_versions_listed(false, QString::from(format!("{err}").as_str()));
                }
            });
        });
    }

    pub fn get_managed_javas(self: Pin<&mut Self>) -> QString {
        let list = crate::instance::java::list_managed_javas();
        let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string());
        QString::from(json.as_str())
    }

    pub fn install_managed_java(self: Pin<&mut Self>, major: i32) {
        let m = major as u32;
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let qt_prog = qt_thread.clone();
            let res = crate::instance::java::install_managed_java_with_progress(
                m,
                move |frac, done, total| {
                    let done_mb = (done as f64) / (1024.0 * 1024.0);
                    let total_mb = (total as f64) / (1024.0 * 1024.0);
                    let status = if total > 0 {
                        format!(
                            "Downloading {:.1} / {:.1} MB ({}%)",
                            done_mb,
                            total_mb,
                            (frac * 100.0).round() as u32
                        )
                    } else {
                        format!("Downloading {:.1} MB...", done_mb)
                    };
                    let _ = qt_prog.queue(move |mut app| {
                        app.as_mut()
                            .java_install_progress(major, frac, QString::from(status.as_str()));
                    });
                },
            )
            .await;
            match res {
                Ok(info) => {
                    let msg = format!("Java {} installed ({})", info.major, info.path);
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().java_install_finished(major, true, QString::from(msg.as_str()));
                        app.as_mut().toast(QString::from(format!("Installed Hive Java {}", info.major).as_str()));
                    });
                }
                Err(err) => {
                    let msg = format!("Failed to install Java {m}: {err}");
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().java_install_finished(major, false, QString::from(msg.as_str()));
                        app.as_mut().toast(QString::from(msg.as_str()));
                    });
                }
            }
        });
    }

    pub fn get_bundled_skins(self: Pin<&mut Self>) -> QString {
        let list = crate::auth::skins::bundled_modrinth_skins();
        let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string());
        QString::from(json.as_str())
    }

    pub fn fetch_profile_skins(self: Pin<&mut Self>, account_id: &QString) {
        let acc_id = account_id.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            let acc = if acc_id.is_empty() {
                auth.default_account().await
            } else {
                accounts.into_iter().find(|a| a.id.to_string() == acc_id)
            };
            let Some(raw_account) = acc else {
                let _ = qt_thread.queue(move |mut app| {
                    app.as_mut().profile_skins_loaded(QString::from("{}"));
                });
                return;
            };
            let account = auth.ensure_fresh_account(raw_account).await;
            let payload = crate::auth::skins::fetch_profile_skins(&account).await;
            let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
            let _ = qt_thread.queue(move |mut app| {
                app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
            });
        });
    }

    pub fn apply_skin(
        self: Pin<&mut Self>,
        account_id: &QString,
        texture: &QString,
        variant: &QString,
        skin_key: &QString,
    ) {
        let acc_id = account_id.to_string();
        let tex = texture.to_string();
        let var = variant.to_string();
        let key = skin_key.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            let Some(raw_account) = accounts.into_iter().find(|a| a.id.to_string() == acc_id) else {
                let _ = qt_thread.queue(move |mut app| {
                    app.as_mut().skin_action_finished(false, QString::from("Account not found"));
                });
                return;
            };
            let mut account = auth.ensure_fresh_account(raw_account).await;
            let mut apply_res = crate::auth::skins::apply_skin(&account, &tex, &var, &key).await;
            if let Err(ref e) = apply_res {
                if account.is_microsoft() && e.to_string().contains("401") {
                    if let Ok(fresh) = auth.refresh_account(account.id).await {
                        account = fresh;
                        apply_res = crate::auth::skins::apply_skin(&account, &tex, &var, &key).await;
                    }
                }
            }
            match apply_res {
                Ok(_) => {
                    let msg = if account.is_microsoft() {
                        "Skin updated on Mojang servers"
                    } else {
                        "Skin updated locally"
                    };
                    let payload = crate::auth::skins::fetch_profile_skins(&account).await;
                    let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
                        app.as_mut().skin_action_finished(true, QString::from(msg));
                        app.as_mut().toast(QString::from(msg));
                    });
                }
                Err(err) => {
                    let msg = format!("Skin update failed: {err}");
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().skin_action_finished(false, QString::from(msg.as_str()));
                        app.as_mut().toast(QString::from(msg.as_str()));
                    });
                }
            }
        });
    }

    pub fn add_custom_skin(
        self: Pin<&mut Self>,
        account_id: &QString,
        file_path: &QString,
        name: &QString,
        variant: &QString,
    ) {
        let acc_id = account_id.to_string();
        let path = file_path.to_string();
        let nm = name.to_string();
        let var = variant.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            let Some(account) = accounts.into_iter().find(|a| a.id.to_string() == acc_id) else {
                return;
            };
            match crate::auth::skins::add_custom_skin(&account, &path, &nm, &var).await {
                Ok(_) => {
                    let payload = crate::auth::skins::fetch_profile_skins(&account).await;
                    let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
                        app.as_mut().skin_action_finished(true, QString::from("Custom skin added"));
                    });
                }
                Err(err) => {
                    let msg = format!("Failed to add skin: {err}");
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().skin_action_finished(false, QString::from(msg.as_str()));
                        app.as_mut().toast(QString::from(msg.as_str()));
                    });
                }
            }
        });
    }

    pub fn remove_custom_skin(self: Pin<&mut Self>, account_id: &QString, skin_key: &QString) {
        let acc_id = account_id.to_string();
        let key = skin_key.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            if let Some(account) = accounts.into_iter().find(|a| a.id.to_string() == acc_id) {
                crate::auth::skins::remove_custom_skin(&account, &key);
                let payload = crate::auth::skins::fetch_profile_skins(&account).await;
                let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
                let _ = qt_thread.queue(move |mut app| {
                    app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
                });
            }
        });
    }

    pub fn set_official_cape(self: Pin<&mut Self>, account_id: &QString, cape_id: &QString) {
        let acc_id = account_id.to_string();
        let cid = cape_id.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            let Some(raw_account) = accounts.into_iter().find(|a| a.id.to_string() == acc_id) else {
                return;
            };
            let mut account = auth.ensure_fresh_account(raw_account).await;
            let mut cape_res = crate::auth::skins::set_official_cape(&account, &cid).await;
            if let Err(ref e) = cape_res {
                if account.is_microsoft() && e.to_string().contains("401") {
                    if let Ok(fresh) = auth.refresh_account(account.id).await {
                        account = fresh;
                        cape_res = crate::auth::skins::set_official_cape(&account, &cid).await;
                    }
                }
            }
            match cape_res {
                Ok(()) => {
                    let payload = crate::auth::skins::fetch_profile_skins(&account).await;
                    let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
                        app.as_mut().skin_action_finished(true, QString::from("Cape updated on Mojang servers"));
                    });
                }
                Err(err) => {
                    let msg = format!("Cape update failed: {err}");
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().skin_action_finished(false, QString::from(msg.as_str()));
                        app.as_mut().toast(QString::from(msg.as_str()));
                    });
                }
            }
        });
    }

    pub fn add_custom_cape(
        self: Pin<&mut Self>,
        account_id: &QString,
        file_path: &QString,
        name: &QString,
    ) {
        let acc_id = account_id.to_string();
        let path = file_path.to_string();
        let nm = name.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            let Some(account) = accounts.into_iter().find(|a| a.id.to_string() == acc_id) else {
                return;
            };
            match crate::auth::skins::add_custom_cape(&account, &path, &nm).await {
                Ok(_) => {
                    let payload = crate::auth::skins::fetch_profile_skins(&account).await;
                    let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
                        app.as_mut().skin_action_finished(true, QString::from("Custom cape added (client-side)"));
                    });
                }
                Err(err) => {
                    let msg = format!("Failed to add cape: {err}");
                    let _ = qt_thread.queue(move |mut app| {
                        app.as_mut().skin_action_finished(false, QString::from(msg.as_str()));
                        app.as_mut().toast(QString::from(msg.as_str()));
                    });
                }
            }
        });
    }

    pub fn select_custom_cape(self: Pin<&mut Self>, account_id: &QString, cape_id: &QString) {
        let acc_id = account_id.to_string();
        let cid = cape_id.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            if let Some(account) = accounts.into_iter().find(|a| a.id.to_string() == acc_id) {
                crate::auth::skins::select_custom_cape(&account, &cid);
                let payload = crate::auth::skins::fetch_profile_skins(&account).await;
                let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
                let _ = qt_thread.queue(move |mut app| {
                    app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
                });
            }
        });
    }

    pub fn remove_custom_cape(self: Pin<&mut Self>, account_id: &QString, cape_id: &QString) {
        let acc_id = account_id.to_string();
        let cid = cape_id.to_string();
        let auth = crate::auth::global_auth_service().clone();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let accounts = auth.list_accounts().await;
            if let Some(account) = accounts.into_iter().find(|a| a.id.to_string() == acc_id) {
                crate::auth::skins::remove_custom_cape(&account, &cid);
                let payload = crate::auth::skins::fetch_profile_skins(&account).await;
                let json = serde_json::to_string(&payload).unwrap_or_else(|_| "{}".to_string());
                let _ = qt_thread.queue(move |mut app| {
                    app.as_mut().profile_skins_loaded(QString::from(json.as_str()));
                });
            }
        });
    }

    pub fn render_skin_3d(
        self: Pin<&mut Self>,
        skin_src: &QString,
        variant: &QString,
        cape_src: &QString,
        yaw_deg: f32,
        pitch_deg: f32,
    ) {
        let s_src = skin_src.to_string();
        let var = variant.to_string();
        let c_src = cape_src.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            if let Ok(data_url) =
                crate::auth::skins::render_skin_3d_data_url(&s_src, &var, &c_src, yaw_deg, pitch_deg)
                    .await
            {
                let _ = qt_thread.queue(move |mut app| {
                    app.as_mut().skin_3d_rendered(QString::from(data_url.as_str()));
                });
            }
        });
    }

    pub fn request_skin_3d_parts(
        self: Pin<&mut Self>,
        skin_src: &QString,
        variant: &QString,
        cape_src: &QString,
    ) {
        let s_src = skin_src.to_string();
        let var = variant.to_string();
        let c_src = cape_src.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            if let Ok(json) =
                crate::auth::skins::export_skin_3d_parts(&s_src, &var, &c_src).await
            {
                let _ = qt_thread.queue(move |mut app| {
                    app.as_mut().skin_3d_parts_ready(QString::from(json.as_str()));
                });
            }
        });
    }

    pub fn remove_managed_java(self: Pin<&mut Self>, major: i32) {
        let m = major as u32;
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();
        runtime.spawn(async move {
            let res = crate::instance::java::remove_managed_java(m).await;
            let _ = qt_thread.queue(move |mut app| match res {
                Ok(()) => {
                    app.as_mut().java_install_finished(major, true, QString::from("Removed"));
                    app.as_mut().toast(QString::from(format!("Removed Hive Java {m}").as_str()));
                }
                Err(err) => {
                    let msg = format!("Failed to remove Java {m}: {err}");
                    app.as_mut().java_install_finished(major, false, QString::from(msg.as_str()));
                }
            });
        });
    }

    pub fn open_managed_java_folder(self: Pin<&mut Self>) {
        let path = crate::instance::java::managed_java_dir();
        let _ = std::fs::create_dir_all(&path);
        let _ = std::process::Command::new("xdg-open").arg(&path).spawn();
    }

    pub fn resolve_content_dependencies(
        self: Pin<&mut Self>,
        source: &QString,
        project_id: &QString,
        version_id: &QString,
        mc_version: &QString,
        loader: &QString,
        content_type: &QString,
    ) {
        let s_source = source.to_string();
        let s_proj = project_id.to_string();
        let s_ver = version_id.to_string();
        let s_mc = mc_version.to_string();
        let s_loader = loader.to_string();
        let s_ct = content_type.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();

        runtime.spawn(async move {
            let res: Result<String, String> = async {
                let deps = crate::explore::resolve_dependencies(
                    &s_source,
                    &s_proj,
                    &s_ver,
                    if s_mc.is_empty() { None } else { Some(&s_mc) },
                    if s_loader.is_empty() { None } else { Some(&s_loader) },
                    if s_ct.is_empty() { None } else { Some(&s_ct) },
                )
                .await
                .map_err(|e| format!("Resolve dependencies error: {}", e))?;
                serde_json::to_string(&deps).map_err(|e| format!("JSON serialize error: {}", e))
            }
            .await;

            let _ = qt_thread.queue(move |mut app| match res {
                Ok(json) => {
                    app.as_mut().content_dependencies_resolved(true, QString::from(json.as_str()));
                }
                Err(err) => {
                    app.as_mut().content_dependencies_resolved(false, QString::from(err.as_str()));
                }
            });
        });
    }

    pub fn install_content_batch(
        self: Pin<&mut Self>,
        instance_id: &QString,
        files_json: &QString,
    ) {
        let inst_id = instance_id.to_string();
        let f_str = files_json.to_string();
        let runtime = crate::auth::runtime();
        let qt_thread = self.qt_thread();

        runtime.spawn(async move {
            let res: Result<String, String> = async {
                let items: Vec<crate::explore::types::VersionFileItem> =
                    serde_json::from_str(&f_str).map_err(|e| format!("Invalid files JSON: {}", e))?;
                let count = items.len();
                crate::explore::installer::install_batch(&inst_id, &items)
                    .await
                    .map_err(|e| format!("Install error: {}", e))?;
                Ok(format!("Successfully installed {} item(s)", count))
            }
            .await;

            let _ = qt_thread.queue(move |mut app| match res {
                Ok(msg) => {
                    app.as_mut().toast(QString::from(msg.as_str()));
                    app.as_mut().content_install_finished(true, QString::from(msg.as_str()));
                }
                Err(err) => {
                    app.as_mut().toast(QString::from(format!("Install failed: {}", err).as_str()));
                    app.as_mut().content_install_finished(false, QString::from(err.as_str()));
                }
            });
        });
    }

    pub fn get_best_content_version(
        self: Pin<&mut Self>,
        source: &QString,
        project_id: &QString,
        mc_version: &QString,
        loader: &QString,
        content_type: &QString,
    ) -> QString {
        let s_source = source.to_string();
        let s_proj = project_id.to_string();
        let s_mc = mc_version.to_string();
        let s_loader = loader.to_string();
        let s_type = content_type.to_string();

        let runtime = crate::auth::runtime();
        let res = runtime.block_on(crate::explore::get_best_version(
            &s_source,
            &s_proj,
            if s_mc.is_empty() { None } else { Some(&s_mc) },
            if s_loader.is_empty() { None } else { Some(&s_loader) },
            &s_type,
        ));

        match res {
            Ok(Some(v)) => QString::from(serde_json::to_string(&v).unwrap_or_default().as_str()),
            _ => QString::from("null"),
        }
    }
}
