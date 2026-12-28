cmake_minimum_required(VERSION 3.5.0)
project(CpuFeatures)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

add_library(entry SHARED napi_init.cpp)
target_compile_options(entry PRIVATE -Wall -Wextra -Werror -Wno-error=unused-command-line-argument)

# [Start cpu_features_cmake]
add_subdirectory(cpu_features) # 添加子目录到工程
target_link_libraries(entry PUBLIC cpu_features) # 添加需要链接依赖的库文件
# [End cpu_features_cmake]

target_link_libraries(entry PUBLIC libace_napi.z.so)
