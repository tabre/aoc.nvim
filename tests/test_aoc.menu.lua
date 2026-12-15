local eq, fin = MiniTest.expect.equality, MiniTest.finally

local menu
local time
local answers = {}
local star_cache = {}
local requested = {}

local T = MiniTest.new_set {
	hooks = {
		pre_once = function ()
			package.loaded["aoc.storage"] = {
				get_answers = function ()
					return answers
				end,
			}
			package.loaded["aoc.api"] = {
				get_star_cache = function ()
					return star_cache
				end,
				fetch_stars = function (year, cb)
					table.insert(requested, { year, cb ~= nil })
					return nil
				end,
			}
			menu = require "aoc.menu"
		end,
		pre_case = function ()
			answers = {}
			star_cache = {}
			requested = {}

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
	star_cache["2026"] = {
		fetched = os.time(),
		days = { ["3"] = 2, ["4"] = 1 },
	}

	local items = menu.build_years()
	eq(items[1].label, "2026 ★3")
	eq(items[2].label, "2025")
end

T["uncached years are requested and cached ones are not"] = function ()
	menu.build_years()

	-- nothing is cached yet, so every year is asked for
	eq(#requested, 12)

	-- a fresh cache is used as it is
	for year = 2015, 2026 do
		star_cache[tostring(year)] = { fetched = os.time(), days = {} }
	end
	requested = {}
	menu.build_years()
	eq(requested, {})

	-- a stale entry is refreshed in the background
	star_cache["2025"] = { fetched = os.time() - 7200, days = {} }
	requested = {}
	menu.build_years()
	eq(requested, { { 2025, true } })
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

T["the calendar page is preferred over the stored answers"] = function ()
	answers["2026"] = { ["3"] = { ["1"] = "an answer" } }
	star_cache["2026"] = { fetched = os.time(), days = { ["3"] = 2 } }

	local items = menu.build_items(2026)
	eq(items[3].label, "★★ Day 3")

	-- a part solved with this plugin still counts when the cached page is older than it
	star_cache["2026"].days = { ["4"] = 1 }
	answers["2026"]["5"] = { ["1"] = "an answer" }
	items = menu.build_items(2026)
	eq(items[4].label, "★ Day 4")
	eq(items[5].label, "★ Day 5")
end

T["the first open shows what a fetch returns"] = function ()
	-- the mock returns the parsed days, so menu must store them in the cache shape it reads back
	local mock = package.loaded["aoc.api"]
	mock.fetch_stars = function (year, cb)
		table.insert(requested, { year, cb ~= nil })
		if year == 2024 then
			local days = { ["1"] = 2 }
			if cb then
				cb(days)
			end
			return days
		end

		return nil
	end

	local items = menu.build_years()
	eq(items[1].label, "2026")

	local found
	for _, item in ipairs(items) do
		if item.year == 2024 then
			found = item.label
		end
	end
	eq(found, "2024 ★2")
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
