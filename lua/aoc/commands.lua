local M = {}

local function day_dir (day, year, inputs_dir)
	if inputs_dir == "" then
		return string.format("%d/day%02d", year, day)
	end

	return string.format("%s/%d/day%02d", inputs_dir, year, day)
end

local function input_path (day, year, inputs_dir)
	return day_dir(day, year, inputs_dir) .. "/input.txt"
end

local function puzzle_path (day, year, inputs_dir)
	return day_dir(day, year, inputs_dir) .. "/puzzle.md"
end

local function download_input (api, day, year, inputs_dir)
	if vim.fn.isdirectory(day_dir(day, year, inputs_dir)) == 0 then
		vim.fn.mkdir(day_dir(day, year, inputs_dir), "p")
	end

	local challenge_input = api.get_challenge_input(day, year)
	vim.fn.writefile({ challenge_input }, input_path(day, year, inputs_dir))
end

local function has_input (day, year, inputs_dir)
	return vim.fn.filereadable(input_path(day, year, inputs_dir)) == 1
end

M.has_input = has_input

function M.download_input (day, year, inputs_dir)
	return download_input(require "aoc.api", day, year, inputs_dir)
end

function M.load_input (day, year, inputs_dir)
	local lines = vim.fn.readfile(input_path(day, year, inputs_dir))
	local input = ""
	local i = 1
	while i < #lines do
		input = input .. lines[i] .. "\n"
	end
	input = input .. lines[#lines]

	return input
end

local function write_puzzle (render, day, year, html, fname)
	local title = render.extract_title(html) or string.format("Advent of Code %d — Day %d", year, day)
	local lines = { "# " .. title }

	for i, article in ipairs(render.extract_articles(html)) do
		table.insert(lines, "")
		table.insert(lines, string.format("## Part %d", i))
		for _, line in ipairs(render.to_markdown(article)) do
			table.insert(lines, line)
		end
	end

	table.insert(lines, "")
	table.insert(lines, string.format(
		"[adventofcode.com/%d/day/%d](https://adventofcode.com/%d/day/%d)",
		year,
		day,
		year,
		day
	))

	vim.fn.writefile(lines, fname)
end

local function open_puzzle (fname, day, year)
	vim.cmd("edit " .. vim.fn.fnameescape(fname))

	local buf = vim.api.nvim_get_current_buf()
	vim.bo[buf].filetype = "markdown"

	-- the browser is only an explicit fallback from the puzzle buffer
	vim.keymap.set("n", "gx", function ()
		require("aoc.api").open_challenge_info(day, year)
	end, { buffer = buf, nowait = true })
end

---Creates the folder for a challenge day, writes the puzzle and input, and opens the puzzle file.
---The puzzle is only rewritten when the fetched page differs from the cached copy.
---@param day integer The day index of the challenge. [1, 25] if doing years [2015, 2025). Otherwise it's [1, 12]
---@param year integer The year index of the challenge. Challenges are from 2015 onward.
---@param inputs_dir string Where the day folders are saved. An empty string uses the current directory.
function M.pull_up_challenge (day, year, inputs_dir)
	local api = require "aoc.api"
	if not api.is_logged_in() then
		Err "Cannot send request without cookie"
		return
	end

	vim.fn.mkdir(day_dir(day, year, inputs_dir), "p")

	if not has_input(day, year, inputs_dir) then
		download_input(api, day, year, inputs_dir)
	end

	local fname = puzzle_path(day, year, inputs_dir)
	local html = api.get_challenge_page(day, year)

	if html then
		if api.read_cached_page(day, year) ~= html or vim.fn.filereadable(fname) == 0 then
			api.write_cached_page(day, year, html)
			write_puzzle(require("aoc.render"), day, year, html, fname)
		end
	elseif vim.fn.filereadable(fname) == 0 then
		Err "Could not fetch the challenge page and there is no cached copy"
		return
	end

	open_puzzle(fname, day, year)
end

---Runs a command with vim.system with arguments about the year and challenge.
---@param day integer
---@param year integer
---@param level 1|2
---@param input string
---@param command string[]
---@return string?
function M.test_challenge_with_command (day, year, level, input, command)
	local syscmd = {}
	for _, token in ipairs(command) do
		local formatted = token
		for argument, value in pairs {
			["{day}"] = day,
			["{year}"] = year,
			["{level}"] = level,
			["{input}"] = input,
		} do
			formatted = string.gsub(formatted, argument, tostring(value))
		end

		table.insert(syscmd, formatted)
	end

	local obj = vim.system(syscmd):wait() -- NOTE: might need to add an on_exit
	return obj.stdout
end

local VERDICTS = {
	correct = "correct!",
	wrong = "wrong",
	rate_limited = "rate limited (you have to wait)",
}

local function verdict_text (verdict)
	local text = VERDICTS[verdict.status] or verdict.status
	if verdict.unlock then
		text = text .. " — part 2 unlocked"
	end
	return text
end

M._results_buf = nil

local function show_results (lines)
	if not M._results_buf or not vim.api.nvim_buf_is_valid(M._results_buf) then
		M._results_buf = vim.api.nvim_create_buf(false, true)
	end

	vim.api.nvim_buf_set_lines(M._results_buf, 0, -1, false, lines)
	vim.bo[M._results_buf].modifiable = false

	local win = vim.fn.bufwinid(M._results_buf)
	if win == -1 then
		-- there is no window to split in headless usage, so the buffer alone is shown
		local ok, opened = pcall(vim.api.nvim_open_win, M._results_buf, false, { split = "top", height = math.min(#lines + 1, 12) })
		if ok then
			vim.wo[opened].winfixheight = true
		end
	end

	vim.keymap.set("n", "q", function ()
		vim.cmd "close"
	end, { buffer = M._results_buf, nowait = true })
end

---Writes the test results and submission verdicts to a scratch buffer.
---@param day integer
---@param year integer
---@param results { level: 1|2, answer: string?, verdict: { status: string, unlock: boolean }? }[]
function M.present_results (day, year, results)
	local lines = { string.format("Advent of Code %d — Day %d", year, day) }

	local summary = {}
	for _, row in ipairs(results) do
		local line = string.format("Part %d: %s", row.level, row.answer or "(no answer)")
		if row.verdict then
			line = line .. " — " .. verdict_text(row.verdict)
			table.insert(summary, string.format("p%d %s", row.level, row.verdict.status))
		end
		table.insert(lines, line)
	end

	if #summary > 0 then
		vim.notify(
			string.format("Day %d %d: %s", day, year, table.concat(summary, ", ")),
			vim.log.levels.INFO
		)
	end

	show_results(lines)
end

return M
