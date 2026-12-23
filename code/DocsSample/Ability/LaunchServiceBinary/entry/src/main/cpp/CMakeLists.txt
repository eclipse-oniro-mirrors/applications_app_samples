# the minimum version of CMake.
cmake_minimum_required(VERSION 3.5.0)
project(LaunchServiceBinary)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

if(DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif()

include_directories(${NATIVERENDER_ROOT_PATH})

add_executable(demo_daemon
    demo_daemon.cpp
)
target_link_libraries(demo_daemon PUBLIC
    libhilog_ndk.z.so
)

add_executable(demo_daemon_ipc
    demo_daemon_ipc.cpp
)
target_link_libraries(demo_daemon_ipc PUBLIC
    libhilog_ndk.z.so
    libipc_capi.so
    libability_runtime.so
)
