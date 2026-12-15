local expect = MiniTest.expect
local eq = expect.equality

local storage
local T = MiniTest.new_set {
	hooks = {
		pre_once = function ()
			package.loaded["aoc.storage"] = nil
		end,
		pre_case = function ()
			storage = require "aoc.storage"
			storage._answers_file = "answers.json"
		end,

		post_case = function ()
			vim.fn.delete(storage._answers_file)
		end,
	},
}

T["Storing an answer"] = function ()
	eq(storage.is_initialized(), false)
	eq(storage.get_answer(1, 2015, 1), nil)

	storage.set_answer(1, 2015, 1, "Fake Answer")
	eq(storage.is_initialized(), true)
	eq(storage.get_answer(1, 2015, 1), "Fake Answer")
end

T["unknown answers return nil"] = function ()
	storage.set_answer(1, 2015, 1, "Fake Answer")
	eq(storage.get_answer(1, 2015, 2), nil)
	eq(storage.get_answer(2, 2015, 1), nil)
	eq(storage.get_answer(1, 2016, 1), nil)
end

T["a corrupt answers.json is handled gracefully"] = function ()
	vim.fn.writefile({ "{ not json" }, storage._answers_file)
	eq(storage.get_answer(1, 2015, 1), nil)

	-- writing still works and replaces the corrupt file
	storage.set_answer(1, 2015, 1, "Fake Answer")
	eq(storage.get_answer(1, 2015, 1), "Fake Answer")
end

T["get_answers reads the file once"] = function ()
	eq(storage.get_answers(), {})

	storage.set_answer(1, 2015, 1, "Fake Answer")
	eq(storage.get_answers()["2015"]["1"]["1"], "Fake Answer")

	-- a missing or corrupt file is an empty table, not nil
	vim.fn.delete(storage._answers_file)
	eq(storage.get_answers(), {})

	vim.fn.writefile({ "{ not json" }, storage._answers_file)
	eq(storage.get_answers(), {})
end

return T
