# OpenComputer

An autonomous macOS agent that controls your computer using AI. It reads the accessibility tree of any application, sends the UI state to GPT, and executes actions — clicks, keystrokes, scrolls, app launches — in a continuous observe-think-act loop until your task is complete.

Think of it as a hands-free co-pilot for your Mac: tell it what to do in plain English, then watch it work.

## Features

- **Natural language control** — describe any task ("Open Safari and search for the weather", "Rename these files", "Fill out this form") and the agent figures out the steps
- **Accessibility-tree vision** — reads the live UI of the frontmost application via macOS Accessibility APIs (AXUIElement), capturing every button, text field, menu, and label with its position, role, value, and enabled state
- **Full input simulation** — clicks, double-clicks, typing, keyboard shortcuts (including modifier combos), and scrolling via CGEvent
- **App launching** — can open any installed application by bundle identifier or name
- **Live status overlay** — a floating HUD in the bottom-right corner shows the current step number, what the agent is thinking, and a reminder to press Space to stop
- **Menu bar app** — runs as an LSUIElement (no Dock icon), lives entirely in the menu bar with a status indicator that changes between idle and running states
- **Global hotkey** — Cmd+Shift+Space toggles the input panel from anywhere
- **Instant stop** — press Space at any time while the agent is running to halt it immediately
- **Multi-step task handling** — the agent tracks progress across multi-part tasks, re-reading the original instruction after each action to ensure all parts are completed before finishing
- **Up to 50 steps per task** — configurable max step limit prevents runaway loops

## Requirements

- **macOS 13** (Ventura) or later
- **Swift 5.9+** with CommandLineTools (Xcode IDE not required)
- **OpenAI API key** with access to GPT-5 (or compatible model)
- **Accessibility permission** granted to the app in System Settings

## Installation

### 1. Clone and build

```bash
git clone https://github.com/ashcastelinocs124/opencomputer.git
cd opencomputer
swift build
```

The project uses Swift Package Manager with no external dependencies — just the macOS system frameworks (AppKit, CoreGraphics, ApplicationServices).

### 2. Configure your API key

OpenComputer reads the API key from a `.env` file in its Application Support directory:

```bash
mkdir -p ~/Library/Application\ Support/OpenComputer
echo 'OPENAI_API_KEY=sk-your-key-here' > ~/Library/Application\ Support/OpenComputer/.env
```

The app will show a notification on launch if no key is found.

### 3. Grant Accessibility permission

OpenComputer needs Accessibility access to read UI elements and simulate input:

1. Open **System Settings** > **Privacy & Security** > **Accessibility**
2. Click the **+** button and add the OpenComputer binary (or Terminal, if running via `swift run`)
3. Toggle it **on**

If you skip this step, the app will prompt you automatically when you submit your first task.

### 4. Run

```bash
swift run OpenComputer
```

You'll see a computer icon appear in your menu bar — the agent is ready.

## Usage

### Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Open / close the input panel | **Cmd + Shift + Space** |
| Stop the running agent | **Space** |
| Quit | Menu bar > **Quit OpenComputer** |

### Giving a task

1. Press **Cmd+Shift+Space** — a floating HUD input panel appears titled *"OpenComputer — What should I do?"*
2. Type your task in natural language and press **Enter**
3. The agent begins its loop:
   - **Observe:** reads all UI elements in the frontmost app (roles, labels, values, positions)
   - **Think:** sends the UI state + task to GPT, which returns a single JSON action with its reasoning
   - **Act:** executes the action (click, type, scroll, key combo, or app launch)
   - **Repeat:** waits 500ms for the UI to settle, reads the updated state, and loops
4. The agent continues until it declares the task `done`, encounters an `error`, reaches the 50-step limit, or you press **Space** to stop
5. A macOS notification is sent when the task finishes or fails

### Example tasks

- "Open Safari, go to google.com, and search for 'best coffee shops near me'"
- "Open System Settings and turn on Dark Mode"
- "Switch to Finder and create a new folder called 'Projects' on the Desktop"
- "Open Notes, create a new note, and type 'Meeting agenda for Monday'"

## Architecture

