cmake_minimum_required(VERSION 3.5.0)
project(cpu_features)

add_library(cpu_features STATIC cpu_features.cpp)
target_include_directories(cpu_features PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/../include)
