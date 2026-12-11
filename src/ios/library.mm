// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import "ios/library.h"
#import "ios/homebrew.h"
#import <CommonCrypto/CommonDigest.h>

#include <algorithm>
#include <cerrno>
#include <cstdio>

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
        (url.port && (url.port.integerValue <= 0 || url.port.integerValue > 65535)) ||
        url.user != nil || url.password != nil) {
        return nil;
    }
    return url;
}

static BOOL HasText(id value) {
    return [value isKindOfClass:NSString.class] &&
        [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
}

static BOOL IsCatalogNumber(id value) {
    return [value isKindOfClass:NSNumber.class] &&
           CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() &&
           !CFNumberIsFloatType((__bridge CFNumberRef)value) && [value longLongValue] >= 0;
}

static BOOL ValidGames(NSArray* games) {
    if (![games isKindOfClass:NSArray.class] || games.count > 200) {
        return NO;
    }
    NSCharacterSet* nonHex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet;
    for (id entry in games) {
        NSDictionary* game = [entry isKindOfClass:NSDictionary.class] ? entry : nil;
        NSString* hash = game[@"sha256"];
        if (!HasText(game[@"title"]) || !LibraryHTTPS(game[@"url"]) ||
            (hash && (![hash isKindOfClass:NSString.class] || hash.length != 64 ||
                      [hash rangeOfCharacterFromSet:nonHex].location != NSNotFound)) ||
            (game[@"source"] && !LibraryHTTPS(game[@"source"])) ||
            (game[@"size"] && (!IsCatalogNumber(game[@"size"]) || [game[@"size"] longLongValue] < 128 ||
                              [game[@"size"] unsignedLongLongValue] > HomebrewByteLimit)) ||
            (game[@"license"] && !HasText(game[@"license"])) ||
            (game[@"compatibility"] && !HasText(game[@"compatibility"]))) {
            return NO;
        }
    }
    return YES;
}

NSDictionary* ParseCatalog(NSData* data, NSError** error) {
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
    id revision = object[@"revision"] ?: @0;
    NSArray* games = object[@"games"];
    if (!IsCatalogNumber(version) || ![version isEqual:@1] || !IsCatalogNumber(revision)) {
        *error = LibraryError(@"Choose a version 1 catalog with a nonnegative integer revision.");
        return nil;
    }
    if (!ValidGames(games)) {
        *error = LibraryError(@"Choose a catalog with up to 200 valid games and HTTPS addresses.");
        return nil;
    }
    // Retain only the supported fields, which are safe to serialize in a property list.
    NSMutableArray* result = [NSMutableArray arrayWithCapacity:games.count];
    for (NSDictionary* game in games) {
        NSMutableDictionary* entry = [NSMutableDictionary dictionary];
        for (NSString* field in @[@"title", @"url", @"sha256", @"license", @"source", @"compatibility", @"size"]) {
            entry[field] = game[field];
        }
        [result addObject:entry];
    }
    return @{@"games":result, @"revision":revision};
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

static NSDictionary* ReadSource(NSURL* file) {
    NSDictionary* source = [NSDictionary dictionaryWithContentsOfURL:file error:nullptr];
    if (!HasText(source[@"title"]) || !ValidGames(source[@"games"]) ||
        (source[@"address"] && !LibraryHTTPS(source[@"address"])) ||
        !IsCatalogNumber(source[@"revision"] ?: @0)) {
        return nil;
    }
    return source;
}

static NSDictionary* BundledSource() {
    static NSDictionary* source;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL* file = [NSBundle.mainBundle URLForResource:@"catalog" withExtension:@"json"];
        NSError* error = nil;
        NSData* data = file ? ReadLocalCatalog(file, &error) : nil;
        NSMutableDictionary* catalog = data ? [ParseCatalog(data, &error) mutableCopy] : nil;
        catalog[@"title"] = @"Switch2Mobile catalog";
        catalog[@"address"] = BuiltInCatalogURL;
        source = catalog;
    });
    return source;
}

static NSDictionary* CurrentSource(NSDictionary* saved) {
    NSDictionary* bundled = BundledSource();
    return !saved || [saved[@"revision"] longLongValue] < [bundled[@"revision"] longLongValue]
        ? bundled : saved;
}

