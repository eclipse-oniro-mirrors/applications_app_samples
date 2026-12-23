cmake_minimum_required(VERSION 3.5.0)
project(Fdsan)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

string(CONCAT HILOG_LIB hilog_ n dk)

# NAPI shared library
add_library(entry SHARED napi_init.cpp)
target_compile_options(entry PRIVATE -Wall -Wextra -Werror -Wno-error=unused-command-line-argument)
target_link_libraries(entry PUBLIC libace_napi.z.so lib${HILOG_LIB}.z.so)

# cmake tagged code blocks
add_subdirectory(cmake)
