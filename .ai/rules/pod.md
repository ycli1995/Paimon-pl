# POD Documentation Rules

## Documentation Timing

- Do not read, create, or modify POD for functions that are still under active development.
- POD documentation should be introduced only after the corresponding function's implementation and public interface have become sufficiently stable.
- During active development, use source code, tests, and explicit requirements as the authoritative references.

## Stable Functions

When a function is considered stable:

- Document its purpose, arguments, defaults, and return values.
- Document important errors, side effects, and context-sensitive behavior.
- Ensure documentation matches the actual implementation.
- Prefer concise and accurate descriptions.

## Documentation Updates

- Update POD when a stable function's public API or documented behavior changes.
- Do not rewrite POD for internal implementation changes.
- Do not polish existing POD merely for stylistic preferences.

## Module Stabilization

Before a module release:

- Review all public function documentation.
- Verify documentation against implementations and tests.
- Check examples, cross-references, and POD syntax.
- Ensure terminology and formatting are consistent.

## General

- Public functions should have appropriate POD documentation.
- Document arguments, defaults, return values, and possible errors.
- Document important side effects and context-sensitive behavior.
- Keep POD consistent with the actual implementation.
- Do not document unsupported behavior or hypothetical features.
- Update POD when a public API or its behavior changes.
- Prefer concise examples that demonstrate normal usage.
- Do not invent unsupported functionality or guarantees.
- Do not treat outdated POD as authoritative during active development.
- Do not perform POD maintenance unless requested or required by the applicable workflow.
