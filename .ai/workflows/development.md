# Development Workflow

## General

1. Understand the requested functionality.
2. Inspect relevant source code and existing tests.
3. Identify affected public APIs and dependencies.
4. Propose a minimal implementation plan.
5. Implement only the requested functionality.
6. Add or update relevant tests and POD.
7. Run appropriate tests.
8. Summarize changes and test results.

## POD Handling

- Do not inspect POD files during active function development.
- Do not create or update POD until the user confirms that the function is stable.
- Focus on implementation, tests, and functional correctness.

## Reuse Existing Functions

Before writing code:

1. Identify existing functions relevant to the requested functionality.
2. Determine which parts of the requirement each existing function can satisfy.
3. Reuse existing functions for all supported parts.
4. Identify only the functionality that remains unsupported.
5. Implement the missing functionality using minimal additional logic.
6. Introduce a new helper function only when the missing functionality is sufficiently independent or reusable to justify one.

When an existing function partially satisfies a requirement:

- Use it as part of the implementation rather than replacing it.
- Do not duplicate its existing functionality in a new implementation.
- Keep additional logic limited to the unsupported behavior.
- Do not create wrappers or abstractions that unnecessarily duplicate or obscure the existing function's behavior.

Before introducing a new helper, explain:
- Which existing function is being reused.
- Which parts of the requirement it already satisfies.
- Which parts remain unsupported.
- Why the remaining functionality requires additional logic or a new helper.

Avoid unnecessary refactoring of existing functions solely to achieve reuse.

Do not expand the task into unrelated refactoring.
