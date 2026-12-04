--!strict
-- Authorization guard for dev-only Mobile HUD and debug remotes on live Private Test Places.
-- Completely dead-code-stripped when Darklua injects __DEV_BUILD__ = false for release.rbxl.

local hasGame, runServiceResult = pcall(function()
	return game:GetService("RunService")
end)
local runService: RunService? = if hasGame then runServiceResult else nil

local DevAccess = {}

-- Optional extra tester UserIds allowed to open the Mobile Dev HUD in dev builds.
local EXTRA_TESTER_IDS: { [number]: boolean } = {}

function DevAccess.setExtraTesterIds(ids: { number }): ()
	table.clear(EXTRA_TESTER_IDS)
	for _, userId in ipairs(ids) do
		EXTRA_TESTER_IDS[userId] = true
	end
end

function DevAccess.isAuthorizedUserId(userId: number, creatorId: number?): boolean
	if __DEV_BUILD__ ~= false then
		if runService ~= nil and runService:IsStudio() then
			return true
		end
		if EXTRA_TESTER_IDS[userId] then
			return true
		end
		local ownerId = creatorId
		if ownerId == nil and hasGame then
			ownerId = game.CreatorId
		end
		-- Allow when CreatorId matches or when running in an unpublished/local place (CreatorId == 0)
		if ownerId == nil or ownerId == 0 or userId == ownerId then
			return true
		end
	end
	return false
end

function DevAccess.isAuthorizedPlayer(player: Player?): boolean
	if __DEV_BUILD__ ~= false then
		if not player then
			return false
		end
		return DevAccess.isAuthorizedUserId(player.UserId, nil)
	end
	return false
end

return DevAccess
