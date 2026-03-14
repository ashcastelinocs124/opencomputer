# OpenComputer

An autonomous macOS agent that reads the screen's accessibility tree, sends UI state to GPT, and executes actions (clicks, keystrokes, scrolls, app launches) in a loop until your task is complete.

## How It Works

1. Press **Cmd+Shift+Space** to open the input panel
2. Describe what you want done (e.g., "Open Safari and search for the weather")
3. OpenComputer reads the frontmost app's accessibility tree, sends it to GPT, and executes the returned action
4. The loop repeats — observe → think → act — until the task is done or you press **Space** to stop

## Requirements

- macOS 13+
- Swift 5.9+ (CommandLineTools)
- An OpenAI API key

## Setup

1. **Clone and build:**
   ```bash
   git clone https://github.com/ashcastelinocs124/opencomputer.git
   cd opencomputer
   swift build
   ```

2. **Add your API key:**
   ```bash
   mkdir -p ~/Library/Application\ Support/OpenComputer
   echo 'OPENAI_API_KEY=sk-...' > ~/Library/Application\ Support/OpenComputer/.env
   ```

3. **Grant Accessibility permission:**
   System Settings → Privacy & Security → Accessibility → enable OpenComputer

4. **Run:**
   ```bash
   swift run OpenComputer
   ```

## Usage

| Action | Shortcut |
|--------|----------|
| Open input panel | **Cmd+Shift+Space** |
| Stop the agent | **Space** (while agent is running) |
| Quit | Menu bar → Quit |

The agent runs as a menu bar app (no Dock icon). A status overlay shows the current step and what the agent is thinking.

## Architecture

```
User task → AgentLoop
              ├── AccessibilityTreeReader (reads UI state via AXUIElement)
              ├── OpenAIService (sends state to GPT, receives action JSON)
              ├── ActionExecutor (clicks, types, scrolls, launches apps)
              └── loops until done or max 50 steps
```

## License

MIT
