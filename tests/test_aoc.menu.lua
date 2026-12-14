local eq, fin = MiniTest.expect.equality, MiniTest.finally

local menu

local T = MiniTest.new_set {
	hooks = {
		pre_once = function ()
			menu = require "aoc.menu"
		end,
	},
}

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
end

T["Opening a menu shows the header and one row per item"] = function ()
	menu.open("Advent of Code 2026. Pick a day", menu.build_items(2026), function (_) end)

	local win = vim.api.nvim_get_current_win()
	fin(function ()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
	end)

	eq(vim.api.nvim_buf_get_lines(vim.api.nvim_get_current_buf(), 0, 3, false), {
		"Advent of Code 2026. Pick a day",
		"Day 1",
		"Day 2",
	})
end

return T
