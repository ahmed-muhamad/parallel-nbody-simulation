# Detailed Code Walkthrough

This guide is the line-by-line companion to [CODE_WALKTHROUGH.md](CODE_WALKTHROUGH.md), which gives the shorter per-file overview.

For each line of interest it records:

- what the line literally means
- why it exists
- what would happen if it were missing

This guide covers:

- every file in `core/`
- `sequential/main.cpp`
- `openmp/main.cpp`
- `mpi/main.cpp`

---

## The Big Idea

The whole project is one N-body simulation written in three execution styles:

1. sequential
2. OpenMP
3. MPI

All three versions try to do the same physics:

1. read the particles from a file
2. for each iteration:
   - clear old forces
   - compute new gravitational forces
   - update velocity
   - update position
3. measure how long it took
4. optionally write a summary file

The `core/` folder exists so the physics and input logic do not have to be rewritten three times.

That is why:

- the particle struct is shared
- the config struct is shared
- the force formula is shared
- the input parser is shared

Only the execution style changes:

- sequential: one thread, one process
- OpenMP: many threads, shared memory
- MPI: many processes, separate memory, explicit communication

---

## Tiny C++ Glossary

Before the file-by-file walkthrough, here are the symbols that scare people the most.

### `#include`

This means "bring in declarations from another file."

Example:

```cpp
#include <vector>
```

means "I want to use `std::vector`."

### `#ifndef`, `#define`, `#endif`

This is called an include guard.

It prevents a header file from being included multiple times in a way that causes duplicate definitions.

Very simple explanation:

"Only include this header once."

### `struct`

A `struct` is a custom data type that groups related variables together.

Example:

```cpp
struct Vec2 {
    double x = 0.0;
    double y = 0.0;
};
```

This creates a type named `Vec2`.

### `std::vector<T>`

This is a growable array.

Example:

```cpp
std::vector<Particle> particles;
```

means "a dynamic list of `Particle` objects."

### `const`

This means "do not modify this."

Example:

```cpp
const SimulationConfig& config
```

means:

- use `config` by reference, not by copy
- do not allow changes to it

### `&`

This usually means reference in these files.

Example:

```cpp
Particle& particle = particles[i];
```

means:

"`particle` is another name for the real object inside the vector."

Without `&`, the assignment would make a copy.

### `std::size_t`

This is an unsigned integer type commonly used for sizes and indexes.

It is often used with arrays and vectors.

### `auto`

This lets the compiler figure out the type automatically.

### `namespace { ... }`

This is an anonymous namespace.

It means:

"Everything inside here is private to this file."

### `static_cast<int>(...)`

This is an explicit type conversion.

It means:

"Convert this value to `int` on purpose."

### `std::cout` and `std::cerr`

- `std::cout` prints normal output
- `std::cerr` prints error output

### `argc` and `argv`

These are the command-line arguments passed into `main`.

- `argc` = how many arguments there are
- `argv` = the actual argument strings

### `#pragma omp parallel for`

This tells OpenMP:

"Run this loop in parallel."

### `MPI_Init`, `MPI_Comm_rank`, `MPI_Comm_size`

These are MPI setup functions:

- `MPI_Init`: start MPI
- `MPI_Comm_rank`: find out which process I am
- `MPI_Comm_size`: find out how many total processes there are

---

## `core/config.hpp`

Source: [core/config.hpp](../core/config.hpp)

```cpp
#ifndef N_BODY_CONFIG_HPP
#define N_BODY_CONFIG_HPP

#include <cstddef>

struct SimulationConfig {
    std::size_t particle_count = 0;
    int iterations = 0;
    double dt = 0.0;
    double gravitational_constant = 1.0;
    double softening = 1e-9;
};

#endif
```

### Lines 1-2

```cpp
#ifndef N_BODY_CONFIG_HPP
#define N_BODY_CONFIG_HPP
```

This is the include guard.

Plain English:

"If this file has not been included before, define a marker so it won't be included again the same way."

Why it matters:

Header files can get included by many files. Without guards, the compiler could see repeated definitions and complain.

### Line 4

```cpp
#include <cstddef>
```

This brings in the definition of `std::size_t`.

Why needed:

Line 7 uses `std::size_t`, so the standard header that defines it is required.

### Line 6

```cpp
struct SimulationConfig {
```

This begins a new struct called `SimulationConfig`.

This struct is the "settings object" for the simulation.

### Line 7

```cpp
std::size_t particle_count = 0;
```

This stores how many particles exist.

Why `std::size_t`:

Because particle count is naturally a size.

Why `= 0`:

So a newly created config is safe and predictable before loading input.

### Line 8

```cpp
int iterations = 0;
```

How many timesteps to run.

### Line 9

```cpp
double dt = 0.0;
```

The timestep size.

`double` is used because `dt` can be fractional, like `0.005`.

### Line 10

```cpp
double gravitational_constant = 1.0;
```

The gravitational constant `G`.

In this project, the input files provide the actual value, but this default makes the object sensible even before loading.

### Line 11

```cpp
double softening = 1e-9;
```

This is the softening value used in the denominator of the force equation.

Why it matters:

If particles get extremely close, force can become numerically huge. Softening reduces that instability.

### Line 12

```cpp
};
```

End of the struct definition.

### Line 14

```cpp
#endif
```

End of the include guard.

### In brief

`config.hpp` defines a small struct that stores the simulation settings like `N`, iterations, `dt`, `G`, and softening. All implementations use the same config object.

