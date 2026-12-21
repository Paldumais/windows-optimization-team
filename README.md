# Windows Optimization Team

Ask Codex for a Windows review that remembers previous work. The team weighs
responsiveness, battery life and stability. It can decide to keep the current
setup, ask for one missing measurement, pause for safety or suggest one
reversible Windows setting to test. **You make any settings changes yourself.**

## Start in the Windows app

1. Clone this repository or extract the ZIP to a private, local folder on
   your PC. Use the same folder for later reviews. Review the files before
   trusting the project.
2. In Codex press **Ctrl + O** and open the folder containing `AGENTS.md`.
   Use **Windows native** with normal sandbox protections and **Ask for
   approval**. Restart Codex after adding or updating project rules.
3. Start a local chat in that folder and send this request.

> Run the Windows team. Reuse previous work, decide the safest next step, and
> save the result. Balance responsiveness, battery life and stability.

For a specific issue, add what you were doing and whether the computer was
plugged in. If files are at risk or a drive disappears, protect your data
first and avoid further testing.

## Continue in a later chat

| What you want | What to say |
| --- | --- |
| Check for dead ends | Show the known bad and verified good results for this issue. |
| View past decisions | Show my Windows team history without scanning. |
| Resume a review | Continue the last review. Skip completed work. |
| Report a trial | I tried the suggested setting. It made scrolling worse, so I restored the old value. Record that outcome. |
| Measure a new problem | I have a new slowdown on battery. Take a fresh baseline. |

The [coordinator](AGENTS.md) runs the [local review](Review-Windows.ps1).
It checks Windows build, boot time, power source, plan, reported refresh rate,
storage health and selected seven-day event counts. If the context, focus,
workload and reported power mode still match, it can reuse a review for up to
**60 minutes**. A cache hit skips the longer sampling and any completed agent
analysis. History lookup alone runs no Windows diagnostics. A new symptom or
a change the checks cannot see calls for a fresh review.

For a pending review [performance](.codex/agents/performance.toml) and
[power and display](.codex/agents/power_display.toml) analyze the same
evidence. [Reliability](.codex/agents/reliability.toml) can veto a trial.
The coordinator saves the decision before presenting it. The standalone
runner collects evidence and enforces safety checks. Agent reasoning requires
a Codex chat.

## How the team remembers previous work

The runner keeps four local files under `.windows-team/` in your project.
Git ignores this folder. The data is plain text, so keep the checkout private,
outside cloud sync and specific to one PC. Use the same folder across chats.

| File | What it contains |
| --- | --- |
| `attempts.jsonl` | An append-only record of deliberate evidence requests, trial plans and outcomes, linked by review ID. |
| `known-bad.md` | Trials reported as worse or ineffective. The team checks these first. |
| `known-good.md` | Improvements that met their predeclared test and had no reported regression. |
| `reviews.json` | The last 30 ordinary reviews, all three possible trial records and an exact copy of the attempt lines for recovery. |

The two Markdown files are generated summaries. The team reads the same
validated results through `-History`. Editing a summary cannot alter the
evidence or authorize a new change. Edits are replaced on the next sync.
The runner also uses a lock file and temporary files during saves.

### One change per attempt

The team saves a plan with one change, a metric, a comparison method, a
success rule and an undo step before asking you to try anything. For
startup, measure seconds until the same app is usable. For power or display,
use battery percentage points per hour or select watts in advance. One
setting at a time keeps the cause of any improvement clear.

For a verified improvement, collect two baseline readings and two trial
readings in comparable conditions. Both trial readings must be lower than
both baselines. Confirm that only one setting changed and nothing else got
worse. A single improvement stays provisional. Skipping a trial, reversing
it or reporting inconclusive evidence creates no positive or negative lesson.
If several settings changed together, report the result as inconclusive.

### When the team stops

- Only one trial can be open. Each of the three setting changes can be
  proposed once per journal. The startup trial covers the entire category
  because the tool does not store app names.
- Five deliberate attempts per focus trigger human review. Each new trial
  plan or explicit request for a measurement counts once. A repeated request
  for the same finding in the same focus is blocked. Scans, automatic safety
  holds, history reads and outcome reports cost no attempts. Refreshing or
  starting another chat cannot reset this limit.
- Destructive changes are outside the team's scope. The team stops and asks
  for human review immediately if a proposed action risks data or security.

### Updates and recovery

On first use, including a history lookup, the runner saves existing trials
as legacy evidence. It never invents a verification plan for an old
improvement. A local lock serializes writes.
The runner commits the journal first and then appends the exact new lines.
After an interruption, ask for history to finish a missing append. A partial
line or conflicting log stops the review. Preserve the folder for inspection
instead of deleting or manually repairing the evidence.

Append-only describes how the runner writes. Anyone with local write access
could still edit both files. Keep private backups if the history matters.
Do not upload this folder. The summary returned to Codex becomes part of
the conversation. The collector omits full logs, usernames and serials.

## Safety boundaries

- No administrator session, Registry Editor, registry writes, downloaded
  code, execution-policy changes or automatic Windows changes. The
  [collector](Check-Windows.ps1) reads three Windows version fields from
  one fixed registry key. Nothing installs or runs in the background.
- The runner accepts fixed operations and typed values. It verifies the
  collector's file hash before use, rejects linked journal paths, serializes
  writes and stops on invalid history. The hash detects mismatched scripts.
  Obtain both files from a trusted copy of the project.
- Storage warnings and selected hardware or crash events pause testing.
  Missing health information triggers an evidence request. Counts alone
  cannot diagnose a fault. The Windows power plan and Power mode are separate.
- [Codex rules](.codex/rules/windows-safety.rules) block matching command
  prefixes for out-of-sandbox requests in trusted projects. These experimental
  rules cannot cover every alias, path or shell wrapper, or control programs
  you run outside Codex. Keep the Windows sandbox and normal permissions.
- For blocked scripts, an inaccessible journal, or a cloud session, follow
  the [policy check and manual checklist](START-HERE.txt). Leave security
  settings in place.

## Tests

Run the following in a normal PowerShell session on a development machine
where script execution is already permitted. Tests use simulated data and a
temporary project copy. They do not inspect the live Windows installation.

```powershell
powershell.exe -NoProfile -NonInteractive -File .\tests\Review.Tests.ps1
```

The [MIT license](LICENSE) applies.
