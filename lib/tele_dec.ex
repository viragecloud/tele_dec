defmodule TeleDec do
  @moduledoc """
  Provides decorators for instrumenting functions with telemetry events.

  ## Usage

  ### Auto-inferred event names (Recommended)

  You can specify the app name either globally via config or per-module:

      # Option 1: Per-module app (recommended for umbrella projects)
      defmodule MyApp.UserService do
        use TeleDec, app: :my_app

        @telemetry_service :user_service

        @telemetry true
        def create_user(attrs) do
          # Emits events: [:my_app, :user_service, :create_user, :start/stop/exception]
        end

        @telemetry include: [:user_count]
        def list_users() do
          users = fetch_users()
          user_count = length(users)
          users
        end
      end

      # Option 2: Global config (fallback if not specified in use)
      # config/config.exs
      config :tele_dec, app: :my_app

      # In your module
      defmodule MyApp.UserService do
        use TeleDec  # Uses config

        @telemetry_service :user_service

        @telemetry true
        def create_user(attrs) do
          # Emits events: [:my_app, :user_service, :create_user, :start/stop/exception]
        end
      end

  ### Explicit event names

  For custom event names, use a tuple:

      defmodule MyApp.Service do
        use TeleDec

        @telemetry {[:my_app, :service, :process], []}
        def process(data) do
          # implementation
        end

        @telemetry {[:my_app, :service, :query], [include: [:result_count]]}
        def query(sql) do
          result = execute_query(sql)
          result_count = length(result)
          result
        end
      end

  ## Configuration

  - `:app` - The application name to use as the event prefix when auto-inferring event names

  ## Module Attributes

  - `@telemetry_service` - The service name to use for auto-inferred event names (e.g., `:user_service`)
  - `@telemetry` - Mark a function for telemetry instrumentation. Can be:
    - `true` - Auto-infer event name from service and function
    - `[include: [:var1, :var2]]` - Auto-infer with options
    - `{[:custom, :event], [opts]}` - Explicit event name with options

  ## Options

  - `:mode` - Telemetry mode (default: `:span`)
    - `:span` - Full span with start/stop/exception events (~700ns overhead)
    - `:one_shot` - Single event on completion (~300ns overhead, no exception tracking)
  - `:include` - List of variable names to include in stop event metadata (e.g., `include: [:count, :status]`)
  - `:args` - List of specific arguments to capture in metadata (e.g., `args: [:user_id]`). Default: all arguments
  - `:metadata` - Set to `false` to skip metadata capture entirely (e.g., `metadata: false`)
  - `:enabled` - Set to `false` to disable instrumentation at compile time (e.g., `enabled: false`)

  ## Global Configuration

  Set in `config/config.exs`:

  - `:app` - Application name prefix for auto-inferred events
  - `:enabled` - Global enable/disable flag (default: `true`)

  ## Events

  Emits three types of events:
  - `event ++ [:start]` - when function starts
  - `event ++ [:stop]` - when function completes successfully
  - `event ++ [:exception]` - when function raises an error
  """

  defmodule Context do
    @moduledoc """
    Context information about the function being decorated.
    """
    defstruct [:name, :arity, :module, :args, :kind]
  end

  @doc """
  Sets up telemetry decoration for a module.

  When you `use TeleDec`, it:
  - Registers the `@telemetry` and `@telemetry_service` module attributes
  - Sets up compile-time hooks to transform decorated functions

  ## Options

  - `:app` - The application name to use for auto-inferred event names.
    Takes precedence over the global config. Useful in umbrella projects
    where different apps need different event prefixes.

  ## Examples

      # Explicit app (recommended for umbrella projects)
      defmodule MyApp.UserService do
        use TeleDec, app: :my_app

        @telemetry_service :users
        @telemetry true
        def create_user(attrs), do: # ...
      end

      # Falls back to global config
      defmodule MyService do
        use TeleDec

        @telemetry true
        def process(), do: # ...
      end
  """
  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      Module.register_attribute(__MODULE__, :telemetry, accumulate: true)
      Module.register_attribute(__MODULE__, :telemetry_service, accumulate: false)
      Module.register_attribute(__MODULE__, :decorated_funs, accumulate: true)
      Module.put_attribute(__MODULE__, :tele_dec_app, Keyword.get(opts, :app))

      @on_definition {TeleDec, :__on_definition__}
      @before_compile {TeleDec, :__before_compile__}
    end
  end

  @doc false
  def __on_definition__(env, kind, name, args, guards, body) do
    telemetry_attrs = Module.get_attribute(env.module, :telemetry)

    if telemetry_attrs != [] do
      # Check global enable flag
      global_enabled = Application.get_env(:tele_dec, :enabled, true)

      service_name = Module.get_attribute(env.module, :telemetry_service)

      # Normalize decorators to {event_name, opts} tuples and filter disabled ones
      decorators =
        telemetry_attrs
        |> Enum.map(fn
          # Explicit event name with opts: @telemetry {[:event], [include: [:foo]]}
          {event_name, opts} when is_list(event_name) and is_list(opts) ->
            {event_name, opts}

          # Auto-infer with opts: @telemetry include: [:foo]
          opts when is_list(opts) ->
            event_name = infer_event_name(env.module, service_name, name)
            {event_name, opts}

          # Auto-infer with no opts: @telemetry true
          true ->
            event_name = infer_event_name(env.module, service_name, name)
            {event_name, []}
        end)
        |> Enum.filter(fn {_event_name, opts} ->
          # Check both global and per-decoration enabled flags
          per_decoration_enabled = Keyword.get(opts, :enabled, true)
          global_enabled and per_decoration_enabled
        end)

      # Only decorate if there are enabled decorators
      if decorators != [] do
        decorated = {kind, name, args, guards, body, decorators}
        Module.put_attribute(env.module, :decorated_funs, decorated)
      end
    end

    Module.delete_attribute(env.module, :telemetry)
  end

  defp infer_event_name(module, service_name, function_name) do
    # Get app name: prefer explicit module-level option over global config
    app = Module.get_attribute(module, :tele_dec_app) || Application.get_env(:tele_dec, :app)

    # Build event name: [app, service_name, function_name]
    cond do
      app && service_name -> [app, service_name, function_name]
      service_name -> [service_name, function_name]
      app -> [app, function_name]
      true -> [function_name]
    end
  end

  @doc false
  defmacro __before_compile__(env) do
    decorated = env.module |> Module.get_attribute(:decorated_funs) |> Enum.reverse()

    for {kind, name, args, guards, body, decorators} <- decorated do
      generate_decorated_function(env.module, kind, name, args, guards, body, decorators)
    end
  end

  defp generate_decorated_function(module, kind, name, args, guards, body, decorators) do
    arity = length(args)
    context = %Context{name: name, arity: arity, module: module, args: args, kind: kind}

    # Apply decorators in reverse order (innermost first)
    decorated_body =
      decorators
      |> Enum.reverse()
      |> Enum.reduce(body, fn {event_name, opts}, acc_body ->
        apply_tele_dec(event_name, opts, acc_body, context)
      end)
      |> ensure_do()

    # Generate the new function definition
    override =
      quote do
        defoverridable [{unquote(name), unquote(arity)}]
      end

    func_def =
      case guards do
        [] ->
          quote do
            Kernel.unquote(kind)(unquote(name)(unquote_splicing(args)), unquote(decorated_body))
          end

        _ ->
          quote do
            Kernel.unquote(kind)(
              unquote(name)(unquote_splicing(args)) when unquote_splicing(guards),
              unquote(decorated_body)
            )
          end
      end

    quote do
      unquote(override)
      unquote(func_def)
    end
  end

  defp ensure_do([{:do, _} | _] = body), do: body
  defp ensure_do(body), do: [do: body]

  defp apply_tele_dec(event_name, opts, body, context) do
    # Handle do-block format
    case body do
      [{:do, do_body} | rest] ->
        [do: apply_telemetry_wrapper(event_name, opts, do_body, context)] ++ rest

      _ ->
        apply_telemetry_wrapper(event_name, opts, body, context)
    end
  end

  defp apply_telemetry_wrapper(event_name, opts, body, context) do
    include = Keyword.get(opts, :include, [])
    metadata_enabled = Keyword.get(opts, :metadata, true)
    args_filter = Keyword.get(opts, :args, :all)
    mode = Keyword.get(opts, :mode, :span)

    cond do
      # One-shot mode: single execute call, ~2x faster than span
      mode == :one_shot ->
        apply_one_shot_wrapper(
          event_name,
          opts,
          body,
          context,
          include,
          metadata_enabled,
          args_filter
        )

      # Metadata-free mode: maximum performance, no argument capture
      metadata_enabled == false ->
        build_span_no_metadata(event_name, body)

      # Standard span mode with possible argument filtering and includes
      true ->
        initial_metadata = build_initial_metadata(context.args, args_filter)
        build_span_with_metadata(event_name, body, initial_metadata, include)
    end
  end

  defp build_span_no_metadata(event_name, body) do
    quote do
      :telemetry.span(unquote(event_name), %{}, fn ->
        result = unquote(body)
        {result, %{}}
      end)
    end
  end

  defp build_span_with_metadata(event_name, body, initial_metadata, include) do
    if include == [] do
      # Inline metadata directly in span call (optimization #4)
      quote do
        :telemetry.span(unquote(event_name), unquote(initial_metadata), fn ->
          result = unquote(body)
          {result, Map.put(unquote(initial_metadata), :result, result)}
        end)
      end
    else
      quote do
        :telemetry.span(unquote(event_name), unquote(initial_metadata), fn ->
          result = unquote(body)

          # Efficiently add included variables without second binding() call
          metadata = unquote(build_metadata_with_includes(initial_metadata, include))

          {result, metadata}
        end)
      end
    end
  end

  # One-shot mode: single telemetry.execute call
  # ~2x faster than span mode (~300ns vs ~700ns)
  # Trade-off: no start event, no exception tracking
  defp apply_one_shot_wrapper(event_name, _opts, body, context, include, metadata_enabled, args_filter) do
    if metadata_enabled == false do
      # One-shot with no metadata
      build_one_shot_no_metadata(event_name, body)
    else
      # One-shot with metadata
      initial_metadata = build_initial_metadata(context.args, args_filter)
      build_one_shot_with_metadata(event_name, body, initial_metadata, include)
    end
  end

  defp build_one_shot_no_metadata(event_name, body) do
    quote do
      start_time = System.monotonic_time()
      result = unquote(body)
      end_time = System.monotonic_time()

      :telemetry.execute(
        unquote(event_name),
        %{duration: end_time - start_time},
        %{}
      )

      result
    end
  end

  defp build_one_shot_with_metadata(event_name, body, initial_metadata, include) do
    if include == [] do
      # No include variables
      quote do
        start_time = System.monotonic_time()
        result = unquote(body)
        end_time = System.monotonic_time()

        :telemetry.execute(
          unquote(event_name),
          %{duration: end_time - start_time},
          Map.put(unquote(initial_metadata), :result, result)
        )

        result
      end
    else
      # With include variables
      quote do
        start_time = System.monotonic_time()
        result = unquote(body)
        end_time = System.monotonic_time()

        metadata = unquote(build_metadata_with_includes(initial_metadata, include))

        :telemetry.execute(
          unquote(event_name),
          %{duration: end_time - start_time},
          metadata
        )

        result
      end
    end
  end

  # Build initial metadata map from function arguments
  # Optimization: For zero-arity functions, return empty map
  # For non-zero arity, build map directly from argument names
  # Supports filtering to only include specific arguments
  defp build_initial_metadata([], _args_filter) do
    # Zero-arity optimization: no need to call Kernel.binding()
    quote do: %{}
  end

  defp build_initial_metadata(args, args_filter) do
    # Extract argument names and build map directly
    # This avoids Kernel.binding() and intermediate keyword list
    arg_map =
      args
      |> Enum.map(fn arg ->
        case arg do
          # Default argument: x \\ default_value
          # AST: {:\\, [], [{:x, [], Elixir}, default_value]}
          {:\\, _, [{name, _, _} = var, _default]} when is_atom(name) ->
            # Extract the variable from the default argument pattern
            {name, var}

          # Normal argument like `x` or `user`
          {name, _, _} when is_atom(name) ->
            {name, Macro.var(name, nil)}

          # Pattern matched arguments or complex forms
          _ ->
            nil
        end
      end)
      |> Enum.reject(&is_nil/1)
      |> maybe_filter_args(args_filter)

    {:%{}, [], arg_map}
  end

  # Filter arguments based on :args option
  defp maybe_filter_args(arg_map, :all), do: arg_map

  defp maybe_filter_args(arg_map, filter_list) when is_list(filter_list) do
    Enum.filter(arg_map, fn {name, _var} -> name in filter_list end)
  end

  # Build metadata assignment with result and included variables
  # Generates: initial_metadata |> Map.put(:result, result) |> Map.put(:var1, var1) |> ...
  defp build_metadata_with_includes(initial_metadata, include_vars) do
    # Start with putting the result into the initial metadata
    initial =
      quote do
        Map.put(unquote(initial_metadata), :result, result)
      end

    # Chain Map.put for each included variable
    Enum.reduce(include_vars, initial, fn var_name, acc ->
      var = Macro.var(var_name, nil)

      quote do
        Map.put(unquote(acc), unquote(var_name), unquote(var))
      end
    end)
  end
end
