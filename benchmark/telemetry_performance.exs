# Benchmark to measure telemetry decorator performance
# Run with: mix run benchmark/telemetry_performance.exs

# Configure app for benchmarks
Application.put_env(:tele_dec, :app, :benchmark_app)

defmodule BenchmarkService do
  use TeleDec

  @telemetry_service :benchmark_service

  # Baseline: undecorated function
  def undecorated_zero_arity do
    :ok
  end

  def undecorated_with_args(a, b, c) do
    a + b + c
  end

  def undecorated_with_computation(x) do
    result = x * 2
    computed = result + 1
    computed
  end

  # Decorated: zero-arity function (tests zero-arity optimization)
  @telemetry true
  def decorated_zero_arity do
    :ok
  end

  # Decorated: function with arguments (tests direct map building)
  @telemetry true
  def decorated_with_args(a, b, c) do
    a + b + c
  end

  # Decorated: function with include (tests single-pass include optimization)
  @telemetry include: [:result, :computed]
  def decorated_with_include(x) do
    result = x * 2
    computed = result + 1
    computed
  end

  # Explicit event names (for comparison)
  @telemetry {[:benchmark_app, :explicit, :function], []}
  def decorated_explicit(x) do
    x * 2
  end

  # Manual telemetry.span (for raw overhead comparison)
  def manual_span_with_args(a, b, c) do
    metadata = %{a: a, b: b, c: c}

    :telemetry.span([:benchmark_app, :manual, :span], metadata, fn ->
      result = a + b + c
      metadata = Map.put(metadata, :result, result)
      {result, metadata}
    end)
  end

  # Manual telemetry.span with include pattern
  def manual_span_with_include(x) do
    metadata = %{x: x}

    :telemetry.span([:benchmark_app, :manual, :span_include], metadata, fn ->
      result = x * 2
      computed = result + 1

      metadata =
        metadata
        |> Map.put(:result, result)
        |> Map.put(:computed, computed)

      {computed, metadata}
    end)
  end

  # Manual telemetry.execute (single event, no span)
  def manual_execute_with_args(a, b, c) do
    :telemetry.execute(
      [:benchmark_app, :manual, :execute],
      %{duration: 100},
      %{a: a, b: b, c: c}
    )

    a + b + c
  end

  # Manual telemetry.execute for start/stop pattern
  def manual_execute_start_stop(x) do
    start_time = System.monotonic_time()
    metadata = %{x: x}

    :telemetry.execute(
      [:benchmark_app, :manual, :execute_start_stop, :start],
      %{monotonic_time: start_time},
      metadata
    )

    result = x * 2

    end_time = System.monotonic_time()
    duration = end_time - start_time

    :telemetry.execute(
      [:benchmark_app, :manual, :execute_start_stop, :stop],
      %{duration: duration},
      Map.put(metadata, :result, result)
    )

    result
  end

  # New optimization features
  @telemetry metadata: false
  def metadata_free_optimized(a, b, c) do
    a + b + c
  end

  @telemetry args: [:a]
  def selective_args_optimized(a, b, c) do
    a + b + c
  end

  @telemetry enabled: false
  def disabled_optimized(a, b, c) do
    a + b + c
  end

  # One-shot mode benchmarks
  @telemetry mode: :one_shot
  def one_shot_basic(a, b, c) do
    a + b + c
  end

  @telemetry mode: :one_shot, include: [:intermediate]
  def one_shot_with_include(x) do
    intermediate = x * 2
    intermediate + 1
  end

  @telemetry mode: :one_shot, args: [:a]
  def one_shot_selective_args(a, b, c) do
    a + b + c
  end
end

# Attach a no-op handler to simulate real-world usage
# (telemetry overhead includes handler execution)
:telemetry.attach_many(
  "benchmark-handler",
  [
    [:benchmark_app, :benchmark_service, :decorated_zero_arity, :start],
    [:benchmark_app, :benchmark_service, :decorated_zero_arity, :stop],
    [:benchmark_app, :benchmark_service, :decorated_with_args, :start],
    [:benchmark_app, :benchmark_service, :decorated_with_args, :stop],
    [:benchmark_app, :benchmark_service, :decorated_with_include, :start],
    [:benchmark_app, :benchmark_service, :decorated_with_include, :stop],
    [:benchmark_app, :explicit, :function, :start],
    [:benchmark_app, :explicit, :function, :stop],
    [:benchmark_app, :manual, :span, :start],
    [:benchmark_app, :manual, :span, :stop],
    [:benchmark_app, :manual, :span_include, :start],
    [:benchmark_app, :manual, :span_include, :stop],
    [:benchmark_app, :manual, :execute],
    [:benchmark_app, :manual, :execute_start_stop, :start],
    [:benchmark_app, :manual, :execute_start_stop, :stop],
    # New optimizations
    [:benchmark_app, :benchmark_service, :metadata_free_optimized, :start],
    [:benchmark_app, :benchmark_service, :metadata_free_optimized, :stop],
    [:benchmark_app, :benchmark_service, :selective_args_optimized, :start],
    [:benchmark_app, :benchmark_service, :selective_args_optimized, :stop],
    # One-shot mode (single event, no suffix)
    [:benchmark_app, :benchmark_service, :one_shot_basic],
    [:benchmark_app, :benchmark_service, :one_shot_with_include],
    [:benchmark_app, :benchmark_service, :one_shot_selective_args]
  ],
  fn _event, _measurements, _metadata, _config ->
    # No-op handler - just measures telemetry overhead
    :ok
  end,
  nil
)

