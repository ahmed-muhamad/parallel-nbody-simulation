# Code Walkthrough

This file explains the main source files that make up the project:

- every file in `core/`
- `sequential/main.cpp`
- `openmp/main.cpp`
- `mpi/main.cpp`

It covers what each file does, why it exists, and how the files connect together.

## Big Picture

All three implementations follow the same simulation logic:

1. read the input file
2. store particles and simulation settings
3. repeat for each iteration:
   - reset forces
   - compute gravitational force on each particle
   - update velocity and position
4. measure execution time
5. optionally write a summary file

The `core/` folder contains the shared logic so that the sequential, OpenMP, and MPI versions all use the same data structures and the same physics formulas.

---

## `core/config.hpp`

### Purpose

This file defines the global simulation settings in one struct.

### What it contains

`SimulationConfig` stores:

- `particle_count`: how many particles exist
- `iterations`: how many timesteps to run
- `dt`: timestep size
- `gravitational_constant`: the value of `G`
- `softening`: a small stabilizing value used in the force formula

### Why it matters

Instead of passing many separate variables around, the program passes one `SimulationConfig` object. This makes the code cleaner and keeps all run settings grouped together.

### Design rationale

`SimulationConfig` is the shared parameter object for the whole simulation. It keeps the runtime settings consistent across the sequential, OpenMP, and MPI builds.

---

## `core/vec2.hpp`

### Purpose

This file defines the simplest math type in the project: a 2D vector.

### What it contains

`Vec2` has:

- `x`
- `y`

Both are `double` values initialized to zero.

### Why it matters

The project is a 2D N-body simulation, so the same type is reused for:

- position
- velocity
- force

### Design rationale

A single small `Vec2` struct backs position, velocity, and force, so all three use the same data type and the code stays consistent.

---

## `core/particle.hpp`

### Purpose

This file defines the particle model used in all implementations.

### What it contains

Each `Particle` stores:

- `id`: particle identifier
- `mass`: particle mass
- `position`: current 2D position
- `velocity`: current 2D velocity
- `force`: accumulated force for the current timestep

### Why it matters

This struct is the central simulation state. Every version of the solver works on a `std::vector<Particle>`.

### Design rationale

Each particle stores permanent state such as mass alongside changing state such as position, velocity, and current force. The force is recomputed every iteration.

---

## `core/physics.hpp`

### Purpose

This file declares the shared physics functions.

### What it contains

It declares three functions:

- `compute_force_for_particle(...)`
- `reset_forces(...)`
- `update_particles(...)`

### Why it matters

This header separates the interface from the implementation. The three executables include this file and call the same shared physics logic.

### Design rationale

The physics is exposed through a small interface so all three implementations reuse the same formulas and update rules.

---

## `core/physics.cpp`

### Purpose

This file implements the actual N-body physics.

### `compute_force_for_particle(...)`

This function computes the net gravitational force on one particle.

For a particle `i`, it:

1. loops over all particles `j`
2. skips `j == i` so a particle does not interact with itself
3. computes:
   - `dx = x_j - x_i`
   - `dy = y_j - y_i`
4. computes softened distance:
   - `distance_squared = dx^2 + dy^2 + softening^2`
   - `distance = sqrt(distance_squared)`
5. computes:
   - `inverse_distance_cubed = 1 / (distance_squared * distance)`
6. computes the scale factor:
   - `scale = G * m_i * m_j * inverse_distance_cubed`
7. adds the force contribution:
   - `F_x += scale * dx`
   - `F_y += scale * dy`

It returns the total force as a `Vec2`.

### Why softening is used

If two particles become extremely close, the denominator in the gravitational equation can become too small, which makes the force explode numerically. The softening term reduces that instability.

### `reset_forces(...)`

This function sets `force = (0,0)` for a range of particles.

Why use a range:

- sequential uses the full range
- MPI uses only the local owned range

### `update_particles(...)`

This function updates motion after force calculation is finished.

For each particle:

1. compute acceleration:
   - `a_x = force.x / mass`
   - `a_y = force.y / mass`
2. update velocity:
   - `v = v + a * dt`
3. update position:
   - `x = x + v * dt`

### Why the order matters

The code first computes all forces, then updates all particles. This preserves a stable particle state during a timestep. One particle's updated position must not affect another particle's force computation within the same iteration.

### Design rationale

`physics.cpp` holds the N-body math itself. The governing rule is that all forces are computed from the old particle state before any position is updated.

---

## `core/io.hpp`

### Purpose

This file declares the shared input and output functions.

### What it contains

It defines:

