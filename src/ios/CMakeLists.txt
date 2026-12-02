# SPDX-FileCopyrightText: Copyright 2026 Eglantine contributors
# SPDX-License-Identifier: GPL-3.0-or-later

if (CMAKE_OSX_SYSROOT MATCHES "[Ss]imulator")
    set(EGLANTINE_IOS_PLATFORM iPhoneSimulator)
else()
    set(EGLANTINE_IOS_PLATFORM iPhoneOS)
endif()

set(ios_resources
    ${PROJECT_SOURCE_DIR}/library/catalog.json
    ${PROJECT_SOURCE_DIR}/examples/mobile-smoke/mobile-smoke.nro
    PrivacyInfo.xcprivacy
)
add_executable(eglantine-ios MACOSX_BUNDLE
    app.mm
    controller.cpp
    homebrew.mm
    library.mm
    library_transfer.mm
    library_controller.mm
    ${ios_resources}
    session.mm
)
set_source_files_properties(${ios_resources} PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
string(TOLOWER "${EGLANTINE_IOS_PLATFORM}" icon_platform)
set(icon_dir "${CMAKE_CURRENT_BINARY_DIR}/AppIcons")
set(icon_resources
    "${icon_dir}/Assets.car"
    "${icon_dir}/AppIcon60x60@2x.png"
    "${icon_dir}/AppIcon76x76@2x~ipad.png"
)
add_custom_command(OUTPUT ${icon_resources}
    COMMAND ${CMAKE_COMMAND} -E make_directory "${icon_dir}"
    COMMAND xcrun actool --compile "${icon_dir}" --platform "${icon_platform}"
        --minimum-deployment-target "${CMAKE_OSX_DEPLOYMENT_TARGET}"
        --target-device iphone --target-device ipad --app-icon AppIcon
        --output-partial-info-plist "${icon_dir}/IconInfo.plist" "${CMAKE_CURRENT_SOURCE_DIR}/Assets.xcassets"
    DEPENDS Assets.xcassets/Contents.json Assets.xcassets/AppIcon.appiconset/Contents.json
        "${PROJECT_SOURCE_DIR}/assets/mobile/app-icon.png"
    VERBATIM
)
set_source_files_properties(${icon_resources} PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
target_sources(eglantine-ios PRIVATE ${icon_resources})

set_target_properties(eglantine-ios PROPERTIES
    OUTPUT_NAME Switch2Mobile
    LINKER_LANGUAGE OBJCXX
    OBJCXX_STANDARD 23
    OBJCXX_STANDARD_REQUIRED ON
    MACOSX_BUNDLE_GUI_IDENTIFIER "io.github.omarcosdecastro.eglantine"
    MACOSX_BUNDLE_BUNDLE_NAME "Switch2Mobile"
    MACOSX_BUNDLE_BUNDLE_VERSION "2"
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
