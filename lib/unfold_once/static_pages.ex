defmodule UnfoldOnce.StaticPages do
  @moduledoc """
  Loads operator-provided Markdown once at startup. Requests only look up
  known slugs and never use URL parameters as filesystem paths.
  """

  def all, do: Application.fetch_env!(:unfold_once, :static_pages)

  def find(slug), do: Enum.find(all(), &(&1.slug == slug))

  def load!(dir) when dir in [nil, ""], do: []

  def load!(dir) do
    for name <- Enum.sort(File.ls!(dir)),
        name =~ ~r/\A[a-z0-9]+(?:-[a-z0-9]+)*\.md\z/,
        path = Path.join(dir, name),
        File.regular?(path) do
      {title, body} = split_title!(File.read!(path), path)
      %{slug: Path.rootname(name), title: title, html: MDEx.to_html!(body, sanitize: :clean)}
    end
  end

  defp split_title!(markdown, path) do
    with ["# " <> heading | rest] <- String.split(markdown, "\n", parts: 2),
         title when title != "" <- String.trim(heading) do
      {title, List.first(rest, "")}
    else
      _ -> raise ArgumentError, "expected a first line of the form '# Title' in #{path}"
    end
  end
end
