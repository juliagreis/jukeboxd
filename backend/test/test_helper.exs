Mox.defmock(Jukeboxd.MusicBrainzMock, for: Jukeboxd.MusicBrainz)
Mox.defmock(Jukeboxd.SpotifyMock, for: Jukeboxd.Spotify)
ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Jukeboxd.Repo, :manual)
