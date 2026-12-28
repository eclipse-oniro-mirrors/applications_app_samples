cmake_minimum_required(VERSION 3.5.0)
project(Neon)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

add_library(entry SHARED napi_init.cpp cpu_features_stub.cpp)
target_compile_options(entry PRIVATE -Wall -Wextra -Werror -Wno-error=unused-command-line-argument -Wno-unused-parameter)
target_link_libraries(entry PUBLIC libace_napi.z.so)

# [Start neon_cmake_arch_flags]
if (${OHOS_ARCH} STREQUAL "armeabi-v7a")
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -mfpu=neon -mfloat-abi=softfp")
endif ()
# [End neon_cmake_arch_flags]