---

## `core/vec2.hpp`

Source: [core/vec2.hpp](../core/vec2.hpp)

```cpp
#ifndef N_BODY_VEC2_HPP
#define N_BODY_VEC2_HPP

struct Vec2 {
    double x = 0.0;
    double y = 0.0;
};

#endif
```

### Lines 1-2

Include guard again. Same purpose as before.

### Line 4

```cpp
struct Vec2 {
```

This creates a simple 2D vector type.

### Lines 5-6

```cpp
double x = 0.0;
double y = 0.0;
```

These are the two coordinates/components.

This struct is reused for:

- position
- velocity
- force

### Why this file exists

Without `Vec2`, separate `pos_x`, `pos_y`, `vel_x`, `vel_y`, `force_x`, and `force_y` fields would be repeated all over the code. `Vec2` keeps it cleaner.

### In brief

`Vec2` is a reusable 2D type. I use it for position, velocity, and force so the code stays consistent.

---

## `core/particle.hpp`

Source: [core/particle.hpp](../core/particle.hpp)

```cpp
#ifndef N_BODY_PARTICLE_HPP
#define N_BODY_PARTICLE_HPP

#include "vec2.hpp"

struct Particle {
    int id = -1;
    double mass = 1.0;
    Vec2 position{};
    Vec2 velocity{};
    Vec2 force{};
};

#endif
```

### Lines 1-2

Include guard.

### Line 4

```cpp
#include "vec2.hpp"
```

This includes the project's own header `vec2.hpp`.

Why quotes instead of angle brackets:

- quotes usually mean "my own local file"
- angle brackets usually mean "standard/system header"

### Line 6

```cpp
struct Particle {
```

Start of the particle definition.

### Line 7

```cpp
int id = -1;
```

This is the particle identifier.

Default `-1` means "not assigned yet."

### Line 8

```cpp
double mass = 1.0;
```

The particle mass.

Mass is needed for:

- gravitational force magnitude
- acceleration = force / mass

### Line 9

```cpp
Vec2 position{};
```

2D position.

The `{}` means value-initialize, which gives `x = 0.0` and `y = 0.0`.

### Line 10

```cpp
Vec2 velocity{};
```

2D velocity.

### Line 11

```cpp
Vec2 force{};
```

Current accumulated force for this timestep.

Important:

This is not a permanent property like mass. It gets reset every iteration and recomputed.

### In brief

A `Particle` stores id, mass, position, velocity, and force. Force is temporary per timestep, while the others describe the particle state.

---

## `core/physics.hpp`

Source: [core/physics.hpp](../core/physics.hpp)

```cpp
#ifndef N_BODY_PHYSICS_HPP
#define N_BODY_PHYSICS_HPP

#include <cstddef>
#include <vector>

#include "config.hpp"
#include "particle.hpp"

Vec2 compute_force_for_particle(
    const std::vector<Particle>& particles,
    std::size_t particle_index,
    const SimulationConfig& config);

void reset_forces(std::vector<Particle>& particles, std::size_t begin_index, std::size_t end_index);

void update_particles(std::vector<Particle>& particles, std::size_t begin_index, std::size_t end_index, double dt);

#endif
```

### What this file is

This is a header file that declares the physics functions.

Important idea:

- `.hpp` says what functions exist
- `.cpp` says how they work

### Line 4

```cpp
#include <cstddef>
```

Needed for `std::size_t`.

### Line 5

```cpp
#include <vector>
```

Needed because the function parameters use `std::vector<Particle>`.

### Lines 7-8

```cpp
#include "config.hpp"
#include "particle.hpp"
```

Needed because the function declarations use `SimulationConfig`, `Particle`, and `Vec2`.

### Function 1: `compute_force_for_particle`

```cpp
Vec2 compute_force_for_particle(
    const std::vector<Particle>& particles,
    std::size_t particle_index,
    const SimulationConfig& config);
```

Meaning:

- it returns a `Vec2`
- it reads the full particle array
- it uses `particle_index` to decide which particle the force is being computed for
- it reads the config

Why `const std::vector<Particle>&`:

- `const`: do not modify the particle array here
- `&`: do not make a full copy of the array

### Function 2: `reset_forces`

```cpp
void reset_forces(std::vector<Particle>& particles, std::size_t begin_index, std::size_t end_index);
```

Meaning:

- returns nothing (`void`)
- modifies the particle vector
- resets only a range `[begin_index, end_index)`

### Function 3: `update_particles`

```cpp
void update_particles(std::vector<Particle>& particles, std::size_t begin_index, std::size_t end_index, double dt);
```

Meaning:

- update particle motion for a chosen range
- use `dt` as timestep size

### In brief

`physics.hpp` is the shared interface for the simulation math. It declares the force computation, force reset, and particle update functions used by all implementations.

---

## `core/physics.cpp`

Source: [core/physics.cpp](../core/physics.cpp)

### Full role of this file

This file contains the real N-body physics.

If someone asks "where is the actual simulation math?", this is the answer.

### Line 1

```cpp
#include "physics.hpp"
```

This includes the matching header file.

Why:

So this `.cpp` file matches the declared function signatures.

### Line 3

```cpp
#include <cmath>
```

Needed for math functions like `std::sqrt`.

### Lines 5-8

```cpp
Vec2 compute_force_for_particle(
    const std::vector<Particle>& particles,
    std::size_t particle_index,
    const SimulationConfig& config) {
```

This is the function definition.

