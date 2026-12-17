local M = {}

local function day_dir (year, day, inputs_dir)
	if inputs_dir == "" then
		return string.format("%d/day%02d", year, day)
	end

	return string.format("%s/%d/day%02d", inputs_dir, year, day)
end

local function input_path (year, day, inputs_dir)
	return day_dir(year, day, inputs_dir) .. "/input.txt"
end

local function puzzle_path (year, day, inputs_dir)
	return day_dir(year, day, inputs_dir) .. "/puzzle.md"
end

local function download_input (api, year, day, inputs_dir)
	if vim.fn.isdirectory(day_dir(year, day, inputs_dir)) == 0 then
		vim.fn.mkdir(day_dir(year, day, inputs_dir), "p")
	end

	-- the input is written as lines, not as one string, or its newlines come out as NUL bytes
	local challenge_input = api.get_challenge_input(year, day)
	vim.fn.writefile(vim.split(challenge_input, "\n"), input_path(year, day, inputs_dir))
end

local function has_input (year, day, inputs_dir)
	return vim.fn.filereadable(input_path(year, day, inputs_dir)) == 1
end

M.has_input = has_input

function M.download_input (year, day, inputs_dir)
	return download_input(require "aoc.api", year, day, inputs_dir)
end

function M.load_input (year, day, inputs_dir)
	local lines = vim.fn.readfile(input_path(year, day, inputs_dir))
	return table.concat(lines, "\n")
end

local function write_puzzle (render, year, day, html, fname)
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

---Reloads a puzzle buffer that is showing the file, when it has no unsaved changes.
---@param fname string The path of the puzzle file
local function reload_puzzle (fname)
	local full = vim.fn.fnamemodify(fname, ":p")

	for _, buf in ipairs(vim.fn.getbufinfo { bufloaded = 1 }) do
		if buf.name == full and not vim.bo[buf.bufnr].modified then
			vim.cmd("silent! checktime " .. vim.fn.fnameescape(full))
		end
	end
end

local function open_puzzle (fname, year, day)
	vim.cmd("edit " .. vim.fn.fnameescape(fname))

	local buf = vim.api.nvim_get_current_buf()
	vim.bo[buf].filetype = "markdown"

	-- the browser is only an explicit fallback from the puzzle buffer
	vim.keymap.set("n", "gx", function ()
		require("aoc.api").open_challenge_info(year, day)
	end, { buffer = buf, nowait = true })
end

---Fetches the challenge page and rewrites the cached copy and the puzzle when they differ.
---The puzzle is only rewritten when the fetched page differs from the cached copy, or when it is missing.
---@param year integer The year index of the challenge. Challenges are from 2015 onward.
---@param day integer The day index of the challenge. [1, 25] if doing years [2015, 2025). Otherwise it's [1, 12]
---@param inputs_dir string Where the day folders are saved. An empty string uses the current directory.
---@return boolean Whether the puzzle file was written
function M.refresh_puzzle (year, day, inputs_dir)
	local api = require "aoc.api"

	if not api.is_logged_in() then
		return false
	end

	vim.fn.mkdir(day_dir(year, day, inputs_dir), "p")

	local fname = puzzle_path(year, day, inputs_dir)
	local html = api.get_challenge_page(year, day)

	if not html then
		return false
	end

	if api.read_cached_page(year, day) ~= html or vim.fn.filereadable(fname) == 0 then
		api.write_cached_page(year, day, html)
		write_puzzle(require("aoc.render"), year, day, html, fname)
		reload_puzzle(fname)
		return true
	end

	return false
end

---Creates the folder for a challenge day, writes the puzzle and input, and opens the puzzle file.
---@param year integer The year index of the challenge. Challenges are from 2015 onward.
---@param day integer The day index of the challenge. [1, 25] if doing years [2015, 2025). Otherwise it's [1, 12]
---@param inputs_dir string Where the day folders are saved. An empty string uses the current directory.
function M.pull_up_challenge (year, day, inputs_dir)
	local api = require "aoc.api"
	if not api.is_logged_in() then
		Err "Cannot send request without cookie"
		return
	end

	if not has_input(year, day, inputs_dir) then
		download_input(api, year, day, inputs_dir)
	end

	local fname = puzzle_path(year, day, inputs_dir)

	if not M.refresh_puzzle(year, day, inputs_dir) and vim.fn.filereadable(fname) == 0 then
		Err "Could not fetch the challenge page and there is no cached copy"
		return
	end

	open_puzzle(fname, year, day)
end

---Runs a command with vim.system with arguments about the year and challenge.
---@param year integer
---@param day integer
---@param level 1|2
---@param input string
---@param command string[]
---@return string?
function M.test_challenge_with_command (year, day, level, input, command)
	local syscmd = {}
	for _, token in ipairs(command) do
		local formatted = token
		for argument, value in pairs {
			["{year}"] = year,
			["{day}"] = day,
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
	already_complete = "already completed",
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

	-- the buffer is read only while it is shown, so it has to be opened for writing again
	vim.bo[M._results_buf].modifiable = true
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
---@param year integer
---@param day integer
---@param results { level: 1|2, answer: string?, verdict: { status: string, unlock: boolean }? }[]
function M.present_results (year, day, results)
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
