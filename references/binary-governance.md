# Binary Size Governance Standard

## 1. Binary Budget principle

Establish a clear Binary Budget. The following are initial governance rules that can be trialed first, not hard limits on the final ELF size.

## 2. Template instantiation budget

| Metric | Initial governance rule |
| --- | --- |
| New large template instances | Must justify necessity |
| Repeated instantiation of the same template | Check whether it can be instantiated centrally |
| New policy types | Check combination count |
| New NTTPs | Justify compile-time necessity |
| Large inline functions | Must undergo code-size evaluation |
| Added `std::variant` types | Evaluate visitor branch growth |
| Template recursion depth | Avoid unnecessary recursive metaprogramming |

Pay special attention to `std::visit`, multi-level `std::tuple`, multi-strategy combinations, and complex generic lambdas. These mechanisms are not bad in themselves, but they tend to produce many distinct instantiation paths.

## 3. Binary analysis workflow

Run on every Release build:

```bash
# ELF section sizes
llvm-size -A build/game_server

# Symbols sorted by size (largest 100)
llvm-nm --size-sort -C build/game_server | tail -100

# Template symbol counting and deduplication
llvm-nm -C build/game_server \
    | grep -E 'DeltaSync|Serializer|SmallVector' \
    | sort -u

# Binary size attribution
bloaty build/game_server -d sections,symbols,compileunits
```

You can also run this skill's `scripts/binary_size.sh` to generate the report in one command.

Key points for interpreting results:

- Symbol count ≠ machine-code size.
- Template symbols may be inlined or merged by the linker.
- Different symbols may correspond to identical machine code.
- `text`, `rodata`, `data`, and `bss` should be observed separately.
- Compare results across two versions rather than looking only at absolute numbers of the current version.

## 4. CI size regression thresholds

| Change | CI behavior |
| --- | --- |
| Total size growth <= 2% | Normal |
| Growth 2%~5% | Warning |
| Growth > 5% | Require manual review |
| Significant hot-path code growth | Benchmark required |
| Many new template instances | Justification required |

Note: different build machines, compiler versions, linker flags, and debug symbols affect results; comparisons must use the **same build environment**.

## 5. Coordination with performance governance

- Size governance cannot be done in isolation: any refactoring to reduce bloat (template → non-template, explicit instantiation) must record benchmarks at the same time.
- Distinguish "hot-path code growth" from "cold-path/debug data growth": the former requires benchmarks, the latter can be managed with size thresholds.
- PGO data changes inlining decisions and therefore size, so separate baselines are needed for PGO and non-PGO builds.

## 6. CI checklist (before commit)

- [ ] `llvm-size -A` section changes within thresholds
- [ ] `llvm-nm --size-sort` shows no abnormally bloated symbols
- [ ] Template symbol list shows no growth of instances outside the registry
- [ ] Bloaty attribution shows no new huge compilation units
- [ ] Hot-path benchmarks show no regression
- [ ] New large templates have Doxygen comments explaining instance-count impact and necessity