This is the actual code for the function declared in the header.

### Line 9

```cpp
const Particle& source = particles[particle_index];
```

This creates a reference named `source` to the particle currently being processed.

Meaning:

"Let `source` be particle `i`."

Why `const Particle&`:

- `const`: it is only being read
- `&`: avoid copying the particle

### Line 11

```cpp
Vec2 total_force{};
```

This creates the running total force and initializes it to `(0,0)`.

Why:

Force on particle `i` is the sum of all pairwise contributions from the other particles.

### Line 12

```cpp
for (std::size_t j = 0; j < particles.size(); ++j) {
```

This loops over every particle `j`.

Meaning:

"Compare particle `i` against every particle in the system."

### Lines 13-15

```cpp
if (j == particle_index) {
    continue;
}
```

If `j` is the same as `i`, skip it.

Why:

A particle should not exert gravitational force on itself.

`continue` means:

"Skip the rest of this loop iteration and go to the next `j`."

### Line 17

```cpp
const Particle& other = particles[j];
```

Create a reference to the other particle.

Meaning:

"Let `other` be particle `j`."

### Lines 18-19

```cpp
const double dx = other.position.x - source.position.x;
const double dy = other.position.y - source.position.y;
```

These compute the direction vector from particle `i` to particle `j`.

Why this order:

- `other - source`
- so the force points from `i` toward `j`

### Line 20

```cpp
const double distance_squared = (dx * dx) + (dy * dy) + (config.softening * config.softening);
```

This computes:

`r^2 = dx^2 + dy^2 + softening^2`

Why squared distance:

It is part of the gravitational formula and avoids taking a square root too early.

Why add `softening^2`:

To avoid numerical instability when particles are very close.

### Line 21

```cpp
const double distance = std::sqrt(distance_squared);
```

Now compute the actual distance `r`.

### Line 22

```cpp
const double inverse_distance_cubed = 1.0 / (distance_squared * distance);
```

This means:

`1 / r^3`

Why written this way:

Because `r^3 = r^2 * r`

This form is convenient for the vector gravity equation.

### Lines 23-24

```cpp
const double scale =
    config.gravitational_constant * source.mass * other.mass * inverse_distance_cubed;
```

This computes the scalar magnitude part of the force:

`G * m_i * m_j / r^3`

Direction has not been applied yet.

### Lines 26-27

```cpp
total_force.x += scale * dx;
total_force.y += scale * dy;
```

This applies the direction and adds the contribution from particle `j` to the running total.

Important:

All pairwise contributions are summed into one net force.

### Line 30

```cpp
return total_force;
```

After the loop finishes, return the final net force on particle `i`.

### Lines 33-37

```cpp
void reset_forces(std::vector<Particle>& particles, std::size_t begin_index, std::size_t end_index) {
    for (std::size_t i = begin_index; i < end_index; ++i) {
        particles[i].force = Vec2{};
    }
}
```

Purpose:

Reset the force vectors to zero before computing the new timestep.

Why it is a range:

- sequential can pass the whole array
- MPI can pass only its local owned chunk

Why this matters:

If old forces were not cleared, the new timestep would incorrectly add on top of the previous timestep's forces.

### Lines 39-50

```cpp
void update_particles(std::vector<Particle>& particles, std::size_t begin_index, std::size_t end_index, double dt) {
    for (std::size_t i = begin_index; i < end_index; ++i) {
        Particle& particle = particles[i];
        const double ax = particle.force.x / particle.mass;
        const double ay = particle.force.y / particle.mass;

        particle.velocity.x += ax * dt;
        particle.velocity.y += ay * dt;
        particle.position.x += particle.velocity.x * dt;
        particle.position.y += particle.velocity.y * dt;
    }
}
```

This updates motion after all forces are known.

#### `Particle& particle = particles[i];`

This creates a reference to the actual particle object so changes happen directly in the vector.

#### `ax` and `ay`

These come from Newton's second law:

`a = F / m`

#### Velocity update

```cpp
particle.velocity.x += ax * dt;
particle.velocity.y += ay * dt;
```

This means:

`v = v + a * dt`

#### Position update

```cpp
particle.position.x += particle.velocity.x * dt;
particle.position.y += particle.velocity.y * dt;
```

This means:

`x = x + v * dt`

### Super important concept

Why force is computed first and position is updated later:

If one particle's position were updated too early, later particles would read a mixture of old and new states within the same timestep, which is wrong.

So the logic must be:

1. compute all forces from the old state
2. then update all particles

### In brief

`physics.cpp` contains the actual N-body math. It computes the net gravitational force for one particle, resets force vectors, and updates particles using acceleration, velocity, and position updates.

---

## `core/io.hpp`

Source: [core/io.hpp](../core/io.hpp)

### Role of this file

This file declares the shared file input/output logic.

### Lines 1-2

Include guard.

### Lines 4-5

```cpp
#include <string>
#include <vector>
```

Needed because the file uses `std::string` and `std::vector`.

### Lines 7-8

```cpp
#include "config.hpp"
#include "particle.hpp"
```

Needed because the function declarations use those types.

### Lines 10-15

```cpp
struct SummaryInfo {
    std::string implementation = "unknown";
    double elapsed_seconds = 0.0;
    int threads = 1;
    int processes = 1;
};
```

This is a small struct used when writing benchmark summary files.

It stores metadata about a run.

### Function declarations

#### `load_simulation_input`

Reads the input file and fills:

