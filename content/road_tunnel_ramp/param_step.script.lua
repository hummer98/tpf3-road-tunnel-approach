-- Steps the length and depth sliders one option at a time with the
-- construction keys (O / P for the length, the two keys after them for the
-- depth). Without a stepValueScript the game steps a script param by
-- adding +-1 to its value as if it were an index and wraps around at the
-- ends [source: 40456 gui construction_react_util.tl makeDefaultValueStepFn
-- and convertScriptParamToMenuParam]; these params hold the number itself
-- (40, 42 ... metres), so that would jump 100 -> 101 -> wrap to 1.
--
-- The game calls fn(captureParams, value, direction, precise) and sets the
-- slider to the returned number [source: construction_react_util.tl 811-816,
-- 3647-3662]. captureParams is the ScriptRef's params from the .con:
-- { numbers = <the slider's numbers> }, so the list lives in one place.
-- The ends stop instead of wrapping: from the gentlest length a wrap would
-- land on the steepest, a surprise one key press away.

local M = {}

-- Index of the option nearest to value (the first one on a tie), as the
-- game's own findNumberIndex does for the slider position.
local function nearestIndex(numbers, value)
	local best, bestDist = 1, math.huge
	for i, n in ipairs(numbers) do
		local d = math.abs(n - value)
		if d < bestDist then best, bestDist = i, d end
	end
	return best
end

-- Next option in list order. A value between two options (a ramp built
-- with the 0.5m depths before 1.4) goes to the option on the side of the
-- press, not past it.
function M.step(numbers, value, direction)
	if type(numbers) ~= "table" or #numbers == 0 then return value end
	local v = tonumber(value)
	if v == nil or v ~= v then return numbers[1] end
	local dir = tonumber(direction) or 0
	if dir == 0 then return v end
	dir = dir > 0 and 1 or -1
	local i = nearestIndex(numbers, v)
	local n = numbers[i]
	local onGrid = math.abs(n - v) < 1e-6
	local nextIdx = i + dir
	-- Off the grid: the nearest option already lies in the pressed
	-- direction when it is past v that way; take it instead of skipping it.
	if not onGrid and (n - v) * dir > 0 then nextIdx = i end
	if nextIdx < 1 then nextIdx = 1 end
	if nextIdx > #numbers then nextIdx = #numbers end
	return numbers[nextIdx]
end

function M.stepNumbersFn(captureParams, value, direction, _precise)
	local ok, r = pcall(M.step, captureParams and captureParams.numbers, value, direction)
	if ok and r ~= nil then return r end
	return value
end

-- The engine reads a .script.lua through its global data(); the GUI state
-- raises on an assignment that creates a global (rtr_proposal.script.lua),
-- so the key is made with rawset first.
if data == nil and type(rawset) == "function" then pcall(rawset, _ENV or _G, "data", false) end
function data()
	return M
end

return M
