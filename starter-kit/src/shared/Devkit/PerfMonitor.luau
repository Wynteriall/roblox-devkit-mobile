--!strict

local PerfBudget = require("./PerfBudget")

export type ScopeReport = {
	name: string,
	stats: PerfBudget.SampleStats,
	totalMs: number,
}

type ScopeBuffer = {
	samples: { number },
	writeIdx: number,
	count: number,
	totalMs: number,
	activeStart: number?,
}

local MAX_SAMPLES = 600

local hasDebugProfile = type(debug) == "table"
	and type(debug.profilebegin) == "function"
	and type(debug.profileend) == "function"

local PerfMonitor = {}

local recordingEnabled = false
local buffersByName: { [string]: ScopeBuffer } = {}
local scopeOrder: { string } = {}

local function getOrCreateBuffer(name: string): ScopeBuffer
	local existing = buffersByName[name]
	if existing then
		return existing
	end
	local created: ScopeBuffer = {
		samples = table.create(MAX_SAMPLES) :: { number },
		writeIdx = 0,
		count = 0,
		totalMs = 0,
		activeStart = nil,
	}
	buffersByName[name] = created
	table.insert(scopeOrder, name)
	return created
end

function PerfMonitor.isDevEnabled(): boolean
	return __DEV_BUILD__ ~= false
end

function PerfMonitor.setRecording(enabled: boolean): ()
	if __DEV_BUILD__ ~= false then
		recordingEnabled = enabled
		return
	end
	recordingEnabled = false
end

function PerfMonitor.isRecording(): boolean
	if __DEV_BUILD__ ~= false then
		return recordingEnabled
	end
	return false
end

function PerfMonitor.reset(): ()
	if __DEV_BUILD__ ~= false then
		for _, name in ipairs(scopeOrder) do
			local buf = buffersByName[name]
			if buf then
				table.clear(buf.samples)
				buf.writeIdx = 0
				buf.count = 0
				buf.totalMs = 0
				buf.activeStart = nil
			end
		end
	end
end

function PerfMonitor.beginScope(name: string): ()
	if __DEV_BUILD__ ~= false then
		if hasDebugProfile then
			debug.profilebegin(name)
		end
		if not recordingEnabled then
			return
		end
		local buf = getOrCreateBuffer(name)
		buf.activeStart = os.clock()
	end
end

function PerfMonitor.endScope(name: string): ()
	if __DEV_BUILD__ ~= false then
		if recordingEnabled then
			local buf = buffersByName[name]
			if buf and buf.activeStart ~= nil then
				local elapsedMs = (os.clock() - buf.activeStart) * 1000
				buf.activeStart = nil
				buf.writeIdx = (buf.writeIdx % MAX_SAMPLES) + 1
				buf.samples[buf.writeIdx] = elapsedMs
				if buf.count < MAX_SAMPLES then
					buf.count += 1
				end
				buf.totalMs += elapsedMs
			end
		end
		if hasDebugProfile then
			debug.profileend()
		end
	end
end

function PerfMonitor.recordSampleMs(name: string, elapsedMs: number): ()
	if __DEV_BUILD__ ~= false then
		if not recordingEnabled then
			return
		end
		local buf = getOrCreateBuffer(name)
		buf.writeIdx = (buf.writeIdx % MAX_SAMPLES) + 1
		buf.samples[buf.writeIdx] = elapsedMs
		if buf.count < MAX_SAMPLES then
			buf.count += 1
		end
		buf.totalMs += elapsedMs
	end
end

function PerfMonitor.scope<T>(name: string, fn: () -> T): T
	if __DEV_BUILD__ ~= false then
		PerfMonitor.beginScope(name)
		local result = fn()
		PerfMonitor.endScope(name)
		return result
	end
	return fn()
end

function PerfMonitor.wrapNoArg(name: string, fn: () -> ()): () -> ()
	if __DEV_BUILD__ ~= false then
		return function()
			PerfMonitor.beginScope(name)
			fn()
			PerfMonitor.endScope(name)
		end
	end
	return fn
end

function PerfMonitor.wrapDt(name: string, fn: (number) -> ()): (number) -> ()
	if __DEV_BUILD__ ~= false then
		return function(dt: number)
			PerfMonitor.beginScope(name)
			fn(dt)
			PerfMonitor.endScope(name)
		end
	end
	return fn
end

function PerfMonitor.getScopeReport(name: string): ScopeReport
	if __DEV_BUILD__ ~= false then
		local buf = buffersByName[name]
		if buf and buf.count > 0 then
			local copy = table.create(buf.count) :: { number }
			for i = 1, buf.count do
				copy[i] = buf.samples[i]
			end
			return {
				name = name,
				stats = PerfBudget.computeSampleStats(copy),
				totalMs = buf.totalMs,
			}
		end
	end
	return {
		name = name,
		stats = PerfBudget.computeSampleStats({}),
		totalMs = 0,
	}
end

function PerfMonitor.getAllReports(): { ScopeReport }
	local reports: { ScopeReport } = {}
	if __DEV_BUILD__ ~= false then
		for _, name in ipairs(scopeOrder) do
			local rep = PerfMonitor.getScopeReport(name)
			if rep.stats.count > 0 then
				table.insert(reports, rep)
			end
		end
		table.sort(reports, function(a: ScopeReport, b: ScopeReport): boolean
			return a.stats.p95 > b.stats.p95
		end)
	end
	return reports
end

return PerfMonitor
