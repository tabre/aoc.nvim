local M = {}

local function day_dir (day, year, inputs_dir)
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
---@param inputs_dir string The path where the day folders will be saved.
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

function M.present_results (day, year, results)
	local prompt = string.format("Day %d %d\n", day, year)
	local part1, part2 = unpack(results)

	if part1 then
		prompt = prompt .. string.format("Part 1: %s\n", part1)
	end
	if part2 then
		prompt = prompt .. string.format("Part 2: %s\n", part2)
	end

	vim.print(prompt)
end

return M
