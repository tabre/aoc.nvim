local eq = MiniTest.expect.equality
local fin = MiniTest.finally

local cmd, api

local mock_page = [[
<html><body>
<h2><span class="spectrum">Day 1</span>: The Half-Witted Sleigh</h2>
<article class="day-desc"><p>First article.</p></article>
</body></html>]]

local T = MiniTest.new_set {
	hooks = {
		pre_once = function ()
			require "aoc" -- defines Err
			cmd = require "aoc.commands"
		end,
		pre_case = function ()
			api = {
				is_logged_in = function ()
					return true
				end,
				get_challenge_input = function (year, day)
					return string.format("Fake Input: D%dY%d", day, year)
				end,
				get_challenge_page = function ()
					return mock_page
				end,
				read_cached_page = function ()
					return nil
				end,
				write_cached_page = function () end,
			}
			package.loaded["aoc.api"] = api
			cmd._results_buf = nil
		end,
		post_case = function ()
			vim.fn.delete("2026", "rf")
			vim.fn.delete("test_inputs", "rf")
			package.loaded["aoc.api"] = nil

			if cmd._results_buf and vim.api.nvim_buf_is_valid(cmd._results_buf) then
				vim.api.nvim_buf_delete(cmd._results_buf, { force = true })
			end
			cmd._results_buf = nil
		end,
	},
}

T["pull_up_challenge creates the day folder in the current directory"] = function ()
	cmd.pull_up_challenge(2026, 1, "")
	fin(function ()
		vim.cmd "bd!"
	end)

	eq(vim.fn.filereadable("2026/day01/input.txt"), 1)
	eq(vim.fn.readfile("2026/day01/input.txt")[1], "Fake Input: D1Y2026")
	eq(cmd.has_input(2026, 1, ""), true)

	local puzzle = vim.fn.readfile("2026/day01/puzzle.md")
	eq(puzzle[1], "# Day 1: The Half-Witted Sleigh")
	eq(puzzle[3], "## Part 1")
	eq(puzzle[4], "First article.")

	-- the puzzle opens in a new buffer with the browser as an explicit fallback
	local buf = vim.api.nvim_get_current_buf()
	eq(string.find(vim.api.nvim_buf_get_name(buf), "day01/puzzle.md", 1, true) ~= nil, true)
	eq(vim.bo[buf].filetype, "markdown")
	eq(vim.fn.maparg("gx", "n", false, true) ~= "", true)
end

T["the input is saved as lines"] = function ()
	api.get_challenge_input = function ()
		return "167\n250\n317"
	end

	cmd.download_input(2026, 3, "")

	local saved = table.concat(vim.fn.readfile("2026/day03/input.txt"), "\n")
	eq(saved, "167\n250\n317")

	-- a whole input written as one string would put NUL bytes where the newlines are
	eq(string.find(saved, "\0", 1, true) == nil, true)

	-- reading it back gives the same text
	eq(cmd.load_input(2026, 3, ""), "167\n250\n317")
end

T["the puzzle is only rewritten when the page changed"] = function ()
	-- a configured inputs_dir still nests the year folders under it
	cmd.pull_up_challenge(2026, 2, "test_inputs")
	fin(function ()
		vim.cmd "bd!"
	end)

	-- mark the rendered file, then re-run with an unchanged page
	vim.fn.writefile({ "sentinel" }, "test_inputs/2026/day02/puzzle.md")
	api.read_cached_page = function ()
		return mock_page
	end
	cmd.pull_up_challenge(2026, 2, "test_inputs")
	eq(vim.fn.readfile("test_inputs/2026/day02/puzzle.md")[1], "sentinel")

	-- a changed page (like a part 2 unlock) re-renders the file
	api.get_challenge_page = function ()
		return '<article class="day-desc"><p>New part two.</p></article>'
	end
	cmd.pull_up_challenge(2026, 2, "test_inputs")

	local puzzle = vim.fn.readfile("test_inputs/2026/day02/puzzle.md")
	eq(puzzle[1], "# Advent of Code 2026 — Day 2")
	eq(puzzle[4], "New part two.")
end

T["refresh_puzzle writes the page when it changed"] = function ()
	eq(cmd.refresh_puzzle(2026, 4, "test_inputs"), true)
	eq(vim.fn.readfile("test_inputs/2026/day04/puzzle.md")[1], "# Day 1: The Half-Witted Sleigh")

	-- an unchanged page leaves the file alone
	vim.fn.writefile({ "sentinel" }, "test_inputs/2026/day04/puzzle.md")
	api.read_cached_page = function ()
		return mock_page
	end
	eq(cmd.refresh_puzzle(2026, 4, "test_inputs"), false)
	eq(vim.fn.readfile("test_inputs/2026/day04/puzzle.md")[1], "sentinel")

	-- a missing session requests nothing
	api.is_logged_in = function ()
		return false
	end
	eq(cmd.refresh_puzzle(2026, 4, "test_inputs"), false)
end

T["a puzzle buffer showing the file is reloaded"] = function ()
	cmd.refresh_puzzle(2026, 5, "test_inputs")

	local fname = vim.fn.fnamemodify("test_inputs/2026/day05/puzzle.md", ":p")
	vim.cmd("edit " .. vim.fn.fnameescape(fname))
	fin(function ()
		vim.cmd "bd!"
	end)

	-- the page gained a part two, so both the file and the buffer showing it are rewritten
	api.get_challenge_page = function ()
		return mock_page .. '<article class="day-desc"><p>New part two.</p></article>'
	end
	eq(cmd.refresh_puzzle(2026, 5, "test_inputs"), true)

	local buf = vim.api.nvim_get_current_buf()
	eq(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):find("New part two", 1, true) ~= nil, true)

	-- text the user has typed is not thrown away by the reload
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "my own note" })
	vim.bo[buf].modified = true
	eq(cmd.refresh_puzzle(2026, 5, "test_inputs"), true)
	eq(vim.api.nvim_buf_get_lines(buf, 0, -1, false), { "my own note" })
end

T["results are presented in a scratch buffer"] = function ()
	cmd.present_results(2026, 1, {
		{ level = 1, answer = "42", verdict = { status = "correct", unlock = true } },
		{ level = 2, answer = nil },
	})

	eq(vim.api.nvim_buf_get_lines(cmd._results_buf, 0, -1, false), {
		"Advent of Code 2026 — Day 1",
		"Part 1: 42 — correct! — part 2 unlocked",
		"Part 2: (no answer)",
	})

	-- the same buffer is reused for the next run, so it has to be writable again
	cmd.present_results(2026, 2, {
		{ level = 1, answer = "43", verdict = { status = "wrong", unlock = false } },
	})

	eq(vim.api.nvim_buf_get_lines(cmd._results_buf, 0, -1, false), {
		"Advent of Code 2026 — Day 2",
		"Part 1: 43 — wrong",
	})

	-- a level that was already complete is shown as itself, not as a wrong answer
	cmd.present_results(2026, 3, {
		{ level = 1, answer = "44", verdict = { status = "already_complete", unlock = false } },
	})

	eq(vim.api.nvim_buf_get_lines(cmd._results_buf, 0, -1, false), {
		"Advent of Code 2026 — Day 3",
		"Part 1: 44 — already completed",
	})
end

return T
