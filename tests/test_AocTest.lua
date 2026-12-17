local eq, er, fin = MiniTest.expect.equality, MiniTest.expect.error, MiniTest.finally

local time, conf, api, aoc, cmd, storage

local presented_results = {}
local submitted_answer_stack = {}
local stored_answers = {}
local refreshed_puzzles = {}

local T = MiniTest.new_set {
	hooks = {
		pre_case = function ()
			time = require "aoc.time"
			time:_test_today(2015, 12, 1)

			conf = require "aoc.config"

			api = require "aoc.api"
			api.get_challenge_input = function (year, day)
				return string.format("Fake Input: D%dY%d", day, year)
			end
			api.submit_answer = function (year, day, level, answer)
				table.insert(submitted_answer_stack, { year, day, level, answer })
				if answer == "Result 1" then
					return { status = "correct", unlock = false }
				end
				if answer == "Result 2" then
					return { status = "already_complete", unlock = false }
				end
				return { status = "wrong", unlock = false }
			end

			storage = require "aoc.storage"
			storage.set_answer = function (year, day, level, answer)
				table.insert(stored_answers, { year, day, level, answer })
			end

			cmd = require "aoc.commands"
			cmd.present_results = function (year, day, results)
				table.insert(presented_results, { year, day, results })
			end
			cmd.refresh_puzzle = function (year, day, inputs_dir)
				table.insert(refreshed_puzzles, { year, day, inputs_dir })
			end

			aoc = require "aoc"
			aoc.setup()
		end,

		post_case = function ()
			vim.fn.delete("test_inputs", "rf")
			presented_results = {}
			submitted_answer_stack = {}
			stored_answers = {}
			refreshed_puzzles = {}
		end,
	},
}

T["Errors"] = MiniTest.new_set {}

T["Errors"]["callback and command are both defined"] = function ()
	conf:_test_config {
		command = {},
		callback = function (_year, _day, _level, _input) end,
	}

	er(function ()
		vim.cmd("AocTest")
	end, "both `callback` and `command` defined$")
end

T["Errors"]["callback and command are both undefined"] = function ()
	conf:_test_config {}

	er(function ()
		vim.cmd("AocTest")
	end, "neither `callback` or `command` defined$")
end

T["Run Tests"] = MiniTest.new_set {}

T["Run Tests"]["Runs callback for both parts"] = function ()
	local call_stack = {}
	conf:_test_config {
		inputs_dir = "test_inputs",
		callback = function (year, day, level, input)
			table.insert(call_stack, { year, day, level, input })
			if level == 1 then
				return "Result 1"
			end
			return nil
		end,
	}

	vim.cmd("AocTest")
	eq(call_stack[1], { 2015, 1, 1, "Fake Input: D1Y2015" })
	eq(call_stack[2], { 2015, 1, 2, "Fake Input: D1Y2015" })

	-- the year comes first, so a day must follow it
	vim.cmd("AocTest 2015 13")
	eq(call_stack[3], { 2015, 13, 1, "Fake Input: D13Y2015" })
	eq(call_stack[4], { 2015, 13, 2, "Fake Input: D13Y2015" })

	-- only non-empty answers are submitted
	eq(submitted_answer_stack, {
		{ 2015, 1, 1, "Result 1" },
		{ 2015, 13, 1, "Result 1" },
	})

	-- correct answers are stored so the day picker can show stars
	eq(stored_answers, {
		{ 2015, 1, 1, "Result 1" },
		{ 2015, 13, 1, "Result 1" },
	})

	eq(presented_results[1][3], {
		{ level = 1, answer = "Result 1", verdict = { status = "correct", unlock = false } },
		{ level = 2, answer = nil },
	})
end

T["Run Tests"]["an already complete answer is presented but not stored"] = function ()
	conf:_test_config {
		inputs_dir = "test_inputs",
		callback = function (_year, _day, level, _input)
			if level == 1 then
				return "Result 2"
			end
			return nil
		end,
	}

	vim.cmd("AocTest 2015 1")

	-- the answer was not judged, so there is nothing to record for the stars
	eq(stored_answers, {})

	eq(presented_results[1][3], {
		{ level = 1, answer = "Result 2", verdict = { status = "already_complete", unlock = false } },
		{ level = 2, answer = nil },
	})
end

