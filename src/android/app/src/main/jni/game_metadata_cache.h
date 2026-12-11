// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <list>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "common/common_types.h"
#include "common/container/unordered_map.h"

namespace AndroidLibrary {

struct RomMetadata {
    std::string title;
    u64 programId{};
    std::string developer;
    std::string version;
    std::vector<u8> icon;
    bool isHomebrew{};
};

using Metadata = std::shared_ptr<const RomMetadata>;

class MetadataCache {
public:
    Metadata Find(const std::string& path, bool reload, u64& generation) {
        std::scoped_lock lock{mutex};
        generation = current_generation;
        if (!reload) {
            if (const auto it = records.find(path); it != records.end()) {
                Touch(it->second);
                return it->second.data;
            }
        }
        return {};
    }

    u64 Generation() {
        std::scoped_lock lock{mutex};
        return current_generation;
    }

    Metadata Store(const std::string& path, Metadata data, u64 generation, bool refresh) {
        std::scoped_lock lock{mutex};
        // A scan may have invalidated this read while the loader was doing I/O.
        if (generation != current_generation) {
            return data;
        }
        if (const auto it = records.find(path); it != records.end()) {
            if (!refresh) {
                Touch(it->second);
                return it->second.data;
            }
            Remove(it->second);
        }
        const auto bytes = data->icon.capacity();
        if (bytes > MaxIconBytes) {
            return data;
        }
        while (records.size() >= MaxEntries || icon_bytes + bytes > MaxIconBytes) {
            Remove(records.at(order.back()));
        }
        order.push_front(path);
        records.emplace(path, Record{data, order.begin()});
        icon_bytes += bytes;
        return data;
    }

    void Reset() {
        std::scoped_lock lock{mutex};
        ++current_generation;
        records.clear();
        order.clear();
        icon_bytes = 0;
    }

private:
    // Only the native cache is budgeted here. Active readers retain their own snapshots.
    static constexpr size_t MaxIconBytes = 16 * 1024 * 1024;
    static constexpr size_t MaxEntries = 512;
    struct Record {
        Metadata data;
        std::list<std::string>::iterator position;
    };

    void Touch(const Record& record) {
        order.splice(order.begin(), order, record.position);
    }

    void Remove(const Record& record) {
        icon_bytes -= record.data->icon.capacity();
        const auto position = record.position;
        records.erase(*position);
        order.erase(position);
    }

    std::mutex mutex;
    u64 current_generation{};
    size_t icon_bytes{};
    std::list<std::string> order;
    Common::unordered_map<std::string, Record> records;
};

} // namespace AndroidLibrary
