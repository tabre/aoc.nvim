--- Makes api calls to advent of code and stuff

local M = {}
M._session = nil
local data_dir = vim.fn.stdpath "data" .. "/aoc.nvim/"
M._session_file = data_dir .. "session.txt"
M._pages_dir = data_dir .. "pages"
M._stars_file = data_dir .. "stars.json"

local function page_cache_fname (year, day)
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

---The value to send as the Cookie header. The stored cookie is just its contents, so the name goes on here.
---@return string
local function session_cookie ()
	local value = M.get_session()
	if value:match("^session=") then
		return value
	end

	return "session=" .. value
end

local function challenge_url (year, day, attach)
	local out = string.format("https://adventofcode.com/%d/day/%d", year, day)
	if attach then
		return out .. "/" .. attach
	end
	return out
end

---Opens the challenge in the user's browser
---@param year integer
---@param day integer
function M.open_challenge_info (year, day)
	vim.ui.open(challenge_url(year, day))
end

---Retrieves the input for the challenge of a specific day and year.
---@param year integer
---@param day integer
---@return string
function M.get_challenge_input (year, day)
	local curl = require "plenary.curl"

	local response = curl.get(challenge_url(year, day, "input"), {
		headers = {
			["Cookie"] = session_cookie(),
		},
	})
	return response.body
end

---Retrieves the HTML of the challenge page. Falls back to the cached copy when the request fails.
---@param year integer
---@param day integer
---@return string?
function M.get_challenge_page (year, day)
	local cached = M.read_cached_page(year, day)

	local ok, response = pcall(function ()
		return require("plenary.curl").get(challenge_url(year, day), {
			headers = {
				["Cookie"] = session_cookie(),
			},
		})
	end)

	if not ok then
		return cached
	end
	return response.body
end

---Reads the cached HTML of a challenge page. Returns nil when there is no cache.
---@param year integer
---@param day integer
---@return string?
function M.read_cached_page (year, day)
	local fname = page_cache_fname(year, day)
	if vim.fn.filereadable(fname) == 0 then
		return nil
	end

	local lines = vim.fn.readfile(fname)
	return table.concat(lines, "\n")
end

---Writes the HTML of a challenge page to the cache.
---@param year integer
---@param day integer
---@param html string
function M.write_cached_page (year, day, html)
	if vim.fn.isdirectory(M._pages_dir) == 0 then
		vim.fn.mkdir(M._pages_dir, "p")
	end

	vim.fn.writefile(vim.split(html, "\n"), page_cache_fname(year, day))
end

---Reads the cached star counts. Returns an empty table when it is missing or corrupt.
---@return table<string, { fetched: integer, days: table<string, integer> }>
function M.get_star_cache ()
	if vim.fn.filereadable(M._stars_file) == 0 then
		return {}
	end

	local ok, decoded = pcall(function ()
		local out = table.concat(vim.fn.readfile(M._stars_file))
		return vim.json.decode(out)
	end)

	if not ok then
		-- a corrupt cache should not stop the plugin from working
		return {}
	end

	return decoded
end

---Writes the star counts of a year into the cache.
---@param year integer
---@param days table<string, integer> The number of stars for each day that has any
function M.write_star_cache (year, days)
	if vim.fn.isdirectory(data_dir) == 0 then
		vim.fn.mkdir(data_dir, "p")
	end

	local cache = M.get_star_cache()
	cache[tostring(year)] = { fetched = os.time(), days = days }

	vim.fn.writefile({ vim.json.encode(cache) }, M._stars_file)
end

---Checks whether a page was served for an account, which is the only kind that says anything about stars.
---@param html string
---@return boolean
function M.is_account_page (html)
	return html:find('class="user"', 1, true) ~= nil
end

---Parses the star counts from a calendar page. Days without stars are not included.
---The page only marks a day when it is for an account, so a logged out page gives nothing.
---@param html string
---@return table<string, integer>
function M.parse_stars (html)
	local days = {}

	for label, attrs in html:gmatch('<a aria%-label="([^"]*)"([^>]*)>') do
		local day = label:match("^Day (%d+)")
		if not day then
			goto continue
		end

		local count = 0
		local words = label:match(", ([%w]+) star")
		if words then
			count = words == "two" and 2 or 1
		elseif attrs:find("calendar%-verycomplete") then
			count = 2
		elseif attrs:find("calendar%-complete") then
			count = 1
		end

		if count > 0 then
			days[day] = count
		end

		::continue::
	end

	return days
end

---Requests the calendar page for a year and caches what it says about stars.
---@param year integer
---@param cb fun(days: table?)|nil When given the request is async and this returns nothing
---@return table? The parsed counts, or nil when there is no session, the request fails, or the page is not for an account
function M.fetch_stars (year, cb)
	if not M.is_logged_in() then
		return nil
	end

	local url = string.format("https://adventofcode.com/%d", year)
	local headers = {
		["Cookie"] = session_cookie(),
	}

	local update = function (html)
		if not M.is_account_page(html) then
			-- a page that is not for an account says nothing about stars, so cache nothing
			return nil
		end

		local days = M.parse_stars(html)
		M.write_star_cache(year, days)
		return days
	end

	if cb then
		require("plenary.curl").get(url, {
			headers = headers,
			cb = function (response)
				cb(update(response.body))
			end,
		})
		return nil
	end

	local ok, response = pcall(function ()
		return require("plenary.curl").get(url, { headers = headers })
	end)

	if not ok then
		return nil
	end

	return update(response.body)
end

---The wording Advent Of Code answers with, in the order it is checked.
---A wrong answer often asks for a wait before trying again, so its own wording has to be read before the rate limit wording.
local VERDICT_PHRASES = {
	{ status = "correct", phrases = { "that's the right answer", "is correct" } },
	{
		status = "already_complete",
		phrases = { "did you already complete it", "both parts of this puzzle are complete", "solving the right level" },
	},
	{ status = "wrong", phrases = { "not the right answer", "is incorrect" } },
	{ status = "rate_limited", phrases = { "too recently", "you have to wait", "too many" } },
}

---Parses the response HTML of an answer submission into a verdict.
---@param html string
---@return { status: "correct"|"wrong"|"rate_limited"|"already_complete", unlock: boolean, message: string }
function M.parse_verdict (html)
	local text = require("aoc.render").to_text(html)
	local lower = string.lower(text)

	local status = "wrong"
	for _, verdict in ipairs(VERDICT_PHRASES) do
		local matched = false
		for _, phrase in ipairs(verdict.phrases) do
			if lower:find(phrase, 1, true) then
				status, matched = verdict.status, true
				break
			end
		end

		if matched then
			break
		end
	end

	return {
		status = status,
		unlock = lower:find("second half is ready", 1, true) ~= nil,
		message = text,
	}
end

---Sends a POST request to Advent Of Code with the level & answer in 
---form data and returns the parsed verdict.
---@param year integer year index
---@param day integer day index
---@param level 1|2 submits to level 1 if false
---@param answer string the answer captured from the user's solution
---@return { status: "correct"|"wrong"|"rate_limited"|"already_complete", unlock: boolean, message: string }
function M.submit_answer (year, day, level, answer)
	local curl = require "plenary.curl"

	local formdata = string.format("level=%d&answer=%s", level, answer)

	local response = curl.post(challenge_url(year, day, "answer"), {
		headers = {
			["Content-Type"] = "application/x-www-form-urlencoded",
			["Cookie"] = session_cookie(),
		},
		body = formdata,
	})

	return M.parse_verdict(response.body)
end

return M
