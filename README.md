# Windows Optimization Team

Three Codex agents review Windows settings to balance everyday responsiveness,
battery life and stability. The review starts with a read-only PowerShell check.
The team recommends at most one reversible experiment at a time. You decide
whether to try it.

## Run a review

1. Clone this repository or download and extract the ZIP on your Windows PC.
2. Open the folder containing `AGENTS.md` in a local Codex client with subagent
   support. Keep the `.codex` folder in place.
3. Start a new chat and send the following request.

> Run the Windows team. Use all three agents to review this PC. Balance
> responsiveness, battery life and stability. Leave all settings unchanged.

If you notice a specific problem, describe what you were doing and whether
the PC was plugged in. For cloud sessions or restricted script execution,
follow the [manual instructions](START-HERE.txt). Leave the execution policy
unchanged.

## How the review works

The [coordinator](AGENTS.md) asks two specialists to review the same evidence
in parallel. A third checks their recommendations before you see a proposed
change.

| Specialist | Review |
| --- | --- |
| [Performance](.codex/agents/performance.toml) | Startup, CPU load, memory and available disk space |
| [Power and display](.codex/agents/power_display.toml) | Power mode, battery runtime and refresh rate |
| [Reliability](.codex/agents/reliability.toml) | Storage health, system events, risks and rollback |

## Privacy and limits

[Check-Windows.ps1](Check-Windows.ps1) prints a local summary. It does not
upload data, install software or change Windows settings. When you run the
check through Codex, the output becomes part of the session. Keep personal
diagnostics out of Git commits and issues.

The team checks the actual PC model before tailoring advice to the ASUS
Vivobook S 14 OLED M5406WA. A short sample can miss intermittent problems.
If a drive disappears or files are at risk, protect your data before testing.
