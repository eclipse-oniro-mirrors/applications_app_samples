# Copyright (c) 2026 Huawei Device Co., Ltd.
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
# the minimum version of CMake.
cmake_minimum_required(VERSION 3.5.0)
project(UIInfoCollectionInteraction)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

if(DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif()

# Feature core: pure C/C++ static library. It never includes N-API headers and
# does not link ace_napi, so the feature can be reused by any native host.
add_library(uicagent STATIC
    uicagent/collector.cpp
    uicagent/injector.cpp
    uicagent/gesture_observer.cpp
    uicagent/rebuilder.cpp
    uicagent/auto_demo.cpp
    uicagent/uic_json.cpp
    uicagent/callback_registry.cpp)
target_include_directories(uicagent PUBLIC ${NATIVERENDER_ROOT_PATH}/uicagent/include)

# Host adapter: the only module that links ace_napi and touches N-API.
add_library(entry SHARED adapter/napi_init.cpp)
target_include_directories(entry PRIVATE ${NATIVERENDER_ROOT_PATH})
target_link_libraries(entry PUBLIC uicagent)

# [Start ui_change_event_cmake]
find_library(libace-lib ace_ndk.z)

find_library(libnapi-lib ace_napi.z)

find_library(libhilog-lib hilog_ndk.z)

target_link_libraries(entry PUBLIC ${libace-lib} ${libnapi-lib} ${libhilog-lib})
# [End ui_change_event_cmake]

# Node image collection converts the collected PixelMap into an ArkTS image
# object in the adapter, and the rebuild uses the drawable descriptor API.
find_library(libpixelmap-lib pixelmap)

target_link_libraries(entry PUBLIC ${libpixelmap-lib})

# The feature core itself only links the pure C libraries.
target_link_libraries(uicagent PUBLIC ${libace-lib} ${libhilog-lib} ${libpixelmap-lib})
