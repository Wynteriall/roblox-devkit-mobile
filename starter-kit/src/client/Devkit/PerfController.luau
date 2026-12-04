--!strict
-- Phone-first Dev HUD & Benchmark Controller for Private Test Place playtesting.
-- Stripped completely when Darklua injects __DEV_BUILD__ = false for release.rbxl.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")

local Trove = require("@packages/Trove")
local DevAccess = require("@shared/Devkit/DevAccess")
local PerfBudget = require("@shared/Devkit/PerfBudget")
local PerfMonitor = require("@shared/Devkit/PerfMonitor")
local Theme = require("@shared/Devkit/Theme")

export type ScopeSummary = {
	name: string,
	avgMs: number,
	p95Ms: number,
	maxMs: number,
	count: number,
}

export type TelemetryHooks = {
	getActiveTier: (() -> PerfBudget.QualityTier)?,
	onBeforeStation: ((spec: PerfBudget.BenchmarkStationSpec) -> ())?,
	getExtraSummary: (() -> string)?,
}

export type StationBenchmarkResult = {
	stationId: string,
	title: string,
	frameStats: PerfBudget.SampleStats,
	fpsAvg: number,
	fpsP50: number,
	fps1PctLow: number,
	renderCpuMsAvg: number?,
	renderGpuMsAvg: number?,
	sceneDrawcallsAvg: number?,
	sceneTrianglesAvg: number?,
	shadowsDrawcallsAvg: number?,
	shadowsTrianglesAvg: number?,
	ui3dDrawcallsAvg: number?,
	memoryTotalMbAvg: number?,
	luaHeapMbAvg: number?,
	gcDeltaKb: number,
	overlap: PerfBudget.LightOverlapResult,
	activeTier: PerfBudget.QualityTier,
	clientTopScopes: { ScopeSummary },
	serverReport: { [string]: any }?,
	budgetChecks: { PerfBudget.BudgetCheck },
	overallVerdict: PerfBudget.BudgetVerdict,
}

export type BenchmarkRunResult = {
	qualityLevel: string,
	activeTier: PerfBudget.QualityTier,
	lightingStyle: string,
	globalShadows: boolean,
	backgroundThrottleDetected: boolean,
	stations: { StationBenchmarkResult },
	overallVerdict: PerfBudget.BudgetVerdict,
	summaryText: string,
	markdownText: string,
}

export type BenchmarkOptions = {
	settleSec: number?,
	sampleSec: number?,
	stationIds: { string }?,
	qualityTier: PerfBudget.QualityTier?,
}

local SWEEP_RENDER_NAME = "DevkitPerfBenchmarkSweep"
local HUD_RING_SIZE = 120

local PerfController = {}

local controllerTrove = Trove.new()
local initialized = false
local started = false
local perfRemote: RemoteEvent? = nil
local registeredHooks: TelemetryHooks = {}
local isBenchmarkRunning = false
local hudVisible = false
local isWindowFocused = true
local lastBenchmarkResult: BenchmarkRunResult? = nil
local stationCycleIdx = 0

local hudCard: Frame? = nil
local hudTextLabel: TextLabel? = nil
local hudStatusLabel: TextLabel? = nil
local hudRing: { number } = {}
local hudRingIdx = 0
local hudRingCount = 0
local hudUpdateAccum = 0
local hudLightCache: { PerfBudget.LightDescriptor } = {}
local hudLightCacheAt = 0

local pendingStationId: string? = nil
local pendingStationDone = false
local pendingServerStationId: string? = nil
local pendingServerReport: { [string]: any }? = nil
local pendingServerDone = false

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

local function getGraphicsQualityName(): string
	local ok, result = pcall(function()
		local gameSettings = UserSettings():GetService("UserGameSettings")
		return gameSettings.SavedQualityLevel.Name
	end)
	if ok and type(result) == "string" then
		return result
	end
	return "Unknown"
end

local function getLightingStyleName(): string
	local ok, result = pcall(function()
		return tostring(Lighting.LightingStyle)
	end)
	if ok and type(result) == "string" then
		return result
	end
	return "Unknown"
end

local function getDefaultQualityTier(): PerfBudget.QualityTier
	if UserInputService.TouchEnabled then
		return "Mobile"
	end
	return "HighPC"
end

local function getLightWorldPosition(light: Light): Vector3?
	local parent = light.Parent
	if not parent then
		return nil
	end
	if parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("BasePart") then
		return parent.CFrame.Position
	end
	return nil
end

