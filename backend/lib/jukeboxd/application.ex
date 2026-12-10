defmodule Jukeboxd.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      JukeboxdWeb.Telemetry,
      {Cachex, :jukeboxd_cache},
      Jukeboxd.Repo,
      {DNSCluster, query: Application.get_env(:jukeboxd, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Jukeboxd.PubSub},
      Jukeboxd.RateLimit,
      {Task.Supervisor, name: Jukeboxd.TaskSupervisor},
      {Oban, Application.fetch_env!(:jukeboxd, Oban)},
      JukeboxdWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: Jukeboxd.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    JukeboxdWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
