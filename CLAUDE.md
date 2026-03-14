# OpenComputer

An autonomous macOS agent that reads the accessibility tree, sends UI state to GPT-4o, and executes actions (clicks, keystrokes, app launches) in a loop until the user's task is complete.

## Stack

- Swift (SPM, no Xcode IDE — only CommandLineTools installed)
- macOS 13+
- GPT-4o via OpenAI HTTP API
- AppKit (menu bar, floating panels, NSEvent monitors)
- macOS Accessibility API (AXUIElement)
- CGEvent (mouse, keyboard, scroll simulation)

## Project Layout

```
opencomputer/
  Sources/OpenComputer/       <- app-level Swift files (AppKit, system APIs)
  Sources/OpenComputerLib/    <- testable pure-logic (models, serialization, prompts)
  Tests/OpenComputerTests/    <- unit tests against OpenComputerLib
  Resources/                  <- Info.plist
  docs/plans/                 <- design & implementation plans
  Package.swift
```

## Key Conventions

- API key loaded from `~/Library/Application Support/OpenComputer/.env` (OPENAI_API_KEY=...)
- App runs as LSUIElement (no Dock icon, menu bar only)
- Build: `swift build` from project root
- Test: `swift test` from project root
- Library target (`OpenComputerLib`) holds all testable code (models, serialization, prompts)
- Executable target (`OpenComputer`) holds AppKit/system-dependent code

## Learnings

This project maintains a `learnings.md` file at the project root. Add entries whenever you:
- Fix a non-obvious bug (include root cause)
- Discover a library/API gotcha or version-specific quirk
- Make an architectural decision worth remembering
- Find a useful command, config, or file path that wasn't obvious

## Memory

This project maintains a `memory.md` file at the project root. Use it to store persistent context that should survive across sessions.
