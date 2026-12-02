# the minimum version of CMake.
cmake_minimum_required(VERSION 3.5.0)
project(NodeAPIAsynchronousTask)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

if(DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif()

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

# entry为本节Promise方式示例所使用的模块，对应napi_init.cpp
add_library(entry SHARED napi_init.cpp)
target_link_libraries(entry PUBLIC libace_napi.z.so)

# entry1为下方callback方式示例所使用的模块，对应callback.cpp
add_library(entry1 SHARED callback.cpp)
target_link_libraries(entry1 PUBLIC libace_napi.z.so)