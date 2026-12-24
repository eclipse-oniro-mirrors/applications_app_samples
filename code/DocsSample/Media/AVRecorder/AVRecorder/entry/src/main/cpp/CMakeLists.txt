cmake_minimum_required(VERSION 3.5.0)
project(AVRecorderNDK)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

if(DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif()

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

add_library(entry SHARED avrecorder_ndk.cpp)

target_link_libraries(entry PUBLIC libace_napi.z.so)
# [Start CMake_lib_avrecorder]
target_link_libraries(entry PUBLIC libavrecorder.so)
# [End CMake_lib_avrecorder]
target_link_libraries(entry PUBLIC libohcamera.so)
# [Start CMake_lib_nativelogger]
target_link_libraries(entry PUBLIC libhilog_ndk.z.so)
# [End CMake_lib_nativelogger]
target_link_libraries(entry PUBLIC libnative_window.so)
# [Start CMake_lib_native_media_core]
target_link_libraries(entry PUBLIC libnative_media_core.so)
# [End CMake_lib_native_media_core]
# [Start CMake_lib_ability_runtime]
target_link_libraries(entry PUBLIC libability_runtime.so)
# [End CMake_lib_ability_runtime]
target_link_libraries(entry PUBLIC libmedia_asset_manager.so)