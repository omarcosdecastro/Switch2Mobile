// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import "ios/library.h"
#import "ios/homebrew.h"
#import <CommonCrypto/CommonDigest.h>

#include <algorithm>

NSString* const BuiltInCatalogURL =
    @"https://raw.githubusercontent.com/omarcosdecastro/Switch2Mobile/mobile/library/catalog.json";

NSError* LibraryError(NSString* message) {
    return [NSError errorWithDomain:@"Switch2Mobile.Library" code:1
                           userInfo:@{NSLocalizedDescriptionKey:message}];
}

NSURL* LibraryHTTPS(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] > 8192 ||
        [value rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) {
        return nil;
    }
    NSURL* url = [NSURL URLWithString:value encodingInvalidCharacters:NO];
    if (![url.scheme.lowercaseString isEqualToString:@"https"] || !url.host.length || url.fragment != nil ||
        url.port.integerValue > 65535 ||
        url.user != nil || url.password != nil) {
        return nil;
    }
    return url;
}

static BOOL HasText(id value) {
    return [value isKindOfClass:NSString.class] &&
        [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
}

NSArray<NSDictionary*>* ParseCatalog(NSData* data, NSError** error) {
    if (!data.length || data.length > CatalogByteLimit) {
        *error = LibraryError(@"Choose a nonempty catalog up to 256 KiB.");
        return nil;
    }
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (!root) {
        return nil;
    }
    NSDictionary* object = [root isKindOfClass:NSDictionary.class] ? root : nil;
    id version = object[@"version"];
    NSArray* games = object[@"games"];
    if (![version isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)version) == CFBooleanGetTypeID() ||
        CFNumberIsFloatType((__bridge CFNumberRef)version) || ![version isEqual:@1] || ![games isKindOfClass:NSArray.class] || games.count > 200) {
        *error = LibraryError(@"Choose a version 1 catalog with up to 200 games.");
        return nil;
    }
    NSCharacterSet* nonHex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet;
    for (id entry in games) {
        NSDictionary* game = [entry isKindOfClass:NSDictionary.class] ? entry : nil;
        NSString* hash = game[@"sha256"];
        if (!HasText(game[@"title"]) || !LibraryHTTPS(game[@"url"]) ||
            (hash && (![hash isKindOfClass:NSString.class] || hash.length != 64 ||
                      [hash rangeOfCharacterFromSet:nonHex].location != NSNotFound)) ||
            (game[@"source"] && !LibraryHTTPS(game[@"source"])) ||
            (game[@"license"] && !HasText(game[@"license"])) ||
            (game[@"compatibility"] && !HasText(game[@"compatibility"]))) {
            *error = LibraryError(@"A game has an invalid title, HTTPS address, checksum or metadata.");
            return nil;
        }
    }
    // Retain only the supported fields, which are safe to serialize in a property list.
    NSMutableArray* result = [NSMutableArray arrayWithCapacity:games.count];
    for (NSDictionary* game in games) {
        NSMutableDictionary* entry = [NSMutableDictionary dictionary];
        for (NSString* field in @[@"title", @"url", @"sha256", @"license", @"source", @"compatibility"]) {
            entry[field] = game[field];
        }
        [result addObject:entry];
    }
    return result;
}

NSData* ReadLocalCatalog(NSURL* url, NSError** error) {
    const BOOL scoped = [url startAccessingSecurityScopedResource];
    __block NSData* data;
    __block NSError* readError;
    NSFileCoordinator* coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    [coordinator coordinateReadingItemAtURL:url options:0 error:error byAccessor:^(NSURL* readable) {
        NSFileHandle* handle = [NSFileHandle fileHandleForReadingFromURL:readable error:&readError];
        data = [handle readDataUpToLength:CatalogByteLimit + 1 error:&readError];
        [handle closeAndReturnError:nullptr];
    }];
    if (scoped) {
        [url stopAccessingSecurityScopedResource];
    }
    if (!data && !*error) {
        *error = readError ?: LibraryError(@"Could not read the catalog file.");
    }
    return data;
}

static NSURL* LibraryFolder(NSString* kind) {
    NSFileManager* files = NSFileManager.defaultManager;
    NSURL* base = [files URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [[base URLByAppendingPathComponent:@"Homebrew Library" isDirectory:YES]
        URLByAppendingPathComponent:kind isDirectory:YES];
}

static NSArray* ListRecords(NSString* kind, BOOL directories) {
    NSFileManager* files = NSFileManager.defaultManager;
    NSArray* paths = [files contentsOfDirectoryAtURL:LibraryFolder(kind) includingPropertiesForKeys:nil
                        options:NSDirectoryEnumerationSkipsHiddenFiles error:nullptr];
    NSMutableArray* records = [NSMutableArray array];
    for (NSURL* path in paths) {
        NSURL* metadata = directories ? [path URLByAppendingPathComponent:@"game.plist"] : path;
        NSMutableDictionary* record = [[NSDictionary dictionaryWithContentsOfURL:metadata error:nullptr] mutableCopy];
        if (HasText(record[@"title"])) {
            record[@"storageURL"] = path;
            if (directories) {
                record[@"file"] = [path URLByAppendingPathComponent:@"homebrew.nro"];
            }
            [records addObject:record];
        }
    }
    return [records sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"title"
        ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)]]];
}

