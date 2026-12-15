local eq, fin = MiniTest.expect.equality, MiniTest.finally

local menu
local time
local answers = {}

local T = MiniTest.new_set {
	hooks = {
		pre_once = function ()
			package.loaded["aoc.storage"] = {
				get_answers = function ()
					return answers
				end,
			}
			menu = require "aoc.menu"
		end,
		pre_case = function ()
			answers = {}

			time = require "aoc.time"
			time:_test_today(15, 12, 2026)
		end,
	},
}

T["Years are listed newest first from 2015"] = function ()
	local items = menu.build_years()

	eq(#items, 12)
	eq(items[1].year, 2026)
	eq(items[1].label, "2026")
	eq(items[12].year, 2015)
end

T["years show their total stars"] = function ()
	answers["2026"] = {
		["3"] = { ["1"] = "an answer", ["2"] = "another answer" },
		["4"] = { ["1"] = "one more" },
	}

	local items = menu.build_years()
	eq(items[1].label, "2026 ★3")
	eq(items[2].label, "2025")
end

T["Building items for years before 2025"] = function ()
	local items = menu.build_items(2024)

	eq(#items, 25)
	eq(items[1].day, 1)
	eq(items[25].day, 25)
end

T["Building items for 2025 onward"] = function ()
	local items = menu.build_items(2026)

	eq(#items, 12)
	eq(items[12].day, 12)
	eq(items[12].label, "Day 12")
end

T["solved days show their stars"] = function ()
	answers["2026"] = { ["3"] = { ["1"] = "an answer" } }
	local items = menu.build_items(2026)

	eq(items[3].label, "★ Day 3")
	eq(items[4].label, "Day 4")

	answers["2026"]["3"]["2"] = "another answer"
	items = menu.build_items(2026)
	eq(items[3].label, "★★ Day 3")
end

T["Opening a menu shows the header and one row per item"] = function ()
	menu.open("Advent of Code. Pick a year", menu.build_years(), function (_) end)

	local win = vim.api.nvim_get_current_win()
	fin(function ()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
	end)

	eq(vim.api.nvim_buf_get_lines(vim.api.nvim_get_current_buf(), 0, 3, false), {
		"Advent of Code. Pick a year",
		"2026",
		"2025",
	})
end

return T
