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
#include "game_metadata_cache.h"
#include "native.h"

namespace {
using AndroidLibrary::Metadata;
using AndroidLibrary::RomMetadata;
AndroidLibrary::MetadataCache metadata_cache;
} // namespace

static Metadata CacheRomMetadata(const std::string& path, Loader::AppLoader& loader, u64 generation,
                                 bool refresh) {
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
    return metadata_cache.Store(path, std::make_shared<const RomMetadata>(std::move(entry)),
                                generation, refresh);
}

static Metadata GetRomMetadata(const std::string& path, bool reload = false) {
    u64 generation;
    if (auto cached = metadata_cache.Find(path, reload, generation)) {
        return cached;
    }
    auto& system = EmulationSession::GetInstance().System();
    const auto file = Core::GetGameFileFromPath(system.GetFilesystem(), path);
    if (auto loader = Loader::GetLoader(system, file)) {
        return CacheRomMetadata(path, *loader, generation, reload);
    }
    return std::make_shared<const RomMetadata>();
}

extern "C" {

jboolean Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getIsValid(
    JNIEnv* env, jobject obj, jstring jpath, jboolean prefetch_metadata) {
    const auto path = Common::Android::GetJString(env, jpath);
    const auto generation = prefetch_metadata ? metadata_cache.Generation() : 0;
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
                CacheRomMetadata(path, *loader, generation, true);
            return true;
        }
    }
    return false;
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getTitle(JNIEnv* env, jobject obj, jstring jpath) {
    return Common::Android::ToJString(env, GetRomMetadata(Common::Android::GetJString(env, jpath))->title);
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getProgramId(JNIEnv* env, jobject obj, jstring jpath) {
    return Common::Android::ToJString(env, std::to_string(GetRomMetadata(Common::Android::GetJString(env, jpath))->programId));
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getDeveloper(JNIEnv* env, jobject obj, jstring jpath) {
    return Common::Android::ToJString(env, GetRomMetadata(Common::Android::GetJString(env, jpath))->developer);
}

jstring Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getVersion(JNIEnv* env, jobject obj, jstring jpath, jboolean jreload) {
    return Common::Android::ToJString(env, GetRomMetadata(Common::Android::GetJString(env, jpath), jreload)->version);
}

jbyteArray Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getIcon(JNIEnv* env, jobject obj, jstring jpath) {
    const auto metadata = GetRomMetadata(Common::Android::GetJString(env, jpath));
    const auto& data = metadata->icon;
    const auto size = static_cast<jsize>(data.size());
    jbyteArray icon = env->NewByteArray(size);
    if (icon && size > 0) {
        env->SetByteArrayRegion(icon, 0, size, reinterpret_cast<const jbyte*>(data.data()));
    }
    return icon;
}

jboolean Java_org_yuzu_yuzu_1emu_utils_GameMetadata_getIsHomebrew(JNIEnv* env, jobject obj, jstring jpath) {
    return jboolean(GetRomMetadata(Common::Android::GetJString(env, jpath))->isHomebrew);
}

void Java_org_yuzu_yuzu_1emu_utils_GameMetadata_resetMetadata(JNIEnv* env, jobject obj) {
    metadata_cache.Reset();
}

} // extern "C"