IO.puts("\n=== TeleDec Performance Benchmark ===\n")

Benchee.run(
  %{
    # Zero-arity benchmarks
    "baseline: zero-arity function" => fn ->
      BenchmarkService.undecorated_zero_arity()
    end,
    "decorated: zero-arity (optimized)" => fn ->
      BenchmarkService.decorated_zero_arity()
    end,

    # Functions with arguments
    "baseline: function with 3 args" => fn ->
      BenchmarkService.undecorated_with_args(1, 2, 3)
    end,
    "decorated: function with 3 args (optimized)" => fn ->
      BenchmarkService.decorated_with_args(1, 2, 3)
    end,
    "manual: telemetry.span with 3 args" => fn ->
      BenchmarkService.manual_span_with_args(1, 2, 3)
    end,
    "manual: telemetry.execute with 3 args" => fn ->
      BenchmarkService.manual_execute_with_args(1, 2, 3)
    end,

    # Functions with include option
    "baseline: function with computation" => fn ->
      BenchmarkService.undecorated_with_computation(5)
    end,
    "decorated: with include option (optimized)" => fn ->
      BenchmarkService.decorated_with_include(5)
    end,
    "manual: telemetry.span with include" => fn ->
      BenchmarkService.manual_span_with_include(5)
    end,

    # Explicit event names
    "decorated: explicit event name" => fn ->
      BenchmarkService.decorated_explicit(5)
    end,

    # Manual start/stop pattern
    "manual: execute start/stop pattern" => fn ->
      BenchmarkService.manual_execute_start_stop(5)
    end,

    # New optimizations
    "optimized: metadata-free mode" => fn ->
      BenchmarkService.metadata_free_optimized(1, 2, 3)
    end,
    "optimized: selective args (1 of 3)" => fn ->
      BenchmarkService.selective_args_optimized(1, 2, 3)
    end,
    "optimized: disabled (no telemetry)" => fn ->
      BenchmarkService.disabled_optimized(1, 2, 3)
    end,

    # One-shot mode (should be ~2x faster than span)
    "one-shot: basic with 3 args" => fn ->
      BenchmarkService.one_shot_basic(1, 2, 3)
    end,
    "one-shot: with include" => fn ->
      BenchmarkService.one_shot_with_include(5)
    end,
    "one-shot: selective args (1 of 3)" => fn ->
      BenchmarkService.one_shot_selective_args(1, 2, 3)
    end
  },
  time: 3,
  memory_time: 1,
  reduction_time: 1,
  formatters: [
    {Benchee.Formatters.Console,
     comparison: true, extended_statistics: true}
  ]
)

IO.puts("\n=== Analysis ===")

IO.puts("""
Expected observations:

1. Zero-arity optimization: The decorated zero-arity function should have
   minimal overhead compared to baseline, as it uses an empty map literal
   instead of calling Kernel.binding().

2. Direct map building: Functions with arguments build metadata maps directly
   from argument names at compile time, avoiding Kernel.binding() and
   intermediate keyword list conversion.

3. Single-pass include: Functions using the :include option no longer call
   Kernel.binding() twice - they reference variables directly via Map.put calls.

4. Decorator vs Manual comparison:
   - "manual: telemetry.span" - Raw :telemetry.span/3 overhead, same pattern as decorator
   - "manual: telemetry.execute" - Single event emission (no start/stop/exception)
   - "manual: execute start/stop" - Manual implementation of start/stop pattern

   The decorator should perform identically or very close to manual :telemetry.span
   since the optimizations generate equivalent code.

5. Telemetry baseline overhead: Even with optimizations, there's inherent
   overhead from :telemetry.span/3 (timestamps, handler execution, etc.).
   This is expected and necessary for the functionality.

Key metrics to watch:
- Absolute runtime (nanoseconds per iteration)
- Memory allocations per operation
- Reductions (BEAM operations count)
- Decorator overhead vs manual telemetry.span (should be ~identical)
- Single execute vs span overhead

The optimizations primarily reduce:
- Function call overhead (no Kernel.binding())
- Memory allocations (no intermediate keyword lists)
- Reductions (simpler operations)

Comparison insights:
- Decorator vs manual span: Shows decorator transformation overhead
- Execute vs span: Shows cost of span wrapper (timestamps, exception handling)
- Manual start/stop: Shows cost of manual pattern (may be higher due to more operations)
""")

:telemetry.detach("benchmark-handler")