- `config`
- `particles`
- `error_message` if something goes wrong

#### `write_summary_output`

Writes a plain-text summary file for the completed run.

### In brief

`io.hpp` exposes the shared input parser and summary writer so all implementations use the same file format.

---

## `core/io.cpp`

Source: [core/io.cpp](../core/io.cpp)

### What this file does

This is where file parsing and summary writing actually happen.

### Lines 1-5

```cpp
#include "io.hpp"

#include <filesystem>
#include <fstream>
#include <sstream>
```

These headers are needed for:

- `filesystem`: creating directories
- `fstream`: reading and writing files
- `sstream`: building error messages

### Lines 7-38

This section defines `validate_config(...)` inside an anonymous namespace.

Why anonymous namespace:

The helper should be private to this file only.

### What `validate_config(...)` checks

- particle count must be greater than zero
- iterations must be non-negative
- `dt` must be greater than zero
- `G` must be greater than zero
- softening must be non-negative

### Why this is useful

It keeps the validation logic in one place instead of scattering it around the code.

### `load_simulation_input(...)`

This is the most important function in this file.

#### Open file

```cpp
std::ifstream input(path);
if (!input) {
    error_message = "Failed to open input file: " + path;
    return false;
}
```

Meaning:

- try to open the file
- if opening fails, return `false` and explain why

#### Read header

```cpp
SimulationConfig loaded_config;
if (!(input >> loaded_config.particle_count
            >> loaded_config.iterations
            >> loaded_config.dt
            >> loaded_config.gravitational_constant
            >> loaded_config.softening)) {
```

This reads the first line:

`N iterations dt G softening`

The `>>` operator means "read the next token from the file."

The `if (!(...))` pattern means:

"If the whole read operation failed, handle it as an error."

#### Validate config

```cpp
if (!validate_config(loaded_config, error_message)) {
    return false;
}
```

If the header values are invalid, stop.

#### Reserve particle storage

```cpp
std::vector<Particle> loaded_particles;
loaded_particles.reserve(loaded_config.particle_count);
```

This creates a temporary vector and reserves enough memory for all particles.

Why `reserve`:

It avoids repeated reallocations while pushing particles.

#### Read each particle

The loop:

```cpp
for (std::size_t i = 0; i < loaded_config.particle_count; ++i) {
```

means:

"Read exactly `N` particle lines."

Inside it:

```cpp
Particle particle;
if (!(input >> particle.id
            >> particle.mass
            >> particle.position.x
            >> particle.position.y
            >> particle.velocity.x
            >> particle.velocity.y)) {
```

reads one full particle record.

#### Why the local `Particle particle;` exists

One complete particle is read into a temporary object and validated before being pushed into the vector.

#### Mass check

```cpp
if (particle.mass <= 0.0) {
```

This rejects non-positive mass.

Why:

- physically it makes no sense here
- mass is divided by later in the acceleration step

#### Push into vector

```cpp
loaded_particles.push_back(particle);
```

Now the particle is stored.

#### Final commit

At the end:

```cpp
config = loaded_config;
particles = loaded_particles;
```

Why not write directly into the output variables from the start?

Because if parsing fails halfway through, no half-valid state should be left behind.

The temporary objects make the function safer.

### `write_summary_output(...)`

This function writes benchmark output.

#### Create directories if needed

```cpp
const std::filesystem::path output_path(path);
if (output_path.has_parent_path()) {
    std::error_code ec;
    std::filesystem::create_directories(output_path.parent_path(), ec);
```

Meaning:

If the file path includes a folder, make sure that folder exists.

#### Open output file

```cpp
std::ofstream output(path);
if (!output) {
    error_message = "Failed to open summary output file: " + path;
    return false;
}
```

If the file cannot be opened for writing, return failure.

#### Write lines

The lines like:

```cpp
output << "implementation " << summary.implementation << '\n';
```

mean:

"Write one text line to the file."

It builds a simple readable format:

- implementation
- particles
- iterations
- `dt`
- gravitational constant
- softening
- elapsed seconds
- threads
- processes

### In brief

`io.cpp` is responsible for reading the simulation input file, validating it, and writing plain-text benchmark summary files.

---

## `core/timer.hpp`

Source: [core/timer.hpp](../core/timer.hpp)

### Full source idea

This is a tiny helper class for timing.

### Line 4

```cpp
#include <chrono>
```

Needed for C++ time utilities.

### Line 6

```cpp
class Timer {
```

This starts a class definition.

Difference from struct here:

- in a `class`, members are private by default
- in a `struct`, members are public by default

### Lines 7-8

```cpp
public:
    Timer() : start_(clock::now()) {}
```

This is the constructor.

Meaning:

When a `Timer` object is created, immediately store the current time in `start_`.

The `:` syntax is a member initializer list.

### Lines 10-12

```cpp
void reset() {
    start_ = clock::now();
}
```

This restarts the timer.

### Lines 14-17

```cpp
double elapsed_seconds() const {
    const auto now = clock::now();
    return std::chrono::duration<double>(now - start_).count();
}
```

Meaning:

- get current time
- subtract the start time
- convert the difference into seconds
- return it as `double`

Why `const` after the function name:

It promises not to modify the `Timer` object.

### Lines 19-21

```cpp
private:
    using clock = std::chrono::steady_clock;
    clock::time_point start_;
```

Meaning:

- `start_` is private
- `clock` is just a shorter alias for `std::chrono::steady_clock`

Why `steady_clock`:

