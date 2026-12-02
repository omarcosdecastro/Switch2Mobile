// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#import <Foundation/Foundation.h>

// A valid local URL remains readable only for the duration of the coordinated callback.
BOOL ReadHomebrew(NSURL* source, NSError** error,
                  BOOL (^accessor)(NSURL* readable, uint64_t fileSize, NSError** operationError));
