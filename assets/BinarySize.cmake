# BinarySize.cmake
# Binary size analysis targets and CI helpers (requires LLVM tools and bloaty).
# Usage: after include(cmake/BinarySize.cmake), run
#        `cmake --build build --target binary_size`.

find_program(LLVM_SIZE NAMES llvm-size size)
find_program(LLVM_NM NAMES llvm-nm nm)
find_program(BLOATY NAMES bloaty)

set(_BS_TARGET "$<TARGET_FILE:game_server>")

if(LLVM_SIZE)
    add_custom_target(binary_size_sections
        COMMAND ${LLVM_SIZE} -A ${_BS_TARGET}
        COMMENT "ELF section sizes"
        VERBATIM)
endif()

if(LLVM_NM)
    add_custom_target(binary_size_symbols
        COMMAND ${LLVM_NM} --size-sort -C ${_BS_TARGET}
        COMMENT "Symbols sorted by size"
        VERBATIM)
endif()

if(BLOATY)
    add_custom_target(binary_size_bloaty
        COMMAND ${BLOATY} ${_BS_TARGET} -d sections,symbols,compileunits
        COMMENT "Bloaty size attribution"
        VERBATIM)
endif()

add_custom_target(binary_size
    DEPENDS game_server
    COMMENT "Binary size analysis (see individual targets above)"
)

# CI size regression thresholds (comparison performed in scripts/binary_size.sh
# or an external CI script):
#   <= 2%          normal
#   2% ~ 5%        warning
#   > 5%           manual review
#   significant hot-path growth  benchmark required
# Note: comparisons must use the same build environment (compiler version,
# linker flags, no debug-symbol differences).