It is good for measuring elapsed time because it does not jump around like wall-clock time can.

### In brief

`Timer` is a small wrapper around `std::chrono::steady_clock` so the executables can measure elapsed time with very little repeated code.

---

## `docs/FILE_FORMATS.md`

Source: [docs/FILE_FORMATS.md](FILE_FORMATS.md)

### This is not compiled code

This file is documentation, not source code.

### Why it still matters

It explains the contract for:

- input files
- output summary files

This is useful because the code is much easier to understand when the data format is clearly documented.

### In brief

`FILE_FORMATS.md` documents the shared input and output formats so the project is easier to run and verify.

---

## `sequential/main.cpp`

Source: [sequential/main.cpp](../sequential/main.cpp)

### Purpose of the whole file

This is the simplest executable.

It is the baseline implementation:

- no threads
- no MPI communication
- one process does everything

### Lines 1-3

```cpp
#include <iostream>
#include <string>
#include <vector>
```

Needed for:

- console printing
- strings
- vectors

### Lines 5-8

```cpp
#include "config.hpp"
#include "io.hpp"
#include "physics.hpp"
#include "timer.hpp"
```

These pull in the shared project pieces.

This is the biggest design idea in the project:

`main.cpp` does not reimplement config, I/O, or physics. It reuses the shared core.

### Line 10

```cpp
namespace {
```

Anonymous namespace.

Meaning:

"The helper things below are private to this file."

### Lines 12-17

```cpp
struct CommandLineOptions {
    std::string input_path;
    std::string output_path;
    int iterations_override = -1;
    double dt_override = -1.0;
};
```

This struct stores command-line options after parsing.

Why use this struct:

It keeps all runtime options together instead of using many separate variables.

Why `-1` and `-1.0`:

These are sentinel values meaning "the user did not override this."

### Lines 19-24

```cpp
void print_usage() {
    std::cout
        << "Usage:\n"
        << "  nbody_seq --input <file> [--iterations <count>] [--dt <value>]\n"
        << "            [--output <summary_file>]\n";
}
```

This prints the correct command format.

Notice the `<<` operator.

That is how C++ streams append output.

### Lines 26-74: `parse_arguments(...)`

This function reads the user's command-line arguments.

#### Parameters

```cpp
int argc, char* argv[], CommandLineOptions& options, std::string& error_message
```

Meaning:

- `argc`, `argv`: raw command-line input
- `options`: fill this with parsed values
- `error_message`: fill this if something goes wrong

#### Line 27

```cpp
for (int i = 1; i < argc; ++i) {
```

Why start from `1` and not `0`:

Because `argv[0]` is usually the program name itself.

### Line 28

```cpp
const std::string argument = argv[i];
```

Take the current raw argument and store it as a C++ string.

### Lines 30-37: the lambda

```cpp
auto require_value = [&](const char* flag, std::string& target) -> bool {
```

This scares many people. Plain English:

"Create a small local helper function."

What it does:

- checks whether a flag like `--input` has another token after it
- if yes, stores that token in the correct variable
- if not, sets an error message

#### Why use a lambda here

Because `--input` and `--output` both need the same repeated logic:

- make sure a value exists after the flag
- take that value

This avoids repeating code.

#### What `[&]` means

It lets the lambda access local variables by reference, especially `i` and `error_message`.

### The `if / else if` chain

This checks which flag the current argument is.

#### `--input`

Stores the input file path.

#### `--output`

Stores the summary output path.

#### `--iterations`

Reads the next token and converts it to integer using `std::stoi`.

#### `--dt`

Reads the next token and converts it to `double` using `std::stod`.

#### `--help` or `-h`

Prints usage and stops early.

#### unknown flag

If the argument does not match anything known, the code returns an error.

### Lines 68-71

```cpp
if (options.input_path.empty()) {
    error_message = "The --input argument is required.";
    return false;
}
```

Even if no parsing syntax error happened, the program still requires an input file.

So if `--input` was never provided, reject the run.

### Lines 76-88: `validate_runtime_options(...)`

This checks whether the parsed values are reasonable.

Why separate parsing from validation:

- parsing = "can I read the value?"
- validation = "is the value acceptable?"

### `main(...)`

This is where the real program flow begins.

### Lines 93-94

```cpp
CommandLineOptions options;
std::string error_message;
```

Create storage for parsed options and any error message.

### Lines 96-103

```cpp
if (!parse_arguments(argc, argv, options, error_message)) {
```

If parsing failed:

- if there is an actual error message, print it and return error code `1`
- if there is no error message, it was probably just `--help`, so return `0`

### Lines 105-108

```cpp
if (!validate_runtime_options(options, error_message)) {
    std::cerr << error_message << '\n';
    return 1;
}
```

Reject invalid runtime overrides.

### Lines 110-115

```cpp
SimulationConfig config;
std::vector<Particle> particles;
if (!load_simulation_input(options.input_path, config, particles, error_message)) {
```

Create the core state objects, then load the input file.

After this:

- `config` contains the header settings
- `particles` contains all loaded particles

### Lines 117-123

Apply command-line overrides if they were provided.

This means the input file can set defaults, but the user can override iterations or `dt` at runtime.

### Line 125

```cpp
Timer timer;
```

Create a timer object. Because the constructor starts timing immediately, timing begins here.

### Lines 127-136: the simulation loop

```cpp
for (int iteration = 1; iteration <= config.iterations; ++iteration) {
```

This runs the simulation for the requested number of timesteps.