NSArray<NSDictionary*>* SavedGames() {
    return ListRecords(@"Games", YES);
}

NSArray<NSDictionary*>* SavedSources() {
    return ListRecords(@"Sources", NO);
}

static NSString* HexDigest(const unsigned char* digest) {
    NSMutableString* text = [NSMutableString stringWithCapacity:64];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; ++i) {
        [text appendFormat:@"%02x", digest[i]];
    }
    return text;
}

NSDictionary* StoreSource(NSString* title, NSString* address, NSArray* games, NSError** error) {
    NSURL* folder = LibraryFolder(@"Sources");
    if (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }
    NSMutableDictionary* record = [@{@"title":title, @"games":games} mutableCopy];
    record[@"address"] = address;
    NSData* identity = address ? [address dataUsingEncoding:NSUTF8StringEncoding] :
        [NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:error];
    if (!identity) {
        return nil;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(identity.bytes, static_cast<CC_LONG>(identity.length), digest);
    NSURL* file = [folder URLByAppendingPathComponent:HexDigest(digest)];
    return [record writeToURL:file error:error] ? record : nil;
}

BOOL RemoveLibraryRecord(NSDictionary* record, BOOL game, NSError** error) {
    NSURL* item = record[@"storageURL"];
    NSURL* folder = LibraryFolder(game ? @"Games" : @"Sources");
    NSURL* parent = item.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath;
    if (!item.isFileURL || ![parent.path isEqual:folder.URLByResolvingSymlinksInPath.path] ||
        (!game && [record[@"address"] isEqual:BuiltInCatalogURL])) {
        *error = LibraryError(@"This library item cannot be removed.");
        return NO;
    }
    return [NSFileManager.defaultManager removeItemAtURL:item error:error];
}

static NSString* CopyAndHash(NSURL* source, uint64_t size, NSURL* stage, NSError** error) {
    NSNumber* capacity = nil;
    if (![stage getResourceValue:&capacity forKey:NSURLVolumeAvailableCapacityKey error:error]) {
        return nil;
    }
    if (!capacity || capacity.longLongValue < 0 || capacity.unsignedLongLongValue < size) {
        *error = LibraryError(@"Not enough space to save this game. Use Open Homebrew to run it from Files.");
        return nil;
    }
    NSFileHandle* input = [NSFileHandle fileHandleForReadingFromURL:source error:error];
    NSURL* target = [stage URLByAppendingPathComponent:@"homebrew.nro"];
    if (!input || ![[NSData data] writeToURL:target options:NSDataWritingWithoutOverwriting error:error]) {
        return nil;
    }
    NSFileHandle* output = [NSFileHandle fileHandleForWritingToURL:target error:error];
    if (!output) {
        return nil;
    }
    CC_SHA256_CTX state;
    CC_SHA256_Init(&state);
    uint64_t remaining = size;
    while (remaining > 0) {
        @autoreleasepool {
            const auto length = std::min<uint64_t>(remaining, 1024 * 1024);
            NSData* chunk = [input readDataUpToLength:length error:error];
            if (!chunk.length) {
                if (!*error) {
                    *error = LibraryError(@"The selected file ended before the expected size.");
                }
                break;
            }
            if (![output writeData:chunk error:error]) {
                break;
            }
            CC_SHA256_Update(&state, chunk.bytes, static_cast<CC_LONG>(chunk.length));
            remaining -= chunk.length;
        }
    }
    [input closeAndReturnError:nullptr];
    NSError* closeError = nil;
    if (![output closeAndReturnError:&closeError] && !*error) {
        *error = closeError;
    }
    if (remaining || *error) {
        return nil;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &state);
    return HexDigest(digest);
}

BOOL StoreGame(NSURL* url, NSString* title, NSString* checksum, NSError** error) {
    NSFileManager* files = NSFileManager.defaultManager;
    NSURL* folder = LibraryFolder(@"Games");
    NSURL* stage = [folder URLByAppendingPathComponent:[@"." stringByAppendingString:NSUUID.UUID.UUIDString]];
    if (![files createDirectoryAtURL:stage withIntermediateDirectories:YES attributes:nil error:error]) {
        return NO;
    }
    __block NSString* hash = nil;
    BOOL saved = ReadHomebrew(url, error, ^BOOL(NSURL* readable, uint64_t size, NSError** readError) {
        hash = CopyAndHash(readable, size, stage, readError);
        return hash != nil;
    });
    if (saved && checksum && ![hash isEqual:checksum.lowercaseString]) {
        *error = LibraryError(@"The SHA-256 checksum does not match this game.");
        saved = NO;
    }
    NSURL* target = saved ? [folder URLByAppendingPathComponent:hash] : nil;
    if (saved && ![files fileExistsAtPath:target.path]) {
        NSDictionary* metadata = @{@"title":title, @"sha256":hash};
        saved = [metadata writeToURL:[stage URLByAppendingPathComponent:@"game.plist"] error:error] &&
                [files moveItemAtURL:stage toURL:target error:error];
    }
    if (target && !saved && (*error).code == NSFileWriteFileExistsError && [files fileExistsAtPath:target.path]) {
        *error = nil;
        saved = YES;
    }
    [files removeItemAtURL:stage error:nullptr];
    return saved;
}
