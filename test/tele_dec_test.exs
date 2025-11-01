# Set config before modules are compiled
Application.put_env(:tele_dec, :app, :test_app)

defmodule TeleDecTest do
  use ExUnit.Case

  # Module using explicit event names
  defmodule TestService do
    @moduledoc false
    use TeleDec

    @telemetry {[:test, :basic], []}
    def basic_function(x) do
      x * 2
    end

    @telemetry {[:test, :with_include], [include: [:intermediate]]}
    def function_with_include(x) do
      intermediate = x * 2
      intermediate + 1
    end

    @telemetry {[:test, :error], []}
    def function_that_errors(_x) do
      raise "intentional error"
    end
  end

  # Module using auto-inferred event names with service
  defmodule AutoInferredService do
    @moduledoc false
    use TeleDec

    @telemetry_service :auto_service

    @telemetry true
    def auto_basic(x) do
      x * 3
    end

    @telemetry include: [:computed]
    def auto_with_include(x) do
      computed = x * 4
      computed + 1
    end
  end

  # Module testing explicit app option (overrides config)
  defmodule ExplicitAppService do
    @moduledoc false
    use TeleDec, app: :explicit_app

    @telemetry_service :explicit_service

    @telemetry true
    def explicit_function(x) do
      x * 5
    end
  end

  # Module with explicit app but no service name
  defmodule ExplicitAppNoService do
    @moduledoc false
    use TeleDec, app: :explicit_app

    # No @telemetry_service set - just app + function
    @telemetry true
    def no_service(x) do
      x + 1
    end
  end

  # Module testing new optimization features
  defmodule OptimizedService do
    @moduledoc false
    use TeleDec

    @telemetry_service :optimized

    # Metadata-free mode
    @telemetry metadata: false
    def metadata_free(x, y) do
      x + y
    end

    # Selective argument capture
    @telemetry args: [:user_id]
    def selective_args(user_id, password, sensitive_data) do
      {user_id, password, sensitive_data}
    end

    # Disabled at decoration level
    @telemetry enabled: false
    def disabled_function(x) do
      x * 2
    end

    # Combined: selective args + include
    @telemetry args: [:user_id], include: [:result_count]
    def combined_optimizations(user_id, _secret) do
      result_count = 42
      result_count
    end

    # One-shot mode
    @telemetry mode: :one_shot
    def one_shot_basic(a, b) do
      a + b
    end

    # One-shot with include
    @telemetry mode: :one_shot, include: [:computed]
    def one_shot_with_include(x) do
      computed = x * 2
      computed + 1
    end

    # One-shot with selective args
    @telemetry mode: :one_shot, args: [:user_id]
    def one_shot_selective(user_id, _secret) do
      user_id * 10
    end
  end

  setup do
    # Capture telemetry events
    :telemetry.attach_many(
      "test-handler",
      [
        # Explicit event names
        [:test, :basic, :start],
        [:test, :basic, :stop],
        [:test, :basic, :exception],
        [:test, :with_include, :start],
        [:test, :with_include, :stop],
        [:test, :error, :start],
        [:test, :error, :exception],
        # Auto-inferred event names with service
        [:test_app, :auto_service, :auto_basic, :start],
        [:test_app, :auto_service, :auto_basic, :stop],
        [:test_app, :auto_service, :auto_with_include, :start],
        [:test_app, :auto_service, :auto_with_include, :stop],
        # Explicit app option events
        [:explicit_app, :explicit_service, :explicit_function, :start],
        [:explicit_app, :explicit_service, :explicit_function, :stop],
        [:explicit_app, :no_service, :start],
        [:explicit_app, :no_service, :stop],
        # New optimization features
        [:test_app, :optimized, :metadata_free, :start],
        [:test_app, :optimized, :metadata_free, :stop],
        [:test_app, :optimized, :selective_args, :start],
        [:test_app, :optimized, :selective_args, :stop],
        [:test_app, :optimized, :combined_optimizations, :start],
        [:test_app, :optimized, :combined_optimizations, :stop],
        # One-shot mode events (no :start/:stop/:exception suffix)
        [:test_app, :optimized, :one_shot_basic],
        [:test_app, :optimized, :one_shot_with_include],
        [:test_app, :optimized, :one_shot_selective]
      ],
      fn event, measurements, metadata, config ->
        send(config, {:telemetry_event, event, measurements, metadata})
      end,
      self()
    )

    on_exit(fn ->
      :telemetry.detach("test-handler")
    end)

    :ok
  end

  test "emits start and stop events for successful function" do
    result = TestService.basic_function(21)
    assert result == 42

    assert_receive {:telemetry_event, [:test, :basic, :start], measurements, metadata}
    assert is_integer(measurements.monotonic_time)
    assert is_map(metadata)

    assert_receive {:telemetry_event, [:test, :basic, :stop], measurements, metadata}
    assert is_integer(measurements.duration)
    assert metadata.result == 42
  end

  test "includes specified variables in stop event metadata" do
    result = TestService.function_with_include(10)
    assert result == 21

    assert_receive {:telemetry_event, [:test, :with_include, :start], _measurements, _metadata}

    assert_receive {:telemetry_event, [:test, :with_include, :stop], _measurements, metadata}
    assert metadata.intermediate == 20
    assert metadata.result == 21
  end

  test "emits exception event when function raises" do
    assert_raise RuntimeError, "intentional error", fn ->
      TestService.function_that_errors(42)
    end

    assert_receive {:telemetry_event, [:test, :error, :start], _measurements, _metadata}

    assert_receive {:telemetry_event, [:test, :error, :exception], measurements, metadata}
    assert is_integer(measurements.duration)
    assert metadata.kind == :error
    assert metadata.reason.__struct__ == RuntimeError
    assert is_list(metadata.stacktrace)
  end

  describe "auto-inferred event names with service" do
    test "emits events with auto-generated names using service" do
      result = AutoInferredService.auto_basic(7)
      assert result == 21

      assert_receive {:telemetry_event, [:test_app, :auto_service, :auto_basic, :start], measurements, metadata}

      assert is_integer(measurements.monotonic_time)
      assert metadata.x == 7

      assert_receive {:telemetry_event, [:test_app, :auto_service, :auto_basic, :stop], measurements, metadata}

      assert is_integer(measurements.duration)
      assert metadata.result == 21
    end

    test "auto-inferred events with include option" do
      result = AutoInferredService.auto_with_include(5)
      assert result == 21

      assert_receive {:telemetry_event, [:test_app, :auto_service, :auto_with_include, :start], _measurements, _metadata}

      assert_receive {:telemetry_event, [:test_app, :auto_service, :auto_with_include, :stop], _measurements, metadata}

      assert metadata.computed == 20
      assert metadata.result == 21
    end
  end

  describe "explicit app option" do
    test "uses explicit app option instead of config" do
      result = ExplicitAppService.explicit_function(6)
      assert result == 30

      # Should use :explicit_app from use option, not :test_app from config
      assert_receive {:telemetry_event, [:explicit_app, :explicit_service, :explicit_function, :start], measurements,
                      metadata}

      assert is_integer(measurements.monotonic_time)
      assert metadata.x == 6

      assert_receive {:telemetry_event, [:explicit_app, :explicit_service, :explicit_function, :stop], measurements,
                      metadata}

      assert is_integer(measurements.duration)
      assert metadata.result == 30
    end

    test "explicit app without service name" do
      result = ExplicitAppNoService.no_service(10)
      assert result == 11

      # Should have [app, function] pattern (no service)
      assert_receive {:telemetry_event, [:explicit_app, :no_service, :start], _measurements, metadata}
      assert metadata.x == 10

      assert_receive {:telemetry_event, [:explicit_app, :no_service, :stop], _measurements, metadata}
      assert metadata.result == 11
    end
  end

  describe "optimization features" do
    test "metadata-free mode emits events with minimal metadata" do
      result = OptimizedService.metadata_free(10, 20)
      assert result == 30

      assert_receive {:telemetry_event, [:test_app, :optimized, :metadata_free, :start], _measurements, metadata}

      # Should have no arguments captured (only telemetry_span_context added by :telemetry.span)
      refute Map.has_key?(metadata, :x)
      refute Map.has_key?(metadata, :y)
      assert Map.has_key?(metadata, :telemetry_span_context)

      assert_receive {:telemetry_event, [:test_app, :optimized, :metadata_free, :stop], _measurements, metadata}

      # Stop event should also have no arguments or result
      refute Map.has_key?(metadata, :x)
      refute Map.has_key?(metadata, :y)
      refute Map.has_key?(metadata, :result)
      assert Map.has_key?(metadata, :telemetry_span_context)
    end

    test "selective argument capture only includes specified args" do
      result = OptimizedService.selective_args(123, "secret", %{sensitive: true})
      assert result == {123, "secret", %{sensitive: true}}

      assert_receive {:telemetry_event, [:test_app, :optimized, :selective_args, :start], _measurements, metadata}

      # Should only have user_id, not password or sensitive_data
      assert Map.has_key?(metadata, :user_id)
      assert metadata.user_id == 123
      refute Map.has_key?(metadata, :password)
      refute Map.has_key?(metadata, :sensitive_data)

      assert_receive {:telemetry_event, [:test_app, :optimized, :selective_args, :stop], _measurements, metadata}

      # Stop event should also only have user_id + result
      assert Map.has_key?(metadata, :user_id)
      assert Map.has_key?(metadata, :result)
      refute Map.has_key?(metadata, :password)
      refute Map.has_key?(metadata, :sensitive_data)
    end

    test "disabled function does not emit events" do
      result = OptimizedService.disabled_function(5)
      assert result == 10

      # Should not receive any telemetry events
      refute_receive {:telemetry_event, [:test_app, :optimized, :disabled_function, :start], _, _}
      refute_receive {:telemetry_event, [:test_app, :optimized, :disabled_function, :stop], _, _}
    end

    test "combined optimizations work together" do
      result = OptimizedService.combined_optimizations(456, "top-secret")
      assert result == 42

      assert_receive {:telemetry_event, [:test_app, :optimized, :combined_optimizations, :start], _measurements, metadata}

      # Should only have user_id (from args filter)
      assert Map.has_key?(metadata, :user_id)
      assert metadata.user_id == 456
      refute Map.has_key?(metadata, :_secret)

      assert_receive {:telemetry_event, [:test_app, :optimized, :combined_optimizations, :stop], _measurements, metadata}

      # Should have user_id, result_count (from include), and result
      assert Map.has_key?(metadata, :user_id)
      assert Map.has_key?(metadata, :result_count)
      assert metadata.result_count == 42
      assert Map.has_key?(metadata, :result)
      assert metadata.result == 42
      refute Map.has_key?(metadata, :_secret)
    end
  end

  describe "one-shot mode" do
    test "emits single event (not start/stop/exception)" do
      result = OptimizedService.one_shot_basic(10, 20)
      assert result == 30

      # Should receive exactly one event (the one-shot event)
      assert_receive {:telemetry_event, [:test_app, :optimized, :one_shot_basic], measurements, metadata}

      # Should have duration measurement
      assert is_integer(measurements.duration)
      assert measurements.duration >= 0

      # Should have arguments and result in metadata
      assert metadata.a == 10
      assert metadata.b == 20
      assert metadata.result == 30

      # Should NOT receive start/stop/exception events
      refute_receive {:telemetry_event, [:test_app, :optimized, :one_shot_basic, :start], _, _}
      refute_receive {:telemetry_event, [:test_app, :optimized, :one_shot_basic, :stop], _, _}

      refute_receive {:telemetry_event, [:test_app, :optimized, :one_shot_basic, :exception], _, _}
    end

    test "one-shot mode with include option" do
      result = OptimizedService.one_shot_with_include(5)
      assert result == 11

      assert_receive {:telemetry_event, [:test_app, :optimized, :one_shot_with_include], measurements, metadata}

      # Should have duration
      assert is_integer(measurements.duration)

      # Should have argument, computed variable, and result
      assert metadata.x == 5
      assert metadata.computed == 10
      assert metadata.result == 11

      # No start/stop events
      refute_receive {:telemetry_event, [:test_app, :optimized, :one_shot_with_include, :start], _, _}
    end

    test "one-shot mode with selective args" do
      result = OptimizedService.one_shot_selective(42, "secret")
      assert result == 420

      assert_receive {:telemetry_event, [:test_app, :optimized, :one_shot_selective], measurements, metadata}

      # Should have duration
      assert is_integer(measurements.duration)

      # Should only have user_id (not _secret)
      assert Map.has_key?(metadata, :user_id)
      assert metadata.user_id == 42
      refute Map.has_key?(metadata, :_secret)

      # Should have result
      assert metadata.result == 420
    end
  end
end