#### Step 1: reset forces

```cpp
reset_forces(particles, 0, particles.size());
```

Clear all forces for the whole array.

#### Step 2: compute force for each particle

```cpp
for (std::size_t i = 0; i < particles.size(); ++i) {
    particles[i].force = compute_force_for_particle(particles, i, config);
}
```

Meaning:

- for each particle `i`
- compute the net force on `i`
- store it into `particles[i].force`

Very important:

This loop reads particle positions but does not update positions yet.

#### Step 3: update all particles

```cpp
update_particles(particles, 0, particles.size(), config.dt);
```

Once all forces are known, update velocity and position.

### Why this exact order is critical

If positions were updated inside the force-computation loop, later particles would use partially updated data. That would make the timestep inconsistent.

### Line 138

```cpp
const double elapsed_seconds = timer.elapsed_seconds();
```

Get total runtime in seconds.

### Lines 140-146

These print human-readable run information to the console.

### Lines 148-161

If the user provided `--output`, build a `SummaryInfo` object and write the summary file.

The summary says:

- which implementation ran
- how long it took
- how many threads/processes were used

### Line 163

```cpp
return 0;
```

Return success.

### In brief

The sequential `main.cpp` is the reference implementation. It parses arguments, loads the particles, runs the timestep loop in the correct order, measures time, and optionally writes a summary.

---

## `openmp/main.cpp`

Source: [openmp/main.cpp](../openmp/main.cpp)

### Big picture

This file is deliberately very similar to `sequential/main.cpp`.

That is good design here.

Why:

If the parallel versions are very different structurally, it becomes harder to trust that they are doing the same physics.

### Lines 1-3

Standard includes, same idea as sequential.

### Line 5

```cpp
#include <omp.h>
```

This is the OpenMP header.

Why needed:

It gives access to functions like:

- `omp_set_dynamic`
- `omp_set_num_threads`
- `omp_get_num_threads`

### Lines 14-20

`CommandLineOptions` carries one more field than the sequential version:

```cpp
int threads = 0;
```

This stores the optional thread count from `--threads`.

### `print_usage()`

Same idea as sequential, but now the usage text also includes `--threads`.

### `parse_arguments(...)`

Same logic as sequential, but one new branch is added:

```cpp
} else if (argument == "--threads") {
```

Then:

```cpp
options.threads = std::stoi(argv[++i]);
```

This reads the next token and converts it to integer.

### `validate_runtime_options(...)`

Same checks as sequential plus:

```cpp
if (options.threads < 0) {
```

Meaning:

Negative thread counts are invalid.

Zero is allowed, which means "do not explicitly set threads."

### Lines 140-143

```cpp
if (options.threads > 0) {
    omp_set_dynamic(0);
    omp_set_num_threads(options.threads);
}
```

Plain-English meaning:

- if the user requested a thread count
- turn off automatic thread-count changes
- ask OpenMP to use the requested number of threads

### Why `omp_set_dynamic(0)` matters

Without it, OpenMP may decide on its own to use a different number of threads.

### Lines 147-171: the simulation loop

This is where the OpenMP behavior appears.

#### First parallel loop

```cpp
#pragma omp parallel for schedule(static)
for (int i = 0; i < static_cast<int>(particles.size()); ++i) {
    particles[static_cast<std::size_t>(i)].force = Vec2{};
}
```

Meaning:

"Run this loop in parallel. Split the iterations among threads."

#### Why `schedule(static)`

It means the iterations are divided in a fixed, predictable way across threads.

This is reasonable here because each particle's work is roughly similar.

#### Why convert `particles.size()` to `int`

OpenMP loop headers often work more cleanly with signed integer loop variables.

That is why the code uses:

```cpp
static_cast<int>(particles.size())
```

#### Second parallel loop

```cpp
#pragma omp parallel for schedule(static)
for (int i = 0; i < static_cast<int>(particles.size()); ++i) {
    particles[static_cast<std::size_t>(i)].force =
        compute_force_for_particle(particles, static_cast<std::size_t>(i), config);
}
```

Meaning:

Each thread computes force for different particles.

Why this is safe:

- every iteration writes to a different `particles[i].force`
- all threads only read the shared particle state

No two threads write to the same target inside this loop.

#### Third parallel loop

```cpp
#pragma omp parallel for schedule(static)
for (int i = 0; i < static_cast<int>(particles.size()); ++i) {
    Particle& particle = particles[static_cast<std::size_t>(i)];
    ...
}
```

This updates particle motion in parallel.

Why safe:

Once force computation is complete, each particle update is independent.

### Lines 173-180

```cpp
const double elapsed_seconds = timer.elapsed_seconds();
int actual_threads = 1;

#pragma omp parallel
{
    #pragma omp single
    actual_threads = omp_get_num_threads();
}
```

This asks OpenMP how many threads were actually active.

#### Why not just trust `options.threads`

Because if the user did not specify a thread count, or if the runtime behaved differently, the program should report the real number used.

#### What `#pragma omp single` means

Inside a parallel region, only one thread executes that block.

That avoids all threads racing to write `actual_threads`.

### Console output and summary writing

Same overall pattern as the sequential version.

The summary uses:

- implementation = `openmp`
- threads = actual OpenMP thread count
- processes = `1`

### In brief

The OpenMP file keeps the same simulation structure as the sequential baseline, but it parallelizes the force reset, force computation, and particle update loops across threads.

---

## `mpi/main.cpp`

