cmake_minimum_required(VERSION 3.16)
project(coldsteel CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()
set(CMAKE_CXX_FLAGS_RELEASE "-O2")

# 源码含中文，MSVC 必须按 UTF-8 解析，否则文字会乱码
if(MSVC)
    add_compile_options(/utf-8)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endif()

option(COLDSTEEL_SDL2 "Link SDL2 for a Linux/macOS window" OFF)

file(GLOB CS_SOURCES
    src/core/*.cpp
    src/render/*.cpp
    src/platform/*.cpp
    src/game/*.cpp
    src/view/*.cpp)

add_library(cs_core STATIC ${CS_SOURCES})

# Windows 原生窗口后端要用到 user32/gdi32
if(WIN32)
    target_link_libraries(cs_core PUBLIC user32 gdi32 winmm)
endif()
target_include_directories(cs_core PUBLIC src)

if(COLDSTEEL_SDL2)
    find_package(SDL2 QUIET)
    if(SDL2_FOUND)
        target_compile_definitions(cs_core PUBLIC COLDSTEEL_WITH_SDL2)
        target_link_libraries(cs_core PUBLIC SDL2::SDL2)
    else()
        message(STATUS "SDL2 not found -> headless build")
    endif()
endif()

add_executable(coldsteel WIN32 src/main.cpp)
if(MSVC)
    target_link_options(coldsteel PRIVATE /ENTRY:mainCRTStartup)
endif()
target_link_libraries(coldsteel PRIVATE cs_core)

add_executable(swing_test src/tests/swing_test.cpp)
target_link_libraries(swing_test PRIVATE cs_core)

add_executable(snapshot src/tests/snapshot.cpp)
target_link_libraries(snapshot PRIVATE cs_core)

add_executable(door_test src/tests/door_test.cpp)
target_link_libraries(door_test PRIVATE cs_core)
if(MSVC AND CMAKE_SIZEOF_VOID_P EQUAL 8)
    include(Canvas.cmake)
endif()
