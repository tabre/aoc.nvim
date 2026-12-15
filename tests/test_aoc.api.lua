local api
local T = MiniTest.new_set {
	hooks = {
		pre_case = function ()
			package.loaded["aoc.api"] = nil
			api = require "aoc.api"
			api._session_file = "session.txt"
			api._pages_dir = "pages"
		end,
		post_case = function ()
			vim.fn.delete(api._session_file)
			vim.fn.delete(api._pages_dir, "rf")
		end,
	},
}

local expect, finally = MiniTest.expect, MiniTest.finally

T["session manipulation"] = MiniTest.new_set()
T["session manipulation"]["raises error when there is no file"] = function ()
	expect.error(api.get_session)
end

T["session manipulation"]["returns a string when there is a file"] = function ()
	expect.error(api.get_session)

	vim.fn.writefile({ "Fake Cookie" }, api._session_file)

	expect.equality(api.get_session(), "Fake Cookie")
end

T["session manipulation"]["set session edits file"] = function ()
	expect.error(api.get_session)

	local result = api.set_session "Fake Cookie"
	expect.equality(result, 0)

	expect.equality(api.get_session(), "Fake Cookie")

	local result2 = api.set_session "Even Faker Cookie"
	expect.equality(result2, 0)

	expect.equality(api.get_session(), "Even Faker Cookie")
end

T["is logged in"] = MiniTest.new_set()

T["is logged in"]["returns false when no session file exists"] = function ()
	expect.equality(api.is_logged_in(), false)
end

T["is logged in"]["returns true when session file does exist"] = function ()
	expect.equality(api.is_logged_in(), false)

	local result = api.set_session "doo doo"
	finally(function ()
		vim.fn.delete(api._session_file)
	end)
	expect.equality(result, 0)

	expect.equality(api.is_logged_in(), true)
end

local last_request = {}
local mock_response_body = "This is a fake response"
local mock_get_fails = false

local mock_curl = {
	get = function (url, opts)
		last_request.url = url
		last_request.opts = opts
		if mock_get_fails then
			error("network down")
		end
		return {
			body = mock_response_body,
		}
	end,

	post = function (url, opts)
		last_request.url = url
		last_request.opts = opts
		return {
			body = mock_response_body,
		}
	end,
}

local plenary_curl
T["Challenge Data"] = MiniTest.new_set {
	hooks = {
		pre_case = function ()
			mock_response_body = "This is a fake response"
			mock_get_fails = false

			plenary_curl = package.loaded["plenary.curl"]
			package.loaded["plenary.curl"] = mock_curl
		end,
		post_case = function ()
			for k, _ in pairs(last_request) do
				last_request[k] = nil
			end
			package.loaded["plenary.curl"] = plenary_curl
		end,
	},
}

T["Challenge Data"]["getting challenge information"] = function ()
	local og_open = vim.ui.open
	vim.ui.open = function (path, _opts)
		expect.equality(path, "https://adventofcode.com/2025/day/1")
	end
	finally(function ()
		vim.ui.open = og_open
	end)
	api.open_challenge_info(1, 2025)
end

T["Challenge Data"]["getting challenge input"] = function ()
	api.set_session "Fake Cookie"
	local challenge_input = api.get_challenge_input(1, 2025)
	expect.equality(last_request.url, "https://adventofcode.com/2025/day/1/input")
	expect.equality(last_request.opts.headers.Cookie, "Fake Cookie")
	expect.equality(challenge_input, "This is a fake response")
end

T["Challenge Data"]["getting the challenge page"] = function ()
	api.set_session "Fake Cookie"

	api.get_challenge_page(1, 2025)
	expect.equality(last_request.url, "https://adventofcode.com/2025/day/1")
	expect.equality(last_request.opts.headers.Cookie, "Fake Cookie")

	-- falls back to the cached copy when the request fails
	api.write_cached_page(1, 2025, "cached html")
	mock_get_fails = true
	expect.equality(api.get_challenge_page(1, 2025), "cached html")
end

T["Challenge Data"]["the page cache round trips"] = function ()
	api.write_cached_page(3, 2024, "line one\nline two")
	expect.equality(api.read_cached_page(3, 2024), "line one\nline two")
	expect.equality(api.read_cached_page(9, 2015), nil)
end

T["Challenge Data"]["parsing verdicts"] = function ()
	local correct = api.parse_verdict(
		[[<article><p>Your answer <code>42</code> is correct! Also, the second half is ready! Please <a href="/2025/day/1#part2">refresh</a> this page to see it!</p></article>]]
	)
	expect.equality(correct.status, "correct")
	expect.equality(correct.unlock, true)

	local wrong = api.parse_verdict("<article><p>Your answer <code>42</code> is incorrect.</p></article>")
	expect.equality(wrong.status, "wrong")
	expect.equality(wrong.unlock, false)

	local limited = api.parse_verdict(
		[[<article><p>To prevent overloading the server, you can only submit one answer every 5 minutes; you have to wait.</p></article>]]
	)
	expect.equality(limited.status, "rate_limited")
end

T["Challenge Data"]["submitting answers"] = function ()
	api.set_session "Fake Cookie"

	mock_response_body = "<article><p>Your answer <code>6969</code> is correct!</p></article>"
	local verdict = api.submit_answer(1, 2025, "6969", 1)
	expect.equality(last_request.url, "https://adventofcode.com/2025/day/1/answer")
	expect.equality(last_request.opts.body, "level=1&answer=6969")
	expect.equality(last_request.opts.headers["Content-Type"], "application/x-www-form-urlencoded")
	expect.equality(verdict.status, "correct")

	mock_response_body = "<article><p>Your answer <code>8008135</code> is incorrect.</p></article>"
	verdict = api.submit_answer(7, 2020, "8008135", 2)
	expect.equality(last_request.opts.headers["Content-Type"], "application/x-www-form-urlencoded")
	expect.equality(last_request.url, "https://adventofcode.com/2020/day/7/answer")
	expect.equality(last_request.opts.body, "level=2&answer=8008135")
	expect.equality(verdict.status, "wrong")
end

return T