T["Run Tests"]["part one being complete refreshes the puzzle"] = function ()
	local answers = { [1] = "Result 1", [2] = "Result 2", [3] = "Result 3" }
	conf:_test_config {
		inputs_dir = "test_inputs",
		callback = function (_year, day, level, _input)
			if level == 1 then
				return answers[day]
			end
			return nil
		end,
	}

	-- a correct part one is what unlocks part two on the page
	vim.cmd("AocTest 2015 1")
	eq(refreshed_puzzles, { { 2015, 1, "test_inputs" } })

	-- an already complete part one has the same effect
	vim.cmd("AocTest 2015 2")
	eq(refreshed_puzzles, { { 2015, 1, "test_inputs" }, { 2015, 2, "test_inputs" } })

	-- a wrong part one has no part two to bring up to date
	vim.cmd("AocTest 2015 3")
	eq(refreshed_puzzles, { { 2015, 1, "test_inputs" }, { 2015, 2, "test_inputs" } })
end

T["Run Tests"]["Runs vim.system with formatted command"] = function ()
	local cmd_stack = {}
	conf:_test_config {
		inputs_dir = "test_inputs",
		command = { "{day}", "{level}", "{input}", "{year}" },
	}
	local og_system = vim.system
	MiniTest.finally(function ()
		vim.system = og_system
	end)

	vim.system = function (cmd, _on_exit)
		table.insert(cmd_stack, cmd)
		return {
			wait = function ()
				return { stdout = "Fake Result" }
			end,
		}
	end

	vim.cmd("AocTest 2025 19")
	eq(cmd_stack, {
		{ "19", "1", "Fake Input: D19Y2025", "2025" },
		{ "19", "2", "Fake Input: D19Y2025", "2025" },
	})

	eq(submitted_answer_stack, {
		{ 2025, 19, 1, "Fake Result" },
		{ 2025, 19, 2, "Fake Result" },
	})

	eq(presented_results[1][3], {
		{ level = 1, answer = "Fake Result", verdict = { status = "wrong", unlock = false } },
		{ level = 2, answer = "Fake Result", verdict = { status = "wrong", unlock = false } },
	})
end

T["Run Tests"]["the year is the first argument"] = function ()
	local call_stack = {}
	conf:_test_config {
		inputs_dir = "test_inputs",
		callback = function (year, day, level, input)
			table.insert(call_stack, { year, day, level, input })
			return nil
		end,
	}

	-- a lone year takes today's day
	vim.cmd("AocTest 2024")
	eq(call_stack[1], { 2024, 1, 1, "Fake Input: D1Y2024" })
	eq(call_stack[2], { 2024, 1, 2, "Fake Input: D1Y2024" })

	vim.cmd("AocTest 2024 3")
	eq(call_stack[3], { 2024, 3, 1, "Fake Input: D3Y2024" })
	eq(call_stack[4], { 2024, 3, 2, "Fake Input: D3Y2024" })
end

T["Aoc menu"] = MiniTest.new_set {}

T["Aoc menu"]["picks a year, then a day within it"] = function ()
	conf:_test_config { inputs_dir = "test_inputs" }

	local pulled = {}
	cmd.pull_up_challenge = function (year, day, _)
		table.insert(pulled, { year, day })
	end

	-- the menus are recorded instead of opened, so both on_select callbacks can be run
	local menu = require "aoc.menu"
	local og_open = menu.open
	fin(function ()
		menu.open = og_open
	end)

	-- no network while building the year list
	local api = require "aoc.api"
	local og_cache, og_fetch = api.get_star_cache, api.fetch_stars
	fin(function ()
		api.get_star_cache, api.fetch_stars = og_cache, og_fetch
	end)
	api.get_star_cache = function () return {} end
	api.fetch_stars = function () return nil end

	local prompts = {}
	menu.open = function (prompt, items, on_select)
		table.insert(prompts, prompt)
		on_select(items[1])
	end

	vim.cmd("Aoc")

	eq(prompts, { "Advent of Code. Pick a year", "Advent of Code 2015. Pick a day" })
	eq(pulled, { { 2015, 1 } })
end

T["Aoc command"] = MiniTest.new_set {}

T["Aoc command"]["the year is the first argument"] = function ()
	conf:_test_config { inputs_dir = "test_inputs" }

	local pulled = {}
	cmd.pull_up_challenge = function (year, day, _)
		table.insert(pulled, { year, day })
	end

	-- a lone year takes today's day
	vim.cmd("Aoc 2024")
	eq(pulled, { { 2024, 1 } })

	vim.cmd("Aoc 2024 3")
	eq(pulled, { { 2024, 1 }, { 2024, 3 } })
end

return T
