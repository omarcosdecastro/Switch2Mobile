// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#import "ios/library_controller.h"
#import "ios/library.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSNotificationName const LibraryChanged = @"Switch2Mobile.LibraryChanged";

@implementation LibraryController {
    NSArray<NSDictionary*>* _saved;
    NSArray<NSDictionary*>* _sources;
    NSDictionary* _source;
    NSError* _gamesError;
    NSError* _sourcesError;
    NSUInteger _reloadGeneration;
    BOOL _pickCatalog;
    BOOL _busy;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _source ? _source[@"title"] : @"Homebrew Library";
    if (!_source) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(libraryChanged:)
                                               name:LibraryChanged object:nil];
    }
    if (_source[@"address"]) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshSource)];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadLibrary];
}

- (void)libraryChanged:(NSNotification*)note {
    [self reloadLibrary];
}

- (void)reloadLibrary {
    if (_source) {
        [self.tableView reloadData];
        return;
    }
    NSUInteger generation = ++_reloadGeneration;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError* gamesError = nil;
        NSError* sourcesError = nil;
        NSArray* games = SavedGames(&gamesError);
        NSArray* sources = SavedSources(&sourcesError);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self->_reloadGeneration) {
                return;
            }
            self->_saved = games;
            self->_sources = sources;
            self->_gamesError = gamesError;
            self->_sourcesError = sourcesError;
            [self.tableView reloadData];
        });
    });
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)view {
    return _source ? 1 : 3;
}

- (NSInteger)tableView:(UITableView*)view numberOfRowsInSection:(NSInteger)section {
    if (_source) {
        return [_source[@"games"] count];
    }
    if (section == 0) {
        return _saved.count;
    }
    return section == 1 ? _sources.count : 4;
}

- (NSString*)tableView:(UITableView*)view titleForHeaderInSection:(NSInteger)section {
    if (_source) {
        return [_source[@"games"] count] ? @"Available games" : @"No games in this catalog";
    }
    return @[@"Saved on this device", @"Catalogs", @"Add to library"][section];
}

- (NSString*)tableView:(UITableView*)view titleForFooterInSection:(NSInteger)section {
    if (!_source && section == 0) {
        return _gamesError.localizedDescription ?: (_saved.count ? nil : @"Import or download homebrew to open it here.");
    }
    return !_source && section == 1 ? _sourcesError.localizedDescription : nil;
}

- (UITableViewCell*)tableView:(UITableView*)view cellForRowAtIndexPath:(NSIndexPath*)path {
    UITableViewCell* cell = [view dequeueReusableCellWithIdentifier:@"item"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"item"];
    }
    UIListContentConfiguration* content = cell.defaultContentConfiguration;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (_source) {
        NSDictionary* game = _source[@"games"][path.row];
        content.text = game[@"title"];
        content.secondaryText = game[@"compatibility"] ?: @"Download details";
    } else if (path.section == 0) {
        content.text = _saved[path.row][@"title"];
        content.secondaryText = @"Open homebrew";
    } else if (path.section == 1) {
        content.text = _sources[path.row][@"title"];
        content.secondaryText = [_sources[path.row][@"address"] length] ? @"Online catalog" : @"Imported catalog";
    } else {
        content.text = @[@"Import NRO from Files", @"Download NRO from URL",
                         @"Import catalog from Files", @"Add catalog URL"][path.row];
    }
    cell.contentConfiguration = content;
    return cell;
}

- (BOOL)tableView:(UITableView*)view canEditRowAtIndexPath:(NSIndexPath*)path {
    return !_source && !_busy && (path.section == 0 || (path.section == 1 && path.row > 0));
}

- (void)tableView:(UITableView*)view commitEditingStyle:(UITableViewCellEditingStyle)style
    forRowAtIndexPath:(NSIndexPath*)path {
    if (style != UITableViewCellEditingStyleDelete || ![self tableView:view canEditRowAtIndexPath:path]) {
        return;
    }
    BOOL game = path.section == 0;
    NSDictionary* item = game ? _saved[path.row] : _sources[path.row];
    NSString* message = game ? @"Remove the saved copy from this device?" : @"Remove this catalog from the library?";
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:item[@"title"]
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction*) {
        [self setBusy:YES];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSError* error = nil;
            BOOL removed = RemoveLibraryRecord(item, game, &error);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self setBusy:NO];
                if (!removed) {
                    [self showMessage:@"Could not remove item" details:error.localizedDescription];
                }
                [self reloadLibrary];
            });
        });
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showMessage:(NSString*)title details:(NSString*)message {
    if (!self.view.window || self.navigationController.topViewController != self) {
        return;
    }
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showSource:(NSDictionary*)source {
    LibraryController* detail = [[LibraryController alloc] init];
    detail->_source = source;
    [self.navigationController pushViewController:detail animated:YES];
}

- (void)tableView:(UITableView*)view didSelectRowAtIndexPath:(NSIndexPath*)path {
    [view deselectRowAtIndexPath:path animated:YES];
    if (_busy) {
        return;
    }
    if (_source) {
        [self confirmGame:_source[@"games"][path.row]];
    } else if (path.section == 0) {
        if (self.openGame) {
            self.openGame(_saved[path.row][@"file"]);
        }
    } else if (path.section == 1) {
        NSDictionary* source = _sources[path.row];
        if (source[@"games"]) {
            [self showSource:source];
        } else {
            [self fetchCatalog:BuiltInCatalogURL title:source[@"title"]];
        }
    } else if (path.row == 0 || path.row == 2) {
        _pickCatalog = path.row == 2;
        UTType* type = _pickCatalog ? UTTypeJSON : [UTType typeWithIdentifier:@"io.github.omarcosdecastro.eglantine.nro"];
        UIDocumentPickerViewController* picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[type] asCopy:NO];
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    } else {
        [self promptURLForCatalog:path.row == 3];
    }
}

