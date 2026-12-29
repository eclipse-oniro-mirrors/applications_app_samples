# the minimum version of CMake.
cmake_minimum_required(VERSION 3.5.0)
project(AVMetadataExtractorNDK)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

if(DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif()

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

add_library(entry SHARED napi_init.cpp)
# [Start TargetLinkLibraries1]
target_link_libraries(entry PUBLIC libavimage_generator.so libace_napi.z.so)
# [End TargetLinkLibraries1]
# [Start TargetLinkLibraries2]
target_link_libraries(entry PUBLIC libpixelmap.so libpixelmap_ndk.z.so)
# [End TargetLinkLibraries2]
# [Start TargetLinkLibraries3]
target_link_libraries(entry PUBLIC libhilog_ndk.z.so)
# [End TargetLinkLibraries3]
# [Start TargetLinkLibraries4]
target_link_libraries(entry PUBLIC libavmetadata_extractor.so libnative_media_core.so)
# [End TargetLinkLibraries4]
