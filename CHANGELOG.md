# Changelog

## [Unreleased]

## [0.5.0] - 2026-12-29

### New

- `assertions:` in `.spec_guard.yml` names the methods of your own that assert something, such as `verify_total` or `check_*`. `diff` and `check` then count them.
- Mocha's `expects`, and any method with the word `assert` or `refute` in its name, such as `sidekiq_assert_enqueued_jobs`, count as assertions. So does a `.to` on a variable that holds an `expect`.
- An example in the block of an `it_behaves_like` or `include_examples` is read as an example. `check` finds its tag, `tag` can write one, and `diff` reports what happened to it.

### Changed

- Each call of a helper in the same file counts for all that the helper asserts. It used to count as one, or as two for a helper named like an assertion, so `diff` could report a loss when assertions only moved into a helper, and gave the wrong number when a call was taken out.
- `diff` reports a case that was taken out of a loop when another loop in the same example, helper or hook has a size that is not known. It used to give up on the whole of it. A block given to a method such as `I18n.with_locale` is one of those.
- `diff` no longer reports a module around the groups of a file (`setup/changed`) for each edit in it. What else is in the module still counts.
- `diff` no longer reports a shared group as changed (`setup/changed`) when only a tag in it changed. A tag that is gone still has its own notice.
- `diff` follows a spec file that was renamed, and compares its examples with the ones they became. It used to report each of them as gone (`proof/removed`), unless its text was the same.
- `diff` recognises a new name. When `brief_spec.rb` became `proposal_spec.rb`, an example that differs only in “brief” and “proposal” is not reported on its own, and neither is its setup. One notice (`spec/renamed`) lists the files. An old word that comes back is still reported.
- `diff` no longer says that a clause moved its proof (`evaluation/moved`) when its spec file was only renamed.
- `diff` reports a case that was taken out of a loop in a helper method or a hook, and a call that was taken out of a helper (`setup/weakened`). With `--all` and no tag, it used to say nothing.
- `diff` follows the examples of a clause that ended (superseded, retired or deleted). One that is still there and got weaker is reported (`proof/weakened`, `proof/skipped`, `proof/unused`, `setup/weakened`). One that is gone or checks something else is named under the notice for the clause. It used to say nothing about them, with `--all` as well.
- `diff` no longer takes an example of a clause that ended for another one, much like it, that is gone.
- `check` fails when a clause that has ended still lists a spec file that does not exist (`evaluation/missing-file`). `sync` empties the list of a clause that has ended, as `supersede` and `retire` do.

## [0.4.0] - 2026-12-28

### Changed

- `diff` reports a case that was taken out of a loop inside an example (`proof/weakened`). With `--all` and no tag, it used to say nothing.
- A guarded example with new words and new code is matched by how much its name has in common with the new ones, not by its place in the file. One that has little in common with any is reported as gone (`proof/removed`). It used to be compared with whatever stood in its place, which could hide a loss or report one that never was.
- A notice about an example with a new name gives the new name as well.
- A notice names an example that has no description by its code, and adds the group when another example in the file has the same name.
- A loop that moved from around an example to inside it is no longer reported as lost cases.
- A guarded example that moved whole to another file is no longer reported as changed when another one took its place.

## [0.3.0] - 2026-12-25

First release as `spec_guard`. It replaces `agent_primitives`, which stopped at 0.2.0, so the versions go on from there.

### New

- `diff --all` covers the whole suite with no tags. It reports examples that were removed, skipped, emptied, or lost assertions or loop cases, and conditions that can now skip them.
- `diff` follows what an example depends on in its own file: `let`, `subject`, hooks, helper methods, matchers, constants, shared groups, and any loop or condition around it. It reports each change once, as `setup/changed` or `setup/weakened`, with the number of examples that depend on it.
- `guard: true` guards an example with no capability doc. It also works on a group, and as `:guard`.
- `guard: "orders#I2"` names a clause, the same as `intent: "orders#I2"`.
- `plan` writes a case that is still to be built, as an empty example, and names its file in the doc. A doc can then say what to build before any code exists.
- Commands write the docs and the tags: `add`, `supersede`, `retire`, `reword`, `remove`, `status`, `history`, `sync` and `tag`.
- `diff --strict` exits 1 when there is a notice. `diff` reports an example that is now skipped.
- `tag --replace CLAUSE` moves an example from one clause to another, such as after two branches gave one id to two clauses.
- Commands that write wait for each other, and write a file whole or not at all.
- `.spec_guard.yml` sets the folders, the tag that commands write, and `require_plan`.

### Changed from agent_primitives

- `evals` is now `check`, and `guard` is now `diff`. `proofs` keeps its name.
- The docs live in `docs/capabilities/`. The history section is `## History`; `## Provenance` is read too.
- Plans are optional. Set `require_plan: true` to require `plan:` on an amending doc and a `planned` history entry.
- Finding codes that began `provenance/` now begin `history/`. A changed or removed proof is reported once for each example, by name, with every clause it proves.
- A command that cannot run exits 2. A failed check still exits 1.
- Spec files are parsed, not matched as text. A tag in a comment, a string or another method's arguments no longer counts, and neither does one built by an expression, such as `intent: names.grep(/x/)`.
- An empty or skipped example no longer proves a clause on a `built` doc. `check` fails, and `status built` refuses.
- `check` warns when the example that proves a clause has no assertion in its file (`proof/no-assertion`), and fails on a spec file that is not valid Ruby (`spec/invalid`).
- `diff` reports new words in a clause even when a new history entry names it. An entry used to silence it.
- `check` also fails when a clause is proven only by an example in a shared group that nothing includes (`proof/unused`).
- `check` fails on a doc with the same key twice in one place (`doc/malformed`), which is what a merge that keeps both sides of a new clause leaves.
- `check` asks for no specs of a `deprecated` capability.
- `diff` accepts a new history entry between older ones, as a merge can leave them. It says so when the doc could not be read at the earlier revision.
- `diff` ignores changes to comments, blank lines, line breaks, indentation and tags. It used to report them as a changed proof.

### Removed

- The `import` command. The skills are now examples in `examples/skills/`, to copy if you want them.
- The check for docs in the retired prose format (`doc/legacy-format`).

### Fixed

- `diff` missed specs in a folder marked `export-ignore` in `.gitattributes`, and specs that a change to the settings had moved out of sight.
- `proofs --since` found nothing when the app was in a subdirectory of its repository.

### Moving from agent_primitives

1. Replace the gem, and rename the commands wherever you run them.
2. To keep your docs where they are, add `.spec_guard.yml`:

   ```yaml
   docs: docs/primitives/capabilities
   tag: intent
   require_plan: true
   ```
