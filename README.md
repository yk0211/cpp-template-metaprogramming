# cpp-template-metaprogramming

**A practical C++ template metaprogramming architecture and engineering standard for large game servers, network frameworks, and high-performance infrastructure.**

[![C++](https://img.shields.io/badge/C%2B%2B-20%2F23%2F26-blue.svg)](https://isocpp.org/)
[![Toolchain](https://img.shields.io/badge/toolchain-Clang%2FLLVM-orange.svg)](https://clang.llvm.org/)
[![Format](https://img.shields.io/badge/format-WorkBuddy%20skill-purple.svg)](SKILL.md)

This repository serves two purposes:

- an **AI-agent skill** ([`SKILL.md`](SKILL.md)) that activates when writing, reviewing, or refactoring C++ template code; and
- a **self-contained engineering standard** that a team can read and adopt without the agent.

> **First principle:** *The Core may be highly templated, but the Core does not mean everything is templated.* Templates handle compile-time specialization of types and algorithms; a shared runtime handles common machine code. This keeps static optimization on hot paths while preventing unbounded growth of template combinations.

The goal is **hot-path performance first, with strictly controlled binary bloat**, decided by measurement rather than intuition:

`Cost = RuntimeCost + BinaryCost + MaintenanceCost`

---

## Why this exists

Template metaprogramming solves real problems in large C++ systems — static dispatch, zero-cost abstraction, compile-time field access — but unchecked it produces:

- **Cartesian-product instantiation**: `Protocol(5) x Compressor(3) x Encryptor(2) x Allocator(4) = 120` complete copies of the send path;
- **binary bloat** from runtime configuration accidentally placed in template parameter lists;
- **slow builds** from repeating one large definition in every translation unit;
- **fragile infrastructure** when unfinished C++26 features (for example Reflection) are treated as available.

This repository turns those failure modes into concrete design rules, review checklists, and a four-phase rollout process.

---

## Core principles (in priority order)

1. **Static polymorphism removes runtime dispatch cost** — templates/CRTP for hot-path static dispatch, no virtual calls or runtime branches.
2. **Explicit instantiation manages finite type sets** — centralize large templates reused across translation units (`extern template` + Registry).
3. **Non-template implementations converge common machine code** — logging, config, errors, statistics, networking, compression, and crypto live in a shared runtime.
4. **Link-time optimization removes redundancy** — ThinLTO + `--icf=safe` + `--gc-sections`.
5. **Decide with data, not intuition** — Benchmark / PGO / Bloaty / llvm-nm validate both speed and size.
6. **Verify C++26 features item by item** — feature-test macros and compile tests; verified C++20/23 remains the production baseline.

---

## Architecture at a glance

### Five layers

| Layer | Responsibility |
| --- | --- |
| 1. Compile-time Core | Concepts, constexpr/consteval, CRTP, static dispatch, ECS/protocol/state sync |
| 2. Template Instantiation Control | `extern template`, explicit instantiation, Type Registry |
| 3. Shared Runtime | Non-template implementations, type erasure, runtime dispatch |
| 4. Binary Optimization | ThinLTO, ICF, section GC, cross-module optimization |
| 5. Quality Governance | Bloaty, llvm-size, llvm-nm, benchmarks, CI size regression |

### Template tiers

| Tier | Scope | Typical modules |
| --- | --- | --- |
| **T1 — fully templated** | Hot path, one code path per type | ECS components, field access, fixed-capacity containers, protocol field parsing |
| **T2 — template interface + shared implementation** | Balanced | Network buffers, allocation, serialization common logic, compression, crypto |
| **T3 — fully non-templated** | Cold path, one copy of machine code | Logging, configuration, error handling, statistics, management interfaces |

Details, anti-patterns, and the recommended design: [references/architecture.md](references/architecture.md).

---

## Repository layout

```text
cpp-template-metaprogramming/
├── SKILL.md                          # Skill entry point: philosophy, rules, workflows
├── README.md                         # This file
├── references/
│   ├── architecture.md               # Five layers, module layout, T1/T2/T3 tiering
│   ├── template-design.md            # Parameter tiering, Concepts, constexpr/consteval, CRTP
│   ├── instantiation.md              # Explicit instantiation and Instantiation Registry
│   ├── delta-sync.md                 # Game-server delta sync, end-to-end example
│   ├── compiler-optimization.md      # Clang/LLVM flags, ThinLTO, PGO, C++26 status
│   ├── binary-governance.md          # Binary Budget, analysis workflow, CI thresholds
│   └── coding-standard.md            # TMP-001 ~ TMP-012 with positive/negative examples
├── assets/
│   ├── CompilerOptions.cmake         # Unified Release/ThinLTO/ICF/GC Sections options
│   ├── LTO.cmake                     # IPO/LTO snippet based on check_ipo_supported
│   └── BinarySize.cmake              # Size analysis targets and CI helpers
└── scripts/
    └── binary_size.sh                # One-command size analysis (POSIX sh, cross-platform)
```

---

## Documentation map

| Document | Read it when you need… |
| --- | --- |
| [SKILL.md](SKILL.md) | The entry point: when to apply the standard, mandatory rules, four workflows |
| [architecture.md](references/architecture.md) | Deciding where a module belongs and how far templating should go |
| [template-design.md](references/template-design.md) | Writing Concepts, `constexpr`/`consteval`, CRTP, and parameter lists |
| [instantiation.md](references/instantiation.md) | Setting up `extern template` and a finite instantiation list |
| [delta-sync.md](references/delta-sync.md) | A concrete game-server state-sync implementation with field metadata |
| [compiler-optimization.md](references/compiler-optimization.md) | Release flags, LTO choices, PGO pipeline, build matrix, C++26 support |
| [binary-governance.md](references/binary-governance.md) | Budgets, symbol analysis, and CI regression thresholds |
| [coding-standard.md](references/coding-standard.md) | Full rule text, decision tables, and template-intensity quick reference |

---

## Quick start

### Install as a WorkBuddy skill

```sh
git clone <repository-url> cpp-template-metaprogramming
cp -r cpp-template-metaprogramming "$HOME/.workbuddy/skills/"
# Windows (Git Bash): cp -r cpp-template-metaprogramming "$USERPROFILE/.workbuddy/skills/"
```

The skill is then available at user level across projects. It loads automatically on triggers such as *template bloat*, *explicit instantiation*, *Concepts*, *CRTP*, *ThinLTO*, or *delta sync*.

### Adopt as a team standard

Copy `references/coding-standard.md` into your engineering handbook and include `assets/CompilerOptions.cmake` from the top-level `CMakeLists.txt`:

```cmake
include(cmake/CompilerOptions.cmake)
target_link_libraries(game_server PRIVATE project_options)
```

### Run the binary analyzer

```sh
sh scripts/binary_size.sh build/game_server 'DeltaSync|Serializer|SmallVector'
```

It reports section sizes, the top 100 symbols by size, deduplicated template symbols, and Bloaty attribution. Missing tools are skipped with a notice instead of aborting.

---

## The 12 rules at a glance

| Rule | Summary |
| --- | --- |
| TMP-001 | Keep only necessary compile-time parameters; runtime configuration belongs in runtime config |
| TMP-002 | Prefer Concepts for new generic interfaces; no new SFINAE overload systems |
| TMP-003 | `consteval` only when execution must be compile time; compile time does not imply smaller binaries |
| TMP-004 | CRTP only for required static polymorphism with a converged type set; never across ABI boundaries |
| TMP-005 | No meaningless Cartesian products of strategies; split orthogonal dimensions into the runtime |
| TMP-006 | Evaluate splitting large template bodies into template interface + shared implementation |
| TMP-007 | Centralize explicit instantiation for large templates with finite type sets |
| TMP-008 | Do not inline blindly because a function is short; use inline reports and benchmarks |
| TMP-009 | Type erasure only at real runtime boundaries (plugins, dynamic containers, stable ABIs) |
| TMP-010 | Every new large template must be checked for binary impact |
| TMP-011 | Do not expose unnecessary template implementations across dynamic-library boundaries |
| TMP-012 | Verify compiler support before using C++26 features; Reflection is not an infrastructure dependency |

Full text, examples, and decision tables: [references/coding-standard.md](references/coding-standard.md).

---

## Tooling

### Build configuration matrix

| Configuration | Optimization | LTO | Sanitizer | Purpose |
| --- | --- | --- | --- | --- |
| Debug | O0 | none | optional ASan | Development |
| RelWithDebInfo | O2 | none | optional | Performance debugging |
| Release | O3 | ThinLTO | none | Performance baseline |
| Release-PGO | O3 | ThinLTO | none | Final production candidate |
| Release-Size | Oz/O2 | ThinLTO | none | Binary-size comparison |

ThinLTO is not guaranteed to shrink a binary — cross-module inlining can make it larger. Always compare under the same toolchain.

### PGO pipeline

1. Build with `-fprofile-instr-generate`.
2. Run a realistic load (login, gateway, message parsing, ECS update, delta sync).
3. Merge profiles with `llvm-profdata merge`.
4. Rebuild with `-fprofile-instr-use`.
5. Verify P50/P99 latency, throughput, text size, and RSS.

### Size regression thresholds

| Growth | CI action |
| --- | --- |
| <= 2% | Normal |
| 2% ~ 5% | Warning |
| > 5% | Manual review required |
| Hot-path growth | Benchmark required |

---

## Example: compile-time mask

```cpp
/**
 * @brief Compute an N-bit mask at compile time.
 * @tparam N Number of bits; must be <= 64.
 * @return A 64-bit mask with the low N bits set to 1.
 * @throws Nothing; N > 64 triggers a static_assert compile-time error.
 */
template<std::size_t N>
consteval std::uint64_t make_mask() {
    static_assert(N <= 64);
    if constexpr (N == 64) {
        return ~std::uint64_t{0};
    } else {
        return (std::uint64_t{1} << N) - 1;
    }
}
```

Public template interfaces, Concepts, and metafunctions use Doxygen comments with `@param`, `@return`, and `@throws`; the comment body is written in English.

---

## Production rollout

| Phase | Deliverable |
| --- | --- |
| 1. Establish baseline | Fixed Clang version, Release build, ELF/section sizes, benchmarks, Bloaty report |
| 2. Establish TMP standard | Unified Concepts, parameter rules, template/non-template separation, Instantiation Registry |
| 3. Refactor core modules | Containers and memory, ECS, protocol, serializer, delta sync — each with size and performance comparison |
| 4. Build and link optimization | ThinLTO, ICF, GC Sections, PGO, binary-size CI |

Do not refactor everything at once. Keep the variant with the lower combined cost, and revert to the simple solution when a complex approach yields no measurable benefit.

---

## FAQ

**Does compile-time computation reduce binary size?** Not necessarily. It reduces runtime work; generating many distinct constant tables, branches, or specializations can still grow the binary.

**Should every template be explicitly instantiated?** No. Traits, Concepts, metafunctions, and small hot algorithms stay header-only. Explicit instantiation is for large templates with a finite, reused type set.

**Can we rely on C++26 Reflection today?** No. Clang implements C++26 features incrementally (the mode is `-std=c++2c`), and Reflection is not complete. Check feature-test macros and keep verified C++20/23 as the production baseline.

**Is `--icf=all` better than `--icf=safe`?** Not by default. `all` is more aggressive and can break code that depends on distinct function addresses. Prefer `safe` unless you have verified the address-identity semantics.

---

## Contributing

- Keep `SKILL.md` and the corresponding `references/*.md` in sync when changing a rule.
- Write documentation and code comments in English.
- Add a positive and a negative example for every new rule.
- Keep shell scripts POSIX sh / dash compatible — no arrays, no process substitution.
- Update size or benchmark evidence when changing optimization recommendations.
