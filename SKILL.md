---
name: cpp-template-metaprogramming
description: C++ template metaprogramming (TMP) architecture and engineering standard. Triggers when writing, reviewing, or refactoring C++ template code, designing Concepts/CRTP/constexpr/explicit instantiation, controlling template binary bloat, or configuring Clang/LLVM (ThinLTO/ICF/GC Sections/PGO) build optimization. Targets large game servers, network frameworks, and high-performance infrastructure, with the core goal of "hot-path performance first + strictly controlled binary bloat". Triggers on C++ template metaprogramming, TMP architecture, Concepts, CRTP, constexpr/consteval, NTTP, explicit instantiation, extern template, template bloat, binary size governance, ThinLTO, ICF, PGO, Bloaty, delta sync, game server template design.
agent_created: true
---

# C++ Template Metaprogramming Architecture Standard

## Overview

This skill provides a C++26 template metaprogramming architecture standard for large game servers, network frameworks, and high-performance infrastructure. Its core goal is **hot-path performance first and strictly controlled binary bloat**. It turns the questions of "where templates belong, how far they should go, how to converge the instance count, and how to govern size at link time and in CI" into actionable design principles, review checklists, and a rollout process.

The core architecture pattern is **Core Template + Shared Runtime + Controlled Instantiation**.

> First principle: **The Core may be highly templated, but the Core does not mean everything is templated.** Templates handle compile-time specialization of types and algorithms; the shared runtime handles common machine code. This preserves static optimization on hot paths while preventing unbounded growth of template combinations.

Design goal dimensions:

| Dimension | Goal |
| --- | --- |
| Standard / compiler | C++26 (verified C++20/23 as the production baseline), Clang/LLVM |
| Template scope | Core modules highly templated, boundary modules lightly templated |
| Runtime performance | Static dispatch on hot paths, shared common implementations at runtime |
| Binary size | Control instance count, eliminate duplicate machine code |
| Type safety | Concepts + Strong Types |
| Compile-time computation | constexpr / consteval / if constexpr |
| Link optimization | ThinLTO + ICF(safe) + GC Sections |
| Extensibility | Type Erasure + stable module boundaries |

## When to use

- Designing or reviewing C++ template libraries, containers, serializers, ECS, protocol layers, or state synchronization modules
- Writing/refactoring `template`, `Concepts`, `CRTP`, `constexpr/consteval`, and NTTP code
- Deciding whether a configuration should be a template parameter or a runtime setting
- Handling "binary too large / compilation too slow / instance explosion / duplicate link symbols" problems
- Configuring Clang/LLVM Release/ThinLTO/ICF/GC Sections/PGO builds
- Establishing binary size budgets, template instance budgets, and CI size regression checks
- Implementing typical game-server TMP patterns such as delta sync

Trigger terms: template bloat, explicit instantiation, `extern template`, Concepts, CRTP, `if constexpr`, NTTP, ThinLTO, ICF, PGO, Bloaty, delta sync, binary budget.

## Core philosophy (in priority order)

1. **Static polymorphism removes runtime dispatch cost**: use templates/CRTP for static dispatch on hot paths, eliminating virtual calls and runtime branches.
2. **Explicit instantiation manages finite type sets**: centralize instantiation for large templates with finite type sets reused across translation units (`extern template` + Registry).
3. **Non-template implementations converge common machine code**: extract cold paths (logging/config/errors/statistics) and common logic (network/compression/crypto) into a shared runtime so all callers share one copy of machine code.
4. **Link-time optimization removes redundancy**: use ThinLTO + `--icf=safe` + `--gc-sections` to handle cross-module redundancy and dead code.
5. **Decide with data, not intuition**: verify performance and size with Benchmark / PGO / Bloaty / llvm-nm, following `Cost = RuntimeCost + BinaryCost + MaintenanceCost`.
6. **Verify C++26 features item by item**: incomplete features such as Reflection must not be the architecture foundation; check with feature-test macros and keep verified C++20/23 as the production baseline.

## Mandatory rules (TMP-001 ~ TMP-012, non-negotiable)

1. **TMP-001 Template parameters**: keep only necessary compile-time parameters; move pure runtime configuration (timeout, enable_log, etc.) into runtime config members—never into the template parameter list.
2. **TMP-002 Concepts**: prefer Concepts to constrain new generic interfaces; do not introduce complex SFINAE overload systems in new code; do not create a separate implementation for every constraint combination.
3. **TMP-003 Compile-time computation**: use `constexpr` for values computable at compile time, `consteval` only when execution must happen at compile time; never force runtime computation into consteval. Remember that compile-time computation reduces runtime cost but **does not necessarily reduce binary size**.
4. **TMP-004 CRTP**: use only where static polymorphism is explicitly required and the type set is converged (ECS Systems, fixed strategies); do not treat it as a free virtual-function replacement and do not use it across dynamic-library ABI boundaries.
5. **TMP-005 Type combinations**: prohibit meaningless Cartesian products of strategies (e.g. Protocol × Compressor × Encryptor × Allocator = 120 combinations); split orthogonal dimensions into the shared runtime.
6. **TMP-006 Large implementations**: when a template body is large and its type set is finite, prioritize evaluating the split of "template interface + shared non-template implementation".
7. **TMP-007 Explicit instantiation**: centralize explicit instantiation for large templates with finite type sets reused across TUs; small traits/concepts/metafunctions do not need it.
8. **TMP-008 Inlining**: never inline blindly just because a function is short; decide based on inline reports and benchmarks.
9. **TMP-009 Type Erasure**: use only at appropriate runtime boundaries (plugins, dynamic-type containers, stable ABIs).
10. **TMP-010 Code bloat**: every new large template must be checked for binary impact with size comparison data.
11. **TMP-011 ABI**: do not expose unnecessary template implementations across dynamic library boundaries; keep Wasm/VM lifecycle handling in the shared Runtime layer and Guest adaptation in the template layer.
12. **TMP-012 C++26 features**: verify compiler implementation status before use (feature-test macro / compile test); Reflection must not be an infrastructure dependency.

