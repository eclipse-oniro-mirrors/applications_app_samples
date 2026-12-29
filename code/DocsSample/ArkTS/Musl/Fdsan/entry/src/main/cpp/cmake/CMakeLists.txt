cmake_minimum_required(VERSION 3.5.0)

string(CONCAT HILOG_LIB hilog_ n dk)

# fdsan double-close demo
add_executable(fdsan_double_close_demo fdsan_double_close_demo.cpp)
target_link_libraries(fdsan_double_close_demo PUBLIC libace_napi.z.so lib${HILOG_LIB}.z.so)
