defmodule JukeboxdWeb.Router do
  use JukeboxdWeb, :router

  import JukeboxdWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_flash
    plug :put_root_layout, html: {JukeboxdWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  scope "/", JukeboxdWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/search", SearchController, :index
    get "/albums/:id", AlbumController, :show
    get "/@:handle", ProfileController, :show
    get "/lists", ListController, :index
    get "/lists/:id", ListController, :show
    delete "/logout", SessionController, :delete
  end

  scope "/", JukeboxdWeb do
    pipe_through [:browser, :redirect_if_logged_in]

    get "/register", UserController, :new
    post "/register", UserController, :create
    get "/login", SessionController, :new
    post "/login", SessionController, :create
  end
end