For complete rules, positive/negative examples, and decision tables, see `references/coding-standard.md`.

## Workflow

### Designing a new template module

1. **Layer placement**: assign the module to one of the five layers (Compile-time Core / Instantiation Control / Shared Runtime / Binary Optimization / Quality Governance); see `references/architecture.md`.
2. **Template tiering**: classify as T1 (fully templated, hot path) / T2 (template interface + shared implementation) / T3 (fully non-templated, cold path); see `references/architecture.md`.
3. **Converge parameters**: review each template parameter against TMP-001 and strip runtime configuration; check strategy combination counts against TMP-005.
4. **Choose constraints**: express interface contracts with Concepts; see `references/template-design.md`.
5. **Plan instantiation**: for large templates with finite type sets, create an explicit instantiation list; see `references/instantiation.md`.
6. **Pre-register governance**: record size budgets and benchmark baselines; see `references/binary-governance.md`.

### Code review

Check the following items one by one (see `references/coding-standard.md` for details):

- **Parameter necessity**: are there template parameters that should be runtime configuration? Do NTTPs have layout/optimization value?
- **Combination explosion**: do multiple strategies/NTTPs produce Cartesian-product instances? Can they be split into the shared runtime?
- **Concepts**: are generic interfaces constrained with Concepts? Are error messages readable?
- **constexpr/consteval**: is runtime logic mistakenly placed in consteval? Is compile-time computation wrongly assumed to reduce size?
- **CRTP boundaries**: does it cross ABI boundaries or get used for dynamic-type containers?
- **Separation decision**: are large templates separated from common implementations? Are cold paths mistakenly templated?
- **Instantiation governance**: are large templates centrally explicitly instantiated? Are `extern template` and definition visibility correct?
- **Bloat evidence**: do new large templates include Bloaty/llvm-nm comparisons and benchmarks?

### Refactoring (reducing bloat)

1. First locate the largest symbols, templates, and compilation units with Bloaty / llvm-nm (see `references/binary-governance.md`).
2. Establish a performance baseline (Benchmark) to avoid "size reduced, performance lost".
3. Change one dimension at a time: first strip runtime configuration parameters, then split orthogonal strategies into the shared runtime, and finally evaluate explicit instantiation.
4. Re-compare size and performance at each step and keep the variant with the lower `Cost = RuntimeCost + BinaryCost + MaintenanceCost`.
5. The user prefers "reverting to the simple solution": when a complex approach yields no benefit, fall back to the simple implementation rather than stacking debugging-style complexity.

### Build and size governance

1. Pin the Clang version, establish a Release baseline, and record ELF size and section distribution.
2. Configure ThinLTO + ICF(safe) + GC Sections; see `references/compiler-optimization.md` and `assets/CompilerOptions.cmake`.
3. Run PGO with realistic workloads (Profile Generate → run → Merge → Use → verify P50/P99, throughput, text size, RSS).
4. Run binary analysis (`scripts/binary_size.sh`) and CI size regression on every Release build (growth >5% requires manual review).

## Comment and code style

- All public template interfaces, Concepts, and metafunctions must use **Doxygen-style** comments including `@param`, `@return`, and `@throws` (write `@throws Nothing` or omit the tag when there is no exception), with the comment body written in **English**.
- Comments explain "why it is designed this way / why instances are converged" rather than restating the code.
- Code contracts (constraints, complexity, impact on instance count) go into Doxygen comments to ease review.
- Example:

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

## Topic references (load on demand)

- `references/architecture.md` — five-layer architecture, module layout, T1/T2/T3 template tiers, template/machine-code separation, anti-patterns and recommended designs.
- `references/template-design.md` — template parameter tiering, Concepts, constexpr/consteval, CRTP boundaries, and code examples.
- `references/instantiation.md` — explicit instantiation system, Instantiation Registry, `extern template` caveats, and instantiation evaluation table.
- `references/delta-sync.md` — complete game-server delta sync example (field metadata / compile-time access / fold expansion / DeltaWriter layering).
- `references/compiler-optimization.md` — Clang/LLVM Release flags, ThinLTO/Full LTO, four PGO phases, C++26 support status, build configuration matrix, and discouraged flags.
- `references/binary-governance.md` — Binary Budget, instance budget, binary analysis workflow, and CI size regression thresholds.
- `references/coding-standard.md` — complete TMP-001 ~ TMP-012 rules, positive/negative examples, decision tables, and template-intensity recommendations.

## Resources

- `scripts/binary_size.sh`: one-command binary analysis (llvm-size -A, llvm-nm --size-sort, template symbol counting, bloaty attribution), dash-compatible and cross-platform (Linux/macOS/Windows via Git Bash).
- `assets/CompilerOptions.cmake`: unified compiler options template (Release/ThinLTO/ICF/GC Sections/C++26 switch).
- `assets/LTO.cmake`: IPO/LTO configuration snippet based on `check_ipo_supported`.
- `assets/BinarySize.cmake`: binary size analysis targets and CI helper configuration.
