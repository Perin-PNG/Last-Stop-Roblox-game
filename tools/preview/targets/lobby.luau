-- lune run tools/preview/preview.luau lobby out.json
-- Builds the depot platform (around x = -16000).
return function(stage, moduleAt, _target)
	local Lobby = moduleAt({ "ServerScriptService", "Server", "Services", "LobbyService" })
	Lobby.buildDepot(stage)
end
