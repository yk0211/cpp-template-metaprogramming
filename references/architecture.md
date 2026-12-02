# Overall Architecture and Template Tiering

## 1. Five-layer architecture

Adopting the **Core Template + Shared Runtime + Controlled Instantiation** pattern, the project is divided into five layers:

| Layer | Name | Responsibility | Key mechanisms |
| --- | --- | --- | --- |
| L1 | Compile-time Core | ECS, protocol parsing, state sync, data structures, algorithm and strategy optimization | C++26 / Concepts / constexpr / consteval / CRTP / Static Dispatch |
| L2 | Template Instantiation Control | Limit instance count, define the supported type set explicitly | extern template / Explicit Instantiation / Type Registry |
| L3 | Shared Runtime | Networking, logging, configuration, error handling, compression, encryption, statistics | Non-template Implementation / Type Erasure / Runtime Dispatch |
| L4 | Binary Optimization | Compile optimization, cross-module optimization, dead code removal, identical machine-code merging | Clang/LLVM / ThinLTO / ICF / Section GC |
| L5 | Quality Governance | Continuous monitoring of binary size, template instance count, and runtime performance | Bloaty / llvm-size / llvm-nm / Benchmark / CI |

Core principle: **The Core may be highly templated, but the Core does not mean everything is templated.** Templates handle compile-time specialization of types and algorithms; the shared runtime handles common implementations. This sacrifices neither static optimization on hot core paths nor allows unbounded growth of template combinations.

## 2. Module layout

```
project/
├── CMakeLists.txt
├── cmake/
│   ├── CompilerOptions.cmake
│   ├── Sanitizers.cmake
│   ├── LTO.cmake
│   └── BinarySize.cmake
├── include/core/
│   ├── concepts/    # container.hpp / serializer.hpp / allocator.hpp
│   ├── meta/        # type_list.hpp / type_traits.hpp / static_string.hpp
│   ├── memory/      # object_pool.hpp / arena.hpp / allocator.hpp
│   ├── container/   # flat_map.hpp / small_vector.hpp
│   ├── ecs/         # component.hpp / query.hpp / system.hpp
│   ├── network/     # packet.hpp / protocol.hpp
│   └── sync/        # field.hpp / delta.hpp
├── src/             # memory / network / logging / compression / crypto / runtime (non-template machine code)
├── instantiations/  # vector_inst.cpp / serializer_inst.cpp / pool_inst.cpp
├── benchmarks/
├── tests/
└── tools/binary_size/
```

Key distinctions:

- `include/core`: template implementations and lightweight compile-time logic.
- `src`: shared non-template machine-code implementations wherever possible.
- `instantiations`: manage only types worth instantiating centrally; not every template needs explicit instantiation.

## 3. Separating templates from machine code (most important)

Divide templates into three tiers as the classification basis for each module:

| Tier | Name | Characteristics | Typical modules |
| --- | --- | --- | --- |
| T1 | Fully templated (Hot Path) | Code generated independently per type | ECS Component operations, field access, fixed-capacity containers, protocol field parsing, compile-time strategy selection |
| T2 | Template interface + shared implementation (Balanced) | Templates handle type adaptation, shared implementation handles common work | Network buffers, general memory allocation, common serialization logic, compression and encryption |
| T3 | Fully non-templated (Cold Path) | All callers share one copy of machine code | Logging, configuration, error handling, statistics, management interfaces, monitoring |

### 3.1 Anti-pattern (prohibited)

```cpp
// Anti-pattern: four orthogonal strategies form 5 x 3 x 2 x 4 = 120 combinations,
// each generating a full send pipeline.
template<typename Protocol, typename Compressor, typename Encryptor, typename Allocator>
class NetworkSession {
public:
    void send() {
        // parse -> serialize -> compress -> encrypt -> allocate -> network send
    }
};
```

Problem: compression, encryption, and memory allocation are unrelated to the protocol type but are bound into the same instantiation dimension, causing obvious code bloat.

