# Learnings

### 2026-03-13 — GPT-5 uses max_completion_tokens, not max_tokens
- **What:** OpenAI GPT-5 rejects the `max_tokens` parameter with a 400 error. Must use `max_completion_tokens` instead.
- **Why it matters:** This is a breaking API change from GPT-4o to GPT-5 that's not obvious until you hit it.
- **Fix/Pattern:** Always use `max_completion_tokens` when targeting GPT-5 or newer models.

### 2026-03-13 — GPT-5 doesn't support temperature parameter
- **What:** GPT-5 rejects any `temperature` value except the default (1). Setting `temperature: 0` returns a 400 error.
- **Why it matters:** Common pattern for deterministic output (temp=0) doesn't work with GPT-5.
- **Fix/Pattern:** Omit `temperature` entirely when using GPT-5.