```
┌──────────────────────────────────────────────────────────┐
│                      AppDelegate                         │
│  Wires together all components, handles lifecycle        │
├──────────────┬───────────────┬───────────────────────────┤
│ HotkeyManager│  InputPanel   │     MenuBarManager        │
│ (Cmd+Shift+  │ (floating HUD │  (status bar icon,        │
│  Space)      │  text input)  │   idle/running state)     │
└──────┬───────┴───────┬───────┴───────────┬───────────────┘
       │               │                   │
       ▼               ▼                   │
┌─────────────────────────────────────┐    │
│            AgentLoop                │    │
│  Observe → Think → Act → Repeat    │    │
│  Max 50 steps, stoppable           │    │
├─────────────────────────────────────┤    │
│ AccessibilityTreeReader             │    │
│  Profile-guided AXUIElement walk.   │    │
│  Skips wrapper nodes, goes deep on  │    │
│  content branches, shallow on menus │    │
│  Per-app profiles cached to disk    │    │
├─────────────────────────────────────┤    │
│ OpenAIService                       │    │
│  Sends messages to GPT-5 via        │    │
│  OpenAI chat completions API        │    │
│  Returns JSON action + reasoning    │    │
├─────────────────────────────────────┤    │
│ AgentAction (parser)                │    │
│  Parses JSON into typed action:     │    │
│  click, doubleClick, type, keyCombo,│    │
│  scroll, openApp, done, error       │    │
├─────────────────────────────────────┤    │
│ ActionExecutor                      │    │
│  Simulates input via CGEvent:       │    │
│  mouse clicks, keyboard input,     │    │
│  scroll wheels, app launches        │    │
├─────────────────────────────────────┤    │
│ StatusOverlay                       │◄───┘
│  Floating HUD showing current       │
│  step, agent thought, stop hint     │
└─────────────────────────────────────┘
```

### Project structure

```
opencomputer/
├── Package.swift                          # SPM manifest (macOS 13+, Swift 5.9)
├── Resources/
│   └── Info.plist                         # LSUIElement = true (no Dock icon)
├── Sources/OpenComputer/
│   ├── main.swift                         # AppDelegate, wires all components
│   ├── AgentLoop.swift                    # Core observe-think-act loop
│   ├── AgentAction.swift                  # Action types + JSON parser
│   ├── AgentPrompt.swift                  # System & user prompts for GPT
│   ├── AccessibilityTreeReader.swift      # AXUIElement tree walker
│   ├── AccessibilityChecker.swift         # Checks/prompts for AX permission
│   ├── ActionExecutor.swift               # CGEvent-based input simulation
│   ├── OpenAIService.swift                # OpenAI HTTP API client
│   ├── UIElement.swift                    # UI element model + serialization
│   ├── Config.swift                       # API key loader, constants
│   ├── InputPanel.swift                   # Floating text input HUD
│   ├── StatusOverlay.swift                # Floating status display
│   ├── MenuBarManager.swift               # Menu bar icon + menu
│   ├── HotkeyManager.swift                # Global Cmd+Shift+Space listener
│   ├── SpacebarMonitor.swift              # Space-to-stop monitor
│   └── NotificationManager.swift          # macOS notification delivery
└── scripts/
    └── bundle.sh                          # Bundle into .app
```

## Configuration

| Setting | Location | Default |
|---|---|---|
| API key | `~/Library/Application Support/OpenComputer/.env` | None (required) |
| Max tokens per response | `Config.swift` | 2048 |
| API timeout | `Config.swift` | 60 seconds |
| Max steps per task | `AgentLoop.swift` | 50 |
| Tree walk depth | `AppProfile` / `AccessibilityTreeReader.swift` | Adaptive: 2-10 per branch |
| Max UI elements | `AccessibilityTreeReader.swift` | 300 (guided), 200 (fallback) |
| Mapping model | `Config.swift` | `gpt-4o-mini` |
| Profile cache | `~/Library/Application Support/OpenComputer/profiles/` | Per bundle ID |
| GPT model | `OpenAIService.swift` | `gpt-5` |

## Supported actions

The agent can perform these actions, one per step:

| Action | Description | Parameters |
|---|---|---|
| `click` | Single click on a UI element | `element_index` |
| `doubleClick` | Double click on a UI element | `element_index` |
| `type` | Type a string of text character by character | `text` |
| `keyCombo` | Press a keyboard shortcut | `keys` (e.g. `["command", "c"]`) |
| `scroll` | Scroll up or down | `direction`, `amount` |
| `openApp` | Launch an application | `app_name` |
| `done` | Declare task complete | `summary` |
| `error` | Report inability to proceed | `summary` |

## How the AI sees your screen

Each step, the agent serializes the frontmost app's accessibility tree into a compact text format that GPT can reason about:

```
[0] Button "Submit" center=(640,400) enabled
[1] TextField "Search" value="hello" center=(320,50) enabled
[2] StaticText "Welcome back" center=(400,200) enabled
[3] CheckBox "Remember me" center=(350,450) disabled
```

Each element includes its index (used to target actions), role, label, current value, center coordinates, and enabled state. The agent uses element indices — never raw coordinates — to target interactions.

## Building a standalone .app

To create a bundled macOS application:

```bash
./scripts/bundle.sh
```

This produces an `.app` bundle you can drag into `/Applications`.

## License

MIT
