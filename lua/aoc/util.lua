local M = {}

function M.is_date_valid(year, month, day)
	if month ~= 12 then
		return false, "Advent of Code is not available yet. Wait for December!"
	end

	if year < 2015 then
		return false, "Advent of Code started in 2015"
	elseif year > os.date("*t").year then
		return false, "Sadly we do not live in the future"
	end

	-- Eric Wastl announced that Advent Of Code will only 
	-- have 12 challenges per year, 2025 onward
	local challenges_count = require("aoc.time").challenge_count(year)
	if day > challenges_count then
		return false, string.format("%d does not have a challenge for day %d", year, day)
	end

	return true
end

return M
