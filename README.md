# Advent Of Code in Neovim

A convenient plugin for working on your advent of code solutions in neovim.

Includes features like:
 - Viewing puzzle descriptions in the editor as saved markdown files
 - Automatically downloading puzzle inputs
 - A spec for you to test your solutions within neovim, with answers submitted and verdicts shown in a results buffer
 - A menu for picking which year and day to work on (`:Aoc` with no arguments), showing `★` counts from your Advent of Code account
 - Staying inside neovim; the browser is only an explicit fallback with `gx` from the puzzle buffer

Each day keeps all of its files in its own folder in the current directory, for example:

```
2026/day01/
├── puzzle.md
└── input.txt
```

`inputs_dir` is optional. When it is set the year folders are created under it instead, otherwise they go straight into the current directory.

The puzzle file is only rewritten when the page on the server has changed, so notes you add to it survive `:Aoc` runs. A puzzle buffer that is showing the file is reloaded with it, unless you have unsaved changes in it.

Part two only appears on a challenge page once part one is done, so `:AocTest` fetches the page again when part one comes back correct or already complete and updates `puzzle.md` from it.

Star counts come from each year's calendar page, one request per year, cached in `stars.json` in the plugin's data directory. `:Aoc` requests a year the first time it is opened and refreshes it at most once an hour, so the counts shown are current. A year that cannot be requested keeps what was cached, and until a page has been fetched the answers this plugin submitted are used instead.

## Commands

Arguments are always the year first, then the day, and a missing argument falls back to today's date:

```
:Aoc 2024          # today's day of 2024
:Aoc 2024 3        # day 3 of 2024
:AocTest 2024 3    # run the solution for day 3 of 2024 and submit the answers
```

Parts come last. `:AocTest` runs part 1 then part 2, so a config command that uses `{year}`, `{day}`, `{level}` in that order matches it, and a `callback` receives the same values in that order:

```lua
return {
  callback = function (year, day, level, input)
    -- return the answer as a string, or nil to skip submitting this part
  end,
}
```

## How to set up
Advent of Code uses OAuth for user authentication. In order to communicate with the API for data that's
specific to you, the plugin needs a cookie to authenticate. To set this up you must:
 1. Log into AOC in your web browser
 2. Run `:AocLogin` to give the plugin your cookie 
 3. Find the cookie and copy it into the field
 4. Work on from there!
