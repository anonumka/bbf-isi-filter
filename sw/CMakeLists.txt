cmake_minimum_required(VERSION 3.12)

set(TARGET_NAME bbf-gse-classifier)
project(${TARGET_NAME})

set(CMAKE_CXX_STANDARD 17)

# ── основная библиотека (без main) ──────────────────────────
add_library(gse-label-filter STATIC
        gse-label-filter.cpp)

target_include_directories(gse-label-filter PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})

# ── основной исполняемый файл ────────────────────────────────
add_executable(${TARGET_NAME} main.cpp)
target_link_libraries(${TARGET_NAME} PRIVATE gse-label-filter)

# ── тесты (Google Test) ──────────────────────────────────────
find_package(GTest QUIET)

if(GTest_FOUND)
    enable_testing()

    add_executable(gse-label-filter-test
            test-gse-label-filter.cpp)

    target_link_libraries(gse-label-filter-test PRIVATE
            gse-label-filter
            GTest::GTest
            GTest::Main)

    include(GoogleTest)
    gtest_discover_tests(gse-label-filter-test)
endif()
