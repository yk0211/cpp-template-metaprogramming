# Explicit Instantiation Management System (Instantiation Registry)

## 1. When explicit instantiation is needed

Not every template needs explicit instantiation. Only templates with the following characteristics are managed centrally:

1. Large template implementation;
2. Finite set of instantiated types;
3. Reused across multiple translation units;
4. Not an open template interface requiring extension by arbitrary user types.

## 2. Evaluation table

| Template category | Explicit instantiation |
| --- | --- |
| Small traits | Not needed |
| Concepts | Not needed |
| Compile-time metafunctions | Not needed |
| Large containers | Evaluate before use |
| Large serializers | Recommended |
| Fixed message types | Recommended |
| User-defined components | Usually not needed |
| High-frequency small algorithms | Usually not needed |

## 3. Standard example: small_vector

`small_vector.hpp` (declaration + `extern template` to suppress implicit instantiation):

```cpp
#pragma once
#include <cstddef>
#include <cstdint>

/**
 * @brief Small vector; hidden implementations are provided only for registered types.
 * @tparam T Element type; must be in the instantiation list.
 */
template<typename T>
class SmallVector {
public:
    /** @brief Reserve capacity. @param size Target capacity. */
    void reserve(std::size_t size);
    /** @brief Resize. @param size Target size. */
    void resize(std::size_t size);
    /** @brief Get current size. @return Number of elements. */
    [[nodiscard]] std::size_t size() const noexcept;
private:
    T* data_{};
    std::size_t size_{};
    std::size_t capacity_{};
};

// extern template: suppress implicit instantiation for these types so each TU
// does not generate its own copy.
extern template class SmallVector<std::uint32_t>;
extern template class SmallVector<std::uint64_t>;
```

`small_vector.cpp` (definitions + centralized explicit instantiation):

```cpp
#include "small_vector.hpp"

template<typename T>
void SmallVector<T>::reserve(std::size_t size) { /* implementation */ }

template<typename T>
void SmallVector<T>::resize(std::size_t size) { /* implementation */ }

template<typename T>
std::size_t SmallVector<T>::size() const noexcept { return size_; }

// One copy of machine code shared by all TUs.
template class SmallVector<std::uint32_t>;
template class SmallVector<std::uint64_t>;
```

## 4. Key caveats (common mistakes)

- **Definition visibility**: when template definitions live in a `.cpp`, the definitions for supported instances must be visible at the point of instantiation. Usually keep the definitions and the `template class` directives in the same `.cpp`.
- **Types outside the list are unusable**: types not in the list cannot use these hidden implementations—the linker will report undefined symbols. For templates that need user-defined types, keeping a header-only interface is more appropriate.
- **Do not explicitly instantiate every template**: small functions are not worth the added complexity.
- **Keep open interfaces header-only**: templates allowing arbitrary user type extension (such as Serializer concept interfaces) must not hide implementations.

## 5. Instantiation Registry

Create a registration list for each controlled template to centrally manage the supported type set:

```
instantiations/
├── vector_inst.cpp        # SmallVector<uint32_t>, SmallVector<uint64_t>
├── serializer_inst.cpp    # PlayerState, NpcState, ...
└── pool_inst.cpp          # ObjectPool<Packet>, ObjectPool<Entity>, ...
```

Governance requirements:

- Every new instance must state its necessity (corresponds to TMP-007, TMP-010).
- When the same template is repeatedly instantiated across TUs, check whether it can be instantiated centrally.
- When adding a policy type, check the combination count (corresponds to TMP-005).
- Count template symbols in CI (see `binary-governance.md`) to prevent silent growth of instances outside the list.

## 6. Cooperation with link-time optimization

- Explicit instantiation reduces duplicate generation across translation units and complements `--icf=safe` (merge identical machine code) and `--gc-sections` (remove dead code).
- ThinLTO performs cross-module function import and inlining, which can make code larger; explicit instantiation provides a stable convergence point for comparing size changes.
- For "large serializers / fixed message types" with finite type sets, explicit instantiation + ThinLTO is usually more controllable than pure header-only.
