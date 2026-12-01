// SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#import <Foundation/Foundation.h>

// The caller owns the temporary directory and removes it when the session ends.
NSURL* CopyHomebrew(NSURL* source, NSURL* directory, NSError** error);
