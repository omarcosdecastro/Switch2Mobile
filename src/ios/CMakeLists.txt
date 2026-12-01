# SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
# SPDX-License-Identifier: GPL-3.0-or-later

if (CMAKE_OSX_SYSROOT MATCHES "[Ss]imulator")
    set(EGLANTINE_IOS_PLATFORM iPhoneSimulator)
else()
    set(EGLANTINE_IOS_PLATFORM iPhoneOS)
endif()

add_executable(eglantine-ios MACOSX_BUNDLE
    app.mm
    controller.cpp
    homebrew.mm
    session.mm
)
set_target_properties(eglantine-ios PROPERTIES
    OUTPUT_NAME EglantineMobile
    LINKER_LANGUAGE OBJCXX
    OBJCXX_STANDARD 23
    OBJCXX_STANDARD_REQUIRED ON
    MACOSX_BUNDLE_GUI_IDENTIFIER "io.github.omarcosdecastro.eglantine"
    MACOSX_BUNDLE_BUNDLE_NAME "Switch2Mobile"
    MACOSX_BUNDLE_BUNDLE_VERSION "1"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "0.1.0"
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/Info.plist.in"
    XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1,2"
)
target_compile_options(eglantine-ios PRIVATE -fobjc-arc -fno-rtti)
target_link_libraries(eglantine-ios PRIVATE common core audio_core input_common frontend_common video_core
    SDL3::SDL3 ${PLATFORM_LIBRARIES})

if (TARGET eglantine-moltenvk)
    target_compile_definitions(eglantine-ios PRIVATE EGLANTINE_IOS_METAL=1)
endif()
