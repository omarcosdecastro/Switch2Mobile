// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#import <Foundation/Foundation.h>

constexpr NSUInteger CatalogByteLimit = 256 * 1024;
constexpr NSUInteger HomebrewByteLimit = 256 * 1024 * 1024;
extern NSString* const BuiltInCatalogURL;

NSError* LibraryError(NSString* message);
NSURL* LibraryHTTPS(id value);
NSDictionary* ParseCatalog(NSData* data, NSError** error);
NSData* ReadLocalCatalog(NSURL* url, NSError** error);
NSArray<NSDictionary*>* SavedSources(NSError** error = nullptr);
NSArray<NSDictionary*>* SavedGames(NSError** error = nullptr);
NSDictionary* StoreSource(NSString* title, NSString* address, NSDictionary* catalog, NSError** error);
BOOL RemoveLibraryRecord(NSDictionary* record, BOOL game, NSError** error);
BOOL StoreGame(NSURL* url, NSString* title, NSString* checksum, NSError** error);

// The callback runs on a worker queue. Its file exists only during the call.
void FetchLibraryFile(NSURL* url, NSUInteger limit, void (^completion)(NSURL*, NSError*));
