--- Makes api calls to advent of code and stuff

local M = {}
M._session = nil
local data_dir = vim.fn.stdpath "data" .. "/aoc.nvim/"
M._session_file = data_dir .. "session.txt"
M._pages_dir = data_dir .. "pages"

local function page_cache_fname (day, year)
	return string.format("%s/%d-%d.html", M._pages_dir, year, day)
end

---Checks if the cookie file for advent of code exists
---@return boolean
function M.is_logged_in ()
	return vim.fn.filereadable(M._session_file) == 1
end

---Writes the provided value to the file that will represent the user's OAuth cookie
---@param session_value string
---@return -1|0
function M.set_session (session_value)
	if vim.fn.isdirectory(data_dir) == 0 then
		vim.fn.mkdir(data_dir, "p")
	end
	return vim.fn.writefile({ session_value }, M._session_file)
end

--- Returns the cookie, if the file doesn't exist it throws an error
--- Check if if the cookie is retrievable with `is_logged_in()`
---@return string
function M.get_session ()
	return vim.fn.readfile(M._session_file)[1]
end

local function challenge_url (day, year, attach)
	local out = string.format("https://adventofcode.com/%d/day/%d", year, day)
	if attach then
		return out .. "/" .. attach
	end
	return out
end

---Opens the challenge in the user's browser
---@param day integer
---@param year integer
function M.open_challenge_info (day, year)
	vim.ui.open(challenge_url(day, year))
end

---Retrieves the input for the challenge of a specific day and year.
---@param day integer
---@param year integer
---@return string
function M.get_challenge_input (day, year)
	local curl = require "plenary.curl"

	local response = curl.get(challenge_url(day, year, "input"), {
		headers = {
			["Cookie"] = M.get_session(),
		},
	})
	return response.body
end

---Retrieves the HTML of the challenge page. Falls back to the cached copy when the request fails.
---@param day integer
---@param year integer
---@return string?
function M.get_challenge_page (day, year)
	local cached = M.read_cached_page(day, year)

	local ok, response = pcall(function ()
		return require("plenary.curl").get(challenge_url(day, year), {
			headers = {
				["Cookie"] = M.get_session(),
			},
		})
	end)

	if not ok then
		return cached
	end
	return response.body
end

---Reads the cached HTML of a challenge page. Returns nil when there is no cache.
---@param day integer
---@param year integer
---@return string?
function M.read_cached_page (day, year)
	local fname = page_cache_fname(day, year)
	if vim.fn.filereadable(fname) == 0 then
		return nil
	end

	local lines = vim.fn.readfile(fname)
	return table.concat(lines, "\n")
end

---Writes the HTML of a challenge page to the cache.
---@param day integer
---@param year integer
---@param html string
function M.write_cached_page (day, year, html)
	if vim.fn.isdirectory(M._pages_dir) == 0 then
		vim.fn.mkdir(M._pages_dir, "p")
	end

	vim.fn.writefile(vim.split(html, "\n"), page_cache_fname(day, year))
end

---Parses the response HTML of an answer submission into a verdict.
---@param html string
---@return { status: "correct"|"wrong"|"rate_limited", unlock: boolean, message: string }
function M.parse_verdict (html)
	local text = require("aoc.render").to_text(html)
	local lower = string.lower(text)

	local status = "wrong"
	if lower:find("is correct", 1, true) then
		status = "correct"
	elseif lower:find("wait", 1, true) or lower:find("too many", 1, true) then
		status = "rate_limited"
	end

	return {
		status = status,
		unlock = lower:find("second half is ready", 1, true) ~= nil,
		message = text,
	}
end

---Sends a POST request to Advent Of Code with the level & answer in 
---form data and returns the parsed verdict.
---@param day integer day index
---@param year integer year index
---@param answer string the answer captured from the user's solution
---@param level 1|2 submits to level 1 if false
---@return { status: "correct"|"wrong"|"rate_limited", unlock: boolean, message: string }
function M.submit_answer (day, year, answer, level)
	local curl = require "plenary.curl"

	local formdata = string.format("level=%d&answer=%s", level, answer)

	local response = curl.post(challenge_url(day, year, "answer"), {
		headers = {
			["Content-Type"] = "application/x-www-form-urlencoded",
			["Cookie"] = M.get_session(),
		},
		body = formdata,
	})

	return M.parse_verdict(response.body)
end

return M
