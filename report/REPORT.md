# Parallel N-Body Simulation Report

## A. Introduction

### Overview of N-Body Simulation

The N-body problem models a system of particles that interact through pairwise gravitational forces. In this project, each particle affects every other particle, so one timestep requires `O(N^2)` force calculations. After computing the net force on each particle, the simulation updates acceleration, velocity, and position using a fixed timestep `dt`.

### Objectives of the Project

The project objectives were:

- implement a correct sequential N-body solver
- implement an OpenMP parallel version
- implement an MPI parallel version
- keep the number of particles and the execution configuration dynamic
- measure execution time and compare the scalability of the three approaches

### Physics Model

This project uses a classical Newtonian N-body gravity model. Each particle attracts every other particle, and the net force on a particle is the sum of all pairwise interactions at the current timestep.

The simulation does not model collisions, rigid-body contact, or a fixed Earth-like gravity field. A softening term is added to the denominator of the force equation to reduce numerical instability when particles move very close to one another.

## B. Implementation Details

### Overall Project Structure

The project is organized into:

- `core/`: shared particle model, configuration, file I/O, timing, and physics logic
- `sequential/`: sequential executable
- `openmp/`: OpenMP executable
- `mpi/`: MPI executable
- `data/`: prepared input cases
- `results/`: generated benchmark summaries
- `report/`: final report
- `docs/`: file format reference and code walkthroughs

### Data Structures Used

The main shared structures are:

- `Vec2`
  - stores 2D coordinates and vector components
- `Particle`
  - `id`
  - `mass`
  - `position`
  - `velocity`
  - `force`
- `SimulationConfig`
  - `particle_count`
  - `iterations`
  - `dt`
  - `gravitational_constant`
  - `softening`

Each implementation uses a `std::vector<Particle>` and follows the same timestep contract:

1. reset forces
2. compute gravitational force from all other particles
3. update velocity from acceleration
4. update position from velocity

### Force Model

For particles `i` and `j`, the implementation computes:

- `dx = x_j - x_i`
- `dy = y_j - y_i`
- `distance_squared = dx^2 + dy^2 + softening^2`
- `distance = sqrt(distance_squared)`
- `inverse_distance_cubed = 1 / (distance_squared * distance)`

The accumulated force uses:

- `scale = G * m_i * m_j * inverse_distance_cubed`
- `F_x += scale * dx`
- `F_y += scale * dy`

After force accumulation:

- `a = F / m`
- `v = v + a * dt`
- `x = x + v * dt`

### Sequential Version

The sequential version follows the reference algorithm directly:

- loop over every particle `i`
- loop over every other particle `j`
- accumulate force on `i`
- update all particles after force computation finishes

### OpenMP Version

The OpenMP version parallelizes the outer particle loop:

- each thread computes the force for a different particle
- threads read the same particle array but write to different `force[i]`
- the update loop is also parallelized because each particle update is independent once forces are ready

This avoids race conditions because threads do not write to the same particle inside the same parallel loop.

### MPI Version

The MPI version distributes contiguous particle ranges across processes:

- each process owns a local subset of particles
- all processes keep a full copy of the current particle state for force computation
- each process computes forces only for its owned range
- each process updates only its owned particles
- updated positions and velocities are exchanged every timestep using `MPI_Allgatherv`

`MPI_Allgatherv` was chosen so the implementation still works when `N` is not divisible by the number of processes.

## C. Results

### Correctness Validation

All three executables use the same shared input parser and core physics routines, which helps keep the mathematical behavior consistent across implementations.

The current submission writes timing summaries rather than per-iteration particle snapshots, so correctness validation in this repository focused on:

- successful execution of the sequential, OpenMP, and MPI programs on the same prepared input cases
- identical simulation parameters across implementations for each case
- shared force and update logic through the common `core/` code

### Experimental Setup

The benchmark cases used in this report were:

- `N = 32`
- `N = 128`
- `N = 512`

Each input file uses:

- `iterations = 200`
- `dt = 0.005`
- `G = 1.0`
- `softening = 1e-6`

OpenMP was tested with `2` and `4` threads. MPI was tested with `2` and `4` processes.

### Experimental Results

#### Case 1: `N = 32`

