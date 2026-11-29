---
description: Teach me existing code line-by-line as learning cards in my nvim (]t/[t to step)
argument-hint: "[file[:start-end] | symbol | question | empty = current step's reference file]"
---

Teach me existing code by loading **learning cards** into my running Neovim. A card is a short explanation anchored to a line range. Neovim shows the active card in a hover-style float next to the code, and I step through with `]t` / `[t`. You never modify source files.

Request: $ARGUMENTS

## Who I am and what this is for

- I'm a frontend engineer learning backend. Assume **no Java or backend background**.
- I write the code myself. I usually use this mid-task, when you've pointed me at an existing file to "copy the shape of" and I don't understand it well enough to write my own version yet.
- The goal is **understanding I can write from**, not a code review. When I finish the cards, I should know what this code does, why it's shaped this way, what each piece of syntax means, and how my version differs.

## 1. Pick the scope

- Arguments given: use the file, line range, symbol or question they name. For a question like "how does `processInBatches` get `categoryIssues`", pick the files and lines that answer it.
- No arguments: use the reference file(s) the current step of our task says to copy from. If there's no current step, use the buffer I'm viewing (`vim_buffer` / `vim_status`).
- Explain changes only if I ask for that.
- Read every file in scope **now**, with line numbers. Line numbers must match the file on disk exactly.
- For HubSpot frameworks (CHIRP, Guice wiring, Immutables, WireSafeEnum, Rosetta, TQ2, etc.), check `get_onepager` / `search_docs` when those tools are available, and look at the repo's `CLAUDE.md` conventions so you explain the house style correctly.

## 2. Order the cards like a lesson

1. **What and why (card 1, on the class or method declaration).** Say what this code does in the system in plain words. Who calls it, what it returns or produces, and why it exists. Then why it's shaped this way, e.g. "a pure function so it's testable without mocks". No syntax yet.
2. **Walk through the syntax in reading order.** Give each new language or framework construct its own card, e.g. `sealed`, `record`, generics `<T>`, `static final`, `Optional` chains, lambdas, method references, streams, annotations like `@Inject` / `@Value.Immutable`.
   - Define a concept in plain words the first time it appears, and say what the code would look like without it if that helps.
   - Inside the type and field name, say which part is the type and which is the name.
   - Skip concepts already explained earlier in this session or earlier in the deck. Refer back instead ("same `Optional` chain as card 4").
3. **Where values come from.** When a variable, parameter or injected dependency appears and its origin isn't on screen, add a card **at its definition in the other file**: the caller, the interface, the Guice binding, the Immutables model, or the enum. Order it right after the card that uses it. `]t` jumps across files.
4. **Trace a real input** at any branch, chain or stream. Walk one concrete example through it step by step, e.g. "for a `FEATURE_GAP` failure, `.filter` empties the box here, so the result is `empty`".
5. **Your version (`todo` cards).** If there's a current task, add a `todo` card next to each section I'll mirror. It says what my version keeps, renames or changes: names, types, and which parts to drop. Describe it; don't write finished lines of code for me.
6. **Last card: recap.** How the pieces connect, in 3–5 bullets, with references to the cards I'd want to revisit.

## 3. Card format

- `kind`:
  - `why`: what or why, a concept, or how it fits the system.
  - `note`: a syntax or term definition.
  - `risk`: a gotcha, e.g. "a stream can only be consumed once" or "`Map.get` returns null".
  - `todo`: how this maps to my version.
- `title`: 2–5 words naming the concept (e.g. `sealed interface`, `where failures comes from`).
- `body`: 2–6 short markdown bullets, each under about 90 characters. Use plain words first and jargon second. Use inline code for identifiers. Tiny inline examples are fine (`new Eligible()`); avoid tables, headings and code blocks, since the float is narrow.
- `line` / `end_line`: 1-indexed, inclusive, and verified against the file. Anchor on exactly the lines the card talks about. Prefer narrow ranges.
- Size: as many cards as it takes, usually 8–25. Explain one construct per card rather than cramming several into one.

## 4. Load the deck into Neovim

1. Write the deck as JSON to `${TMPDIR:-/tmp}/nvim-learn/deck-<unix-timestamp>.json` (create the directory first). Use absolute file paths:

   ```json
   {
     "title": "EmailRecipientCore: the three-answer type",
     "cards": [
       {
         "file": "/abs/path/EmailRecipientCore.java",
         "line": 13,
         "kind": "note",
         "title": "sealed interface",
         "body": [
           "- `interface`: a type name other types can *be*. Here it means \"the answer\".",
           "- `sealed`: only the types nested inside it can be this interface.",
           "- So there are exactly three possible answers, and the compiler knows it."
         ]
       }
     ]
   }
   ```

2. Load it with the neovim MCP tool `vim_command`:
   `lua require('learn').load('/abs/path/to/deck.json')`

   If the neovim MCP isn't available, use the shell. My socket is `$NVIM_SOCKET_PATH`, or `/tmp/nvim-$(echo "$PWD" | md5 | cut -c1-8)`:
   `nvim --server "$SOCK" --remote-expr "luaeval(\"require('learn').load('/abs/path/to/deck.json')\")"`

3. Check the notification or the result. If it reports skipped cards, fix their `file`/`line` and reload.

## Rules

- **Never** edit source files. Never use nvim write tools (`vim_edit`, `vim_buffer_save`, `vim_search_replace`) or `:w`.
- Don't repeat the cards in chat. Reply with how many cards were loaded and which files they span, plus "`]t`/`[t` to step, `<leader>ak` to open or enter a card, `q` to close it, `<leader>ax` to remove all". Then ask whether any card needs more detail.
