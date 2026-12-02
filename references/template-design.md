# Template Design Guidelines

## 1. Template parameter tiering

All template parameters fall into three categories:

| Category | Examples | Recommended |
| --- | --- | --- |
| Type parameters | `T`, `Allocator` | Recommended |
| Compile-time value parameters (NTTP) | `Capacity`, `Alignment` | Use only when there is real optimization value |
| Policy parameters | `LockPolicy`, `StoragePolicy` | Strictly control combinations |

### 1.1 Correct use of NTTP

Use NTTP only when the capacity truly affects object layout:

```cpp
/**
 * @brief Fixed-capacity vector; capacity participates in object layout.
 * @tparam T Element type.
 * @tparam Capacity Inline capacity affecting stack layout.
 */
template<typename T, std::size_t Capacity>
class FixedVector;
```

### 1.2 Anti-pattern: templating runtime configuration

```cpp
// Anti-pattern: these configurations are runtime behaviors and should not be template
// parameters (would produce 2^4 combinations).
template<typename T, std::size_t Timeout, bool EnableLog,
         bool EnableMetric, bool EnableTrace>
class Service;
```

### 1.3 Recommended: runtime configuration struct

```cpp
/** @brief Service runtime configuration; changes do not create new instances. */
struct ServiceConfig {
    std::chrono::milliseconds timeout;
    bool enable_log;
    bool enable_metric;
    bool enable_trace;
};

/**
 * @brief Service type; only the type parameter T enters the instantiation dimension.
 * @tparam T Type handled by the service.
 */
template<typename T>
class Service {
public:
    /** @param config Runtime configuration. */
    explicit Service(ServiceConfig config);
};
```

Benefit: significantly reduces the number of instantiation combinations.

## 2. Concepts for unified interface constraints

Prefer Concepts over heavy SFINAE.

```cpp
/**
 * @brief Contiguous buffer concept: requires data()/size() with size convertible to size_t.
 * @tparam T Type to check.
 */
template<typename T>
concept ContiguousBuffer = requires(T& buffer) {
    { buffer.data() };
    { buffer.size() } -> std::convertible_to<std::size_t>;
};

/**
 * @brief Serializable concept: requires a static serialize returning size_t.
 * @tparam T Type to check.
 */
template<typename T>
concept Serializable = requires(const T& value, std::span<std::byte> output) {
    { T::serialize(value, output) } -> std::same_as<std::size_t>;
};
```

Usage:

```cpp
/**
 * @brief Process a contiguous buffer.
 * @tparam Buffer Buffer type satisfying ContiguousBuffer.
 * @param buffer Buffer to process.
 */
template<ContiguousBuffer Buffer>
void process(Buffer& buffer);
```

Advantages:

- Clearer constraints and friendlier error messages.
- Reduces complex SFINAE overload systems.
- Easier to maintain common generic interfaces.

**Note**: Concepts do not automatically reduce machine code. Do not create a large number of independent implementations for each constraint combination.

## 3. constexpr / consteval guidelines

| Scenario | Choice |
| --- | --- |
| Compile-time constant computation | `constexpr` |
| Must execute at compile time | `consteval` |
| Compile-time type selection | `if constexpr` |
| Compile-time data structures | `constexpr` |
| Runtime computation | Ordinary function |
| Complex algorithms | Choose based on actual cost |

```cpp
/**
 * @brief Compute an N-bit mask (forced at compile time).
 * @tparam N Number of bits; must be <= 64.
 * @return A 64-bit mask with the low N bits set to 1; all ones when N==64.
 * @throws Nothing; N > 64 triggers a static_assert compile-time error.
 */
template<std::size_t N>
consteval auto make_mask() {
    static_assert(N <= 64);
    if constexpr (N == 64) {
        return ~std::uint64_t{0};
    } else {
        return (std::uint64_t{1} << N) - 1;
    }
}
```

Key reminder: **compile-time computation reduces runtime computation, not necessarily binary size.** If compile-time computation generates many different constant tables, branches, and specialized functions, the final binary can still grow.

## 4. CRTP boundaries

CRTP suits scenarios requiring static polymorphism:

```cpp
/**
 * @brief System base class dispatching statically to the derived update_impl.
 * @tparam Derived Derived system type.
 */
template<typename Derived>
class SystemBase {
public:
    /** @brief Call the derived implementation. */
    void update() {
        static_cast<Derived&>(*this).update_impl();
    }
};

/** @brief Movement system. */
class MovementSystem : public SystemBase<MovementSystem> {
public:
    /** @brief High-performance movement logic. */
    void update_impl();
};
```

Applicable:

- ECS Systems.
- Static policies.
- Fixed algorithm implementations.
- Compile-time-selected executors.

Not applicable:

- Plugins requiring runtime loading.
- Containers composed of many dynamic types.
- Interfaces that must keep a stable ABI across dynamic libraries.

Cost: different `Derived` types produce different instances; CRTP is not a free virtual-function replacement.

## 5. Small traits / metafunction principles

- Small traits, Concepts, and compile-time metafunctions **do not need** explicit instantiation (see `instantiation.md`).
- High-frequency small algorithms usually stay header-only to avoid the complexity of explicit instantiation.
- Avoid unnecessary recursive metaprogramming (template recursion depth governance); prefer modern techniques such as fold expressions, `if constexpr`, and Concepts.