static NSArray* ListRecords(NSString* kind, BOOL directories, NSError** error) {
    NSFileManager* files = NSFileManager.defaultManager;
    NSError* failure = nil;
    NSArray* paths = [files contentsOfDirectoryAtURL:LibraryFolder(kind) includingPropertiesForKeys:nil
                        options:NSDirectoryEnumerationSkipsHiddenFiles error:&failure];
    if (!paths && error && !([failure.domain isEqual:NSCocoaErrorDomain] &&
        (failure.code == NSFileReadNoSuchFileError || failure.code == NSFileNoSuchFileError))) {
        *error = failure;
    }
    NSMutableArray* records = [NSMutableArray array];
    for (NSURL* path in paths) {
        NSURL* metadata = directories ? [path URLByAppendingPathComponent:@"game.plist"] : path;
        NSDictionary* data = directories ? [NSDictionary dictionaryWithContentsOfURL:metadata error:nullptr]
                                         : ReadSource(metadata);
        NSMutableDictionary* record = [data mutableCopy];
        NSURL* game = directories ? [path URLByAppendingPathComponent:@"homebrew.nro"] : nil;
        BOOL isDirectory = NO;
        if (HasText(record[@"title"]) &&
            (!game || ([files fileExistsAtPath:game.path isDirectory:&isDirectory] && !isDirectory))) {
            record[@"storageURL"] = path;
            record[@"file"] = game;
            [records addObject:record];
        } else if (error && !*error) {
            *error = LibraryError(directories ? @"Some saved game records could not be read."
                                              : @"Some saved catalogs could not be read.");
        }
    }
    return [records sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"title"
        ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)]]];
}

NSArray<NSDictionary*>* SavedGames(NSError** error) {
    return ListRecords(@"Games", YES, error);
}

NSArray<NSDictionary*>* SavedSources(NSError** error) {
    NSMutableArray* sources = [NSMutableArray arrayWithObject:BundledSource() ?:
        @{@"title":@"Switch2Mobile catalog", @"address":BuiltInCatalogURL}];
    for (NSDictionary* record in ListRecords(@"Sources", NO, error)) {
        if ([record[@"address"] isEqual:BuiltInCatalogURL]) {
            sources[0] = CurrentSource(record);
        } else {
            [sources addObject:record];
        }
    }
    return sources;
}

static NSString* HexDigest(const unsigned char* digest) {
    NSMutableString* text = [NSMutableString stringWithCapacity:64];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; ++i) {
        [text appendFormat:@"%02x", digest[i]];
    }
    return text;
}

NSDictionary* StoreSource(NSString* title, NSString* address, NSDictionary* catalog, NSError** error) {
    NSURL* folder = LibraryFolder(@"Sources");
    if (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }
    NSMutableDictionary* record = [@{@"title":title, @"games":catalog[@"games"]} mutableCopy];
    record[@"address"] = address;
    NSData* identity = address ? [address dataUsingEncoding:NSUTF8StringEncoding] :
        [NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:error];
    if (!identity) {
        return nil;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(identity.bytes, static_cast<CC_LONG>(identity.length), digest);
    NSURL* file = [folder URLByAppendingPathComponent:HexDigest(digest)];
    if ([address isEqual:BuiltInCatalogURL]) {
        record[@"revision"] = catalog[@"revision"];
        @synchronized (BuiltInCatalogURL) {
            NSDictionary* current = CurrentSource(ReadSource(file));
            if ([record[@"revision"] longLongValue] < [current[@"revision"] longLongValue]) {
                *error = LibraryError(@"This catalog is older than the available copy.");
                return nil;
            }
            return [record writeToURL:file error:error] ? record : nil;
        }
    }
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

static BOOL SaveDuplicate(NSURL* stage, NSURL* target, NSDictionary* metadata, NSError** error) {
    NSDictionary* attrs = [NSFileManager.defaultManager attributesOfItemAtPath:target.path error:error];
    if (!attrs) {
        return NO;
    }
    if (![attrs.fileType isEqual:NSFileTypeDirectory]) {
        *error = LibraryError(@"An invalid library item occupies this game's folder.");
        return NO;
    }
    NSURL* info = [target URLByAppendingPathComponent:@"game.plist"];
    NSDictionary* old = [NSDictionary dictionaryWithContentsOfURL:info error:nullptr];
    if ((!HasText(old[@"title"]) || ![old[@"sha256"] isEqual:metadata[@"sha256"]]) &&
        ![metadata writeToURL:info error:error]) {
        return NO;
    }
    // A matching folder name does not prove its NRO still contains the verified bytes.
    NSURL* original = [stage URLByAppendingPathComponent:@"homebrew.nro"];
    NSURL* destination = [target URLByAppendingPathComponent:@"homebrew.nro"];
    if (std::rename(original.fileSystemRepresentation, destination.fileSystemRepresentation) != 0) {
        *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
        return NO;
    }
    return YES;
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
    if (saved) {
        NSURL* target = [folder URLByAppendingPathComponent:hash];
        NSDictionary* metadata = @{@"title":HasText(title) ? title : hash, @"sha256":hash};
        saved = [metadata writeToURL:[stage URLByAppendingPathComponent:@"game.plist"] error:error];
        if (saved && ![files moveItemAtURL:stage toURL:target error:error]) {
            saved = NO;
            if ([(*error).domain isEqual:NSCocoaErrorDomain] && (*error).code == NSFileWriteFileExistsError) {
                *error = nil;
                saved = SaveDuplicate(stage, target, metadata, error);
            }
        }
    }
    [files removeItemAtURL:stage error:nullptr];
    return saved;
}