- `SummaryInfo`: metadata for benchmark output
- `load_simulation_input(...)`
- `write_summary_output(...)`

### `SummaryInfo`

This struct stores:

- implementation name
- elapsed time
- thread count
- process count

### Why it matters

The simulation input format and benchmark summary format are shared by all three implementations, so the file I/O should also be shared.

### Design rationale

File parsing and summary writing are centralized so all three versions use the same format and produce comparable outputs.

---

## `core/io.cpp`

### Purpose

This file implements parsing and summary-file writing.

### `validate_config(...)`

This helper checks that:

- particle count is greater than zero
- iterations are non-negative
- `dt` is positive
- `G` is positive
- softening is non-negative

It is placed in an anonymous namespace so it is private to this file.

### `load_simulation_input(...)`

This function:

1. opens the input file
2. reads the header:
   - `N iterations dt G softening`
3. validates the config
4. allocates space for `N` particles
5. reads each particle line:
   - `id mass pos_x pos_y vel_x vel_y`
6. checks that mass is positive
7. stores everything into `config` and `particles`

### Why temporary variables are used

The function reads into temporary local objects first, then copies them into the output variables only after parsing succeeds. This prevents partially loaded state if an error happens in the middle of reading.

### `write_summary_output(...)`

This function:

1. creates the output directory if needed
2. opens the summary file
3. writes a text summary including:
   - implementation
   - particles
   - iterations
   - `dt`
   - gravitational constant
   - softening
   - elapsed seconds
   - threads
   - processes

### Design rationale

`io.cpp` guarantees that every implementation reads the same input format and writes benchmark summaries in the same structure.

---

## `core/timer.hpp`

### Purpose

This file provides a small reusable timer class.

### What it contains

`Timer` uses `std::chrono::steady_clock` and supports:

- automatic start in the constructor
- `reset()`
- `elapsed_seconds()`

### Why `steady_clock` is used

`steady_clock` is appropriate for measuring elapsed time because it is monotonic and not affected by system clock changes.

### Design rationale

A thin wrapper around `steady_clock` keeps timing code simple inside the executables.

---

## `docs/FILE_FORMATS.md`

### Purpose

This Markdown file documents the text formats used by the project.

### What it explains

It describes:

- the simulation input file format
- the summary output file format

### Why it matters

This file is not part of the executable code, but it is part of the project design. It makes the input/output contract clear and helps anyone run the project correctly.

### Design rationale

The shared input and output formats are documented separately, which makes the project easier to run, test, and describe.

---

## `sequential/main.cpp`

### Purpose

This is the baseline sequential implementation of the N-body solver.

### Main responsibilities

It does five main jobs:

1. parse command-line arguments
2. load the input file
3. run the simulation loop
4. measure execution time
5. optionally write a summary file

### `CommandLineOptions`

This local struct stores:

- `input_path`
- `output_path`
- `iterations_override`
- `dt_override`

The override values are initialized to sentinel values so the code can tell whether the user supplied them.

### `print_usage()`

This prints the correct way to run the executable.

### `parse_arguments(...)`

This function reads command-line flags:

- `--input`
- `--output`
- `--iterations`
- `--dt`
- `--help`

It uses a small local lambda called `require_value` to avoid repeating the same check for flags that need an argument after them.

### `validate_runtime_options(...)`

This verifies that any command-line override is reasonable:

- iterations must not be less than `-1`
- `dt`, if overridden, must be positive

### Simulation flow in `main`

The `main` function:

1. parses arguments
2. validates runtime options
3. loads the input file through `load_simulation_input`
4. applies optional overrides
5. starts the timer
6. runs the simulation loop:
   - reset forces
   - compute force on each particle
   - update all particles
7. measures elapsed time
8. prints run information
9. optionally writes a summary file

### Why this file matters

This is the correctness baseline. The OpenMP and MPI versions should follow the same mathematical sequence as this file.

### Design rationale

The sequential version is the reference implementation. The parallel versions follow the same loop structure, so the only difference between them is parallel execution rather than different physics.

---

## `openmp/main.cpp`

### Purpose

This is the shared-memory parallel version using OpenMP.

### What is the same as sequential

Most of the file is intentionally similar to `sequential/main.cpp`:

- same input loading
- same runtime overrides
- same physics functions
- same summary writing

This helps preserve correctness.

### What is added

The file includes `<omp.h>` and adds one more command-line option:

- `--threads`

### OpenMP setup

If the user provides a positive thread count, the program:

- disables dynamic thread adjustment with `omp_set_dynamic(0)`
- requests the given number of threads with `omp_set_num_threads(...)`

### Parallel simulation loop

