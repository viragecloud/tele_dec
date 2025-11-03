# Test for default argument handling
Application.put_env(:tele_dec, :app, :test_app)

defmodule DefaultArgsTest do
  use ExUnit.Case

  defmodule DefaultArgsService do
    @moduledoc false
    use TeleDec

    @telemetry_service :default_args

    # Function with default argument
    @telemetry true
    def with_default(x, y \\ 42) do
      x + y
    end

    # Function with multiple defaults
    @telemetry true
    def multiple_defaults(a, b \\ 10, c \\ 20) do
      a + b + c
    end

    # Function with default and selective args
    @telemetry args: [:x]
    def default_with_selective(x, y \\ 100) do
      x * y
    end

    # One-shot mode with defaults
    @telemetry mode: :one_shot
    def one_shot_with_default(x, y \\ 5) do
      x * y
    end
  end

  setup do
    # Capture telemetry events
    :telemetry.attach_many(
      "default-args-test-handler",
      [
        [:test_app, :default_args, :with_default, :start],
        [:test_app, :default_args, :with_default, :stop],
        [:test_app, :default_args, :multiple_defaults, :start],
        [:test_app, :default_args, :multiple_defaults, :stop],
        [:test_app, :default_args, :default_with_selective, :start],
        [:test_app, :default_args, :default_with_selective, :stop],
        [:test_app, :default_args, :one_shot_with_default]
      ],
      fn event, measurements, metadata, config ->
        send(config, {:telemetry_event, event, measurements, metadata})
      end,
      self()
    )

    on_exit(fn ->
      :telemetry.detach("default-args-test-handler")
    end)

    :ok
  end

  test "function with default argument - both args provided" do
    result = DefaultArgsService.with_default(10, 20)
    assert result == 30

    assert_receive {:telemetry_event, [:test_app, :default_args, :with_default, :start], _measurements, metadata}
    assert metadata.x == 10
    assert metadata.y == 20

    assert_receive {:telemetry_event, [:test_app, :default_args, :with_default, :stop], _measurements, metadata}
    assert metadata.result == 30
  end

  test "function with default argument - default used" do
    result = DefaultArgsService.with_default(10)
    # 10 + 42
    assert result == 52

    assert_receive {:telemetry_event, [:test_app, :default_args, :with_default, :start], _measurements, metadata}
    assert metadata.x == 10
    # Note: When default is used, y should still be captured with value 42

    assert_receive {:telemetry_event, [:test_app, :default_args, :with_default, :stop], _measurements, metadata}
    assert metadata.result == 52
  end

  test "function with multiple defaults - all provided" do
    result = DefaultArgsService.multiple_defaults(1, 2, 3)
    assert result == 6

    assert_receive {:telemetry_event, [:test_app, :default_args, :multiple_defaults, :start], _measurements, metadata}
    assert metadata.a == 1
    assert metadata.b == 2
    assert metadata.c == 3
  end

  test "function with multiple defaults - some defaults used" do
    result = DefaultArgsService.multiple_defaults(5, 10)
    # 5 + 10 + 20
    assert result == 35

    assert_receive {:telemetry_event, [:test_app, :default_args, :multiple_defaults, :start], _measurements, metadata}
    assert metadata.a == 5
    assert metadata.b == 10
  end

  test "function with default and selective args" do
    result = DefaultArgsService.default_with_selective(5, 3)
    assert result == 15

    assert_receive {:telemetry_event, [:test_app, :default_args, :default_with_selective, :start], _measurements,
                    metadata}

    # Should only capture x, not y (due to args filter)
    assert metadata.x == 5
    refute Map.has_key?(metadata, :y)
  end

  test "one-shot mode with default argument" do
    result = DefaultArgsService.one_shot_with_default(10, 3)
    assert result == 30

    assert_receive {:telemetry_event, [:test_app, :default_args, :one_shot_with_default], measurements, metadata}
    assert is_integer(measurements.duration)
    assert metadata.x == 10
    assert metadata.y == 3
    assert metadata.result == 30

    # Should not receive start/stop events
    refute_receive {:telemetry_event, [:test_app, :default_args, :one_shot_with_default, :start], _, _}
  end

  test "one-shot mode with default used" do
    result = DefaultArgsService.one_shot_with_default(7)
    # 7 * 5
    assert result == 35

    assert_receive {:telemetry_event, [:test_app, :default_args, :one_shot_with_default], measurements, metadata}
    assert is_integer(measurements.duration)
    assert metadata.x == 7
    assert metadata.result == 35
  end
end
