defmodule Mindwendel.ErrorDescription do
  @moduledoc """
  Describes errors for the logs without the data they contain.

  Exceptions, their messages and the arguments in a stacktrace can contain complete records,
  requests or user input. The description is limited to the kind of error and the places in
  the code.
  """

  @doc """
  ## Examples

      iex> describe(%KeyError{key: :name, term: %{body: "private"}})
      "KeyError"

      iex> describe({:badmatch, "private"})
      ":badmatch"

  """
  def describe(error, stacktrace \\ [])
  def describe(error, []), do: kind(error)

  def describe(error, stacktrace),
    do:
      kind(error) <> "\n" <> Exception.format_stacktrace(Enum.map(stacktrace, &drop_arguments/1))

  # Contains only the address of the database and the reason
  defp kind(%DBConnection.ConnectionError{} = error), do: Exception.message(error)
  defp kind(%struct{}), do: inspect(struct)
  defp kind(error) when is_atom(error), do: inspect(error)
  defp kind(error) when is_tuple(error) and tuple_size(error) > 0, do: kind(elem(error, 0))
  defp kind(_error), do: "unknown error"

  defp drop_arguments({module, function, arguments, location}) when is_list(arguments),
    do: {module, function, length(arguments), location}

  defp drop_arguments({function, arguments, location}) when is_list(arguments),
    do: {function, length(arguments), location}

  defp drop_arguments(entry), do: entry
end
