local eq = MiniTest.expect.equality

local render = require "aoc.render"

local T = MiniTest.new_set()

T["decodes entities"] = function ()
	eq(render.decode_entities("&amp; &#60; &#126;"), "& < ~")
	eq(render.decode_entities("&foo;"), "&foo;")
end

T["extracts articles and the page title"] = function ()
	local page = [[
<html><body>
<h2><span class="spectrum">Day 1</span>: The Half-Witted Sleigh</h2>
<article class="day-desc">
<p>First article.</p>
</article>
<article class="day-desc">
<p>Second article.</p>
</article>
</body></html>]]

	eq(#render.extract_articles(page), 2)
	eq(render.extract_title(page), "Day 1: The Half-Witted Sleigh")
end

T["converts an article to markdown"] = function ()
	local article = [[
<h2>--- Part Two ---</h2>
<p>Now <em>with</em> <code>code</code> and an <a href="https://adventofcode.com/2024/day/1">anchor</a>.</p>
<pre>  /\
 *  &amp; 126
/   &#60;</pre>
<ul><li>one</li><li>&amp; two</li></ul>]]

	eq(render.to_markdown(article), {
		"## --- Part Two ---",
		"",
		"Now *with* `code` and an [anchor](https://adventofcode.com/2024/day/1).",
		"",
		"```",
		"  /\\",
		" *  & 126",
		"/   <",
		"```",
		"",
		"- one",
		"- & two",
	})
end

T["drawn diagrams are kept verbatim inside fenced blocks"] = function ()
	local article = [[<pre>    +---+
    |   |   2
    |   |
    +---+</pre>]]

	eq(render.to_markdown(article), {
		"```",
		"    +---+",
		"    |   |   2",
		"    |   |",
		"    +---+",
		"```",
	})
end

T["plain text is used for verdict messages"] = function ()
	eq(
		render.to_text("<article><p>Your answer <code>42</code> is correct!</p></article>"),
		"Your answer 42 is correct!"
	)
end

return T
