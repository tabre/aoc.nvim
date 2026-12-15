---Converts Advent of Code challenge pages into markdown lines.
local M = {}

local ENTITIES = {
	amp = "&",
	lt = "<",
	gt = ">",
	quot = '"',
	apos = "'",
	nbsp = " ",
}

---Decodes HTML entities (&amp; and &#126;) in a string.
---@param text string
---@return string
function M.decode_entities (text)
	return (text:gsub("&(#?)(%w+);", function (hash, name)
		if hash == "#" then
			local code = tonumber(name)
			if code then
				return vim.fn.nr2char(code)
			end
		else
			local entity = ENTITIES[name]
			if entity then
				return entity
			end
		end
		-- unknown entities keep their original text
		return nil
	end))
end

---Plain text of an HTML fragment (entities decoded, tags stripped).
---@param html string
---@return string
function M.to_text (html)
	local text = M.decode_entities(html):gsub("<[^>]*>", " ")
	text = text:gsub("%s+", " ")
	return (text:match("^%s*(.-)%s*$"))
end

---Converts inline HTML (code, em, links) inside block text to markdown.
---@param text string
---@return string
local function inline_to_md (text)
	text = M.decode_entities(text)
	text = text:gsub("<code>(.-)</code>", function (inner)
		return "`" .. inner .. "`"
	end)
	text = text:gsub("<em>(.-)</em>", function (inner)
		return "*" .. inner .. "*"
	end)
	text = text:gsub('<a href="([^"]+)">(.-)</a>', function (url, label)
		return string.format("[%s](%s)", label, url)
	end)
	-- any tags left over are not part of the markdown
	return (text:gsub("<[^>]*>", ""))
end

---Finds the challenge articles (one per part) in a challenge page.
---@param html string the full page HTML
---@return string[]
function M.extract_articles (html)
	local articles = {}
	for article in html:gmatch('<article class="day%-desc">(.-)</article>') do
		table.insert(articles, article)
	end
	return articles
end

---The day title from the first h2 of a challenge page, if present.
---@param html string the full page HTML
---@return string?
function M.extract_title (html)
	local title = html:match("<h2>(.-)</h2>")
	if title then
		return inline_to_md(title)
	end
end

---Converts an article's HTML into markdown lines.
---@param html string the inner HTML of a single `<article class="day-desc">`
---@return string[]
function M.to_markdown (html)
	local blocks = {}

	for tag, content in html:gmatch("<(%w+)[^>]*>(.-)</%1>") do
		if tag == "h2" then
			table.insert(blocks, { "## " .. inline_to_md(content) })
		elseif tag == "p" then
			table.insert(blocks, { inline_to_md(content) })
		elseif tag == "pre" then
			-- fenced blocks are kept verbatim so drawn diagrams survive the conversion
			local fenced = { "```" }
			for _, line in ipairs(vim.split(M.decode_entities(content), "\n")) do
				table.insert(fenced, line)
			end
			table.insert(fenced, "```")
			table.insert(blocks, fenced)
		elseif tag == "ul" then
			local items = {}
			for li in content:gmatch("<li>(.-)</li>") do
				table.insert(items, "- " .. inline_to_md(li))
			end
			if #items > 0 then
				table.insert(blocks, items)
			end
		end
	end

	local lines = {}
	for i, block in ipairs(blocks) do
		if i > 1 then
			table.insert(lines, "")
		end
		for _, line in ipairs(block) do
			table.insert(lines, line)
		end
	end

	return lines
end

return M