- (void)setBusy:(BOOL)busy {
    _busy = busy;
    self.tableView.userInteractionEnabled = !busy;
    self.navigationItem.rightBarButtonItem.enabled = !busy;
    self.navigationItem.prompt = busy ? @"Working…" : nil;
}

- (void)finishGame:(NSError*)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self setBusy:NO];
        if (!error) {
            [NSNotificationCenter.defaultCenter postNotificationName:LibraryChanged object:nil];
        }
        [self showMessage:error ? @"Could not save homebrew" : @"Saved to library"
                  details:error ? error.localizedDescription : @"Select the game under Saved on this device to open it."];
    });
}

- (void)confirmGame:(NSDictionary*)game {
    NSMutableArray* lines = [NSMutableArray array];
    if (game[@"size"]) {
        [lines addObject:[NSByteCountFormatter stringFromByteCount:[game[@"size"] longLongValue]
                                                         countStyle:NSByteCountFormatterCountStyleFile]];
    }
    for (NSString* field in @[@"compatibility", @"license", @"source", @"url"]) {
        if (game[field]) {
            [lines addObject:game[field]];
        }
    }
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:game[@"title"]
        message:[lines componentsJoinedByString:@"\n"] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Download" style:UIAlertActionStyleDefault handler:^(UIAlertAction*) {
        [self downloadGame:game];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)downloadGame:(NSDictionary*)game {
    [self setBusy:YES];
    FetchLibraryFile(LibraryHTTPS(game[@"url"]), HomebrewByteLimit, ^(NSURL* file, NSError* failure) {
        NSError* error = failure;
        if (file) {
            StoreGame(file, game[@"title"], game[@"sha256"], &error);
        }
        [self finishGame:error];
    });
}

- (void)promptURLForCatalog:(BOOL)catalog {
    NSString* title = catalog ? @"Add catalog URL" : @"Download NRO from URL";
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* field) {
        field.placeholder = @"https://";
        field.keyboardType = UIKeyboardTypeURL;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak UIAlertController* weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:catalog ? @"Add" : @"Download" style:UIAlertActionStyleDefault handler:^(UIAlertAction*) {
        NSString* address = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSURL* url = LibraryHTTPS(address);
        if (!url) {
            [self showMessage:@"Invalid address" details:@"Enter an absolute HTTPS address without credentials."];
        } else if (catalog) {
            [self fetchCatalog:address title:[address isEqual:BuiltInCatalogURL] ? @"Switch2Mobile catalog" : address];
        } else {
            NSString* name = url.lastPathComponent.stringByDeletingPathExtension;
            [self downloadGame:@{@"title": name.length ? name : url.host, @"url":address}];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)finishCatalog:(NSURL*)url title:(NSString*)title address:(NSString*)address error:(NSError*)failure {
    NSError* error = failure;
    NSData* data = url ? ReadLocalCatalog(url, &error) : nil;
    NSDictionary* catalog = data ? ParseCatalog(data, &error) : nil;
    NSDictionary* source = catalog ? StoreSource(title, address, catalog, &error) : nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self setBusy:NO];
        if (source) {
            [NSNotificationCenter.defaultCenter postNotificationName:LibraryChanged object:nil];
        }
        if (self.navigationController.topViewController != self) {
            return;
        }
        if (!source) {
            [self showMessage:@"Could not read catalog" details:error.localizedDescription];
        } else if (self->_source) {
            self->_source = source;
            [self.tableView reloadData];
        } else {
            [self showSource:source];
        }
    });
}

- (void)refreshSource {
    [self fetchCatalog:_source[@"address"] title:_source[@"title"]];
}

- (void)fetchCatalog:(NSString*)address title:(NSString*)title {
    [self setBusy:YES];
    FetchLibraryFile(LibraryHTTPS(address), CatalogByteLimit, ^(NSURL* file, NSError* error) {
        [self finishCatalog:file title:title address:address error:error];
    });
}

- (void)documentPicker:(UIDocumentPickerViewController*)picker didPickDocumentsAtURLs:(NSArray<NSURL*>*)urls {
    NSURL* url = urls.firstObject;
    if (!url) {
        return;
    }
    BOOL catalog = _pickCatalog;
    [self setBusy:YES];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (catalog) {
            [self finishCatalog:url title:url.lastPathComponent address:nil error:nil];
        } else {
            NSError* error = nil;
            StoreGame(url, url.lastPathComponent.stringByDeletingPathExtension, nil, &error);
            [self finishGame:error];
        }
    });
}
@end