Source: [mpi/main.cpp](../mpi/main.cpp)

### Big picture

This is the most complicated file because MPI processes do not share memory.

That means:

- process 0 has its own memory
- process 1 has its own memory
- process 2 has its own memory

So after a process updates its own particles, the other processes do not automatically know that.

That is why MPI communication exists in this file.

### Lines 1-4

Standard library headers.

### Line 6

```cpp
#include <mpi.h>
```

This is the MPI header.

Needed for all MPI functions and types.

### Lines 14-19

This is the same `CommandLineOptions` idea as before.

### Lines 21-28: `PartitionInfo`

This struct stores how particles are split among processes.

#### `begin_index`

Where this process's local block starts in the global particle array.

#### `local_count`

How many particles this process owns.

#### `particle_counts`

How many particles each process owns.

#### `particle_displacements`

Where each process's particle block begins.

#### `state_counts`

How many `double` values each process sends/receives.

Why doubles and not particles:

Because MPI communication here uses a flat `double` buffer, not a custom `Particle` MPI datatype.

Each particle contributes 4 doubles:

- `x`
- `y`
- `vx`
- `vy`

#### `state_displacements`

Offsets into that flat state buffer.

### `print_usage()`

Same idea as before, but now the command starts with:

```text
mpiexec -n <processes> nbody_mpi.exe ...
```

because MPI programs are launched through `mpiexec`.

### `parse_arguments(...)`

Very similar to sequential. No `--threads` here because MPI uses processes, not OpenMP threads.

### `validate_runtime_options(...)`

Same meaning as in sequential.

### `build_partition(...)`

This is a very important helper.

Its job is:

"Given `N` particles and `P` processes, decide which particles belong to which process."

#### Line 103

```cpp
PartitionInfo partition;
```

Create the struct that will hold the answer.

#### Lines 104-107

```cpp
partition.particle_counts.resize(process_count, 0);
partition.particle_displacements.resize(process_count, 0);
partition.state_counts.resize(process_count, 0);
partition.state_displacements.resize(process_count, 0);
```

Create vectors of length `process_count` and initialize with zeros.

### Lines 109-111

```cpp
const int total_particles = static_cast<int>(particle_count);
const int base_count = total_particles / process_count;
const int remainder = total_particles % process_count;
```

This is the classic balanced partitioning logic.

Meaning:

- every process gets at least `base_count`
- the first `remainder` processes get one extra particle

Example:

If `N = 10` and `P = 3`:

- base = 3
- remainder = 1

So:

- process 0 gets 4
- process 1 gets 3
- process 2 gets 3

### Lines 113-114

These keep track of where each process's section starts.

### Lines 116-130

This loop fills all partition arrays.

#### Line 117

```cpp
const int count = base_count + (process < remainder ? 1 : 0);
```

If this process index is among the first `remainder` ones, give it one extra particle.

The `? :` syntax is the ternary operator.

Meaning:

"If condition is true, use this value, otherwise use that one."

#### Line 120

```cpp
partition.state_counts[process] = count * 4;
```

Because each particle contributes 4 doubles to the communication buffer.

#### Lines 123-126

```cpp
if (process == rank) {
    partition.begin_index = running_particle_offset;
    partition.local_count = count;
}
```

When the loop reaches the current process, save the begin index and local count for this process.

### Why this function matters

Without a correct partition, MPI would not know which particles belong to which process.

### `pack_local_state(...)`

Purpose:

Convert this process's updated local particles into a flat `double` buffer for MPI communication.

#### Line 140

```cpp
buffer.resize(static_cast<std::size_t>(local_count) * 4);
```

Make room for 4 doubles per local particle.

#### Lines 142-149

Loop over local particles and store:

- `position.x`
- `position.y`
- `velocity.x`
- `velocity.y`

Why not pack mass and id:

Because they do not change during simulation, so they do not need to be communicated each timestep.

### `unpack_global_state(...)`

Purpose:

Take the gathered flat buffer and copy the updated positions and velocities back into the full particle array.

This gives every process the same latest global particle state before the next timestep.

### `main(...)`

This is where the actual MPI program flow begins.

### Line 165

```cpp
MPI_Init(&argc, &argv);
```

Start MPI.

Must be called before almost all other MPI functions.

### Lines 167-170

```cpp
int rank = 0;
int process_count = 1;
MPI_Comm_rank(MPI_COMM_WORLD, &rank);
MPI_Comm_size(MPI_COMM_WORLD, &process_count);
```

Meaning:

- `rank`: which process am I?
- `process_count`: how many total processes are in this MPI job?

### Argument parsing and validation

Same pattern as before, but only rank 0 prints user-facing errors in some cases to avoid duplicated messages.

### Why `MPI_Finalize()` appears on error paths

If MPI has already started, the program should shut it down cleanly before returning.

### Lines 192-200

Load the same input file on every process.

This is simple and acceptable for the project.

### Lines 202-208

Apply runtime overrides if provided.

### Lines 211-213

```cpp
const PartitionInfo partition = build_partition(particles.size(), process_count, rank);
std::vector<double> local_state_buffer;
std::vector<double> global_state_buffer(particles.size() * 4);
```

Meaning:

- compute ownership information for this process
- create a local send buffer
- create a full receive buffer for the global state

Why `particles.size() * 4`:

Because each particle contributes 4 doubles.

### Lines 215-216

```cpp
MPI_Barrier(MPI_COMM_WORLD);
const double start_time = MPI_Wtime();
```

