# LTO.cmake
# IPO/LTO configuration snippet based on check_ipo_supported.
# Choose either this or the LTO block in CompilerOptions.cmake, not both, to
# avoid duplicate configuration.

include(CheckIPOSupported)

option(ENABLE_LTO "Enable link-time optimization (ThinLTO)" ON)

if(ENABLE_LTO)
    check_ipo_supported(
        RESULT IPO_SUPPORTED
        OUTPUT IPO_ERROR
        LANGUAGES CXX
    )
    if(IPO_SUPPORTED)
        set_property(
            TARGET game_server
            PROPERTY INTERPROCEDURAL_OPTIMIZATION_RELEASE TRUE
        )
        message(STATUS "IPO/LTO enabled for target game_server (Release).")
    else()
        message(WARNING "IPO/LTO not supported, falling back: ${IPO_ERROR}")
    endif()
endif()

# Alternative: explicit ThinLTO flags (enable after disabling the IPO block above).
# Suitable for scenarios requiring precise control over lld / thin:
#
# target_compile_options(game_server PRIVATE $<$<CONFIG:Release>:-flto=thin>)
# target_link_options(game_server PRIVATE
#     $<$<CONFIG:Release>:-flto=thin>
#     $<$<CONFIG:Release>:-fuse-ld=lld>
# )
