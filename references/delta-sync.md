# A Typical Game-Server Example: C++26 Delta State Sync

This is the best module to demonstrate TMP architecture: field types are determined at compile time, field access logic is generated at compile time, only changed fields are detected and encoded at runtime, and the common buffer and network send logic is shared.

## 1. Field metadata

```cpp
#include <array>
#include <cstdint>
#include <tuple>
#include <type_traits>

/**
 * @brief Field descriptor identifying a field with a compile-time member pointer.
 * @tparam Member Non-type template parameter pointing to a member.
 */
template<auto Member>
struct Field {
    static constexpr auto member = Member;
};

/** @brief Player state. */
struct PlayerState {
    std::uint32_t hp{};
    std::uint32_t mp{};
    float x{}, y{}, z{};
    std::uint32_t level{};
};

/** @brief Player field list: each field identified by a compile-time member pointer. */
using PlayerFields = std::tuple<
    Field<&PlayerState::hp>,
    Field<&PlayerState::mp>,
    Field<&PlayerState::x>,
    Field<&PlayerState::y>,
    Field<&PlayerState::z>,
    Field<&PlayerState::level>
>;
```

## 2. Compile-time field access (no runtime reflection / virtual functions)

```cpp
/**
 * @brief Valid field concept: requires Descriptor::member to apply to T.
 * @tparam T Object type.
 * @tparam Descriptor Field descriptor type.
 */
template<typename T, typename Descriptor>
concept ValidField = requires(T& value) {
    value.*Descriptor::member;
};

/**
 * @brief Access a field at compile time, returning a reference.
 * @tparam T Object type.
 * @tparam Descriptor Field descriptor.
 * @param value Target object.
 * @return Lvalue reference to the field.
 * @throws Nothing.
 */
template<typename T, typename Descriptor>
requires ValidField<T, Descriptor>
constexpr decltype(auto) get_field(T& value) noexcept {
    return value.*Descriptor::member;
}
```

## 3. Compile-time generated field comparison (fold expression expansion)

```cpp
#include <bitset>
#include <utility>

/**
 * @brief Delta sync generator producing comparison logic from a field list.
 * @tparam T State type.
 * @tparam Fields Tuple of field descriptors.
 */
template<typename T, typename Fields>
class DeltaSync;

/**
 * @brief Partial specialization of DeltaSync for a tuple.
 * @tparam T State type.
 * @tparam Descriptors Field descriptor pack.
 */
template<typename T, typename... Descriptors>
class DeltaSync<T, std::tuple<Descriptors...>> {
public:
    static constexpr std::size_t field_count = sizeof...(Descriptors);
    using ChangeMask = std::bitset<field_count>;

    /**
     * @brief Compare current and previous state, producing a change bitmap.
     * @param current Current state.
     * @param previous Previously synced state.
     * @return Bitmap of changed fields.
     * @throws Nothing; floating-point comparison strategy must be added per business needs.
     */
    [[nodiscard]] static ChangeMask compare(const T& current, const T& previous) {
        ChangeMask mask;
        compare_impl(current, previous, mask, std::index_sequence_for<Descriptors...>{});
        return mask;
    }
private:
    /**
     * @brief Expand comparison for each field with a fold expression.
     * @tparam I Field index pack.
     */
    template<std::size_t... I>
    static void compare_impl(const T& current, const T& previous,
                             ChangeMask& mask, std::index_sequence<I...>) {
        using FieldTuple = std::tuple<Descriptors...>;
        ([&] {
            using D = std::tuple_element_t<I, FieldTuple>;
            if (current.*D::member != previous.*D::member) {
                mask.set(I);
            }
        }(), ...);  // fold expansion: one lambda call per field
    }
};
```

Usage:

```cpp
using PlayerDeltaSync = DeltaSync<PlayerState, PlayerFields>;
PlayerState current{}, previous{};
auto changes = PlayerDeltaSync::compare(current, previous);
```

This implementation fixes field access at compile time and expands comparison logic with a fold expression, with no runtime reflection and no virtual functions.

## 4. What a production version must add

The above is a teaching skeleton; production environments must also add:

- **Floating-point field comparison strategy**: do not blindly use `!=` for every business field; judge by epsilon / business thresholds.
- Nested structures and array/container fields.
- Field version compatibility and optional fields.
- Network byte order and serialization length.
- Change-state cleanup (update previous after sync).

## 5. Key point: do not template the entire network layer

```cpp
/**
 * @brief DeltaWriter: the non-template layer handles common machine code.
 */
class DeltaWriter {
public:
    /** @brief Write a change mask. @param mask 64-bit mask. */
    void write_mask(std::uint64_t mask);
    /** @brief Write a u32. @param value Value. */
    void write_u32(std::uint32_t value);
    /** @brief Write an f32. @param value Value. */
    void write_f32(float value);
    /** @brief Write a byte stream. @param data Byte span. */
    void write_bytes(std::span<const std::byte> data);
};
```

Responsibility layering:

| Layer | Decides |
| --- | --- |
| Template layer | Which fields changed, which fields need encoding, and the encoding method per field |
| Non-template layer | Buffer growth, network byte order, batch writes, encryption, compression, network send |

Benefit: state sync keeps static field-access efficiency while avoiding generating a full network infrastructure for every Component. This is the most recommended TMP design pattern for game servers (combining architecture L1 + L3 and T1 + T3).
