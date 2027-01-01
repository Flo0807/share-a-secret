defmodule UnfoldOnceWeb.StaticPageController do
  use UnfoldOnceWeb, :controller

  alias UnfoldOnce.StaticPages

  def show(conn, %{"slug" => slug}) do
    case StaticPages.find(slug) do
      nil -> send_resp(conn, :not_found, "Not Found")
      page -> render(conn, :show, static_page: page, page_title: page.title <> " · UnfoldOnce")
    end
  end
end
