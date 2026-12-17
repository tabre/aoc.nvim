local M = {}

M._answers_file = vim.fn.stdpath "data" .. "/answers.json"

function M.is_initialized ()
	return vim.fn.filereadable(M._answers_file) == 1
end

---Reads the answers file. Returns an empty table when it is missing or corrupt.
---@return table
function M.get_answers ()
	if not M.is_initialized() then
		return {}
	end

	local ok, decoded = pcall(function ()
		local out = table.concat(vim.fn.readfile(M._answers_file))
		return vim.json.decode(out)
	end)

	if not ok then
		-- a corrupt answers.json should not stop the plugin from working
		return {}
	end
	return decoded
end

---Get the answer for a specific part of a challenge. Returns nil when it is unknown.
---@param year integer
---@param day integer
---@param level 1|2
---@return string?
function M.get_answer (year, day, level)
	local answers = M.get_answers()

	local year_node = answers[tostring(year)]
	local day_node = year_node and year_node[tostring(day)]
	return day_node and day_node[tostring(level)]
end

local function add_or_insert (tbl, value, ...)
	local keys = { ... }
	local node = tbl
	local i, k = 1, tostring(keys[1])
	while i < #keys do
		if not node[k] then
			node[k] = {}
			node = node[k]
		end
		i = i + 1
		k = tostring(keys[i])
	end
	node[k] = value
end

function M.set_answer (year, day, level, answer)
	local current_answers = M.get_answers()

	-- current_answers[year][day][level] = answer
	add_or_insert(current_answers, answer, year, day, level)

	vim.fn.writefile({
		vim.json.encode(current_answers),
	}, M._answers_file)
end

return M
