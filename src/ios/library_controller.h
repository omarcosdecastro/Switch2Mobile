// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#import <UIKit/UIKit.h>

@interface LibraryController : UITableViewController <UIDocumentPickerDelegate>
@property(nonatomic, copy) void (^openGame)(NSURL*);
@end
