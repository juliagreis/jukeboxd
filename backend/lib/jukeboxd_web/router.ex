defmodule JukeboxdWeb.Router do
  use JukeboxdWeb, :router

  pipeline :api do
    plug(:accepts, ["json"])
    plug(:fetch_session)
    plug(:protect_from_forgery, with: :null_session)
    plug(JukeboxdWeb.Plugs.AuthRateLimit)
    plug(JukeboxdWeb.Plugs.FetchCurrentUser)
    plug(JukeboxdWeb.Plugs.ActionRateLimit)
  end

  # A raiz do site: o Plug.Static serve só arquivos pelo nome, então "/" vai para a home.
  scope "/", JukeboxdWeb do
    get("/", PageController, :home)
    get("/uploads/avatars/:file", AvatarController, :show)
  end

  pipeline :authenticated do
    plug(JukeboxdWeb.Plugs.RequireAuth)
  end

  # Navegação do navegador (ida e volta do Spotify): sessão e usuário, sem exigir JSON.
  # Só GET, então o CSRF não se aplica; a callback se protege pelo `state`.
  pipeline :browser_nav do
    plug(:fetch_session)
    plug(JukeboxdWeb.Plugs.FetchCurrentUser)
  end

  scope "/api/spotify", JukeboxdWeb do
    pipe_through(:browser_nav)

    # sem login a callback volta para o perfil com erro, em vez de um 401 em JSON
    get("/callback", SpotifyController, :callback)
  end

  scope "/api/spotify", JukeboxdWeb do
    pipe_through([:browser_nav, :authenticated])

    get("/connect", SpotifyController, :connect)
  end

  # Rotas públicas (visitantes podem navegar pelo catálogo, perfis e resenhas)
  scope "/api", JukeboxdWeb do
    pipe_through(:api)

    get("/health", HealthController, :index)
    get("/csrf", AuthController, :csrf)

    post("/auth/register", AuthController, :register)
    post("/auth/login", AuthController, :login)
    # visitante recebe `user: null` (200), sem erro 401 no console a cada página
    get("/auth/me", AuthController, :me)

    get("/genres", AlbumController, :genres)
    get("/search", SearchController, :index)
    get("/albums", AlbumController, :index)
    get("/albums/:id", AlbumController, :show)
    get("/covers/:mbid", AlbumController, :cover)
    get("/albums/:id/tracks", AlbumController, :tracks)
    get("/albums/:id/related", AlbumController, :related)
    get("/albums/:id/friends", AlbumController, :friends)
    get("/albums/:id/reviews", ReviewController, :index)

    get("/artists", ArtistController, :index)
    get("/artists/:id", ArtistController, :show)
    get("/tracks/:id", TrackController, :show)
    get("/tracks/:id/reviews", ReviewController, :index_track)
    # logado: atividade de quem segue; visitante: atividade pública geral
    get("/feed", FeedController, :index)
    get("/home", HomeController, :index)
    get("/users/suggestions", SocialController, :suggestions)

    get("/users/:handle", UserController, :show)
    get("/users/:handle/page", UserController, :page)
    get("/users/:handle/ratings", UserController, :ratings)
    get("/users/:handle/diary", UserController, :diary)
    get("/users/:handle/reviews", UserController, :reviews)
    get("/users/:handle/favorites", UserController, :favorites)
    get("/users/:handle/lists", ListController, :by_user)
    get("/users/:handle/followed-lists", ListController, :followed_by_user)
    get("/users/:handle/followers", SocialController, :followers)
    get("/users/:handle/following", SocialController, :following)
    get("/lists", ListController, :index)
    get("/lists/:id", ListController, :show)

    get("/reviews/:id/comments", ReviewController, :comments)
    get("/reviews/:id/likes", SocialController, :review_likes)
    get("/lists/:id/likes", SocialController, :list_likes)
  end

  # Rotas que exigem a sessão cookie Phoenix.
  scope "/api", JukeboxdWeb do
    pipe_through([:api, :authenticated])

    delete("/auth/logout", AuthController, :logout)
    patch("/me", UserController, :update)
    post("/me/avatar", UserController, :upload_avatar)
    get("/notifications", NotificationController, :index)
    post("/notifications/read", NotificationController, :read)
    get("/users/:handle/compatibility", SocialController, :compatibility)
    get("/recommendations", RecommendationController, :index)
    get("/me/stats", StatsController, :show)
    get("/me/stats/years", StatsController, :years)
    get("/spotify/status", SpotifyController, :status)
    get("/spotify/suggestions", SpotifyController, :suggestions)
    get("/spotify/recent", SpotifyController, :recent)
    delete("/spotify", SpotifyController, :delete)
    put("/users/:handle/follow", SocialController, :follow)
    delete("/users/:handle/follow", SocialController, :unfollow)
    post("/lists", ListController, :create)
    patch("/lists/:id", ListController, :update)
    delete("/lists/:id", ListController, :delete)
    post("/lists/:id/cover", ListController, :upload_cover)
    delete("/lists/:id/cover", ListController, :remove_cover)
    post("/lists/:id/items", ListController, :add_item)
    delete("/lists/:id/items/:item_id", ListController, :remove_item)
    put("/lists/:id/like", ListController, :like)
    delete("/lists/:id/like", ListController, :unlike)
    put("/lists/:id/follow", ListController, :follow)
    delete("/lists/:id/follow", ListController, :unfollow)
    put("/lists/:id/items/order", ListController, :reorder_items)
    post("/catalog/release-groups/:mbid/sync", SearchController, :sync)

    put("/albums/:id/rating", RatingController, :upsert)
    delete("/albums/:id/rating", RatingController, :delete)
    put("/tracks/:id/rating", RatingController, :upsert_track)
    delete("/tracks/:id/rating", RatingController, :delete_track)

    post("/albums/:id/reviews", ReviewController, :create)
    post("/tracks/:id/reviews", ReviewController, :create_track)
    patch("/reviews/:id", ReviewController, :update)
    delete("/reviews/:id", ReviewController, :delete)

    put("/albums/:id/favorite", FavoriteController, :add)
    delete("/albums/:id/favorite", FavoriteController, :remove)
    put("/tracks/:id/favorite", FavoriteController, :add_track)
    delete("/tracks/:id/favorite", FavoriteController, :remove_track)

    post("/diary", DiaryController, :create)
    delete("/diary/:id", DiaryController, :delete)

    put("/reviews/:id/like", ReviewController, :like)
    delete("/reviews/:id/like", ReviewController, :unlike)
    post("/reviews/:id/comments", ReviewController, :create_comment)
  end
end
