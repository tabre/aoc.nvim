---Floating menu for picking a challenge day, in the style of Lazy or Mason.
local time = require "aoc.time"
local storage = require "aoc.storage"

local M = {}

local ns = vim.api.nvim_create_namespace("aoc.menu")

vim.api.nvim_set_hl(0, "AocMenuHeader", { link = "Title", default = true })
vim.api.nvim_set_hl(0, "AocMenuSelected", { link = "PmenuSel", default = true })

---Builds the menu entries for a given year. Days with solved parts show their stars.
---@param year integer
---@return { day: integer, label: string }[]
function M.build_items (year)
	local items = {}
	for day = 1, time.challenge_count(year) do
		local stars = ""
		if storage.get_answer(day, year, 1) then
			stars = "★"
		end
		if storage.get_answer(day, year, 2) then
			stars = stars .. "★"
		end

		local label = stars ~= "" and stars .. " Day " .. day or string.format("Day %d", day)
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
