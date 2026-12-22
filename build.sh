#!/usr/bin/env bash
# Build the sequential, OpenMP and MPI executables on macOS or Linux.
# The Makefiles target MinGW on Windows; this script is the Unix equivalent.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

CXXFLAGS=(-std=c++17 -O2 -Wall -Wextra -pedantic)
CORE=("core/io.cpp" "core/physics.cpp")
INCLUDE=(-Icore)

# Plain C++ compiler for the sequential build.
CXX="${CXX:-}"
if [ -z "$CXX" ]; then
    if command -v clang++ >/dev/null 2>&1; then
        CXX="clang++"
    elif command -v g++ >/dev/null 2>&1; then
        CXX="g++"
    else
        echo "error: no C++ compiler found (looked for clang++ and g++)" >&2
        exit 1
    fi
fi

# Apple's clang++ rejects -fopenmp, so the OpenMP build needs either a real
# GCC or clang paired with the separately installed libomp.
OMP_CXX=""
OMP_EXTRA=()
if [ -n "${OMP_CXX_OVERRIDE:-}" ]; then
    OMP_CXX="$OMP_CXX_OVERRIDE"
    OMP_EXTRA=(-fopenmp)
else
    for candidate in g++-15 g++-14 g++-13; do
        if command -v "$candidate" >/dev/null 2>&1; then
            OMP_CXX="$candidate"
            OMP_EXTRA=(-fopenmp)
            break
        fi
    done
fi
if [ -z "$OMP_CXX" ] && command -v brew >/dev/null 2>&1; then
    LIBOMP="$(brew --prefix libomp 2>/dev/null || true)"
    if [ -n "$LIBOMP" ] && [ -d "$LIBOMP" ]; then
        OMP_CXX="$CXX"
        OMP_EXTRA=(-Xpreprocessor -fopenmp -I"$LIBOMP/include" -L"$LIBOMP/lib" -lomp)
    fi
fi

echo "==> sequential  ($CXX)"
"$CXX" "${CXXFLAGS[@]}" "${INCLUDE[@]}" "sequential/main.cpp" "${CORE[@]}" -o "sequential/nbody_seq"

if [ -n "$OMP_CXX" ]; then
    echo "==> openmp      ($OMP_CXX)"
    "$OMP_CXX" "${CXXFLAGS[@]}" "${OMP_EXTRA[@]}" "${INCLUDE[@]}" "openmp/main.cpp" "${CORE[@]}" -o "openmp/nbody_omp"
else
    echo "==> openmp      SKIPPED: no OpenMP-capable compiler." >&2
    echo "    Install one with: brew install gcc     (or: brew install libomp)" >&2
fi

if command -v mpic++ >/dev/null 2>&1; then
    echo "==> mpi         (mpic++)"
    mpic++ "${CXXFLAGS[@]}" "${INCLUDE[@]}" "mpi/main.cpp" "${CORE[@]}" -o "mpi/nbody_mpi"
else
    echo "==> mpi         SKIPPED: mpic++ not on PATH." >&2
    echo "    Install an MPI implementation with: brew install mpich   (or: brew install open-mpi)" >&2
fi

echo "done."
