# C++ Template Programming Standard (TMP-001 ~ TMP-012)

Write the following rules directly into the project's C++ Coding Standard. Each entry contains the rule, requirements, positive/negative examples, and the decision criterion.

## TMP-001 Template parameters

- **Requirement**: keep only necessary compile-time parameters. Type parameters are recommended; NTTPs only when they affect layout/optimization; strictly control policy combinations.
- **Negative example**: making timeout, enable_log, and other runtime configurations into template parameters, producing exponential combinations.
- **Positive example**: put runtime configuration in a `ServiceConfig` struct; only type parameters enter the instantiation dimension.
- **Criterion**: after removing the parameter, can the behavior be expressed at runtime? If yes, remove it.

## TMP-002 Concepts

- **Requirement**: prefer Concepts to constrain new generic interfaces; prohibit introducing complex SFINAE overload systems in new code.
- **Note**: Concepts do not automatically reduce machine code; do not create a separate implementation for every constraint combination.
- **Positive example**: `template<ContiguousBuffer Buffer> void process(Buffer&);`
- **Criterion**: can a clear concept express the constraint and improve error messages?

## TMP-003 Compile-time computation

- **Requirement**: `constexpr` for values computable at compile time; `consteval` only when execution must happen at compile time; never force runtime computation into consteval.
- **Note**: compile-time computation reduces runtime cost but not necessarily binary size (it may produce many constant tables/specializations).
- **Criterion**: must the value be available at compile time? Is the number of compile-time tables/specializations controllable?

## TMP-004 CRTP

- **Requirement**: use only where static polymorphism is explicitly required and the type set is converged (ECS Systems, fixed strategies, compile-time executors).
- **Prohibited**: across dynamic-library ABI boundaries, dynamic-type containers, runtime-loaded plugins.
- **Criterion**: is the Derived set finite and known at compile time? Does it need to cross an ABI boundary?

## TMP-005 Type combinations

- **Requirement**: prohibit meaningless Cartesian products of strategies.
- **Negative example**: `NetworkSession<Protocol, Compressor, Encryptor, Allocator>` → 5×3×2×4 = 120 combinations.
- **Positive example**: split orthogonal dimensions into the shared runtime (NetworkRuntime); the template keeps only protocol static optimization.
- **Criterion**: does a new strategy multiply with existing dimensions? Is the product above a reasonable threshold?

## TMP-006 Large implementations

- **Requirement**: when a template body is large and its type set is finite, prioritize evaluating the split of "template interface + shared non-template implementation" (T2 pattern).
- **Exception**: functions called millions of times per frame, with clear type-related optimization, depending on compile-time constants, or where inlining eliminates many instructions—do not extract them merely to reduce size.
- **Criterion**: does the split lower `Cost = RuntimeCost + BinaryCost + MaintenanceCost`?

## TMP-007 Explicit instantiation

- **Requirement**: centralize explicit instantiation for large templates with finite type sets reused across TUs (`extern template` + `template class`).
- **Not needed**: small traits, Concepts, metafunctions, high-frequency small algorithms, open user-extension interfaces.
- **Note**: definition visibility, types outside the registry are unusable, keep open interfaces header-only.
- **Criterion**: large implementation? Finite type set? Reused across TUs? Only do it when all three hold.

## TMP-008 Inlining

- **Requirement**: never inline blindly just because a function is short; decide based on inline reports and benchmarks.
- **Criterion**: does inlining actually eliminate hot-path instructions? Does it cause size bloat?

## TMP-009 Type Erasure

- **Requirement**: use only at appropriate runtime boundaries (plugins, dynamic-type containers, stable ABI, Type Erasure interfaces).
- **Criterion**: is runtime polymorphism truly needed? Can Concepts + static dispatch replace it?

## TMP-010 Code bloat

- **Requirement**: every new large template must be checked for binary impact with size comparison data (Bloaty / llvm-nm).
- **Criterion**: does the new template trigger CI size regression thresholds (>5% requires manual review)?

## TMP-011 ABI

- **Requirement**: do not expose unnecessary template implementations across dynamic-library boundaries. Put Wasm/VM lifecycle, Instance, and resource management in the shared Runtime layer; put Guest type/message adaptation in the template layer.
- **Criterion**: does the interface cross a dynamic-library boundary? Can it be converged with a stable non-template ABI?

## TMP-012 C++26 features

- **Requirement**: verify compiler implementation status before use (feature-test macro / compile test). Incomplete features such as Reflection must not be infrastructure dependencies.
- **Criterion**: does the target Clang version support it? Is it guarded by a feature-test macro? Are there compatibility tests for compiler upgrades?

## Appendix: Template intensity quick reference

| Module | Intensity | Tier |
| --- | --- | --- |
| ECS / Component | High | T1 |
| Delta state sync | High | T1 |
| Protocol / Serializer | High | T1 (large finite types use T2 + explicit instantiation) |
| Memory Pool / Container | Medium-high | T1/T2 |
| Asio network infrastructure | Medium | T2 |
| Encryption / Compression | Low | T2/T3 |
| Logging / Monitoring / Configuration / Management | Low | T3 |
| Wasm Runtime interface | Low (stable boundary) | T3 |

## Appendix: Comment standard

All public template interfaces, Concepts, and metafunctions must use Doxygen tags (`@brief`, `@tparam`, `@param`, `@return`, `@throws`), with the body written in English, explaining design intent and instance-count impact rather than restating the code. When there is no exception, write `@throws Nothing` or omit the tag.
