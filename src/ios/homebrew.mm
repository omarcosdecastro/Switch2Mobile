// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import "ios/homebrew.h"

#include <cstdint>
#include <cstring>

namespace {

constexpr NSUInteger MaxHomebrewBytes = 256 * 1024 * 1024;
constexpr NSUInteger NroHeaderBytes = 0x80;

NSError* ImportError(NSString* message) {
    return [NSError errorWithDomain:@"EglantineHomebrew"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

bool IsHomebrew(NSURL* url, NSError** error) {
    NSDictionary* values = [url resourceValuesForKeys:@[NSURLIsRegularFileKey, NSURLFileSizeKey]
                                                error:error];
    if (!values) {
        return false;
    }
    NSNumber* size = values[NSURLFileSizeKey];
    if (![values[NSURLIsRegularFileKey] boolValue] || !size ||
        size.unsignedLongLongValue < NroHeaderBytes ||
        size.unsignedLongLongValue > MaxHomebrewBytes) {
        *error = ImportError(NSLocalizedString(@"Choose a homebrew file between 128 bytes and 256 MiB.", nil));
        return false;
    }

    NSFileHandle* file = [NSFileHandle fileHandleForReadingFromURL:url error:error];
    if (!file) {
        return false;
    }
    NSData* header = [file readDataUpToLength:NroHeaderBytes error:error];
    [file closeAndReturnError:nullptr];
    if (!header) {
        if (!*error) {
            *error = ImportError(NSLocalizedString(@"This homebrew file is empty.", nil));
        }
        return false;
    }

    if (header.length != NroHeaderBytes ||
        std::memcmp(static_cast<const std::uint8_t*>(header.bytes) + 0x10, "NRO0", 4) != 0) {
        *error = ImportError(NSLocalizedString(@"The file does not contain a valid NRO header.", nil));
        return false;
    }
    std::uint32_t declaredSize = 0;
    std::memcpy(&declaredSize, static_cast<const std::uint8_t*>(header.bytes) + 0x18, sizeof(declaredSize));
    declaredSize = CFSwapInt32LittleToHost(declaredSize);
    if (declaredSize < NroHeaderBytes || declaredSize > size.unsignedLongLongValue) {
        *error = ImportError(NSLocalizedString(@"The NRO declares an invalid image size.", nil));
        return false;
    }
    return true;
}

} // namespace

NSURL* CopyHomebrew(NSURL* source, NSURL* directory, NSError** error) {
    if (!source.isFileURL ||
        ![source.pathExtension.lowercaseString isEqualToString:@"nro"]) {
        *error = ImportError(NSLocalizedString(@"Choose a .nro homebrew file.", nil));
        return nil;
    }

    NSURL* target = [directory URLByAppendingPathComponent:@"homebrew.nro" isDirectory:NO];
    const BOOL hasAccess = [source startAccessingSecurityScopedResource];
    NSFileCoordinator* coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    __block NSError* copyError = nil;
    __block BOOL copied = NO;
    NSError* coordinationError = nil;
    [coordinator coordinateReadingItemAtURL:source options:0 error:&coordinationError
                               byAccessor:^(NSURL* readable) {
        NSError* operationError = nil;
        if (IsHomebrew(readable, &operationError)) {
            copied = [NSFileManager.defaultManager copyItemAtURL:readable
                                                          toURL:target error:&operationError];
        }
        copyError = operationError;
    }];
    if (hasAccess) {
        [source stopAccessingSecurityScopedResource];
    }
    if (!copied) {
        *error = coordinationError ?: copyError ?:
            ImportError(NSLocalizedString(@"Could not read the selected file.", nil));
        return nil;
    }
    return target;
}
