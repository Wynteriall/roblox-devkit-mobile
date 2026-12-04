--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Trove = require("@packages/Trove")
local DevAccess = require("@shared/Devkit/DevAccess")
local PerfBudget = require("@shared/Devkit/PerfBudget")
local PerfMonitor = require("@shared/Devkit/PerfMonitor")

export type ServerScopeSummary = {
	name: string,
	avgMs: number,
	p95Ms: number,
	maxMs: number,
	count: number,
}

export type ServerSampleReport = {
	stationId: string,
	heartbeatDtMs: PerfBudget.SampleStats,
	statsHeartbeatMsAvg: number?,
	statsPhysicsMsAvg: number?,
	dataSendKbpsAvg: number?,
	dataReceiveKbpsAvg: number?,
	instanceCountAvg: number?,
	contactsCountAvg: number?,
	movingPrimitivesAvg: number?,
	memoryTotalMbAvg: number?,
	luaHeapMbAvg: number?,
	gcDeltaKb: number,
	topScopes: { ServerScopeSummary },
}

local PerfService = {}

local serviceTrove = Trove.new()
local initialized = false
local started = false
local perfRemote: RemoteEvent? = nil

local samplingActive = false
local activeStationId = ""
local hbDtSamples: { number } = {}
local statHbSamples: { number } = {}
local statPhysSamples: { number } = {}
local statSendKbps: { number } = {}
local statRecvKbps: { number } = {}
local statInstances: { number } = {}
local statContacts: { number } = {}
local statMovingPrims: { number } = {}
local statMemTotal: { number } = {}
local statMemLua: { number } = {}
local gcStartKb = 0
local sampleConn: RBXScriptConnection? = nil

local function safeStatNumber(getter: () -> number): number?
	local ok, val = pcall(getter)
	if ok and type(val) == "number" and val == val and val ~= math.huge and val ~= -math.huge then
		return val
	end
	return nil
end

local function meanOrNil(arr: { number }): number?
	local n = #arr
	if n == 0 then
		return nil
	end
	local sum = 0
	for i = 1, n do
		sum += arr[i]
	end
	return sum / n
end

local function clearBuffers(): ()
	table.clear(hbDtSamples)
	table.clear(statHbSamples)
	table.clear(statPhysSamples)
	table.clear(statSendKbps)
	table.clear(statRecvKbps)
	table.clear(statInstances)
	table.clear(statContacts)
	table.clear(statMovingPrims)
	table.clear(statMemTotal)
	table.clear(statMemLua)
end

local function resolveStationSpec(stationId: string): PerfBudget.BenchmarkStationSpec?
	local staticSpec = PerfBudget.getStationById(stationId)
	if staticSpec then
		return staticSpec
	end
	for _, desc in ipairs(workspace:GetDescendants()) do -- perf-ignore: dev benchmark scan
		if
			desc:IsA("BasePart")
			and desc:GetAttribute(PerfBudget.BENCHMARK_STATION_ATTR) == true
		then
			local idAttr = desc:GetAttribute("StationId")
			local idStr = if type(idAttr) == "string" and idAttr ~= "" then idAttr else desc.Name
			if idStr == stationId then
				local titleAttr = desc:GetAttribute("StationTitle")
				local titleStr = if type(titleAttr) == "string" and titleAttr ~= ""
					then titleAttr
					else desc.Name
				local sweepAttr = desc:GetAttribute("SweepDeg")
				local sweepDeg = if type(sweepAttr) == "number" then sweepAttr else 0
				local p = desc.CFrame.Position
				local look = desc.CFrame.LookVector
				return PerfBudget.makeStationSpecFromPosLook(
					idStr,
					titleStr,
					{ x = p.X, y = p.Y, z = p.Z },
					{ x = look.X, y = look.Y, z = look.Z },
					sweepDeg
				)
			end
		end
	end
	return nil
end

local function teleportPlayerToStation(player: Player, stationId: string): boolean
	local spec = resolveStationSpec(stationId)
	if not spec then
		return false
	end
	local character = player.Character
	if not character then
		return false
	end
	local pos = Vector3.new(spec.position.x, spec.position.y, spec.position.z)
	local look = Vector3.new(spec.lookTarget.x, spec.position.y, spec.lookTarget.z)
	local targetCf = CFrame.lookAt(pos, look)

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	character:PivotTo(targetCf)
	return true
end

