// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

// SPDX-FileCopyrightText: Copyright 2023 yuzu Emulator Project
// SPDX-License-Identifier: GPL-2.0-or-later

#include "common/android/android_common.h"
#include "core/core.h"
#include "core/file_sys/fs_filesystem.h"
#include "core/file_sys/patch_manager.h"
#include "core/loader/loader.h"
#include "core/loader/nro.h"
#include "native.h"

struct RomMetadata {
    std::string title;
    u64 programId;
    std::string developer;
    std::string version;
    std::vector<u8> icon;
    bool isHomebrew;
};
static ::Common::unordered_map<std::string, RomMetadata> m_rom_metadata_cache;

static RomMetadata CacheRomMetadata(const std::string& path, Loader::AppLoader& loader) {
    auto& instance = EmulationSession::GetInstance();
    RomMetadata entry{};
    loader.ReadTitle(entry.title);
    loader.ReadProgramId(entry.programId);
    loader.ReadIcon(entry.icon);
    const FileSys::PatchManager pm{
        entry.programId,
        instance.System().GetFileSystemController(),
        instance.System().GetContentProvider()
    };
    const auto control = pm.GetControlMetadata();
    if (control.first != nullptr) {
        entry.developer = control.first->GetDeveloperName();
        entry.version = control.first->GetVersionString();
    } else {
        FileSys::NACP nacp{};
        entry.developer = loader.ReadControlData(nacp) == Loader::ResultStatus::Success
            ? nacp.GetDeveloperName()
            : "";
        entry.version = "1.0.0";
    }
    if (loader.GetFileType() == Loader::FileType::NRO) {
        entry.isHomebrew = static_cast<Loader::AppLoader_NRO&>(loader).IsHomebrew();
    }
    m_rom_metadata_cache[path] = entry;
    return entry;
}

static RomMetadata LoadRomMetadata(const std::string& path) {
    auto& system = EmulationSession::GetInstance().System();
    const auto file = Core::GetGameFileFromPath(system.GetFilesystem(), path);
    if (auto loader = Loader::GetLoader(system, file)) {
        return CacheRomMetadata(path, *loader);
    }
    return {};
}

static RomMetadata GetRomMetadata(const std::string& path, bool reload = false) {
    if (reload)
        return LoadRomMetadata(path);
    if (auto it = m_rom_metadata_cache.find(path); it != m_rom_metadata_cache.end())
        return it->second;
    return LoadRomMetadata(path);
}

extern "C" {

jboolean Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getIsValid(
    JNIEnv* env, jobject obj, jstring jpath, jboolean prefetch_metadata) {
    const auto path = Common::Android::GetJString(env, jpath);
    if (auto const file = EmulationSession::GetInstance().System().GetFilesystem()->OpenFile(path, FileSys::OpenMode::Read); file) {
        if (auto loader = Loader::GetLoader(EmulationSession::GetInstance().System(), file); loader) {
            auto const file_type = loader->GetFileType();
            if (file_type == Loader::FileType::Unknown || file_type == Loader::FileType::Error)
                return false;
            if ((file_type == Loader::FileType::NSP || file_type == Loader::FileType::XCI ||
                 file_type == Loader::FileType::NSZ || file_type == Loader::FileType::XCZ) &&
                !Loader::IsBootableGameContainer(file, file_type))
                return false;
            // NROs without a NACP have no title ID.
            if (file_type != Loader::FileType::NRO) {
                u64 program_id = 0;
                if (loader->ReadProgramId(program_id) != Loader::ResultStatus::Success)
                    return false;
            }
            if (prefetch_metadata)
                CacheRomMetadata(path, *loader);
            return true;
        }
    }
    return false;
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getTitle(JNIEnv* env, jobject obj, jstring jpath) {
    return Common::Android::ToJString(env, GetRomMetadata(Common::Android::GetJString(env, jpath)).title);
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getProgramId(JNIEnv* env, jobject obj, jstring jpath) {
    return Common::Android::ToJString(env, std::to_string(GetRomMetadata(Common::Android::GetJString(env, jpath)).programId));
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getDeveloper(JNIEnv* env, jobject obj, jstring jpath) {
    return Common::Android::ToJString(env, GetRomMetadata(Common::Android::GetJString(env, jpath)).developer);
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getVersion(JNIEnv* env, jobject obj, jstring jpath, jboolean jreload) {
    return Common::Android::ToJString(env, GetRomMetadata(Common::Android::GetJString(env, jpath), jreload).version);
}

jbyteArray Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getIcon(JNIEnv* env, jobject obj, jstring jpath) {
    auto icon_data = GetRomMetadata(Common::Android::GetJString(env, jpath)).icon;
    jbyteArray icon = env->NewByteArray(jsize(icon_data.size()));
    env->SetByteArrayRegion(icon, 0, env->GetArrayLength(icon), reinterpret_cast<jbyte*>(icon_data.data()));
    return icon;
}

jboolean Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getIsHomebrew(JNIEnv* env, jobject obj, jstring jpath) {
    return jboolean(GetRomMetadata(Common::Android::GetJString(env, jpath)).isHomebrew);
}

void Java_org_yuzu_yuzu_1emu_utils_GameMetadata_resetMetadata(JNIEnv* env, jobject obj) {
    m_rom_metadata_cache.clear();
}

} // extern "C"
