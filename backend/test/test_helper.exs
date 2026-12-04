Mox.defmock(Jukeboxd.MusicBrainzMock, for: Jukeboxd.MusicBrainz)
ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Jukeboxd.Repo, :manual)
