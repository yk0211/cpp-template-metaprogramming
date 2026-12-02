#!/bin/sh
# binary_size.sh — one-command binary size analysis for C++ projects
#
# Features:
#   1) ELF/Mach-O section sizes
#   2) Symbols sorted by size (largest N)
#   3) Template symbol counting (deduplicated)
#   4) Bloaty size attribution (sections,symbols,compileunits)
#
# Compatibility: POSIX sh / dash (no bash arrays, process substitution, etc.);
# Linux/macOS/Windows (Git Bash).
# Usage:
#   sh binary_size.sh <binary> [template_regex]
#   sh binary_size.sh build/game_server 'DeltaSync|Serializer|SmallVector'
#
# Missing tools are skipped with a notice; the analysis is not interrupted.

set -u

# ---------- Argument parsing ----------
BIN="$1"
REGEX="${2:-DeltaSync|Serializer|SmallVector}"

if [ -z "$BIN" ]; then
    echo "Usage: sh binary_size.sh <binary> [template_regex]" >&2
    exit 1
fi

if [ ! -f "$BIN" ]; then
    echo "Error: binary not found: $BIN" >&2
    exit 1
fi

# ---------- Tool detection (cross-platform, first available wins) ----------
find_tool() {
    # $1..$n = candidate command names; echo the first found by command -v, else empty
    _candidate=""
    for _candidate in "$@"; do
        if command -v "$_candidate" >/dev/null 2>&1; then
            echo "$_candidate"
            return 0
        fi
    done
    return 1
}

SIZE_TOOL=$(find_tool llvm-size size || true)
NM_TOOL=$(find_tool llvm-nm nm || true)
BLOATY_TOOL=$(find_tool bloaty || true)

echo "=========================================="
echo " Binary Size Report: $BIN"
echo " size tool : ${SIZE_TOOL:-<missing>}"
echo " nm tool   : ${NM_TOOL:-<missing>}"
echo " bloaty    : ${BLOATY_TOOL:-<missing>}"
echo "=========================================="
echo ""

# ---------- 1. Section sizes ----------
echo "---- [1/4] Section sizes ----"
if [ -n "$SIZE_TOOL" ]; then
    "$SIZE_TOOL" -A "$BIN"
else
    echo "Skipped: llvm-size or size is required."
fi
echo ""

# ---------- 2. Symbols sorted by size (largest 100) ----------
echo "---- [2/4] Top 100 symbols by size ----"
if [ -n "$NM_TOOL" ]; then
    "$NM_TOOL" --size-sort -C "$BIN" | tail -100
else
    echo "Skipped: llvm-nm or nm is required."
fi
echo ""

# ---------- 3. Template symbol counting (deduplicated) ----------
echo "---- [3/4] Template symbols (regex: $REGEX) ----"
if [ -n "$NM_TOOL" ]; then
    "$NM_TOOL" -C "$BIN" | grep -E "$REGEX" | sort -u
else
    echo "Skipped: llvm-nm or nm is required."
fi
echo ""

# ---------- 4. Bloaty size attribution ----------
echo "---- [4/4] Bloaty attribution ----"
if [ -n "$BLOATY_TOOL" ]; then
    "$BLOATY_TOOL" "$BIN" -d sections,symbols,compileunits
else
    echo "Skipped: bloaty is required (https://github.com/google/bloaty)."
fi
echo ""

echo "Done. Size regression thresholds: <=2% normal, 2%~5% warning, >5% manual review."
echo "Note: symbol count != machine-code size; compare two builds in the same environment."