local function collectWorkspaceLights(): { PerfBudget.LightDescriptor }
	local out: { PerfBudget.LightDescriptor } = {}
	local localPlayer = Players.LocalPlayer
	local localCharacter = if localPlayer then localPlayer.Character else nil
	for _, desc in ipairs(workspace:GetDescendants()) do -- perf-ignore: dev perf HUD cache
		if desc:IsA("PointLight") or desc:IsA("SurfaceLight") or desc:IsA("SpotLight") then
			if localCharacter and desc:IsDescendantOf(localCharacter) then
				continue
			end
			local pos = getLightWorldPosition(desc)
			if pos then
				local kind: PerfBudget.LightKind = if desc:IsA("PointLight")
					then "PointLight"
					elseif desc:IsA("SurfaceLight") then "SurfaceLight"
					else "SpotLight"
				table.insert(out, {
					x = pos.X,
					y = pos.Y,
					z = pos.Z,
					range = desc.Range,
					shadows = desc.Shadows,
					kind = kind,
					enabled = desc.Enabled,
				})
			end
		end
	end
	return out
end

local function formatOptionalNum(val: number?, fmt: string): string
	if val == nil then
		return "N/A"
	end
	return string.format(fmt, val)
end

local function detectBackgroundThrottle(results: { StationBenchmarkResult }): boolean
	if not isWindowFocused then
		return true
	end
	if #results == 0 then
		return false
	end
	local throttledCount = 0
	for _, st in ipairs(results) do
		local cpuMs = st.renderCpuMsAvg or 0
		if st.frameStats.p50 >= 63.0 and st.frameStats.p50 <= 70.0 and cpuMs < 15.0 then
			throttledCount += 1
		end
	end
	return throttledCount == #results
end

local function buildSummaryAndMarkdown(
	qualityLevel: string,
	activeTier: PerfBudget.QualityTier,
	lightingStyle: string,
	globalShadows: boolean,
	backgroundThrottled: boolean,
	results: { StationBenchmarkResult },
	overall: PerfBudget.BudgetVerdict
): (string, string)
	local lines: { string } = {}
	local md: { string } = {}
	local focusTag = if backgroundThrottled then " | WARNING: BACKGROUND THROTTLED" else ""

	table.insert(
		lines,
		string.format(
			"=== PERF BENCHMARK [%s] | Tier=%s | Quality=%s | LightingStyle=%s (GlobalShadows=%s)%s ===",
			overall,
			activeTier,
			qualityLevel,
			lightingStyle,
			tostring(globalShadows),
			focusTag
		)
	)
	table.insert(md, "# Live Performance Benchmark Report")
	table.insert(md, "")
	table.insert(
		md,
		string.format(
			"- **Overall Verdict**: `%s`\n- **Active Tier**: `%s`\n- **Graphics Quality**: `%s`\n- **LightingStyle**: `%s` (`GlobalShadows = %s`)\n- **Background Throttle**: `%s`",
			overall,
			activeTier,
			qualityLevel,
			lightingStyle,
			tostring(globalShadows),
			tostring(backgroundThrottled)
		)
	)

	for _, st in ipairs(results) do
		local topName = if #st.clientTopScopes > 0 then st.clientTopScopes[1].name else "None"
		local topP95 = if #st.clientTopScopes > 0 then st.clientTopScopes[1].p95Ms else 0
		table.insert(
			lines,
			string.format(
				"[%s] %-16s | FPS %.1f (1%% %.1f) | ms p50=%.2f p95=%.2f | GPU=%s CPU=%s | DC=%s/%s | Lights=%d (%d shad) | Top=%s %.2fms",
				st.overallVerdict,
				st.stationId,
				st.fpsAvg,
				st.fps1PctLow,
				st.frameStats.p50,
				st.frameStats.p95,
				formatOptionalNum(st.renderGpuMsAvg, "%.1f"),
				formatOptionalNum(st.renderCpuMsAvg, "%.1f"),
				formatOptionalNum(st.sceneDrawcallsAvg, "%.0f"),
				formatOptionalNum(st.shadowsDrawcallsAvg, "%.0f"),
				st.overlap.totalLights,
				st.overlap.shadowLights,
				topName,
				topP95
			)
		)
		table.insert(md, "")
		table.insert(
			md,
			string.format("### `%s` — %s (`%s`)", st.stationId, st.title, st.overallVerdict)
		)
		table.insert(md, PerfBudget.formatBudgetChecks(st.budgetChecks))
	end

	return table.concat(lines, "\n"), table.concat(md, "\n")
end

local function waitForStationReady(stationId: string, timeoutSec: number): boolean
	local deadline = os.clock() + timeoutSec
	while os.clock() < deadline do
		if pendingStationDone and pendingStationId == stationId then
			return true
		end
		task.wait(0.02)
	end
	return false
end

