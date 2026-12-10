## Summary
<2–4 sentences: what changed and why>

## Refs
<business rules, ADRs, PRD features or stories, e.g. BR-020, ADR-0001, F-03; docs edited in this PR>

## Tests
<commands run + short result, e.g. bundle exec rspec — 42 examples, 0 failures>
<the specs added or changed, one line each>

## Manual checks pending
<what has only been checked by specs and still needs a look in the browser (EN and VI); "None" if nothing>

## Checklist
- [ ] Full local CI passes (1.2)
- [ ] No new gem or importmap pin (or approved by the repository owner)
- [ ] Migrations are reversible; no merged migration was edited
- [ ] Every new UI text is in both `config/locales/en.yml` and `vi.yml`
- [ ] PRD / business rules / data model / ADR / STATUS.md updated where needed
- [ ] No secrets and no real personal data

## Tôi làm thay bạn, nhưng bạn cần biết
<at most 3 points, the ones most likely asked in an interview; skip config, CSS and generated code. Each point:
what and why (2–3 simple Vietnamese sentences), trade-off (1 sentence), where (`path:line`), interview line (1 short
English sentence). Security work is always a point and names its specs. No check question. The owner merges only
after reading this section (CLAUDE.md)>
