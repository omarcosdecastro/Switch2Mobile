// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import "ios/library.h"

#include <cassert>
#include <cstdio>

static void TestCatalog(NSURL* storage) {
    NSError* error = nil;
    NSDictionary* bundled = SavedSources(&error).firstObject;
    assert(!error);
    NSURL* broken = [storage URLByAppendingPathComponent:@"Games"];
    assert([NSFileManager.defaultManager createDirectoryAtURL:storage withIntermediateDirectories:YES attributes:nil error:&error]);
    assert([NSData.data writeToURL:broken options:NSDataWritingWithoutOverwriting error:&error]);
    assert(!SavedGames(&error).count && error);
    error = nil;
    assert([NSFileManager.defaultManager removeItemAtURL:broken error:&error]);
    NSNumber* revision = bundled[@"revision"];
    assert(revision.longLongValue > 0 && [bundled[@"games"] count] > 0);
    for (NSString* value in @[@"-1", @"true", @"1.5", @"null", @"\"2\"", @"9223372036854775808"]) {
        NSString* json = [NSString stringWithFormat:@"{\"version\":1,\"games\":[],\"revision\":%@}", value];
        assert(!ParseCatalog([json dataUsingEncoding:NSUTF8StringEncoding], &error) && error);
        error = nil;
    }
    for (NSString* value in @[@"-1", @"0", @"1.5", @"null", @"true", @"268435457"]) {
        NSString* json = [NSString stringWithFormat:
            @"{\"version\":1,\"games\":[{\"title\":\"Test\",\"url\":\"https://example.org/g.nro\",\"size\":%@}]}", value];
        assert(!ParseCatalog([json dataUsingEncoding:NSUTF8StringEncoding], &error) && error);
        error = nil;
    }
    assert(!LibraryHTTPS(@"https://example.org:0/g.nro"));
    assert(!ParseCatalog(NSData.data, &error) && error);
    error = nil;
    assert(!ParseCatalog([NSMutableData dataWithLength:CatalogByteLimit + 1], &error) && error);
    error = nil;
    NSDictionary* legacy = ParseCatalog([@"{\"version\":1,\"games\":[]}" dataUsingEncoding:NSUTF8StringEncoding], &error);
    assert([legacy[@"revision"] isEqual:@0]);
    assert(StoreSource(@"Local", nil, legacy, &error));
    NSURL* sources = [storage URLByAppendingPathComponent:@"Sources"];
    NSURL* cache = [sources URLByAppendingPathComponent:@"damaged"];
    for (id games in @[@"bad", @[@1], @[@{@"title":@"Game", @"url":@"http://example.org"}]]) {
        NSDictionary* damaged = @{@"title":@"Bad", @"games":games};
        assert([damaged writeToURL:cache error:&error]);
        assert(SavedSources(&error).count == 2 && error);
        error = nil;
    }
    NSDictionary* old = @{@"title":@"Old", @"games":@[], @"address":BuiltInCatalogURL};
    assert([old writeToURL:cache error:&error]);
    assert([SavedSources().firstObject isEqual:bundled]);
    assert([NSFileManager.defaultManager removeItemAtURL:cache error:&error]);
    assert(!StoreSource(@"Old", BuiltInCatalogURL, legacy, &error) && error);
    error = nil;
    NSNumber* newer = @(revision.longLongValue + 1);
    NSDictionary* update = @{@"games":@[], @"revision":newer};
    assert(StoreSource(@"Updated", BuiltInCatalogURL, update, &error));
    assert(!StoreSource(@"Older", BuiltInCatalogURL, bundled, &error) && error);
    assert([SavedSources().firstObject[@"revision"] isEqual:newer]);
    std::puts("PASS catalog input, damaged records, bundled fallback and downgrade prevention");
}

static void TestReimport() {
    NSFileManager* files = NSFileManager.defaultManager;
    NSURL* source = [NSURL fileURLWithPath:@"examples/mobile-smoke/mobile-smoke.nro"];
    NSError* error = nil;
    assert(StoreGame(source, @"Original", nil, &error));
    NSDictionary* saved = SavedGames().firstObject;
    NSURL* copy = saved[@"file"];
    NSData* bytes = [NSData dataWithContentsOfURL:source];
    assert([files removeItemAtURL:copy error:&error]);
    assert(!SavedGames(&error).count && error);
    error = nil;
    assert(StoreGame(source, @"Duplicate", nil, &error));
    assert([bytes isEqual:[NSData dataWithContentsOfURL:copy]]);
    NSData* damaged = [NSMutableData dataWithLength:bytes.length];
    assert([damaged writeToURL:copy options:NSDataWritingAtomic error:&error]);
    assert(!StoreGame(source, @"Mismatch", @"00", &error) && error);
    assert([damaged isEqual:[NSData dataWithContentsOfURL:copy]]);
    error = nil;
    assert(StoreGame(source, @"Duplicate", saved[@"sha256"], &error));
    assert([bytes isEqual:[NSData dataWithContentsOfURL:copy]]);
    assert(SavedGames().count == 1 && [SavedGames().firstObject[@"title"] isEqual:@"Original"]);
    NSURL* metadata = [saved[@"storageURL"] URLByAppendingPathComponent:@"game.plist"];
    assert([files removeItemAtURL:metadata error:&error]);
    assert(StoreGame(source, @"Recovered", nil, &error));
    assert([SavedGames().firstObject[@"title"] isEqual:@"Recovered"]);
    std::puts("PASS missing or corrupt NRO, checksum rejection, title preservation and metadata recovery");
}

int main() {
    @autoreleasepool {
        NSFileManager* files = NSFileManager.defaultManager;
        NSURL* base = [files URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL* storage = [base URLByAppendingPathComponent:@"Homebrew Library"];
        NSString* home = NSProcessInfo.processInfo.environment[@"CFFIXED_USER_HOME"];
        if (!home.length || ![base.path isEqual:[home stringByAppendingPathComponent:@"Library/Application Support"]] ||
            [files fileExistsAtPath:storage.path]) {
            std::fputs("Use a fresh temporary CFFIXED_USER_HOME.\n", stderr);
            return 2;
        }
        TestCatalog(storage);
        TestReimport();
    }
}
