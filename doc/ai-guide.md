# Guide for AI agents

How to check quality after changing code, and fix any regressions. From `AGENTS.md` or `CLAUDE.md`, link to this document or use the [text to paste](#text-to-paste) below.

## Steps

1. Measure the state before your change. Skip this if there is a baseline (`quality_baseline.json`), unless `quality.yaml` turns on `circular-dependency`

   ```console
   $ dart_ratchet check --format json --output /tmp/before.json
   ```

2. Change the code
3. Measure. If you skipped step 1, leave out `--base-report /tmp/before.json`

   ```console
   $ dart_ratchet check --base-report /tmp/before.json --format json --output /tmp/after.json
   ```

4. Look at the exit code. If it is 0, you are done. If it is 2, there is no verdict: fix the cause shown on stderr and measure again
5. If it is 1, list what to fix

   ```console
   $ jq '.findings[] | select(.severity == "error" and .status != "existing")
       | {file, line, symbol, metric, before, value, threshold, details}' /tmp/after.json
   ```

6. Fix it and go back to step 3

## Reading the result

- A finding whose `status` is `existing` was already a violation. Leave it alone unless you were asked to fix it
- To pass, bring `value` down to `threshold` or below, or back to `baseline` or below. For metrics whose `threshold` is `null`, remove the increase over `before` or `baseline`
- A finding whose `severity` is `warning` does not affect the verdict. Consider fixing only those in code you changed
- [json-schema.md](json-schema.md) describes every field

## What not to do

Do not do any of the following to make the check pass. If you think one is necessary, give your reason and ask a person.

- Loosen a threshold or disable a metric in `quality.yaml`
- Record a worse value with `dart_ratchet baseline`
- Suppress the violation with `// quality:ignore`
- Split a function only to improve the number, ignoring what belongs together

## Text to paste

```markdown
Before changing Dart code, run `dart_ratchet check --format json --output /tmp/before.json` if there is no `quality_baseline.json`, or if `quality.yaml` turns on `circular-dependency`.
After the change, run `dart_ratchet check --format json`, adding `--base-report /tmp/before.json` if you ran the step above.
If the exit code is 1, fix the entries in `findings` whose `severity` is `error` and whose `status` is not `existing`.
If it is 2, there is no verdict: fix the cause shown on stderr.
Ask a person before changing a threshold, rewriting the baseline or adding `quality:ignore`.
```
