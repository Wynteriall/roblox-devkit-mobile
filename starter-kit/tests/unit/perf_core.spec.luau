--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local frktest = require("../vendor/frktest/frktest")
local DevAccess = require("../../src/shared/Devkit/DevAccess")
local PerfBudget = require("../../src/shared/Devkit/PerfBudget")
local PerfMonitor = require("../../src/shared/Devkit/PerfMonitor")
local PerfUtil = require("../../src/shared/Devkit/PerfUtil")

local themeLoader = luau.load(fs.readFile("src/shared/Devkit/Theme.luau"), {
	debugName = "Theme",
	environment = {
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		UDim = roblox.UDim,
	},
})
local Theme = themeLoader()

local test = frktest.test
local check = frktest.assert.check

test.suite("PerfCore", function()
	test.case("computeSampleStats computes percentiles and counts", function()
		local stats = PerfBudget.computeSampleStats({ 10, 12, 16, 20, 40 })
		check.equal(stats.count, 5)
		check.equal(stats.min, 10)
		check.equal(stats.max, 40)
		check.equal(stats.p50, 16)
		check.equal(stats.over16ms, 2)
		check.equal(stats.over33ms, 1)
	end)

	test.case("evaluateLightOverlap distinguishes total vs shadow lights", function()
		local overlap = PerfBudget.evaluateLightOverlap({ x = 0, y = 5, z = 0 }, {
			{
				x = 0,
				y = 5,
				z = 2,
				range = 10,
				shadows = true,
				kind = "PointLight",
				enabled = true,
			},
			{
				x = 2,
				y = 5,
				z = 0,
				range = 10,
				shadows = false,
				kind = "SpotLight",
				enabled = true,
			},
			{
				x = 50,
				y = 5,
				z = 0,
				range = 10,
				shadows = true,
				kind = "PointLight",
				enabled = true,
			},
			{
				x = 0,
				y = 5,
				z = 1,
				range = 10,
				shadows = true,
				kind = "PointLight",
				enabled = false,
			},
		})
		check.equal(overlap.totalLights, 2)
		check.equal(overlap.shadowLights, 1)
		check.equal(overlap.pointLights, 1)
		check.equal(overlap.spotLights, 1)
	end)

	test.case("evaluateStationBudgets enforces HighPC vs Mobile thresholds", function()
		local pcChecks = PerfBudget.evaluateStationBudgets({
			qualityTier = "HighPC",
			frameMsP50 = 15.0,
			frameMsP95 = 18.0,
			frameMsP99 = 24.0,
			frameJitterStdMs = 1.5,
			sceneDrawcallsAvg = 320,
			shadowsDrawcallsAvg = 30,
			overlappingLights = 4,
			overlappingShadowLights = 2,
			worstScriptMsP95 = 0.4,
			worstScriptName = "Core",
		})
		check.equal(PerfBudget.summarizeOverallVerdict(pcChecks), "PASS")

		local mobileChecks = PerfBudget.evaluateStationBudgets({
			qualityTier = "Mobile",
			frameMsP50 = 15.0,
			frameMsP95 = 18.0,
			frameMsP99 = 24.0,
			frameJitterStdMs = 1.5,
			sceneDrawcallsAvg = 320,
			shadowsDrawcallsAvg = 30,
			overlappingLights = 4,
			overlappingShadowLights = 2,
			worstScriptMsP95 = 0.4,
			worstScriptName = "Core",
		})
		check.equal(PerfBudget.summarizeOverallVerdict(mobileChecks), "WARN")
	end)

	test.case("findDuplicateMaterialVariants catches numeric clones", function()
		local dups = PerfBudget.findDuplicateMaterialVariants({ "Brick", "Brick2", "Wood", "Wood" })
		check.equal(#dups, 2)
	end)

	test.case("PerfMonitor records scopes and resets cleanly", function()
		PerfMonitor.reset()
		PerfMonitor.setRecording(true)
		local sum = PerfMonitor.scope("UnitScope", function()
			return 2 + 3
		end)
		check.equal(sum, 5)
		local wrapped = PerfMonitor.wrapDt("DtScope", function(dt: number)
			check.equal(dt, 0.016)
		end)
		wrapped(0.016)
		local reports = PerfMonitor.getAllReports()
		check.equal(#reports, 2)
		PerfMonitor.reset()
		PerfMonitor.setRecording(false)
		check.equal(#PerfMonitor.getAllReports(), 0)
	end)

	test.case("PerfUtil diff-guards numbers, NaNs, and strings", function()
		check.is_false(PerfUtil.shouldWriteAttribute(1.0, 1.00001))
		check.is_true(PerfUtil.shouldWriteAttribute(1.0, 1.01))
		local nanVal = 0 / 0
		check.is_false(PerfUtil.shouldWriteAttribute(nanVal, nanVal))
		check.is_true(PerfUtil.shouldWriteAttribute(nil, "ready"))
	end)

	test.case("Theme tokens expose touch targets and clamped viewport scale", function()
		check.is_true(Theme.Touch.MinTargetPx >= 48)
		check.equal(Theme.computeViewportScale(1920, 1080), 1)
		check.equal(Theme.computeViewportScale(800, 400), 0.75)
		check.equal(Theme.computeViewportScale(3840, 2160), 1.35)
	end)

	test.case("DevAccess authorizes creator and allowlisted testers only", function()
		DevAccess.setExtraTesterIds({ 999 })
		check.is_true(DevAccess.isAuthorizedUserId(100, 100))
		check.is_true(DevAccess.isAuthorizedUserId(999, 100))
		check.is_false(DevAccess.isAuthorizedUserId(200, 100))
		check.is_true(DevAccess.isAuthorizedUserId(200, 0))
		DevAccess.setExtraTesterIds({})
	end)
end)
