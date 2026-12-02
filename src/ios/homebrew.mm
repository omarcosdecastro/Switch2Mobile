// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import "ios/homebrew.h"

#include <cstdint>
#include <cstring>

namespace {

constexpr NSUInteger NroHeaderBytes = 0x80;

NSError* ImportError(NSString* message) {
    return [NSError errorWithDomain:@"EglantineHomebrew"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

bool IsHomebrew(NSURL* url, uint64_t& fileSize, NSError** error) {
    NSDictionary* values = [url resourceValuesForKeys:@[NSURLIsRegularFileKey, NSURLFileSizeKey]
                                                error:error];
    if (!values) {
        return false;
    }
    NSNumber* size = values[NSURLFileSizeKey];
    if (![values[NSURLIsRegularFileKey] boolValue] || !size ||
        size.longLongValue < static_cast<int64_t>(NroHeaderBytes)) {
        *error = ImportError(NSLocalizedString(@"Choose a regular homebrew file with a complete NRO header.", nil));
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
    fileSize = size.unsignedLongLongValue;
    return true;
}

} // namespace

BOOL ReadHomebrew(NSURL* source, NSError** error,
                  BOOL (^accessor)(NSURL*, uint64_t, NSError**)) {
    if (!source.isFileURL || ![source.pathExtension.lowercaseString isEqualToString:@"nro"]) {
        *error = ImportError(NSLocalizedString(@"Choose a .nro homebrew file.", nil));
        return NO;
    }
    const BOOL hasAccess = [source startAccessingSecurityScopedResource];
    NSFileCoordinator* coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    __block BOOL success = NO;
    __block NSError* operationError = nil;
    NSError* coordinationError = nil;
    [coordinator coordinateReadingItemAtURL:source options:0 error:&coordinationError
                               byAccessor:^(NSURL* readable) {
        uint64_t size = 0;
        NSError* readError = nil;
        success = IsHomebrew(readable, size, &readError) && accessor(readable, size, &readError);
        operationError = readError;
    }];
    if (hasAccess) {
        [source stopAccessingSecurityScopedResource];
    }
    if (!success) {
        *error = coordinationError ?: operationError ?:
            ImportError(NSLocalizedString(@"Could not read the selected file.", nil));
    }
    return success;
}
