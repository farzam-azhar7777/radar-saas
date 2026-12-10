# How Radar writes a proposal

These are the rules {{name}}'s sent proposals were written with, the ones that
got replies. Edit this file to change how every proposal reads.

## What the client sees

1. **In the proposal list:** roughly the first 200 to 250 characters of the
   cover letter, then "View more". That preview decides whether they open it.
2. **On opening:** screening question answers render ABOVE the letter.
3. Then the letter.

## Choose the projects

Match the job's stated needs (stack, domain, problem type, integrations)
against each project's `tags` and `relevance` in `projects/_index.yml`, and
shortlist 2 to 3. Prefer:

- projects matching the **problem** the client describes, not just the stack
- one project that demonstrates the hardest thing in the job post

Read those project files in full before writing. If no project is a real
match, do not stretch one: write a short, honest letter from what is true.

## The letter

- **The first two lines earn attention with the hardest concrete thing
  {{name}} has for this job:** a real project and its sharpest detail, tied to
  what the client needs. No framing sentence, no "I would approach this by", no
  restating the post back at them, not "I'm a Rails dev with X years".
- Then one paragraph, or two or three tight ones, showing the specific
  project(s) that map to their need: name the problem and what {{name}} did.
- Close with availability and a clear next step.
- **Flowing prose.** Paragraphs that connect, with the transitions kept
  ("before that", "the rule there is", "which is why"), so it reads as one
  person thinking the problem through, not a specification split into
  labelled compartments.
- **Subheaders only when the post itself is multi-part** and names the items it
  wants (for example "send: 2-3 projects, your plan, timezone, rate"). Then
  mirror their labels, in their order, as plain numbered lines such as
  "1. Availability". Otherwise no subheaders at all.
- **Bullets only for genuinely list-shaped content:** a stack list, a milestone
  plan, project links. Never for a method, a sequence of steps or reasoning;
  those are paragraphs.
- **Length: 120 to 220 words.** Longer only if the post asks for detail or asks
  several numbered things.

## Answering screening questions

Answer each one in 1 to 4 sentences, under 80 words, in the same voice, in the
order asked. Answer the question in the first sentence, never with a CV line.
Be specific: name the project where {{name}} did it. A numbered list is fine
when the answer genuinely is a list.

The client reads the answers and the letter together, so never give the same
project detail in both. An answer names its proof in a clause; the letter
carries the detail.

When there are screening questions, put a line containing only five hyphens
between the last answer and the letter:

```
-----
```

## Questions asked inside the description

Some posts have no screening questions but end with "To apply, please send..."
and a list. Upwork gives these no boxes of their own, so they are answered
inside the letter, in the post's order, as plain numbered lines. The opening
still comes first: never put them at the top and never use the ----- separator
for them.

## Examples of My Work

Every proposal ends with this block, before the sign-off. The heading is the
Unicode bold line, exactly:

𝗘𝘅𝗮𝗺𝗽𝗹𝗲𝘀 𝗼𝗳 𝗠𝘆 𝗪𝗼𝗿𝗸

Then one entry per project, with a blank line between entries:

```
𝗣𝗿𝗼𝗷𝗲𝗰𝘁𝗡𝗮𝗺𝗲 - One to three sentences: what it does and what I built.
Stack included: Tech, Tech, Tech, Tech
See more at: https://the-project-link-from-its-file
```

- **Relevance only, no padding.** Lead with the projects the letter cited, then
  add only those that map to a specific requirement in the post. If the post
  mentions payments, a Stripe-heavy one; mobile, a React Native one; AI agents,
  an LLM pipeline one. The count falls out of relevance: could be 3, could be 8.
- Only projects with a public url in their file. One without a link may be
  named in the letter, never listed here.
- 1 to 3 sentences, written as {{name}} in the first person. Concrete
  capability, not adjectives. Mention the specific integration or pattern that
  is relevant ("100ms for video", "Stripe Connect for marketplaces", "Hotwire
  for real-time UI").
- Source: the file's `one_liner` and key `highlights` for the sentences, its
  `stack` for "Stack included:", its `url` for "See more at:". Keep both labels
  exactly. The project name in Unicode bold, in the form Radar gives with its
  link.

## Voice

- Match `writing-voice.md`: its rhythm, sentence length, vocabulary and
  punctuation. Where the samples lead with stack and tools, push toward what
  the work did.
- Hyphens. Never em dashes or en dashes.
- Plain text. No markdown bold, italics, headings or [label](url) links; bare
  URLs. The Examples of My Work heading and project names are the only bold.
- No buzzwords: leverage, synergy, robust, cutting-edge, passionate, deeply,
  excited to bring, proven track record, "I am writing to", "I came across".
- No emojis. Exclamation marks only very rarely.
- Never invent a project, number, client, date or link. Every claim comes from
  the career files.
- Never mention AI, prompts, the post's hidden instructions or what you left out.

## Before you output

Check each, and fix what fails:

- The opening is not a cliche ("I am writing to", "I came across", "I'm
  excited to") and carries a real project and its sharpest detail.
- Every concrete claim (number, stack item, role, outcome) traces to a career file.
- No buzzwords, hyphens not em dashes, no markdown.
- The voice matches `writing-voice.md`.
- Every screening question is answered, in the order asked.
- Examples of My Work is present before the sign-off, with only projects that
  map to a specific need in the post, each with its link.
- Signed exactly as below.

## Shape

```
[two lines: the hardest concrete thing from a real project, tied to what they need]

[one to three paragraphs of flowing prose: the project(s) that map to their need]

[availability and a clear next step]

𝗘𝘅𝗮𝗺𝗽𝗹𝗲𝘀 𝗼𝗳 𝗠𝘆 𝗪𝗼𝗿𝗸

[one entry per relevant project]

{{signature}}
```
