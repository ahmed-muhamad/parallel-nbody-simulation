#!/usr/bin/env bash
# Run the prepared N = 32, 128 and 512 benchmark cases across all three
# implementations and write summary files into results/.
# Unix equivalent of run_experiments.ps1.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

CASES=(32 128 512)
CONFIGS=(2 4)

SEQ="sequential/nbody_seq"
OMP="openmp/nbody_omp"
MPI="mpi/nbody_mpi"

for binary in "$SEQ" "$OMP" "$MPI"; do
    if [ ! -x "$binary" ]; then
        echo "error: $binary is missing. Run ./build.sh first." >&2
        exit 1
    fi
done

if ! command -v mpirun >/dev/null 2>&1; then
    echo "error: mpirun is not on PATH." >&2
    exit 1
fi

echo "Cleaning up old result files..."
rm -f results/*.txt

mkdir -p results

for c in "${CASES[@]}"; do
    input="data/case${c}.txt"

    echo "----------------------------------------"
    echo "Running Case $c"
    echo "----------------------------------------"

    echo " -> Sequential"
    "./$SEQ" --input "$input" --output "results/case${c}_seq_summary.txt"

    for threads in "${CONFIGS[@]}"; do
        echo " -> OpenMP ($threads threads)"
        "./$OMP" --input "$input" --threads "$threads" --output "results/case${c}_omp${threads}_summary.txt"
    done

    for procs in "${CONFIGS[@]}"; do
        echo " -> MPI ($procs processes)"
        mpirun -n "$procs" "./$MPI" --input "$input" --output "results/case${c}_mpi${procs}_summary.txt"
    done
done

echo "========================================"
echo "All experiments completed."
echo "========================================"