`MPI_Barrier` means:

"Wait until all processes reach this point."

Why:

So timing starts fairly for everyone.

`MPI_Wtime()` gives an MPI wall-clock time value.

### Lines 218-248: the MPI timestep loop

This is the real distributed simulation loop.

#### Step 1: reset local forces

```cpp
reset_forces(
    particles,
    static_cast<std::size_t>(partition.begin_index),
    static_cast<std::size_t>(partition.begin_index + partition.local_count));
```

Only local owned particles are reset.

Why not all particles:

This process is only responsible for computing and updating its own chunk.

#### Step 2: compute local forces

```cpp
for (int offset = 0; offset < partition.local_count; ++offset) {
    const std::size_t index = static_cast<std::size_t>(partition.begin_index + offset);
    particles[index].force = compute_force_for_particle(particles, index, config);
}
```

Meaning:

- loop over this process's owned particles
- compute the net force on each owned particle

Important:

Even though the process only updates local particles, `compute_force_for_particle` still reads the full global particle array. That is necessary because every particle is influenced by every other particle.

#### Step 3: update local particles

```cpp
update_particles(
    particles,
    static_cast<std::size_t>(partition.begin_index),
    static_cast<std::size_t>(partition.begin_index + partition.local_count),
    config.dt);
```

Again, only the owned range is updated by this process.

#### Step 4: pack local updated state

```cpp
pack_local_state(particles, partition.begin_index, partition.local_count, local_state_buffer);
```

Prepare this process's changed state for communication.

#### Step 5: communicate with `MPI_Allgatherv`

```cpp
MPI_Allgatherv(
    local_state_buffer.empty() ? nullptr : local_state_buffer.data(),
    partition.local_count * 4,
    MPI_DOUBLE,
    global_state_buffer.empty() ? nullptr : global_state_buffer.data(),
    partition.state_counts.data(),
    partition.state_displacements.data(),
    MPI_DOUBLE,
    MPI_COMM_WORLD);
```

This is the single most important MPI call in the file.

What it means in plain English:

"Every process sends its updated local particle state, and every process receives the complete updated global state."

Why `Allgatherv` and not `Allgather`:

Because local particle counts may differ by 1 when `N` is not divisible by `P`.

Why `MPI_DOUBLE`:

Because the communication buffers are arrays of doubles.

Why the `...? nullptr : ...` pattern:

It safely handles edge cases where the buffer could be empty.

#### Step 6: unpack global state

```cpp
unpack_global_state(particles, global_state_buffer);
```

Now every process updates its full local copy of the particle array with the just-gathered global values.

That way, the next timestep reads a correct global state.

### Lines 250-253

```cpp
MPI_Barrier(MPI_COMM_WORLD);
const double local_elapsed = MPI_Wtime() - start_time;
double max_elapsed = 0.0;
MPI_Reduce(&local_elapsed, &max_elapsed, 1, MPI_DOUBLE, MPI_MAX, 0, MPI_COMM_WORLD);
```

This final timing logic matters a lot.

Why barrier again:

So no process finishes timing too early before others have completed.

Why use `MPI_MAX` in `MPI_Reduce`:

Because total parallel runtime is determined by the slowest process.

If one process takes longer, the job is not done until that process is done.

### Lines 255-278

Only rank 0 prints final output and writes the summary file.

Why:

If all processes printed the same summary, output would be duplicated and messy.

The summary stores:

- implementation = `mpi`
- elapsed time = max runtime across processes
- threads = 1
- processes = process count

### Lines 280-281

```cpp
MPI_Finalize();
return 0;
```

Shut down MPI cleanly and return success.

### In brief

The MPI version divides particles among processes, computes and updates only the local owned subset on each process, then synchronizes the new positions and velocities every timestep using `MPI_Allgatherv` so the next iteration sees a consistent global state.

---

## What Is Shared vs What Changes

This is one of the best things to say in the discussion.

### Shared across all three versions

- particle structure
- simulation config
- input parsing
- force formula
- particle update formula
- summary output format

### Different across versions

- sequential: one loop on one process
- OpenMP: same logic, but loops are parallelized across threads
- MPI: particles are partitioned across processes and synchronized every timestep

---

## Three Points That Explain The Design

### 1. Why force is computed before updating positions

Because all particles in a timestep must use the same old state.

If positions were updated too early, later particles would read a mixed old/new state and the timestep would be wrong.

### 2. Why OpenMP is easy here

Because the force on particle `i` can be computed independently from particle `k`, as long as both read the same stable particle data.

### 3. Why MPI needs communication every timestep

Because each process has its own memory.

After local updates, the processes must exchange the new particle state, or the next iteration would use stale information.

---

## Summary

The project is one shared simulation core with three execution models built on top of it. The core defines the particles, the configuration, the input parser, the timing helper, and the force and update formulas. The sequential version is the baseline, the OpenMP version parallelizes the outer particle loop across threads, and the MPI version splits particles across processes and uses `MPI_Allgatherv` each timestep so every process sees the updated global state.

## Suggested Reading Order

The code is easiest to follow in this order:

1. `sequential/main.cpp`, and in particular its timestep loop
2. `core/physics.cpp`
3. `openmp/main.cpp`, which is the sequential loop with parallel regions added
4. `mpi/main.cpp`, which is the sequential loop with partitioning and communication added

Starting from `mpi/main.cpp` is considerably harder, since it layers partitioning and message passing on top of logic introduced in the other files.
