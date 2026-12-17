local M = {
	_project_config = nil,
}

function Err (msg)
	vim.notify(msg, vim.log.levels.ERROR)
end

local function search_for_config ()
	require("aoc.config"):search()
end

--- Sets up the advent of code plugin
function M.setup ()
	-- loads project config on start
	local auid = vim.api.nvim_create_augroup("AdventOfCode", { clear = true })
	local auopts = {
		group = auid,
		callback = search_for_config,
	}
	vim.api.nvim_create_autocmd("VimEnter", auopts)
	vim.api.nvim_create_autocmd("DirChanged", auopts)

	-- :Aoc (no args) picks a year, then a day within it.
	-- :Aoc YY to pull up the challenge for today's day in a specific year.
	-- :Aoc YY DD to pull up challenge for a specific day on a specific year
	-- arguments are always the year first, then the day
	vim.api.nvim_create_user_command("Aoc", function (args)
		local time, conf = require "aoc.time", require "aoc.config"
		local menu = require "aoc.menu"

		if #args.fargs == 0 then
			menu.open(
				"Advent of Code. Pick a year",
				menu.build_years(),
				function (item)
					menu.open(
						string.format("Advent of Code %d. Pick a day", item.year),
						menu.build_items(item.year),
						function (day)
							require("aoc.commands").pull_up_challenge(item.year, day.day, conf.get.inputs_dir)
						end
					)
				end
			)
			return
		end

		local td = time:today()
		local year = tonumber(args.fargs[1]) or conf.get.year
		local day = tonumber(args.fargs[2]) or td.day

		local valid, msg = time:is_date_valid(year, day, false)
		if valid then
			require("aoc.commands").pull_up_challenge(year, day, conf.get.inputs_dir)
		else
			Err(msg)
		end
	end, {
		nargs = "*",
	})

	-- :AocLogin takes secret user input and sets a private cookie file
	vim.api.nvim_create_user_command("AocLogin", function (_)
		local instructions = [[
		1. Log into AOC in your web browser
		2. Run `:AocLogin` to give the plugin your cookie 
		3. Find the cookie and copy it into the field
		4. Work on from there!]]

		local api = require "aoc.api"
		if
			api.is_logged_in()
			and vim.fn.confirm("Cookie already exists. Do you want to replace it?", "&Yes\n&No") == 2
		then
			return
		end
		local session = vim.fn.inputsecret(instructions .. "\nPaste new cookie: ")
		api.set_session(session)
	end, {})

	-- :AocTest [YY [DD]] runs the solution for a day and submits both parts, part 1 first.
	-- arguments are always the year first, then the day
	vim.api.nvim_create_user_command("AocTest", function (args)
		local conf = require "aoc.config"
		if not conf:check() then
			return
		end

		local time = require "aoc.time"
		local td = time:today()
		local year = tonumber(args.fargs[1]) or conf.get.year
		local day = tonumber(args.fargs[2]) or td.day

		local cmd = require "aoc.commands"
		local id = conf.get.inputs_dir
		if not cmd.has_input(year, day, id) then
			cmd.download_input(year, day, id)
		end
		local input = cmd.load_input(year, day, id)

		local function action (level)
			if conf.get.command then
				return cmd.test_challenge_with_command(year, day, level, input, conf.get.command)
			end
			return conf.get.callback(year, day, level, input)
		end

		local api, storage = require "aoc.api", require "aoc.storage"

		local results = {}
		for level = 1, 2 do
			local answer = action(level)
			local row = { level = level, answer = answer }

			if answer and answer ~= "" then
				row.verdict = api.submit_answer(year, day, level, answer)
				if row.verdict.status == "correct" then
					storage.set_answer(year, day, level, answer)
				end
			end

			table.insert(results, row)
		end

		-- part two is only on the page once part one is done, so a run that says part one is complete can bring the puzzle up to date
		local p1 = results[1]
		if p1.verdict and (p1.verdict.status == "correct" or p1.verdict.status == "already_complete") then
			cmd.refresh_puzzle(year, day, id)
		end

		cmd.present_results(year, day, results)
	end, {
		nargs = "*",
	})
end

return M
