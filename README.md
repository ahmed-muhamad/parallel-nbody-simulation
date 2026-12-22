# Parallel N-Body Simulation

A two-dimensional gravitational N-body simulation implemented three ways on one shared physics core: a sequential reference solver, a shared-memory OpenMP solver and a distributed-memory MPI solver. Forces are computed by direct pairwise summation (O(N²) per timestep), and all three programs read the same input format and write the same benchmark summary, so their timings are directly comparable.

| | |
|---|---|
| Course | CSE455 High Performance Computing, Ain Shams University |
| Term | Spring 2026 |
| Stack | C++17, OpenMP, MPI (MPICH / MS-MPI), Make, LaTeX |
| Type | Team project, 5 members |

## Results

200 iterations, dt = 0.005, measured on the same machine:

| N | Sequential (s) | OpenMP, 4 threads | MPI, 4 processes |
|---:|---:|---:|---:|
| 32 | 0.0024 | 0.11x | 1.02x |
| 128 | 0.0427 | 1.06x | 2.14x |
| 512 | 0.6924 | 1.80x | 2.42x |

At small N the cost of starting threads and exchanging data outweighs the computation. As N grows, the O(N²) work makes parallel execution worthwhile, and MPI gave the best time at N = 512. Efficiency falls as more workers are added because synchronisation and communication overhead grows. The full tables are in [results/EXPERIMENTAL_RESULTS.md](results/EXPERIMENTAL_RESULTS.md) and the analysis is in the [report](report/report.pdf).

## Design

- **Shared core.** `core/` holds the vector and particle types, the input parser, the force computation with softening, and the integrator. All three executables call the same routines.
- **Consistent timestep.** Each step clears the forces, computes every net force from an unmodified snapshot, then integrates velocity and position, so no particle sees a half-updated state.
- **OpenMP.** Each phase of the timestep is parallelised with `#pragma omp parallel for schedule(static)`. Threads write to disjoint particles, so the implicit barrier at the end of each region is the only synchronisation needed.
- **MPI.** Each rank owns a contiguous block of particles and computes and integrates only that block. The updated state is shared with every rank through `MPI_Allgatherv`. Timing runs between two `MPI_Barrier` calls and is reduced with `MPI_MAX`, so the reported time is that of the slowest rank.

## Build

Linux and macOS (picks a suitable compiler for each target and skips any target whose toolchain is missing):

```sh
./build.sh
```

Windows with MinGW-w64 and MS-MPI:

```powershell
mingw32-make
```

On macOS, Apple clang does not support `-fopenmp`; install Homebrew GCC or `libomp` (`brew install gcc mpich`).

## Run

```sh
./sequential/nbody_seq --input data/case128.txt --output results/seq_summary.txt
./openmp/nbody_omp     --input data/case128.txt --threads 4 --output results/omp_summary.txt
mpirun -n 4 ./mpi/nbody_mpi --input data/case128.txt --output results/mpi_summary.txt
```

`--iterations` and `--dt` override the values in the input header. To run every case (N = 32, 128, 512) with 2 and 4 workers:

```sh
./run_experiments.sh          # Windows: .\run_experiments.ps1
```

Run the programs from the project root, because `data/` and `results/` are referenced by relative path.

## Input and output

```text
N iterations dt G softening        <- header
id mass pos_x pos_y vel_x vel_y    <- one line per particle
```

The output is a key-value summary: implementation, particle count, iterations, parameters, elapsed seconds, and thread or process count. Both formats are specified in [docs/FILE_FORMATS.md](docs/FILE_FORMATS.md).

## Repository structure

```
core/         shared types, physics, input and output, timer
sequential/   reference solver
openmp/       shared-memory solver
mpi/          distributed-memory solver
data/         input cases (a small smoke test and N = 32, 128, 512)
results/      benchmark summaries
report/       LaTeX report and compiled PDF
docs/         file formats, code walkthroughs and course handouts
```

## Documentation

- [Final report](report/report.pdf) ([Markdown version](report/REPORT.md)) and [submitted report](docs/final-report.pdf)
- [Code walkthrough](docs/CODE_WALKTHROUGH.md) and [detailed walkthrough](docs/CODE_WALKTHROUGH_DETAILED.md)
- [Course project brief](docs/HPC%20Project%20Ideas%20SP26.pdf)

## Team

Omar Tamer, Ahmed Ehab El-Baramony, Ahmed Mohamed Mostafa, Hesham El-Afandi, Omar Ashraf.
