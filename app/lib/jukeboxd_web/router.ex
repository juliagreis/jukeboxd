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

  # rotas que exigem login; ficam antes de /lists/:id para "new" não virar id
  scope "/", JukeboxdWeb do
    pipe_through [:browser, :require_login]

    get "/settings", SettingsController, :edit
    put "/settings", SettingsController, :update
    put "/albums/:album_id/rating", RatingController, :update
    delete "/albums/:album_id/rating", RatingController, :delete
    get "/albums/:album_id/reviews/new", ReviewController, :new
    post "/albums/:album_id/reviews", ReviewController, :create
    get "/reviews/:id/edit", ReviewController, :edit
    put "/reviews/:id", ReviewController, :update
    delete "/reviews/:id", ReviewController, :delete
    put "/albums/:album_id/favorite", FavoriteController, :update
    delete "/albums/:album_id/favorite", FavoriteController, :delete
    post "/albums/:album_id/diary", DiaryController, :create
    delete "/diary/:id", DiaryController, :delete
    get "/lists/new", ListController, :new
    post "/lists", ListController, :create
    get "/lists/:id/edit", ListController, :edit
    put "/lists/:id", ListController, :update
    delete "/lists/:id", ListController, :delete
    post "/albums/:album_id/list-items", ListItemController, :create
    delete "/lists/:list_id/items/:album_id", ListItemController, :delete
    get "/stats", StatsController, :index
    get "/feed", FeedController, :index
    put "/@:handle/follow", FollowController, :update
    delete "/@:handle/follow", FollowController, :delete
  end

  scope "/", JukeboxdWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/search", SearchController, :index
    get "/albums/:id", AlbumController, :show
    get "/@:handle", ProfileController, :show
    get "/@:handle/followers", ProfileController, :followers
    get "/@:handle/following", ProfileController, :following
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
