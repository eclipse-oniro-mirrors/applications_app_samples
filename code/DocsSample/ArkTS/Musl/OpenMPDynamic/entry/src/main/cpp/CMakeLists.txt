cmake_minimum_required(VERSION 3.5.0)
project(OpenMP)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

add_library(entry SHARED napi_init.cpp)
target_compile_options(entry PRIVATE -Wall -Wextra -Werror -Wno-error=unused-command-line-argument -Wno-unused-parameter)
set(OMP_LIB_NAME omp)
string(CONCAT LOG_LIB hilog_ n dk)
target_link_libraries(entry PUBLIC lib${OMP_LIB_NAME}.so libace_napi.z.so lib${LOG_LIB}.z.so)
