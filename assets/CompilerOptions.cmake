# CompilerOptions.cmake
# Unified compiler options template for C++ template projects (Clang/LLVM).
# Usage: include(cmake/CompilerOptions.cmake) in the top-level CMakeLists.txt,
#        then target_link_libraries(game_server PRIVATE project_options).

include(CheckIPOSupported)

option(ENABLE_LTO "Enable ThinLTO" ON)
option(ENABLE_BINARY_OPT "Enable binary optimization" ON)
option(ENABLE_PGO "Enable profile guided optimization" OFF)
option(ENABLE_CXX26 "Enable C++26 mode (-std=c++2c)" OFF)

add_library(project_options INTERFACE)

# Compatibility baseline: C++23. See the end of this file for C++26 notes.
target_compile_features(project_options INTERFACE cxx_std_23)

target_compile_options(project_options INTERFACE
    $<$<CONFIG:Release>:
        -O3
        -DNDEBUG
        -ffunction-sections
        -fdata-sections
    >
)

target_link_options(project_options INTERFACE
    $<$<CONFIG:Release>:
        -fuse-ld=lld
    >
)

if(ENABLE_BINARY_OPT)
    target_link_options(project_options INTERFACE
        $<$<CONFIG:Release>:
            -Wl,--gc-sections
            -Wl,--icf=safe
        >
    )
endif()

# LTO: choose either the IPO property or manual -flto flags, not both, to avoid
# duplicate configuration.
if(ENABLE_LTO)
    check_ipo_supported(
        RESULT IPO_SUPPORTED
        OUTPUT IPO_ERROR
        LANGUAGES CXX
    )
    if(IPO_SUPPORTED)
        set_property(
            TARGET project_options
            PROPERTY INTERPROCEDURAL_OPTIMIZATION_RELEASE TRUE
        )
    else()
        message(WARNING "IPO/LTO not supported: ${IPO_ERROR}")
    endif()
endif()

# To use manual LTO instead, disable the IPO block above and use:
#   target_compile_options(project_options INTERFACE $<$<CONFIG:Release>:-flto=thin>)
#   target_link_options(project_options INTERFACE $<$<CONFIG:Release>:-flto=thin>)

# Separate C++26 standard switch (if Clang/CMake still uses c++2c).
# Choose either this or cxx_std_23, not both, to avoid conflicting standard flags.
if(ENABLE_CXX26)
    target_compile_options(project_options INTERFACE -std=c++2c)
    message(STATUS "C++26 mode enabled via -std=c++2c; verify feature-test macros.")
endif()

# Notes:
#   - Do not depend on unimplemented C++26 features (such as Reflection) as
#     infrastructure requirements.
#   - Establish separate compatibility tests after a toolchain upgrade before
#     switching to the official standard mode.
