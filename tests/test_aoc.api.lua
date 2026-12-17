local api
local T = MiniTest.new_set {
	hooks = {
		pre_case = function ()
			package.loaded["aoc.api"] = nil
			api = require "aoc.api"
			api._session_file = "session.txt"
			api._pages_dir = "pages"
			api._stars_file = "stars.json"
		end,
		post_case = function ()
			vim.fn.delete(api._session_file)
			vim.fn.delete(api._pages_dir, "rf")
			vim.fn.delete(api._stars_file)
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
		local response = {
			body = mock_response_body,
		}
		if opts.cb then
			opts.cb(response)
		end
		return response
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
	api.open_challenge_info(2025, 1)
end

T["Challenge Data"]["getting challenge input"] = function ()
	api.set_session "Fake Cookie"
	local challenge_input = api.get_challenge_input(2025, 1)
	expect.equality(last_request.url, "https://adventofcode.com/2025/day/1/input")
	expect.equality(last_request.opts.headers.Cookie, "session=Fake Cookie")
	expect.equality(challenge_input, "This is a fake response")
end

T["Challenge Data"]["getting the challenge page"] = function ()
	api.set_session "Fake Cookie"

	api.get_challenge_page(2025, 1)
	expect.equality(last_request.url, "https://adventofcode.com/2025/day/1")
	expect.equality(last_request.opts.headers.Cookie, "session=Fake Cookie")

	-- falls back to the cached copy when the request fails
	api.write_cached_page(2025, 1, "cached html")
	mock_get_fails = true
	expect.equality(api.get_challenge_page(2025, 1), "cached html")
end

T["Challenge Data"]["the page cache round trips"] = function ()
	api.write_cached_page(2024, 3, "line one\nline two")
	expect.equality(api.read_cached_page(2024, 3), "line one\nline two")
	expect.equality(api.read_cached_page(2015, 9), nil)
end

T["Challenge Data"]["the cookie gets the session name on it"] = function ()
	api.set_session "Fake Cookie"
	api.get_challenge_input(2025, 1)
	expect.equality(last_request.opts.headers.Cookie, "session=Fake Cookie")

	-- a value that already names the cookie is left as it is
	api.set_session "session=Fake Cookie"
	api.get_challenge_input(2025, 1)
	expect.equality(last_request.opts.headers.Cookie, "session=Fake Cookie")
end

T["Challenge Data"]["parsing stars from a calendar page"] = function ()
	local html = [[
<a aria-label="Day 1, two stars" href="/2024/day/1" class="calendar-day1 calendar-verycomplete">art</a>
<a aria-label="Day 2, one star" href="/2024/day/2" class="calendar-day2 calendar-complete">art</a>
<a aria-label="Day 3" href="/2024/day/3" class="calendar-day3"><span class="calendar-mark-complete">*</span><span class="calendar-mark-verycomplete">*</span></a>
]]
	expect.equality(api.parse_stars(html), { ["1"] = 2, ["2"] = 1 })

	-- the classes are what an account page marks a solved day with
	expect.equality(
		api.parse_stars('<a aria-label="Day 4" href="/2024/day/4" class="calendar-day4 calendar-verycomplete">art</a>'),
		{ ["4"] = 2 }
	)

	-- a logged out page has the decorative marks and nothing else
	expect.equality(
		api.parse_stars('<a aria-label="Day 5" href="/2024/day/5"><span class="calendar-mark-complete">*</span></a>'),
		{}
	)
end

T["Challenge Data"]["the star cache round trips"] = function ()
	expect.equality(api.get_star_cache(), {})

	api.write_star_cache(2024, { ["1"] = 2 })
	expect.equality(api.get_star_cache()["2024"].days, { ["1"] = 2 })

	-- a corrupt cache is an empty table
	vim.fn.writefile({ "{ not json" }, api._stars_file)
	expect.equality(api.get_star_cache(), {})
end

T["Challenge Data"]["a page that is not for an account caches nothing"] = function ()
	expect.equality(api.is_account_page('<div class="user">someone</div>'), true)
	expect.equality(api.is_account_page('<h1 class="title-event">2015</h1>'), false)

	api.set_session "Fake Cookie"
	mock_response_body = '<a aria-label="Day 1" href="/2015/day/1"><span class="calendar-mark-complete">*</span></a>'
	expect.equality(api.fetch_stars(2015), nil)
	expect.equality(api.get_star_cache(), {})
end

T["Challenge Data"]["fetching stars caches what the page says"] = function ()
	api.set_session "Fake Cookie"

	mock_response_body = '<div class="user">someone</div><a aria-label="Day 1, one star" href="/2015/day/1" class="calendar-day1 calendar-complete">art</a>'
	local days = api.fetch_stars(2015)
	expect.equality(last_request.url, "https://adventofcode.com/2015")
	expect.equality(last_request.opts.headers.Cookie, "session=Fake Cookie")
	expect.equality(days, { ["1"] = 1 })
	expect.equality(api.get_star_cache()["2015"].days, { ["1"] = 1 })

	-- a failed request caches nothing and returns nothing
	mock_get_fails = true
	expect.equality(api.fetch_stars(2015), nil)

	-- nothing is requested without a session
	vim.fn.delete(api._session_file)
	expect.equality(api.fetch_stars(2015), nil)
end

T["Challenge Data"]["async star requests use the callback"] = function ()
	api.set_session "Fake Cookie"
	mock_response_body =
		'<div class="user">someone</div><a aria-label="Day 2, two stars" href="/2024/day/2" class="calendar-day2 calendar-verycomplete">art</a>'

	local got
	expect.equality(api.fetch_stars(2024, function (days)
		got = days
	end), nil)

	expect.equality(last_request.url, "https://adventofcode.com/2024")
	expect.equality(got, { ["2"] = 2 })
end

T["Challenge Data"]["parsing verdicts"] = function ()
	local correct = api.parse_verdict(
		[[<article><p>That's the right answer!  Also, the second half is ready! Please <a href="/2025/day/1#part2">refresh</a> this page to see it!</p></article>]]
	)
	expect.equality(correct.status, "correct")
	expect.equality(correct.unlock, true)

	-- a wrong answer asks for a wait too, so it must not read as the rate limit
	local wrong = api.parse_verdict(
		[[<article><p>That's not the right answer.  If you're stuck, make sure you're using the full input data; there are also some general tips on the <a href="/2015/about">about page</a>.  Please wait one minute before trying again. <a href="/2015/day/1">[Return to Day 1]</a></p></article>]]
	)
	expect.equality(wrong.status, "wrong")
	expect.equality(wrong.unlock, false)

	local complete = api.parse_verdict(
		[[<article><p>You don't seem to be solving the right level.  Did you already complete it? <a href="/2015/day/1">[Return to Day 1]</a></p></article>]]
	)
	expect.equality(complete.status, "already_complete")

	local limited = api.parse_verdict(
		[[<article><p>You gave an answer too recently; you have to wait after submitting an answer before trying again.  You have 54s left to wait. <a href="/2015/day/1">[Return to Day 1]</a></p></article>]]
	)
	expect.equality(limited.status, "rate_limited")

	-- wording that matches none of the phrases is still a wrong answer
	expect.equality(api.parse_verdict("<article><p>Something went wrong.</p></article>").status, "wrong")
end

T["Challenge Data"]["submitting answers"] = function ()
	api.set_session "Fake Cookie"

	mock_response_body = [[<article><p>That's the right answer!  You have earned one star on this day.</p></article>]]
	local verdict = api.submit_answer(2025, 1, 1, "6969")
	expect.equality(last_request.url, "https://adventofcode.com/2025/day/1/answer")
	expect.equality(last_request.opts.body, "level=1&answer=6969")
	expect.equality(last_request.opts.headers["Content-Type"], "application/x-www-form-urlencoded")
	expect.equality(verdict.status, "correct")

	mock_response_body = [[<article><p>That's not the right answer; your answer is too high.</p></article>]]
	verdict = api.submit_answer(2020, 7, 2, "8008135")
	expect.equality(last_request.opts.headers["Content-Type"], "application/x-www-form-urlencoded")
	expect.equality(last_request.url, "https://adventofcode.com/2020/day/7/answer")
	expect.equality(last_request.opts.body, "level=2&answer=8008135")
	expect.equality(verdict.status, "wrong")

	-- a level that is already complete is not judged, so its answer is not a wrong one
	mock_response_body = [[<article><p>You don't seem to be solving the right level.  Did you already complete it?</p></article>]]
	verdict = api.submit_answer(2015, 1, 1, "177")
	expect.equality(verdict.status, "already_complete")
end

return T
