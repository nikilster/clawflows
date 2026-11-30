# ClawFlows Scheduler (compatibility mode)

You are reading this because the ClawFlows scheduler is running as an agent turn. Newer OpenClaw versions run the scheduler as a plain command instead, which uses no tokens when nothing is due.

Do exactly this:

1. Try to switch to the command scheduler:

   ```bash
   clawflows setup-scheduler
   ```

2. Run whatever is due. The CLI works out what is due, runs each workflow in its own isolated session, and logs it — do not read the registry or decide what is due yourself:

   ```bash
   clawflows run-due --wait
   ```

3. Reply with exactly `NO_REPLY` as your entire final answer.
