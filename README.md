# Windows Optimization Team

Use Codex to review responsiveness, battery life and stability. The team
remembers previous results. **Only you change Windows settings.**

**Stop before any command, including a history lookup, if a drive disappears,
files are at risk or crashes recur.** Protect your data first. Reject
destructive changes or requests to weaken security. Seek human help immediately.

- **Requirements** &mdash; Use local Codex, a standard account and Windows
  PowerShell 5.1 or later. Follow local and organizational script policy.
- **Input** &mdash; Request a review or describe the symptom, task and power source.
- **Output** &mdash; Expect a review ID, decision and next step, or a reason to stop.
- **Cloud or blocked scripts** &mdash; Use the [manual checklist](START-HERE.txt).
  Manual reviews cannot save local history automatically.

[Resume a review](#continue-in-a-later-chat) &middot; [Report a trial](#report-one-final-outcome) &middot; [Recover from an error](#recover-after-a-problem)

## Start in the Windows app

1. Clone the repository or extract the ZIP to a private, writable folder
   on this PC. Avoid cloud sync, shared locations and linked folders.
2. Inspect the files before trusting the project.
3. Open the folder containing `AGENTS.md` in Codex with **Ctrl + O**.
4. Select **Windows native** with the normal sandbox and **Ask for approval**.
5. Restart Codex after adding or updating project rules.
6. Send this request in a local chat in that project.

> Run the Windows team. Reuse previous work. Balance responsiveness,
> battery life and stability. Save the safest next step. Leave Windows
> settings unchanged.

## Follow the decision

| Decision | Your next step |
| --- | --- |
| Keep | Leave the current settings in place. |
| Measure | Provide only the requested observation. Power mode and the power plan are separate settings. |
| Pause | Stop testing until you resolve the safety concern. |
| Optional trial | Test one setting or report Skipped. |
| Escalated | Seek human help with a summary and the existing IDs. |

### Test one setting

1. Check the saved plan for the change, metric, comparison method, success rule, stop conditions and undo step.
2. Record the original setting.
3. Take a baseline reading. Use two readings per setting for verification.
4. Change only the planned setting yourself.
5. Repeat the task under matching conditions on the same power source.
6. Restore the original for unclear gains or any downside. Stop at any safety risk.

| Trial | Measurement |
| --- | --- |
| One optional startup app | Time routine sign-ins in seconds until the same app becomes usable. Avoid extra restarts. |
| Balanced mode on battery or 60 Hz on the internal display | Compare matching unplugged runs of 30 to 60 minutes. Use battery percentage points lost per hour or preselect watts with verified energy readings. Report task time separately. |

### Report one final outcome

Send the review ID, effects and any readings in the same project. Use the
[report template](START-HERE.txt). Include both pairs together if you
repeated the comparison. Choose the first description that fits.

| Situation | Outcome |
| --- | --- |
| You made no change. | Skipped |
| You changed several settings together, abandoned the comparison or cannot tell what caused the result. | Inconclusive |
| The change made something worse, even if you undid it. | Worse |
| You saw no benefit. | NoBenefit |
| You saw a benefit without a downside. | Improved |
| You restored the setting without reporting an effect. | Reverted |

For verification, confirm one change under matching conditions with no
downsides. Both trial readings must fall below both baselines. A single gain
stays provisional. Skipped, Reverted and Inconclusive stay neutral.

## Continue in a later chat

Update the same project folder to preserve history. A new folder starts fresh.

| Goal | Message to Codex |
| --- | --- |
| Check previous outcomes | Which tests should we avoid repeating, and which gains did we verify? |
| View past decisions | Show my Windows team history without scanning. |
| Resume a review | Continue the last review. Skip completed work. |
| Report a downside | Record Worse for review [ID]. Scrolling got worse, so I restored the original setting. |
| Check a new symptom or a change the team cannot detect | I have a new slowdown on battery. Take a fresh baseline. |

### Know when to stop

- Close the open trial before starting another. Each trial type gets one
  proposal per journal. Startup covers all apps because the journal omits names.
- Seek human help at **five attempts per focus**. Escalation creates no new
  ID. You can still close the fifth trial. Refreshing or opening a new chat
  cannot reset the limit.

Each deliberate measurement request or trial plan counts once. The team
blocks duplicate requests for the same finding and focus. Scans, automatic
safety decisions, history lookups and outcome reports use no attempts.

## Understand a review

The [coordinator](AGENTS.md) uses the [local runner](Review-Windows.ps1)
to collect evidence and enforce checks. Agent analysis requires a Codex chat.

**History** checks prior failures first. A lookup skips Windows diagnostics
but can finish interrupted writes, import old trials or rebuild summaries.

**Review** checks the Windows build, boot time, power source, power plan,
reported refresh rate, disk health and selected seven-day event counts.
The runner pauses automatically for storage warnings and selected hardware
or crash events. Incomplete health data triggers an evidence request.
Counts alone cannot diagnose faults.

**Reuse** skips sampling and completed analysis for reviews under **60
minutes** old when context, safety, focus, workload and reported Power mode
match and boot time is available.

**Pending** reviews still need analysis, even after reuse. The
[performance](.codex/agents/performance.toml) and
[power and display](.codex/agents/power_display.toml) agents assess the same
evidence. [Reliability](.codex/agents/reliability.toml) can veto a trial.
The coordinator can decide only the latest review while pending and under
60 minutes old. It saves the decision before presenting it.

## Protect your local history

Keep `.windows-team/` private. Git ignores its plain-text files. Never
upload, edit or commit them. Keep a private backup if you need the history.
The summary returned to Codex becomes part of the conversation. The
[collector](Check-Windows.ps1) omits full logs, usernames and serials.

| File | Contents |
| --- | --- |
| `known-bad.md` | Trials reported as Worse or NoBenefit. |
| `known-good.md` | Improvements that passed the test defined before the trial. |
| `attempts.jsonl` | Measurement requests, trial plans and outcomes linked by review ID. The runner only appends entries. |
| `reviews.json` | The last 30 ordinary reviews, up to three trial records and an exact copy of the attempt lines for recovery. |

The runner uses a lock and temporary files to save the journal before
appending new lines. Anyone with local write access could edit both copies.
The team reads validated evidence through `-History`. It rebuilds both Markdown
summaries from that evidence. Edits to a summary cannot authorize a change.
On first use, the runner imports older trials without inventing a verification
plan for past improvements.

### Recover after a problem

- Wait for any other review to finish if the history is locked.
- Check history after an interrupted save before retrying. The runner can
  append missing complete lines.
- Stop at a partial line, conflicting log or damaged journal. Preserve the folder.
- Restore both scripts from one trusted release if the integrity check fails.
- Follow the [policy check and manual checklist](START-HERE.txt) if blocked.

## Keep Windows protections in place

- Reject Registry Editor, registry writes, downloaded code, elevation and
  execution-policy changes. The collector reads three version fields from
  one fixed registry key. The team installs nothing and runs no background tasks.
- Use only fixed operations and typed values. The runner rejects linked journal
  paths, checks the collector's hash before use and stops on invalid history.
- Keep the sandbox enabled. Experimental [Codex rules](.codex/rules/windows-safety.rules)
  block matching command prefixes for requests outside the sandbox in trusted
  projects. They cannot cover every alias, path or shell wrapper or control
  programs outside Codex.

## Test the project as a developer

Run this command from the project root in a standard PowerShell session on
a development machine where policy permits it. Tests use simulated data in
a temporary project copy and skip live Windows checks.

```powershell
powershell.exe -NoProfile -NonInteractive -File .\tests\Review.Tests.ps1
```

The [MIT license](LICENSE) applies.
