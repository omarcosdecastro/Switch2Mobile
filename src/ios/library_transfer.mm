// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import "ios/library.h"

@interface LibraryTransfer : NSObject <NSURLSessionDataDelegate>
@property(nonatomic) NSUInteger limit;
@property(nonatomic) NSUInteger received;
@property(nonatomic, strong) NSURL* destination;
@property(nonatomic, strong) NSFileHandle* file;
@property(nonatomic, strong) NSError* failure;
@property(nonatomic, copy) void (^completion)(NSURL*, NSError*);
@end

@implementation LibraryTransfer
- (NSError*)sizeError {
    return LibraryError(self.limit == HomebrewByteLimit
        ? @"This download exceeds 256 MiB. Choose Open Homebrew to open a local copy from Files."
        : @"This catalog exceeds 256 KiB.");
}

- (void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task
    willPerformHTTPRedirection:(NSHTTPURLResponse*)response newRequest:(NSURLRequest*)request
    completionHandler:(void (^)(NSURLRequest*))completionHandler {
    if (!LibraryHTTPS(request.URL.absoluteString)) {
        self.failure = LibraryError(@"The server redirected to an invalid HTTPS address.");
        completionHandler(nil);
        return;
    }
    completionHandler(request);
}

- (void)URLSession:(NSURLSession*)session dataTask:(NSURLSessionDataTask*)task
    didReceiveResponse:(NSURLResponse*)response
    completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    NSHTTPURLResponse* http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse*)response : nil;
    if (!http || http.statusCode != 200 || !LibraryHTTPS(response.URL.absoluteString)) {
        self.failure = self.failure ?: LibraryError([NSString stringWithFormat:@"The server returned HTTP %ld.", (long)http.statusCode]);
    } else if (response.expectedContentLength > static_cast<int64_t>(self.limit)) {
        self.failure = [self sizeError];
    }
    completionHandler(self.failure ? NSURLSessionResponseCancel : NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession*)session dataTask:(NSURLSessionDataTask*)task didReceiveData:(NSData*)data {
    if (self.failure) {
        return;
    }
    if (data.length > self.limit - self.received) {
        self.failure = [self sizeError];
    } else {
        NSError* error = nil;
        if ([self.file writeData:data error:&error]) {
            self.received += data.length;
            return;
        }
        self.failure = error;
    }
    [task cancel];
}

- (void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task didCompleteWithError:(NSError*)error {
    NSError* closeError = nil;
    [self.file closeAndReturnError:&closeError];
    NSError* failure = self.failure ?: error ?: closeError;
    self.completion(failure ? nil : self.destination, failure);
    [NSFileManager.defaultManager removeItemAtURL:self.destination error:nullptr];
    [session finishTasksAndInvalidate];
}
@end

void FetchLibraryFile(NSURL* url, NSUInteger limit, void (^completion)(NSURL*, NSError*)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (!LibraryHTTPS(url.absoluteString)) {
            completion(nil, LibraryError(@"Enter an absolute HTTPS address without credentials."));
            return;
        }
        LibraryTransfer* transfer = [[LibraryTransfer alloc] init];
        transfer.limit = limit;
        transfer.completion = completion;
        NSFileManager* files = NSFileManager.defaultManager;
        transfer.destination = [files.temporaryDirectory URLByAppendingPathComponent:
            [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"nro"]];
        NSError* error = nil;
        if (![[NSData data] writeToURL:transfer.destination options:NSDataWritingWithoutOverwriting error:&error]) {
            completion(nil, error);
            return;
        }
        transfer.file = [NSFileHandle fileHandleForWritingToURL:transfer.destination error:&error];
        if (!transfer.file) {
            [files removeItemAtURL:transfer.destination error:nullptr];
            completion(nil, error);
            return;
        }
        NSURLSessionConfiguration* config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.timeoutIntervalForRequest = 30;
        config.timeoutIntervalForResource = 300;
        config.HTTPCookieStorage = nil;
        config.URLCredentialStorage = nil;
        config.URLCache = nil;
        NSURLSession* session = [NSURLSession sessionWithConfiguration:config delegate:transfer delegateQueue:nil];
        [[session dataTaskWithURL:url] resume];
    });
}