Each timestep has three parallel loops:

1. reset forces in parallel
2. compute `force[i]` in parallel
3. update particles in parallel

### Why this is safe

The outer loop over particles is parallelized, and each iteration writes only to one particle index:

- in force computation, thread `t` writes only to `particles[i].force`
- in the update loop, thread `t` updates only `particles[i]`

All threads only read shared particle data during force computation. No two threads write to the same location in the same loop, so there is no race condition there.

### Actual thread count

After the simulation, the file uses a small OpenMP region to query `omp_get_num_threads()` and store the actual thread count for reporting.

### Why this file matters

This file shows how the N-body problem maps naturally to shared-memory parallelism: different particles can be handled independently as long as all threads read the same stable state.

### Design rationale

The OpenMP version parallelizes the outer particle loop, because the force on particle `i` can be computed independently of particle `k` as long as both read the same old positions.

---

## `mpi/main.cpp`

### Purpose

This is the distributed-memory version using MPI.

### Why it is more complex

MPI is more complex than OpenMP because each process has its own memory space. That means processes cannot directly read updated particles from other processes. They must communicate.

### `CommandLineOptions`

This is the same idea as in the sequential file:

- input path
- output path
- optional iteration override
- optional `dt` override

### `PartitionInfo`

This struct stores the ownership layout for MPI:

- `begin_index`: first owned particle index for this process
- `local_count`: number of owned particles
- `particle_counts`: how many particles belong to each process
- `particle_displacements`: where each process's particle block begins
- `state_counts`: send/receive sizes in doubles
- `state_displacements`: offsets in the flattened state buffer

### `build_partition(...)`

This function divides particles among processes.

It uses:

- `base_count = N / P`
- `remainder = N % P`

The first `remainder` processes receive one extra particle. This keeps load balancing fair when `N` is not divisible by the number of processes.

### `pack_local_state(...)`

After a process updates its local particles, it packs the changed state into a flat buffer.

Each particle contributes four values:

- `position.x`
- `position.y`
- `velocity.x`
- `velocity.y`

Only these values are packed because they are the changing state needed for the next timestep. Particle id and mass do not change.

### `unpack_global_state(...)`

After communication, each process unpacks the gathered buffer into its full particle array so that every process has the updated global state for the next iteration.

### MPI startup

At the beginning of `main`, the program:

1. calls `MPI_Init(...)`
2. gets:
   - `rank`
   - `process_count`

`rank` identifies the current process.

### Input loading

Each process loads the same input file locally. This is simple and valid for the project, even though more advanced MPI programs sometimes read input differently.

### Per-iteration logic

For each timestep:

1. reset forces only for the local owned range
2. compute forces only for local owned particles
3. update only local owned particles
4. pack local updated state
5. call `MPI_Allgatherv(...)`
6. unpack the gathered global state

### Why `MPI_Allgatherv` is used

`MPI_Allgatherv` is better than plain `MPI_Allgather` here because different processes may own slightly different numbers of particles when `N` is not divisible by `P`.

### Timing in MPI

The program uses:

- `MPI_Barrier(...)` before starting the timer
- `MPI_Wtime()` for timing
- `MPI_Reduce(..., MPI_MAX, ...)` at the end

The maximum elapsed time across all processes is used because the total MPI run time is determined by the slowest process.

### Rank 0 output

Only rank `0` prints the final report and writes the summary file. This avoids duplicated output from all processes.

### Why this file matters

This file demonstrates the key MPI idea:

- each process computes only part of the work
- all processes synchronize particle state every iteration so the next force calculation is correct

### Design rationale

Under MPI, each process owns a contiguous block of particles. After updating its local block it shares the new position and velocity values with every process using `MPI_Allgatherv`, so the next iteration sees a consistent global state.

---

## Final Connection Between Files

Here is the clean way to describe the project architecture:

- `core/config.hpp`, `vec2.hpp`, and `particle.hpp` define the data model
- `core/physics.hpp` and `physics.cpp` define the simulation math
- `core/io.hpp` and `io.cpp` define input parsing and summary output
- `core/timer.hpp` handles timing
- `sequential/main.cpp` is the baseline solver
- `openmp/main.cpp` adds shared-memory parallelism
- `mpi/main.cpp` adds distributed-memory parallelism and communication

That means the project has one shared physics core and three execution models.

---

## Summary

All three implementations share the same particle model, input parser, timing logic, and physics equations. The sequential version is the baseline, the OpenMP version parallelizes the outer particle loop on shared memory, and the MPI version distributes particles across processes and synchronizes updated state each timestep using `MPI_Allgatherv`.