local function waitForServerSample(stationId: string, timeoutSec: number): { [string]: any }?
	local deadline = os.clock() + timeoutSec
	while os.clock() < deadline do
		if pendingServerDone and pendingServerStationId == stationId then
			return pendingServerReport
		end
		task.wait(0.02)
	end
	return nil
end

local function sampleSingleStation(
	spec: PerfBudget.BenchmarkStationSpec,
	activeTier: PerfBudget.QualityTier,
	settleSec: number,
	sampleSec: number
): StationBenchmarkResult
	local remote = perfRemote
	if remote then
		pendingStationId = spec.id
		pendingStationDone = false
		remote:FireServer("TeleportStation", spec.id)
		waitForStationReady(spec.id, 1.5)
	end

	if registeredHooks.onBeforeStation then
		registeredHooks.onBeforeStation(spec)
	end

	local eyePos = Vector3.new(spec.position.x, spec.position.y + 1.5, spec.position.z)
	local lookTarget = Vector3.new(spec.lookTarget.x, spec.lookTarget.y, spec.lookTarget.z)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CFrame = CFrame.lookAt(eyePos, lookTarget)
	end
	task.wait(settleSec)

	if remote then
		pendingServerStationId = spec.id
		pendingServerDone = false
		pendingServerReport = nil
		remote:FireServer("StartServerSample", spec.id)
	end

	PerfMonitor.reset()
	PerfMonitor.setRecording(true)
	local gcStartKb = gcinfo()

	local dtMsSamples: { number } = {}
	local statRenderCpuMs: { number } = {}
	local statRenderGpuMs: { number } = {}
	local statSceneDc: { number } = {}
	local statSceneTris: { number } = {}
	local statShadowsDc: { number } = {}
	local statShadowsTris: { number } = {}
	local statUi3dDc: { number } = {}
	local statMemTotal: { number } = {}
	local statMemLua: { number } = {}

	local baseLookDir = lookTarget - eyePos
	local baseYaw = math.atan2(-baseLookDir.X, -baseLookDir.Z)
	local baseHoriz = math.sqrt(baseLookDir.X * baseLookDir.X + baseLookDir.Z * baseLookDir.Z)
	local basePitch = math.atan2(baseLookDir.Y, math.max(baseHoriz, 1e-4))
	local sweepRadTotal = math.rad(spec.sweepDeg)
	local sweepElapsed = 0

	if spec.sweepDeg ~= 0 then
		RunService:BindToRenderStep(
			SWEEP_RENDER_NAME,
			Enum.RenderPriority.Camera.Value,
			function(dt: number)
				sweepElapsed += dt
				local cam = workspace.CurrentCamera
				if not cam then
					return
				end
				local alpha = math.clamp(sweepElapsed / math.max(0.05, sampleSec), 0, 1)
				local yawNow = baseYaw + sweepRadTotal * alpha
				local dir = (CFrame.Angles(0, yawNow, 0) * CFrame.Angles(basePitch, 0, 0)).LookVector
				local zoom = (cam.CFrame.Position - cam.Focus.Position).Magnitude
				cam.CFrame = CFrame.lookAlong(cam.Focus.Position - dir * zoom, dir)
			end
		)
	end

	local startClock = os.clock()
	local sampleConn = RunService.RenderStepped:Connect(function(dt: number)
		table.insert(dtMsSamples, dt * 1000)

		local rCpu = safeStatNumber(function()
			return Stats.RenderCPUFrameTime
		end)
		if rCpu ~= nil then
			table.insert(statRenderCpuMs, rCpu * 1000)
		end

		local rGpu = safeStatNumber(function()
			return Stats.RenderGPUFrameTime
		end)
		if rGpu ~= nil then
			table.insert(statRenderGpuMs, rGpu * 1000)
		end

		local sDc = safeStatNumber(function()
			return Stats.SceneDrawcallCount
		end)
		if sDc ~= nil then
			table.insert(statSceneDc, sDc)
		end

		local sTris = safeStatNumber(function()
			return Stats.SceneTriangleCount
		end)
		if sTris ~= nil then
			table.insert(statSceneTris, sTris)
		end

		local shDc = safeStatNumber(function()
			return Stats.ShadowsDrawcallCount
		end)
		if shDc ~= nil then
			table.insert(statShadowsDc, shDc)
		end

		local shTris = safeStatNumber(function()
			return Stats.ShadowsTriangleCount
		end)
		if shTris ~= nil then
			table.insert(statShadowsTris, shTris)
		end

		local ui3d = safeStatNumber(function()
			return Stats.UI3DDrawcallCount
		end)
		if ui3d ~= nil then
			table.insert(statUi3dDc, ui3d)
		end

		if Stats.MemoryTrackingEnabled then
			local memTotal = safeStatNumber(function()
				return Stats:GetTotalMemoryUsageMb()
			end)
			if memTotal ~= nil then
				table.insert(statMemTotal, memTotal)
			end

			local memLua = safeStatNumber(function()
				return Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.LuaHeap)
			end)
			if memLua ~= nil then
				table.insert(statMemLua, memLua)
			end
		end
	end)

	while os.clock() - startClock < sampleSec do
		task.wait(0.05)
	end

	sampleConn:Disconnect()
	if spec.sweepDeg ~= 0 then
		pcall(function()
			RunService:UnbindFromRenderStep(SWEEP_RENDER_NAME)
		end)
	end

	local gcDeltaKb = gcinfo() - gcStartKb
	local clientRawScopes = PerfMonitor.getAllReports()
	if not hudVisible then
		PerfMonitor.setRecording(false)
	end

	local serverReport: { [string]: any }? = nil
	if remote then
		remote:FireServer("StopServerSample", spec.id)
		serverReport = waitForServerSample(spec.id, 1.5)
	end

	local clientTopScopes: { ScopeSummary } = {}
	for i = 1, math.min(8, #clientRawScopes) do
		local rep = clientRawScopes[i]
		table.insert(clientTopScopes, {
			name = rep.name,
			avgMs = rep.stats.avg,
			p95Ms = rep.stats.p95,
			maxMs = rep.stats.max,
			count = rep.stats.count,
		})
	end

	local frameStats = PerfBudget.computeSampleStats(dtMsSamples)
	local liveLights = collectWorkspaceLights()
	local overlap = PerfBudget.evaluateLightOverlap(
		{ x = spec.position.x, y = spec.position.y + 1.5, z = spec.position.z },
		liveLights
	)

	local worstScriptName = if #clientTopScopes > 0 then clientTopScopes[1].name else "None"
	local worstScriptP95 = if #clientTopScopes > 0 then clientTopScopes[1].p95Ms else 0

	local renderGpuMsAvg = meanOrNil(statRenderGpuMs)
	local sceneDrawcallsAvg = meanOrNil(statSceneDc)
	local shadowsDrawcallsAvg = meanOrNil(statShadowsDc)
	local sceneTrianglesAvg = meanOrNil(statSceneTris)
	local shadowsTrianglesAvg = meanOrNil(statShadowsTris)
	local ui3dDrawcallsAvg = meanOrNil(statUi3dDc)
	local memoryTotalMbAvg = meanOrNil(statMemTotal)

	local checks = PerfBudget.evaluateStationBudgets({
		qualityTier = activeTier,
		frameMsP50 = frameStats.p50,
		frameMsP95 = frameStats.p95,
		frameMsP99 = frameStats.p99,
		frameJitterStdMs = frameStats.stddev,
		renderGpuMsAvg = renderGpuMsAvg,
		sceneDrawcallsAvg = sceneDrawcallsAvg,
		shadowsDrawcallsAvg = shadowsDrawcallsAvg,
		sceneTrianglesAvg = sceneTrianglesAvg,
		shadowsTrianglesAvg = shadowsTrianglesAvg,
		ui3dDrawcallsAvg = ui3dDrawcallsAvg,
		memoryTotalMbAvg = memoryTotalMbAvg,
		overlappingLights = overlap.totalLights,
		overlappingShadowLights = overlap.shadowLights,
		worstScriptMsP95 = worstScriptP95,
		worstScriptName = worstScriptName,
	})
	local verdict: PerfBudget.BudgetVerdict = PerfBudget.summarizeOverallVerdict(checks)

	return {
		stationId = spec.id,
		title = spec.title,
		frameStats = frameStats,
		fpsAvg = PerfBudget.fpsFromMs(frameStats.avg),
		fpsP50 = PerfBudget.fpsFromMs(frameStats.p50),
		fps1PctLow = PerfBudget.fpsFromMs(frameStats.p99),
		renderCpuMsAvg = meanOrNil(statRenderCpuMs),
		renderGpuMsAvg = renderGpuMsAvg,
		sceneDrawcallsAvg = sceneDrawcallsAvg,
		sceneTrianglesAvg = sceneTrianglesAvg,
		shadowsDrawcallsAvg = shadowsDrawcallsAvg,
		shadowsTrianglesAvg = shadowsTrianglesAvg,
		ui3dDrawcallsAvg = ui3dDrawcallsAvg,
		memoryTotalMbAvg = memoryTotalMbAvg,
		luaHeapMbAvg = meanOrNil(statMemLua),
		gcDeltaKb = gcDeltaKb,
		overlap = overlap,
		activeTier = activeTier,
		clientTopScopes = clientTopScopes,
		serverReport = serverReport,
		budgetChecks = checks,
		overallVerdict = verdict,
	}
end

local function collectAllBenchmarkStations(): { PerfBudget.BenchmarkStationSpec }
	local out: { PerfBudget.BenchmarkStationSpec } = {}
	local seenIds: { [string]: boolean } = {}
	for _, spec in ipairs(PerfBudget.BenchmarkStations) do
		table.insert(out, spec)
		seenIds[spec.id] = true
	end
	for _, desc in ipairs(workspace:GetDescendants()) do -- perf-ignore: dev benchmark scan
		if
			desc:IsA("BasePart")
			and desc:GetAttribute(PerfBudget.BENCHMARK_STATION_ATTR) == true
		then
			local idAttr = desc:GetAttribute("StationId")
			local idStr = if type(idAttr) == "string" and idAttr ~= "" then idAttr else desc.Name
			if not seenIds[idStr] then
				seenIds[idStr] = true
				local titleAttr = desc:GetAttribute("StationTitle")
				local titleStr = if type(titleAttr) == "string" and titleAttr ~= ""
					then titleAttr
					else desc.Name
				local sweepAttr = desc:GetAttribute("SweepDeg")
				local sweepDeg = if type(sweepAttr) == "number" then sweepAttr else 0
				local p = desc.CFrame.Position
				local look = desc.CFrame.LookVector
				table.insert(
					out,
					PerfBudget.makeStationSpecFromPosLook(
						idStr,
						titleStr,
						{ x = p.X, y = p.Y, z = p.Z },
						{ x = look.X, y = look.Y, z = look.Z },
						sweepDeg
					)
				)
			end
		end
	end
	if #out == 0 then
		local cam = workspace.CurrentCamera
		local pos = if cam then cam.CFrame.Position else Vector3.new(0, 6, 16)
		local look = if cam then cam.CFrame.LookVector else Vector3.new(0, 0, -1)
		table.insert(
			out,
			PerfBudget.makeStationSpecFromPosLook(
				"CurrentCamera",
				"Current Camera Fallback",
				{ x = pos.X, y = pos.Y, z = pos.Z },
				{ x = look.X, y = look.Y, z = look.Z },
				0
			)
		)
	end
	return out
end

local function toggleDevConsole(): ()
	pcall(function()
		local current = StarterGui:GetCore("DevConsoleVisible")
		StarterGui:SetCore("DevConsoleVisible", not current)
	end)
end

local function teleportNextStation(): ()
	local stations = collectAllBenchmarkStations()
	if #stations == 0 then
		return
	end
	stationCycleIdx = (stationCycleIdx % #stations) + 1
	local spec = stations[stationCycleIdx]
	if perfRemote then
		perfRemote:FireServer("TeleportStation", spec.id)
	end
	if hudStatusLabel then
		hudStatusLabel.Text = "Station: " .. spec.title
		hudStatusLabel.TextColor3 = Theme.Colors.Accent
	end
end

function PerfController.registerHooks(hooks: TelemetryHooks): ()
	if __DEV_BUILD__ ~= false then
		registeredHooks = hooks
	end
end

function PerfController.runBenchmark(options: BenchmarkOptions?): BenchmarkRunResult?
	if __DEV_BUILD__ ~= false then
		if isBenchmarkRunning then
			warn("[PerfController] Benchmark is already running.")
			return lastBenchmarkResult
		end
		isBenchmarkRunning = true

		if hudStatusLabel then
			hudStatusLabel.Text = "Running benchmark..."
			hudStatusLabel.TextColor3 = Theme.Colors.Warning
		end

		local settleSec = if options and options.settleSec then options.settleSec else 0.5
		local sampleSec = if options and options.sampleSec then options.sampleSec else 1.5
		local activeTier: PerfBudget.QualityTier = if options and options.qualityTier
			then options.qualityTier
			elseif registeredHooks.getActiveTier then registeredHooks.getActiveTier()
			else getDefaultQualityTier()

		local allStations = collectAllBenchmarkStations()
		local targetStations: { PerfBudget.BenchmarkStationSpec } = {}
		if options and options.stationIds and #options.stationIds > 0 then
			local byId: { [string]: PerfBudget.BenchmarkStationSpec } = {}
			for _, spec in ipairs(allStations) do
				byId[spec.id] = spec
			end
			for _, id in ipairs(options.stationIds) do
				if byId[id] then
					table.insert(targetStations, byId[id])
				end
			end
		else
			targetStations = allStations
		end

		local ok, resultOrErr = pcall(function()
			local stationResults: { StationBenchmarkResult } = {}
			local allChecks: { PerfBudget.BudgetCheck } = {}
			for _, spec in ipairs(targetStations) do
				local res = sampleSingleStation(spec, activeTier, settleSec, sampleSec)
				table.insert(stationResults, res)
				for _, chk in ipairs(res.budgetChecks) do
					table.insert(allChecks, chk)
				end
			end

			local qualityLevel = getGraphicsQualityName()
			local lightingStyle = getLightingStyleName()
			local globalShadows = Lighting.GlobalShadows
			local bgThrottled = detectBackgroundThrottle(stationResults)
			local overall: PerfBudget.BudgetVerdict = PerfBudget.summarizeOverallVerdict(allChecks)
			local summaryText, markdownText = buildSummaryAndMarkdown(
				qualityLevel,
				activeTier,
				lightingStyle,
				globalShadows,
				bgThrottled,
				stationResults,
				overall
			)

			return {
				qualityLevel = qualityLevel,
				activeTier = activeTier,
				lightingStyle = lightingStyle,
				globalShadows = globalShadows,
				backgroundThrottleDetected = bgThrottled,
				stations = stationResults,
				overallVerdict = overall,
				summaryText = summaryText,
				markdownText = markdownText,
			}
		end)

		isBenchmarkRunning = false
		if not ok then
			warn("[PerfController] Benchmark error: " .. tostring(resultOrErr))
			if hudStatusLabel then
				hudStatusLabel.Text = "Bench error (tap Console)"
				hudStatusLabel.TextColor3 = Theme.Colors.Danger
			end
			return nil
		end

		local finalResult = resultOrErr :: BenchmarkRunResult
		lastBenchmarkResult = finalResult
		print(finalResult.summaryText)

		if hudStatusLabel then
			hudStatusLabel.Text = string.format(
				"Bench: [%s] (%d stn) — see Console",
				finalResult.overallVerdict,
				#finalResult.stations
			)
			hudStatusLabel.TextColor3 = if finalResult.overallVerdict == "PASS"
				then Theme.Colors.Success
				elseif finalResult.overallVerdict == "WARN" then Theme.Colors.Warning
				else Theme.Colors.Danger
		end

		return finalResult
	end
	return nil
end

function PerfController.getLastBenchmarkResult(): BenchmarkRunResult?
	return lastBenchmarkResult
end

function PerfController.isBenchmarkRunning(): boolean
	return isBenchmarkRunning
end

function PerfController.isHudVisible(): boolean
	return hudVisible
end

local function makeActionButton(
	parent: Instance,
	name: string,
	label: string,
	accentColor: Color3,
	onTap: () -> ()
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(88, 36)
	btn.BackgroundColor3 = accentColor
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Font = Theme.Typography.HeadingFont
	btn.TextSize = 12
	btn.TextColor3 = Theme.Colors.TextPrimary
	btn.Text = label
	btn.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Radii.Small
	corner.Parent = btn

	controllerTrove:Connect(btn.Activated, onTap)
	return btn
end

local function buildHudGui(): ()
	if __DEV_BUILD__ ~= false then
		local localPlayer = Players.LocalPlayer
		if not localPlayer or not DevAccess.isAuthorizedPlayer(localPlayer) then
			return
		end
		local playerGui = localPlayer:WaitForChild("PlayerGui", 10)
		if not playerGui then
			return
		end

		local guiName = "DevkitPerfHudGui"
		local existing = playerGui:FindFirstChild(guiName)
		if existing then
			existing:Destroy()
		end

		local gui = Instance.new("ScreenGui")
		gui.Name = guiName
		gui.ScreenInsets = Theme.Layout.SafeInsets
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 19
		gui.Enabled = true
		gui.Parent = playerGui
		controllerTrove:Add(gui)

		-- Compact thumb-friendly floating toggle pill (top-right safe area)
		local toggleBtn = Instance.new("TextButton")
		toggleBtn.Name = "DevkitMobileToggle"
		toggleBtn.AnchorPoint = Vector2.new(1, 0)
		toggleBtn.Position = UDim2.new(1, -10, 0, 10)
		toggleBtn.Size = UDim2.fromOffset(56, 36)
		toggleBtn.BackgroundColor3 = Theme.Colors.Background
		toggleBtn.BackgroundTransparency = 0.15
		toggleBtn.BorderSizePixel = 0
		toggleBtn.Font = Theme.Typography.HeadingFont
		toggleBtn.TextSize = 12
		toggleBtn.TextColor3 = Theme.Colors.Accent
		toggleBtn.Text = "DEV"
		toggleBtn.Parent = gui

		local toggleCorner = Instance.new("UICorner")
		toggleCorner.CornerRadius = Theme.Radii.Medium
		toggleCorner.Parent = toggleBtn

		local toggleStroke = Instance.new("UIStroke")
		toggleStroke.Color = Theme.Colors.Accent
		toggleStroke.Thickness = 1.2
		toggleStroke.Parent = toggleBtn

		controllerTrove:Connect(toggleBtn.Activated, function()
			PerfController.setHudVisible(not hudVisible)
		end)

		-- Collapsible phone-width Dev Drawer card
		local frame = Instance.new("Frame")
		frame.Name = "PerfHudCard"
		frame.AnchorPoint = Vector2.new(1, 0)
		frame.Position = UDim2.new(1, -10, 0, 52)
		frame.Size = UDim2.fromOffset(316, 224)
		frame.BackgroundColor3 = Theme.Colors.Background
		frame.BackgroundTransparency = 0.12
		frame.BorderSizePixel = 0
		frame.Visible = false
		frame.Parent = gui
		hudCard = frame

		local corner = Instance.new("UICorner")
		corner.CornerRadius = Theme.Radii.Medium
		corner.Parent = frame

		local stroke = Instance.new("UIStroke")
		stroke.Color = Theme.Colors.Border
		stroke.Thickness = 1.2
		stroke.Parent = frame

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 8)
		pad.PaddingBottom = UDim.new(0, 8)
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 10)
		pad.Parent = frame

		local header = Instance.new("TextLabel")
		header.Name = "Title"
		header.Size = UDim2.new(1, 0, 0, 18)
		header.BackgroundTransparency = 1
		header.Font = Theme.Typography.HeadingFont
		header.TextSize = 12
		header.TextColor3 = Theme.Colors.Accent
		header.TextXAlignment = Enum.TextXAlignment.Left
		header.Text = "MOBILE DEV HUD"
		header.Parent = frame

		local actionsRow = Instance.new("Frame")
		actionsRow.Name = "ActionsRow"
		actionsRow.Position = UDim2.fromOffset(0, 22)
		actionsRow.Size = UDim2.new(1, 0, 0, 36)
		actionsRow.BackgroundTransparency = 1
		actionsRow.Parent = frame

		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.Padding = UDim.new(0, 8)
		rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		rowLayout.Parent = actionsRow

		makeActionButton(
			actionsRow,
			"ConsoleButton",
			"Console",
			Theme.Colors.SurfaceHover,
			function()
				toggleDevConsole()
			end
		)
		makeActionButton(
			actionsRow,
			"RunBenchButton",
			"Bench",
			Theme.Colors.SurfaceHover,
			function()
				task.spawn(function()
					PerfController.runBenchmark()
				end)
			end
		)
		makeActionButton(
			actionsRow,
			"NextStationButton",
			"Next Stn",
			Theme.Colors.SurfaceHover,
			function()
				teleportNextStation()
			end
		)

		local body = Instance.new("TextLabel")
		body.Name = "MetricsText"
		body.Position = UDim2.fromOffset(0, 64)
		body.Size = UDim2.new(1, 0, 1, -84)
		body.BackgroundTransparency = 1
		body.Font = Theme.Typography.MonoFont
		body.TextSize = 11
		body.TextColor3 = Theme.Colors.TextPrimary
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextWrapped = true
		body.Text = "Sampling..."
		body.Parent = frame
		hudTextLabel = body

		local status = Instance.new("TextLabel")
		status.Name = "StatusText"
		status.AnchorPoint = Vector2.new(0, 1)
		status.Position = UDim2.fromScale(0, 1)
		status.Size = UDim2.new(1, 0, 0, 16)
		status.BackgroundTransparency = 1
		status.Font = Theme.Typography.BodyFont
		status.TextSize = 10
		status.TextColor3 = Theme.Colors.TextSecondary
		status.TextXAlignment = Enum.TextXAlignment.Left
		status.Text = "Ready (tap DEV or F4 to hide)"
		status.Parent = frame
		hudStatusLabel = status
	end
end

function PerfController.setHudVisible(visible: boolean): ()
	if __DEV_BUILD__ ~= false then
		hudVisible = visible
		if hudCard then
			hudCard.Visible = visible
		end
		if visible then
			PerfMonitor.setRecording(true)
		elseif not isBenchmarkRunning then
			PerfMonitor.setRecording(false)
		end
	end
end

local function stepHud(dt: number): ()
	if not hudVisible or not hudTextLabel then
		return
	end
	hudRingIdx = (hudRingIdx % HUD_RING_SIZE) + 1
	hudRing[hudRingIdx] = dt * 1000
	if hudRingCount < HUD_RING_SIZE then
		hudRingCount += 1
	end

	hudUpdateAccum += dt
	if hudUpdateAccum < 0.25 then
		return
	end
	hudUpdateAccum = 0

	local copy = table.create(hudRingCount) :: { number }
	for i = 1, hudRingCount do
		copy[i] = hudRing[i]
	end
	local stats = PerfBudget.computeSampleStats(copy)
	local fpsAvg = PerfBudget.fpsFromMs(stats.avg)
	local fpsLow = PerfBudget.fpsFromMs(stats.p99)

	local now = os.clock()
	if now - hudLightCacheAt > 1.0 then
		hudLightCache = collectWorkspaceLights()
		hudLightCacheAt = now
	end

	local overlapTotal = 0
	local overlapShadows = 0
	local camera = workspace.CurrentCamera
	if camera then
		local p = camera.CFrame.Position
		local ov = PerfBudget.evaluateLightOverlap({ x = p.X, y = p.Y, z = p.Z }, hudLightCache)
		overlapTotal = ov.totalLights
		overlapShadows = ov.shadowLights
	end

	local cpuMs = safeStatNumber(function()
		return Stats.RenderCPUFrameTime * 1000
	end)
	local gpuMs = safeStatNumber(function()
		return Stats.RenderGPUFrameTime * 1000
	end)
	local sceneDc = safeStatNumber(function()
		return Stats.SceneDrawcallCount
	end)
	local shadowDc = safeStatNumber(function()
		return Stats.ShadowsDrawcallCount
	end)
	local memMb = if Stats.MemoryTrackingEnabled
		then safeStatNumber(function()
			return Stats:GetTotalMemoryUsageMb()
		end)
		else nil

	local scopes = PerfMonitor.getAllReports()
	local topStr = "None"
	if #scopes > 0 then
		topStr = string.format("%s %.2fms", scopes[1].name, scopes[1].stats.p95)
	end

	local tierLabel = getDefaultQualityTier()
	local extraLine = if registeredHooks.getExtraSummary
		then "\n" .. registeredHooks.getExtraSummary()
		else ""

	hudTextLabel.Text = string.format(
		"FPS: %.1f (1%%: %.1f) | %s | %s\nFrame: p50=%.1f p95=%.1f jit=%.1f ms\nGPU/CPU: %s / %s ms\nDrawcalls: Scene=%s Shadow=%s\nLights here: %d (Shad=%d)\nMem: %s MB | Top: %s%s",
		fpsAvg,
		fpsLow,
		tierLabel,
		getGraphicsQualityName(),
		stats.p50,
		stats.p95,
		stats.stddev,
		formatOptionalNum(gpuMs, "%.1f"),
		formatOptionalNum(cpuMs, "%.1f"),
		formatOptionalNum(sceneDc, "%.0f"),
		formatOptionalNum(shadowDc, "%.0f"),
		overlapTotal,
		overlapShadows,
		formatOptionalNum(memMb, "%.0f"),
		topStr,
		extraLine
	)
end

local function bindPerfRemote(remote: RemoteEvent): ()
	perfRemote = remote
	controllerTrove:Connect(remote.OnClientEvent, function(action: any, arg1: any, arg2: any)
		if action == "StationReady" and type(arg1) == "string" then
			pendingStationId = arg1
			pendingStationDone = true
		elseif action == "ServerSampleResult" and type(arg1) == "string" then
			pendingServerStationId = arg1
			pendingServerReport = if type(arg2) == "table" then arg2 else nil
			pendingServerDone = true
		end
	end)
end

function PerfController.Init(_registry: { [string]: any }?): ()
	if __DEV_BUILD__ ~= false then
		if initialized then
			return
		end
		initialized = true
		debug.setmemorycategory("PerfController")
		buildHudGui()
	end
end

function PerfController.Start(): ()
	if __DEV_BUILD__ ~= false then
		if started then
			return
		end
		started = true

		controllerTrove:Connect(UserInputService.WindowFocused, function()
			isWindowFocused = true
		end)
		controllerTrove:Connect(UserInputService.WindowFocusReleased, function()
			isWindowFocused = false
		end)
		controllerTrove:Connect(
			UserInputService.InputBegan,
			function(input: InputObject, processed: boolean)
				if not processed and input.KeyCode == Enum.KeyCode.F4 then
					PerfController.setHudVisible(not hudVisible)
				end
			end
		)
		controllerTrove:Connect(RunService.RenderStepped, stepHud)

		local existing = ReplicatedStorage:FindFirstChild(PerfBudget.PERF_REMOTE_NAME)
		if existing and existing:IsA("RemoteEvent") then
			bindPerfRemote(existing)
		else
			task.spawn(function()
				local found = ReplicatedStorage:WaitForChild(PerfBudget.PERF_REMOTE_NAME, 10)
				if found and found:IsA("RemoteEvent") then
					bindPerfRemote(found)
				end
			end)
		end
	end
end

return PerfController
