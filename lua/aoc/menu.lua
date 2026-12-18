---Floating menu for picking a challenge year and day, in the style of Lazy or Mason.
local time = require "aoc.time"
local storage = require "aoc.storage"
local api = require "aoc.api"

local M = {}

---The first year Advent of Code was held.
local FIRST_YEAR = 2015

---A cached year is only requested again after this many seconds.
local STALE_AFTER = 60 * 60

local ns = vim.api.nvim_create_namespace("aoc.menu")

vim.api.nvim_set_hl(0, "AocMenuHeader", { link = "Title", default = true })
vim.api.nvim_set_hl(0, "AocMenuSelected", { link = "PmenuSel", default = true })

---The star counts for every year. Years that have never been fetched, or were fetched more than
---STALE_AFTER ago, are requested now so the counts shown are current. A year that cannot be
---requested keeps whatever it had cached.
---@return table<string, { fetched: integer, days: table<string, integer> }>
local function star_cache ()
	local stars = api.get_star_cache()

	for year = time:today().year, FIRST_YEAR, -1 do
		local key = tostring(year)
		local entry = stars[key]

		if not entry or os.time() - (entry.fetched or 0) > STALE_AFTER then
			local days = api.fetch_stars(year)
			if days then
				stars[key] = { fetched = os.time(), days = days }
			end
		end
	end

	return stars
end

---How many stars a day has. Uses the calendar page when it was fetched, otherwise the answers this plugin submitted.
---@param stars table The star cache, as returned by api.get_star_cache()
---@param answers table The decoded answers file, as returned by storage.get_answers()
---@param year integer
---@param day integer
---@return integer
local function day_stars (stars, answers, year, day)
	local entry = stars[tostring(year)]
	local fetched = entry and entry.days and entry.days[tostring(day)] or 0

	local day_node = (answers[tostring(year)] or {})[tostring(day)] or {}
	local own = 0
	if day_node["1"] then
		own = 1
	end
	if day_node["2"] then
		own = 2
	end

	-- a part solved with this plugin still counts when the cached page is older than it
	return math.max(fetched, own)
end

---How many stars a year has.
---@param stars table
---@param answers table
---@param year integer
---@return integer
local function star_count (stars, answers, year)
	local total = 0
	for day = 1, time.challenge_count(year) do
		total = total + day_stars(stars, answers, year, day)
	end

	return total
end

---Builds the menu entries for every year, newest first. Years with stars show their count.
---@return { year: integer, label: string }[]
function M.build_years ()
	local stars = star_cache()
	local answers = storage.get_answers()
	local items = {}

	for year = time:today().year, FIRST_YEAR, -1 do
		local total = star_count(stars, answers, year)
		local label = tostring(year)
		if total > 0 then
			label = label .. " ★" .. total
		end

		table.insert(items, { year = year, label = label })
	end

	return items
end

---Builds the menu entries for a given year. Days with stars show them.
---@param year integer
---@return { day: integer, label: string }[]
function M.build_items (year)
	local stars = star_cache()
	local answers = storage.get_answers()
	local items = {}

	for day = 1, time.challenge_count(year) do
		local count = day_stars(stars, answers, year, day)
		local label = string.format("Day %d", day)
		if count > 0 then
			label = string.rep("★", count) .. " Day " .. day
		end

		table.insert(items, { day = day, label = label })
	end

	return items
end

---Opens a menu in a floating window.
---@param prompt string Header line shown at the top of the menu
---@param items { label: string }[] The rows to display
---@param on_select fun(item: table) Called with the chosen item. Not called if the menu is cancelled
function M.open (prompt, items, on_select)
	if #items == 0 then
		Err "The menu has nothing to select from"
		return
	end

	local lines = { prompt }
	for _, item in ipairs(items) do
		table.insert(lines, item.label)
	end

	local width = 0
	for _, line in ipairs(lines) do
		width = math.max(width, #line)
	end
	local height = #lines

	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false

	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		row = math.max(1, math.floor((vim.o.lines - height - 2) / 2)),
		col = math.max(1, math.floor((vim.o.columns - width - 2) / 2)),
		width = width,
		height = height,
		border = "single",
	})
	vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder"

	local selected = 1

	local function render ()
		vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
		vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, {
			end_col = #prompt,
			hl_group = "AocMenuHeader",
		})
		-- row 0 is the header, so item `selected` sits on buffer row `selected`
		vim.api.nvim_buf_set_extmark(buf, ns, selected, 0, {
			end_col = #items[selected].label,
			hl_group = "AocMenuSelected",
		})
	end

	local function move (offset)
		selected = math.max(1, math.min(#items, selected + offset))
		render()
	end

	local function close ()
		if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_win_get_buf(win) == buf then
			vim.api.nvim_win_close(win, true)
		end
	end

	local function choose ()
		local item = items[selected]
		close()
		if on_select then
			-- let the window close before opening anything else
			vim.schedule(function ()
				on_select(item)
			end)
		end
	end

	local function keymap (lhs, action)
		vim.keymap.set("n", lhs, action, { buffer = buf, nowait = true })
	end

	keymap("j", function () move(1) end)
	keymap("<Down>", function () move(1) end)
	keymap("k", function () move(-1) end)
	keymap("<Up>", function () move(-1) end)
	keymap("<CR>", choose)
	keymap("q", close)
	keymap("<Esc>", close)

	render()
end

return M
