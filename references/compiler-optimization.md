# Clang / LLVM Compile and Link Optimization

## 1. C++26 compiler support status (important)

Clang's C++26 support is implemented feature by feature; not all features are fully supported. The official status page uses `-std=c++2c` as the C++26 mode entry point and lists features that are unimplemented or partially implemented. In particular, do not assume Clang 21 fully supports C++26.

Rollout recommendations:

- Use verified C++20/23 features in production builds (Clang 21+).
- Verify each new C++26 feature with compile tests and feature-test macros.
- Do not rely on unimplemented Reflection to generate core architecture automatically.
- Establish separate compatibility tests for compiler upgrades.

Reference: <https://clang.llvm.org/cxx_status>

## 2. Release compiler flags

```cmake
target_compile_options(game_server PRIVATE
    $<$<CONFIG:Release>:
        -O3
        -DNDEBUG
        -ffunction-sections
        -fdata-sections
    >
)

target_link_options(game_server PRIVATE
    $<$<CONFIG:Release>:
        -fuse-ld=lld
        -Wl,--gc-sections
        -Wl,--icf=safe
    >
)
```

Standard setting (choose one; do not use both, to avoid duplicate/conflicting standard flags):

- When CMake has verified C++26 support:

```cmake
set_target_properties(game_server PROPERTIES
    CXX_STANDARD 26
    CXX_STANDARD_REQUIRED ON
    CXX_EXTENSIONS OFF
)
```

- When the current Clang/CMake combination still uses `c++2c`:

```cmake
target_compile_options(game_server PRIVATE -std=c++2c)
```

## 3. LTO configuration

Prioritize testing **ThinLTO**. Method A (CMake IPO, recommended as the single management approach):

```cmake
include(CheckIPOSupported)
check_ipo_supported(RESULT ipo_supported OUTPUT ipo_error LANGUAGES CXX)
if(ipo_supported)
    set_property(TARGET game_server PROPERTY INTERPROCEDURAL_OPTIMIZATION_RELEASE TRUE)
endif()
```

Method B (explicit flags):

```cmake
target_compile_options(game_server PRIVATE $<$<CONFIG:Release>:-flto=thin>)
target_link_options(game_server PRIVATE
    $<$<CONFIG:Release>:-flto=thin>
    $<$<CONFIG:Release>:-fuse-ld=lld>
)
```

**Do not use the IPO property and manual LTO flags together**, to avoid duplicate configuration.

Configuration comparison (do not assume ThinLTO always reduces binary size; cross-module inlining can sometimes make code larger):

| Configuration | Runtime performance | Binary size | Build cost |
| --- | --- | --- | --- |
| O3 | High | Possibly larger | Low |
| O3 + ThinLTO | High | Improves depending on case | Medium |
| O3 + Full LTO | High | Improves depending on case | High |
| Oz | May decrease | Usually smaller | Low |

ThinLTO suits incremental builds of large projects; Full LTO has high build cost. Reference: <https://clang.llvm.org/docs/ThinLTO.html>

## 4. PGO (worth focused testing)

For game servers, PGO is often more worthwhile than blindly tweaking templates. Four-phase workflow:

**Phase 1 Profile Generate**

```bash
clang++ -O3 -flto=thin -fprofile-instr-generate ...
```

**Phase 2 Run with realistic load**: use stress tests covering login, gateway, message parsing, ECS updates, state sync, and other hot spots.

**Phase 3 Profile Use**

```bash
llvm-profdata merge -output=game.profdata *.profraw
clang++ -O3 -flto=thin -fprofile-instr-use=game.profdata ...
```

**Phase 4 Verify**: compare P50/P99 latency, throughput, text size, and RSS.

PGO helps the compiler decide which branches are worth optimizing and which functions are worth inlining, which is especially valuable for game servers with many message types and large hot/cold path differences.

## 5. Flags not recommended for direct use

| Flag | Recommendation | Reason |
| --- | --- | --- |
| `-Oz` | Not a performance-build default | Prioritizes size, may sacrifice performance |
| `-fno-inline` | Not recommended | May damage hot-path performance |
| `-fno-exceptions` | Not globally | Changes exception semantics and dependency compatibility |
| `-fno-rtti` | Depends on architecture | Affects RTTI use and ABI |
| `-Wl,--icf=all` | Use with caution | More aggressive than safe; requires checking address-identity semantics |
| `-fvisibility=hidden` | Consider for shared libraries | Requires explicit ABI exports |
| `-mllvm -inline-threshold=...` | Do not tune initially | Review inline reports first |

Although `-ffunction-sections` and `--gc-sections` improve dead-code removal, they can also affect code layout; final decisions must be based on benchmarks.

## 6. Recommended build configuration matrix

| Configuration | Optimization | LTO | Sanitizer | Purpose |
| --- | --- | --- | --- | --- |
| Debug | O0 | None | Optional ASan | Development |
| RelWithDebInfo | O2 | None | Optional | Debugging performance issues |
| Release | O3 | ThinLTO | None | Production (performance baseline) |
| Release-PGO | O3 | ThinLTO | None | Final performance build |
| Release-Size | Oz/O2 | ThinLTO | None | Binary size comparison |

Treat `Release` as the performance baseline and `Release-PGO` as the final production candidate, rather than replacing the performance build with `Release-Size`.

## 7. Recommended toolchain

- **Primary compiler/linker**: Clang (verified stable recent version), LLD, LLVM Profdata, llvm-nm, llvm-size, llvm-objdump.
- **Binary analysis**: Bloaty (size attribution), llvm-cov (coverage).
- **Performance testing**: Google Benchmark, perf, jemalloc profiling.

Reference links:

- <https://clang.llvm.org/cxx_status>
- <https://clang.llvm.org/docs/ThinLTO.html>
- <https://lld.llvm.org>
- <https://github.com/google/bloaty>
- <https://llvm.org/docs/CommandGuide/llvm-profdata.html>
