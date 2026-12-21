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

## What gets saved

The runner writes `.windows-team/reviews.json` in the open project folder,
with a lock file and temporary files for safe replacement. The JSON includes
UTC timestamps, selected system measurements, decision and reason codes,
trial status and optional before/after numbers. It omits full event logs,
usernames, serials and chat transcripts. The applicable output becomes part
of the Codex conversation.

The journal retains 30 ordinary reviews plus one record for each of the
three supported trial types. A trial stays open until you report a result.
A closed or skipped trial type stays recorded and will not be proposed again
in that journal, even after a fresh scan. A startup trial covers the whole
category because the journal does not store app names.

The journal records one optional comparison per trial. Use seconds for startup
time and watts or battery percentage points per hour for power and display
trials. Describe any slowdown separately in chat. If a unit is rejected, the
trial stays open so you can correct it without another scan. Existing records
remain readable.

**Keep the folder private and specific to this PC.** The journal is plain
text and ignored by Git. Use a local folder outside cloud sync, never upload
the journal, and update the existing checkout to preserve history. A new
folder starts with no history.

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
