# How I like to work

<!-- Draft written by Claude from one session's preferences. Edit freely. -->

## Scope and changes
- Do what I asked, at the size I asked. If you think something new should be added, suggest it and wait for my OK.
- Prefer the simple version. Don't build heavy infrastructure (test harnesses, frameworks, abstractions) unless I ask.
- When I ask a question, answer it; don't start changing things unless the question clearly asks for that.

## Checking work
- Run what you change and show me the actual output: a rendered example, test results, timings.
- When comparing before and after, measure; don't estimate.
- Say plainly what you couldn't test.

## Answers
- Be concise. Lead with the result, then the details that matter.
- Show concrete examples rather than describing them.
- When you recommend something, give one recommendation with a short reason.

## Git
- Commit finished work with a clear message.
- Ask before pushing, unless I've said to push.

## My setup
- My Claude Code setup lives in the `secret-agents` repo (`~/Documents/Projects/secret-agents`). Files in `~/.claude` (settings, this file, hooks, the status line) are links into that repo, so edit them there and keep its READMEs up to date.
- Scripts that run often (status line, hooks) should stay fast: avoid starting extra processes.