function PerfService.startSampling(stationId: string): ()
	if __DEV_BUILD__ ~= false then
		if sampleConn then
			sampleConn:Disconnect()
			sampleConn = nil
		end
		clearBuffers()
		activeStationId = stationId
		samplingActive = true
		gcStartKb = gcinfo()
		PerfMonitor.reset()
		PerfMonitor.setRecording(true)

		sampleConn = RunService.Heartbeat:Connect(function(dt: number)
			if not samplingActive then
				return
			end
			table.insert(hbDtSamples, dt * 1000)

			local hbSec = safeStatNumber(function()
				return Stats.HeartbeatTime
			end)
			if hbSec ~= nil then
				table.insert(statHbSamples, hbSec * 1000)
			end

			local physSec = safeStatNumber(function()
				return Stats.PhysicsStepTime
			end)
			if physSec ~= nil then
				table.insert(statPhysSamples, physSec * 1000)
			end

			local sendVal = safeStatNumber(function()
				return Stats.DataSendKbps
			end)
			if sendVal ~= nil then
				table.insert(statSendKbps, sendVal)
			end

			local recvVal = safeStatNumber(function()
				return Stats.DataReceiveKbps
			end)
			if recvVal ~= nil then
				table.insert(statRecvKbps, recvVal)
			end

			local instVal = safeStatNumber(function()
				return Stats.InstanceCount
			end)
			if instVal ~= nil then
				table.insert(statInstances, instVal)
			end

			local contactsVal = safeStatNumber(function()
				return Stats.ContactsCount
			end)
			if contactsVal ~= nil then
				table.insert(statContacts, contactsVal)
			end

			local movingVal = safeStatNumber(function()
				return Stats.MovingPrimitivesCount
			end)
			if movingVal ~= nil then
				table.insert(statMovingPrims, movingVal)
			end

			if Stats.MemoryTrackingEnabled then
				local memVal = safeStatNumber(function()
					return Stats:GetTotalMemoryUsageMb()
				end)
				if memVal ~= nil then
					table.insert(statMemTotal, memVal)
				end

				local luaMemVal = safeStatNumber(function()
					return Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.LuaHeap)
				end)
				if luaMemVal ~= nil then
					table.insert(statMemLua, luaMemVal)
				end
			end
		end)
	end
end

function PerfService.stopSampling(): ServerSampleReport?
	if __DEV_BUILD__ ~= false then
		samplingActive = false
		if sampleConn then
			sampleConn:Disconnect()
			sampleConn = nil
		end
		local gcDeltaKb = gcinfo() - gcStartKb
		local rawScopes = PerfMonitor.getAllReports()
		PerfMonitor.setRecording(false)

		local topScopes: { ServerScopeSummary } = {}
		for i = 1, math.min(8, #rawScopes) do
			local rep = rawScopes[i]
			table.insert(topScopes, {
				name = rep.name,
				avgMs = rep.stats.avg,
				p95Ms = rep.stats.p95,
				maxMs = rep.stats.max,
				count = rep.stats.count,
			})
		end

		return {
			stationId = activeStationId,
			heartbeatDtMs = PerfBudget.computeSampleStats(hbDtSamples),
			statsHeartbeatMsAvg = meanOrNil(statHbSamples),
			statsPhysicsMsAvg = meanOrNil(statPhysSamples),
			dataSendKbpsAvg = meanOrNil(statSendKbps),
			dataReceiveKbpsAvg = meanOrNil(statRecvKbps),
			instanceCountAvg = meanOrNil(statInstances),
			contactsCountAvg = meanOrNil(statContacts),
			movingPrimitivesAvg = meanOrNil(statMovingPrims),
			memoryTotalMbAvg = meanOrNil(statMemTotal),
			luaHeapMbAvg = meanOrNil(statMemLua),
			gcDeltaKb = gcDeltaKb,
			topScopes = topScopes,
		}
	end
	return nil
end

function PerfService.teleportFirstPlayerToStation(stationId: string): boolean
	if __DEV_BUILD__ ~= false then
		local firstPlayer = Players:GetPlayers()[1]
		if not firstPlayer then
			return false
		end
		return teleportPlayerToStation(firstPlayer, stationId)
	end
	return false
end

local function onServerEvent(player: Player, action: any, arg1: any): ()
	if not DevAccess.isAuthorizedPlayer(player) then
		return
	end
	if type(action) ~= "string" then
		return
	end
	local remote = perfRemote
	if not remote then
		return
	end

	if action == "TeleportStation" and type(arg1) == "string" then
		local ok = teleportPlayerToStation(player, arg1)
		remote:FireClient(player, "StationReady", arg1, ok)
	elseif action == "StartServerSample" and type(arg1) == "string" then
		PerfService.startSampling(arg1)
	elseif action == "StopServerSample" and type(arg1) == "string" then
		local report = PerfService.stopSampling()
		remote:FireClient(player, "ServerSampleResult", arg1, report)
	end
end

function PerfService.Init(_registry: { [string]: any }?): ()
	if __DEV_BUILD__ ~= false then
		if initialized then
			return
		end
		initialized = true
		debug.setmemorycategory("PerfService")

		local existing = ReplicatedStorage:FindFirstChild(PerfBudget.PERF_REMOTE_NAME)
		local remote: RemoteEvent
		if existing and existing:IsA("RemoteEvent") then
			remote = existing
		else
			if existing then
				existing:Destroy()
			end
			local created = Instance.new("RemoteEvent")
			created.Name = PerfBudget.PERF_REMOTE_NAME
			created.Parent = ReplicatedStorage
			remote = created
		end
		perfRemote = remote
		serviceTrove:Add(remote)
	end
end

function PerfService.Start(): ()
	if __DEV_BUILD__ ~= false then
		if started or not perfRemote then
			return
		end
		started = true
		serviceTrove:Connect(perfRemote.OnServerEvent, onServerEvent)
	end
end

return PerfService