| Implementation | Workers | Time (s) | Speedup | Efficiency |
|---|---:|---:|---:|---:|
| Sequential | 1 | 0.0024447 | 1.00 | 1.00 |
| OpenMP | 2 threads | 0.0183113 | 0.13 | 0.07 |
| OpenMP | 4 threads | 0.0226908 | 0.11 | 0.03 |
| MPI | 2 processes | 0.0027808 | 0.88 | 0.44 |
| MPI | 4 processes | 0.0023888 | 1.02 | 0.26 |

#### Case 2: `N = 128`

| Implementation | Workers | Time (s) | Speedup | Efficiency |
|---|---:|---:|---:|---:|
| Sequential | 1 | 0.0427318 | 1.00 | 1.00 |
| OpenMP | 2 threads | 0.0388238 | 1.10 | 0.55 |
| OpenMP | 4 threads | 0.0404547 | 1.06 | 0.26 |
| MPI | 2 processes | 0.0269722 | 1.58 | 0.79 |
| MPI | 4 processes | 0.0200022 | 2.14 | 0.53 |

#### Case 3: `N = 512`

| Implementation | Workers | Time (s) | Speedup | Efficiency |
|---|---:|---:|---:|---:|
| Sequential | 1 | 0.6923780 | 1.00 | 1.00 |
| OpenMP | 2 threads | 0.4743650 | 1.46 | 0.73 |
| OpenMP | 4 threads | 0.3838890 | 1.80 | 0.45 |
| MPI | 2 processes | 0.3794970 | 1.82 | 0.91 |
| MPI | 4 processes | 0.2860570 | 2.42 | 0.61 |

### Performance Analysis

The measurements show the expected problem-size trend:

- for `N = 32`, parallel overhead dominates and the sequential solver remains strongest except for a slight MPI improvement at `4` processes
- for `N = 128`, both OpenMP and MPI start to provide useful speedup, with MPI showing the larger gain in this test set
- for `N = 512`, the heavier `O(N^2)` work makes parallelism more worthwhile and MPI achieves the best time among the tested configurations

The results also show that efficiency drops as worker count increases. This is expected because thread management, synchronization, and MPI communication overhead do not disappear as more workers are added.

## D. Discussion

### Challenges Faced

The main challenges were:

- keeping all three implementations logically identical
- preserving a stable particle state within a timestep
- preventing race conditions in OpenMP
- handling non-uniform particle distribution in MPI

### Debugging Strategies

The following strategies were used:

- verify the sequential version first
- keep the physics and file parsing logic in shared `core/` files
- run the same prepared input cases through all three executables
- store summary outputs for later timing comparison

### Observations on Performance

- OpenMP is sensitive to problem size, and very small cases can become slower because the threading overhead is larger than the saved compute time
- MPI introduces communication overhead every timestep, but that cost becomes more acceptable as the particle count grows
- The benchmark data suggests that this workload benefits from parallelism only once the force calculation is large enough to amortize coordination costs

### Load Balancing

The OpenMP version uses a parallel outer loop where each thread handles a subset of particles. Since each particle performs roughly the same amount of arithmetic work, the load is naturally balanced.

The MPI version distributes contiguous ranges of particles and assigns one extra particle to the first few processes when `N % P != 0`. This prevents lost work and keeps the distribution balanced even when the particle count is not perfectly divisible by the number of processes.

### Bottlenecks

The main bottlenecks are:

- `O(N^2)` force computation for all implementations
- thread overhead for small OpenMP runs
- `MPI_Allgatherv` communication cost in the MPI version
- synchronization between timesteps

## E. Conclusion

### Summary of Findings

This project successfully implements the required N-body simulation in:

- sequential form
- OpenMP parallel form
- MPI parallel form

The current benchmark data shows that:

- very small inputs do not benefit much from parallelism
- larger inputs improve the usefulness of both OpenMP and MPI
- MPI achieved the strongest performance among the tested larger cases in this repository

### Possible Improvements

Possible future improvements include:

- adding stricter numerical validation output, such as optional final-state dumps
- using Barnes-Hut or another approximation method to reduce complexity below `O(N^2)`
- improving MPI communication by exchanging only the minimum required state
- experimenting with OpenMP scheduling policies

## Appendix: Output Files Produced During Testing

Examples of generated files:

- `results/case32_seq_summary.txt`
- `results/case32_omp2_summary.txt`
- `results/case32_omp4_summary.txt`
- `results/case32_mpi2_summary.txt`
- `results/case32_mpi4_summary.txt`
