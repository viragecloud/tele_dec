# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

`tele_dec` (module name: `TeleDec`) is an Elixir library that provides zero-dependency declarative telemetry instrumentation using the `@telemetry` attribute. It eliminates boilerplate telemetry code by generating optimized instrumentation at compile time.

**Key Design Philosophy:**
- Zero external dependencies (only `:telemetry` from Erlang stdlib)
- Performance-first: all optimizations happen at compile time via macros
- Clean API: uses `@telemetry` attribute instead of external decorator libraries
- Multiple performance modes for different use cases

## Key Commands

### Running Tests
```bash
mix test                              # Run all tests
mix test test/tele_dec_test.exs      # Run specific test file
mix test test/tele_dec_test.exs:42   # Run specific test at line 42
```

### Code Quality
```bash
mix format                            # Format all code
mix format --check-formatted          # Check if code is formatted
mix credo --strict                    # Run code quality checks
```

### Development
```bash
mix compile                           # Compile the project
mix deps.get                          # Fetch dependencies
iex -S mix                            # Start IEx with project loaded
```

### Performance Benchmarking
```bash
mix run benchmark/telemetry_performance.exs   # Run performance benchmarks
```

## Architecture

### Core Implementation (`lib/tele_dec.ex`)

The library implements its own decorator system using Elixir metaprogramming rather than depending on external libraries. This provides:

1. **Compile-time transformation**: The `@on_definition` and `@before_compile` hooks intercept function definitions and rewrite them at compile time
2. **Zero runtime overhead from decoration**: All decorator logic runs during compilation
3. **Performance optimizations built-in**: Direct map building, zero-arity optimizations, single-pass variable capture

### Decorator Pattern Flow

```
@telemetry true              →  __on_definition__ hook captures
def my_function(x) do        →  Function metadata + args
  # body                     →
end                          →  __before_compile__ generates optimized code
                             →  with telemetry instrumentation
```

### Event Name Resolution

Event names can be:
1. **Auto-inferred**: `[:app, :service_name, :function_name]` from `use TeleDec` option or config + `@telemetry_service` + function name
2. **Explicit**: `@telemetry {[:custom, :event, :name], opts}`

#### App Name Priority Order
1. **Explicit module option** (highest): `use TeleDec, app: :my_app`
2. **Global config fallback**: `Application.get_env(:tele_dec, :app)`
3. **No app prefix**: If neither is set, uses service/function only

### Telemetry Modes

The library supports two distinct modes with different performance characteristics:

#### Span Mode (default)
- Uses `:telemetry.span/3`
- Emits 3 events: `[:start]`, `[:stop]`, `[:exception]`
- Handles exceptions automatically
- **Overhead**: ~700ns per call (this is the `:telemetry.span/3` infrastructure cost)

#### One-Shot Mode
- Uses single `:telemetry.execute/1`
- Emits 1 event with duration
- No exception tracking
- **Overhead**: ~300ns per call (~2x faster than span)
- Use for high-frequency, performance-critical functions

### Performance Optimizations

All optimizations happen at **compile time** via macro-generated code:

1. **Zero-arity optimization**: Empty map literal instead of `Kernel.binding()`
2. **Direct map building**: `%{a: a, b: b}` generated at compile time (no reflection)
3. **Single-pass include**: Variables referenced directly, no second `Kernel.binding()` call
4. **Inlined metadata**: Metadata maps inlined into span calls where possible

The library went from ~1500ns overhead to ~700ns through eliminating all runtime reflection (`Kernel.binding()` calls).

### Option System

Options control both **what** gets instrumented and **how**:

- `:mode` - `:span` (default) or `:one_shot` (2x faster, no exceptions)
- `:include` - List of intermediate variables to capture in stop event
- `:args` - Filter which function arguments to capture (for security/privacy)
- `:metadata` - Set to `false` to skip metadata entirely (keeps span overhead)
- `:enabled` - Compile-time disable (removes all instrumentation)

### Key Implementation Details

1. **Decorator Registration**: `@telemetry` is a module attribute that accumulates decorations per function
2. **Normalization**: All `@telemetry` forms are normalized to `{event_name, opts}` tuples in `__on_definition__`
3. **Function Rewriting**: `__before_compile__` uses `defoverridable` to replace original functions with instrumented versions
4. **AST Generation**: All instrumentation code is AST generated via `quote/unquote` - no runtime metaprogramming

## Testing Structure

- `test/tele_dec_test.exs` - Main test suite covering all features
- `test/telemtry_decorator_test.exs` - Legacy placeholder (project name inconsistency)
- Tests verify both explicit and auto-inferred event patterns
- Tests confirm metadata capture, filtering, and optimization modes

## Performance Characteristics

Based on benchmarks with no-op handlers:

```
Baseline (no telemetry):          ~30 ns
enabled: false (compile-time):    ~32 ns  (near baseline)
mode: :one_shot:                 ~300 ns  (recommended for perf-critical)
mode: :span (default):           ~700 ns  (full observability)
```

The ~670ns gap between one-shot and span is the `:telemetry.span/3` infrastructure (dual timestamps, exception handling, start/stop event emission).

## Common Patterns

### Umbrella projects with per-app event prefixes
```elixir
# In app1/lib/my_app/user_service.ex
defmodule MyApp.UserService do
  use TeleDec, app: :my_app

  @telemetry_service :users

  @telemetry true
  def create_user(attrs) do
    # Events: [:my_app, :users, :create_user, :start/:stop/:exception]
  end
end

# In app2/lib/other_app/order_service.ex
defmodule OtherApp.OrderService do
  use TeleDec, app: :other_app

  @telemetry_service :orders

  @telemetry true
  def process_order(id) do
    # Events: [:other_app, :orders, :process_order, :start/:stop/:exception]
  end
end
```

### High-performance instrumentation
```elixir
@telemetry mode: :one_shot, args: [:user_id]
def process_request(user_id, sensitive_data) do
  # Only captures user_id, emits single event, ~300ns overhead
end
```

### Development-only instrumentation
```elixir
@telemetry enabled: Mix.env() != :prod
def debug_function() do
  # Completely removed in production builds
end
```

### Sensitive data filtering
```elixir
@telemetry args: [:user_id, :action]
def authenticate(user_id, password, action) do
  # Password never captured in metadata
end
```

## Important Notes

- **Module name**: `TeleDec` (in `lib/tele_dec.ex`)
- **Config key**: `:tele_dec` in `config/config.exs` (optional, can be overridden per-module)
- **App configuration**: Supports both global config (`Application.get_env(:tele_dec, :app)`) and per-module option (`use TeleDec, app: :my_app`). Per-module takes precedence.
- **No helper functions**: This library intentionally does NOT provide handler attachment helpers - users should use `:telemetry` directly
- **Compile-time config**: Both config and `use` options are evaluated at compile time, not runtime
- **Umbrella projects**: Use the per-module `app` option to allow different apps in an umbrella project to have different event prefixes
