// SPDX-License-Identifier: GPL-3.0-or-later

#include <cassert>
#include <cstdio>
#include <thread>

#include "android/app/src/main/jni/game_metadata_cache.h"

using namespace AndroidLibrary;

static Metadata MakeIcon(std::size_t bytes) {
    RomMetadata data;
    data.icon.resize(bytes, 42);
    return std::make_shared<const RomMetadata>(std::move(data));
}

int main() {
    MetadataCache cache;
    u64 generation = cache.Generation();
    const auto small = MakeIcon(1);
    const auto large = MakeIcon(1024 * 1024);
    for (int i = 0; i < 16; ++i) {
        cache.Store(std::to_string(i), large, generation, true);
    }
    auto snapshot = cache.Find("0", false, generation);
    cache.Store("extra", small, generation, true);
    assert(!cache.Find("1", false, generation));
    assert(cache.Find("0", false, generation) == large);
    assert(cache.Store("0", small, generation, false) == large);
    assert(cache.Store("0", small, generation, true) == small);
    assert(!cache.Find("0", true, generation));
    cache.Reset();
    cache.Store("stale", small, generation, true);
    assert(!cache.Find("stale", false, generation));
    assert(snapshot->icon[0] == 42);
    cache.Store("giant", MakeIcon(17 * 1024 * 1024), generation, true);
    assert(!cache.Find("giant", false, generation));
    for (int i = 0; i < 513; ++i) {
        cache.Store(std::to_string(i), small, generation, false);
    }
    assert(!cache.Find("0", false, generation));
    assert(cache.Find("1", false, generation) == small);
    std::puts("PASS metadata budget, recency, refresh and invalidation");

    auto read = [&] {
        for (int i = 0; i < 10000; ++i) {
            u64 epoch;
            const auto key = std::to_string(i % 101);
            auto record = cache.Find(key, false, epoch);
            if (!record) {
                record = cache.Store(key, small, epoch, false);
            }
            assert(record->icon.at(0) == 42);
        }
    };
    std::thread first(read);
    std::thread second(read);
    std::thread third(read);
    for (int i = 0; i < 1000; ++i) {
        cache.Reset();
    }
    first.join();
    second.join();
    third.join();
    std::puts("PASS 30000 concurrent lookups with 1000 resets");
}
