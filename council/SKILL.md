---
name: council
description: Get review or feedback from three strong models from three different providers, and loop until they agree. Trigger when the user says "council".
---

# Council

Adapted for DeepSeek Harness from Theo's `council` skill in
https://github.com/t3dotgg/tstack/blob/main/skills/council/SKILL.md.

Before an audit, address outstanding PR comments, fix known issues, and run
relevant checks. Give the council the updated implementation; do not defer
known fixes until reviews return. If the user wants to discard the
implementation and explore new ideas, skip fixes to code being replaced.

Bring in three delegates to help with the user's request, usually for review
or feedback. Use one strong model from each of three different providers, at
high reasoning effort. If the user's instructions name council members, use
those. Otherwise pick the latest flagship model from each provider, for
example Claude Opus, GPT, and Gemini Pro.

## Starting the delegates in DeepSeek Harness

The plain `subagent` tool has no model or provider choice, so it cannot seat a
council. Use the `workflow` tool instead: its `agent(prompt, opts)` hook takes
independent `provider` and `model` overrides. Saying "council" counts as the
user's explicit request for a workflow.

Run the three delegates in parallel in one script, for example:

```js
const members = args.members; // [{ label, provider, model }, ...]
const results = await parallel(
  members.map((m) => () =>
    agent(args.brief, { label: m.label, provider: m.provider, model: m.model, phase: "review" }),
  ),
);
return members.map((m, i) => ({ member: m.label, review: results[i] }));
```

Pass the provider and model ids that this harness has configured. If you cannot
reach three different providers, or a named member is unavailable, report it
instead of substituting. A `null` result means that delegate failed; report it
as failed, do not rerun it silently on another provider.

Give each delegate the request and relevant context: the brief, the diff or
file paths, and for later rounds the prior findings, your responses, and any
unresolved objections. Delegates do not see this conversation. For review or
feedback, tell them their work is read-only and that they must not edit files.
Collect their responses and summarize the useful findings, disagreements, and
recommended next steps.

## Scoring and rounds

For a code review, ask each delegate for a score out of 10.
Count each full review pass as one round.
A fresh review after fixes starts a new round.

If the work ends in a pull request, put the results in the PR description.
Put this section before the model and harness line at the end:

```markdown
## Council review

Rounds: 2

| Delegate | Round 1 | Round 2 |
| --- | --- | --- |
| Claude Opus | 7/10 | 9/10 |
| GPT | 8/10 | 10/10 |
| Gemini Pro | 7/10 | 9/10 |
```

If a delegate gives no score, write `no score`. Do not invent one.
If the PR is open, edit the description. Do not post a comment for this.
If there is no PR, put the same results in the final reply only.

If you agree with their recommendations, make the changes and request a fresh
review after. Continue this process until all delegates are satisfied with the
outcome.

Do not let repeated reviews result in scope creep. It is your job to fight to
keep scope limited.