### 3.2 Recommended design

```cpp
/**
 * @brief Shared network runtime: centralizes common machine code independent of protocol.
 */
class NetworkRuntime {
public:
    /** @brief Send a byte stream. @param data Byte span to send. */
    void send_bytes(std::span<const std::byte> data);

    /** @brief Compress. @param input Input. @param output Output buffer. */
    void compress(std::span<const std::byte> input, std::vector<std::byte>& output);

    /** @brief Encrypt. @param input Input. @param output Output buffer. */
    void encrypt(std::span<const std::byte> input, std::vector<std::byte>& output);
};

/**
 * @brief Templated session: keeps only protocol-related static optimization.
 * @tparam Protocol Protocol type providing encode(Message).
 */
template<typename Protocol>
class NetworkSession {
public:
    /** @param runtime Shared runtime reference; lifetime guaranteed by the caller. */
    explicit NetworkSession(NetworkRuntime& runtime) : runtime_(runtime) {}

    /**
     * @brief Encode and send a message.
     * @tparam Message Protocol message type.
     * @param message Message to send.
     * @return Nothing.
     * @throws Determined by Protocol::encode.
     */
    template<typename Message>
    void send(const Message& message) {
        auto packet = Protocol::encode(message);  // only this step needs static specialization
        runtime_.send_bytes(packet);              // common logic shared
    }
private:
    NetworkRuntime& runtime_;
};
```

Benefits:

- Protocol encoding can be statically optimized; common network send logic is shared.
- Compression/encryption no longer form combinations with every protocol.
- Compression and encryption implementations can be replaced independently later.

Note: if `Protocol::encode()` is itself a large function, each protocol still generates a copy of code; continue analyzing whether its common parts are worth extracting.

### 3.3 When implementations should NOT be shared

When a function meets any of the following conditions, **do not** extract it into a non-template function merely to reduce binary size:

- Called millions of times per frame;
- Has clear type-related optimization opportunities;
- Depends on compile-time constants;
- Inlining can eliminate a large number of instructions.

The final decision criterion is `Cost = RuntimeCost + BinaryCost + MaintenanceCost`, not simply minimizing machine code.

## 4. Recommended template intensity by module (initial reference, not mandatory targets)

| Module | Template intensity |
| --- | --- |
| ECS / Component | High |
| Delta state sync | High |
| Protocol / Serializer | High |
| Memory Pool | Medium-high |
| Container | Medium-high |
| Asio network infrastructure | Medium |
| Encryption / Compression | Low |
| Logging / Monitoring | Low |
| Configuration / Management | Low |
| Wasm Runtime interface | Low (stable boundary) |

For Wasm/VM, the VM, Instance, and resource lifecycle must not turn into a large set of template combinations in the pursuit of TMP: put Guest type adaptation and message type adaptation in the template layer, and put VM lifecycle and WasmEdge call management in the shared Runtime layer.

## 5. Four rollout phases

1. **Phase 1 Establish the baseline**: pin the Clang version, establish a Release build, record ELF and section distribution, record per-module benchmarks, and use Bloaty to find the largest functions and compilation units. Deliver Binary Baseline + Performance Baseline.
2. **Phase 2 Establish the TMP standard**: unify Concepts, standardize constexpr/consteval, standardize template parameters, establish template/non-template separation rules, and create an Explicit Instantiation Registry. Deliver TMP Coding Standard.
3. **Phase 3 Refactor core modules**: containers and memory management, ECS, Protocol, Serializer, Delta Sync; compare performance and size for each module. Deliver Core Template Library.
4. **Phase 4 Compile and link optimization**: ThinLTO, ICF, GC Sections, PGO, Binary Size CI. Deliver Production Build Pipeline.

Do not refactor all modules at once. First build this architecture as a reusable `Core Template Library`, then let business modules depend on it, instead of each business module inventing its own template system.
