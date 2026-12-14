local M = {
	_today = os.date "*t",
}

function M:_test_today (day, month, year)
	self._today = os.date(
		"*t",
		os.time {
			day = day,
			month = month,
			year = year,
		}
	)
end

---How many challenges a year has.
---Eric Wastl announced that 2025 onward there would only be 12 challenges.
---@param year integer
---@return integer
function M.challenge_count (year)
	return year >= 2025 and 12 or 25
end

function M:is_date_valid (day, year, check_month)
	if check_month and self._today.month ~= 12 then
		return false, "Advent of Code is not available yet. Wait for December!"
	end
	local challenges = self.challenge_count(year)
	if day > challenges then
		return false, "Advent of Code has ended. Try a specific day."
	end

	return true
end

function M:today ()
	return self._today
end

return M
