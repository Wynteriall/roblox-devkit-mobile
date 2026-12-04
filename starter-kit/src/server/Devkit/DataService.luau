--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProfileStore = require("@serverpackages/ProfileStore")
local Trove = require("@packages/Trove")

export type DataStoreConfig = {
	storeName: string,
	template: { [string]: any },
	devStorePrefix: string?,
	useMockInDev: boolean?,
}

local DataService = {}

local serviceTrove = Trove.new()
local initialized = false
local started = false
local usingMock = false

local config: DataStoreConfig = {
	storeName = "PlayerData_v1",
	template = {
		Version = 1,
	},
	devStorePrefix = "Dev_",
	useMockInDev = false,
}

local activeStore: any = nil
local profilesByPlayer: { [Player]: any } = {}

local function resolveStoreName(): string
	if __DEV_BUILD__ ~= false then
		local prefix = config.devStorePrefix
		if type(prefix) == "string" and prefix ~= "" then
			return prefix .. config.storeName
		end
	end
	return config.storeName
end

local function getStore(): any
	if activeStore then
		return activeStore
	end
	local baseStore = ProfileStore.New(resolveStoreName(), config.template)
	if RunService:IsStudio() or (__DEV_BUILD__ ~= false and config.useMockInDev == true) then
		usingMock = true
		activeStore = baseStore.Mock
	else
		usingMock = false
		activeStore = baseStore
	end
	return activeStore
end

local function loadPlayerProfile(player: Player): ()
	if profilesByPlayer[player] then
		return
	end
	local store = getStore()
	local profileKey = "Player_" .. tostring(player.UserId)
	local profile = store:StartSessionAsync(profileKey, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})

	if not profile then
		if player.Parent == Players then
			player:Kick("Failed to load player data. Please rejoin.")
		end
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profilesByPlayer[player] = nil
		if player.Parent == Players then
			player:Kick("Data session ended on another server.")
		end
	end)

	if player.Parent == Players then
		profilesByPlayer[player] = profile
	else
		profile:EndSession()
	end
end

local function releasePlayerProfile(player: Player): ()
	local profile = profilesByPlayer[player]
	if profile then
		profilesByPlayer[player] = nil
		profile:EndSession()
	end
end

function DataService.configure(nextConfig: DataStoreConfig): ()
	if activeStore then
		warn("[DataService] configure() called after store creation; ignoring")
		return
	end
	config = nextConfig
end

function DataService.isUsingMock(): boolean
	return usingMock
end

function DataService.getProfile(player: Player): any?
	return profilesByPlayer[player]
end

function DataService.getData(player: Player): { [string]: any }?
	local profile = profilesByPlayer[player]
	if profile and profile:IsActive() then
		return profile.Data
	end
	return nil
end

function DataService.waitForData(player: Player, timeoutSec: number?): { [string]: any }?
	local deadline = os.clock() + (timeoutSec or 10)
	while os.clock() < deadline do
		if player.Parent ~= Players then
			return nil
		end
		local data = DataService.getData(player)
		if data then
			return data
		end
		task.wait(0.05)
	end
	return nil
end

function DataService.Init(_registry: { [string]: any }?): ()
	if initialized then
		return
	end
	initialized = true
	debug.setmemorycategory("DataService")
	getStore()
end

function DataService.Start(): ()
	if started then
		return
	end
	started = true

	serviceTrove:Connect(Players.PlayerAdded, function(player: Player)
		task.spawn(loadPlayerProfile, player)
	end)
	serviceTrove:Connect(Players.PlayerRemoving, releasePlayerProfile)

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadPlayerProfile, player)
	end
end

return DataService
